using System.Text.Json;

namespace Tidbits.Core.Networking;

/// The account-aware identity layer for Windows — the port of the Swift
/// `PlayerIdentityStore.bootstrap()/linkApple()` re-keying logic (1.6.22 portable-identity
/// spine). This is what lets a Windows player share ONE profile with their phone, and
/// what an entitlement can key on (Decision 047).
///
/// Deliberately additive: the existing `PlayerIdentityStore` stays exactly as-is as the
/// local-first name/avatar store. This class owns the *account* — anon uid vs verified
/// email — and never blocks the app from running signed-out.
///
/// The invariant that matters: the RTDB rules only accept a write to `players/{key}` when
/// `auth.token.email_verified === true` AND `emailOwners/{key}` matches the token email.
/// So we re-key by email ONLY when the token says the email is verified; otherwise we stay
/// uid-keyed and the UI must not promise cross-device sync.
public sealed class AccountIdentity(FirebaseRtdb db, ITokenStore tokens, WindowsSignIn? signIn = null)
{
    private const string EmailKey = "account_email";

    private const string ProfileKey = "profile_cache";
    private const string PendingKey = "profile_pending";

    private readonly WindowsSignIn _signIn = signIn ?? new WindowsSignIn(db);
    private readonly SemaphoreSlim _flushing = new(1, 1);
    private readonly List<PlayerIdentity.PendingGame> _pending = Stored<List<PlayerIdentity.PendingGame>>(tokens, PendingKey) ?? new();
    private PlayerIdentity.Profile? _profile = Stored<PlayerIdentity.Profile>(tokens, ProfileKey);
    private bool _synced;   // the cloud profile was read cleanly

    private static T? Stored<T>(ITokenStore store, string key) where T : class
    {
        try { return store.Get(key) is { Length: > 0 } json ? JsonSerializer.Deserialize<T>(json) : null; }
        catch (JsonException) { return null; }
    }

    private void SavePending() => tokens.Set(PendingKey, JsonSerializer.Serialize(_pending.TakeLast(200)));

    private PlayerIdentity.Profile WithPending(PlayerIdentity.Profile p, string key) =>
        _pending.Where(g => g.BelongsTo(key)).Aggregate(p, PlayerIdentity.Apply);

    private void DropPending(string key)
    {
        _pending.RemoveAll(g => g.BelongsTo(key));
        SavePending();
    }

    /// The profile key currently in force — an email accountKey when signed in, else the
    /// anonymous uid. This is the value an entitlement lookup uses.
    public string? ProfileId { get; private set; }

    public PlayerIdentity.Profile? Profile
    {
        get => _profile;
        private set
        {
            _profile = value;
            if (value is not null) tokens.Set(ProfileKey, JsonSerializer.Serialize(value));
        }
    }
    public bool SignedIn { get; private set; }
    public string? AccountEmail { get; private set; }
    public string? AuthError { get; private set; }

    public bool CanSignIn => _signIn.IsConfigured;

    /// Idempotent; safe at launch and again after a sign-in.
    ///
    /// Prefers the token's email, falling back to the persisted one so a refreshed token
    /// that omits the claim still re-keys to the shared profile (the same trap the Swift
    /// side hit with Apple).
    public Task Bootstrap() => _booting is { IsCompleted: false } ? _booting : _booting = Load();
    private Task? _booting;

    private async Task Load()
    {
        _synced = false;
        try
        {
            var uid = await db.EnsureAuth();
            var email = db.CurrentEmail() ?? tokens.Get(EmailKey);

            if (email is { Length: > 0 } && db.CurrentEmailVerified())
            {
                SignedIn = true;
                AccountEmail = email;
                tokens.Set(EmailKey, email);
                var key = PlayerIdentity.AccountKey(email);
                ProfileId = key;
                // A read that FAILS throws to the catch below; only a real absence creates.
                var existing = await db.Get<PlayerIdentity.Profile>(PlayerIdentity.PublicPath(key));
                if (existing is not null)
                {
                    Profile = WithPending(existing, key);
                    await Swallow(db.ClaimEmailKey(key, email));
                }
                else await AdoptUidProfile(uid, key, email);
            }
            else
            {
                SignedIn = false;
                ProfileId = uid;
                var existing = await db.Get<PlayerIdentity.Profile>(PlayerIdentity.PublicPath(uid));
                if (existing is not null) Profile = WithPending(existing, uid);
                else
                {
                    Profile ??= PlayerIdentity.Profile.New(SuggestedName());
                    await db.Put(PlayerIdentity.PublicPath(uid), Profile);
                    DropPending(uid);
                }
            }
            _synced = true;
            await AdoptLocalName();
            await Flush();
        }
        catch (Exception e)
        {
            // Offline: keep the cached profile and write nothing until a clean read.
            Profile ??= PlayerIdentity.Profile.New(SuggestedName());
            AuthError = e.Message;
        }
        ProfileChanged?.Invoke();   // Settings may already be open: it read the account before this resolved
    }

    /// Raised on the UI-agnostic side whenever the profile changes (a game recorded, a
    /// bootstrap that found the account) so Settings and the wrap can re-read it.
    public event Action? ProfileChanged;
    /// The last failed profile write, for the launch diagnostics; null after a clean one.
    public string? LastRecordError { get; private set; }

    /// The name the LOCAL store carried before the portable profile became the truth
    /// (3.71): a player who named themselves on this machine keeps that name when the
    /// portable profile still has its "Player NNNN" default.
    public string? LocalNameHint { get; set; }

    /// Rename the portable profile — the leaderboard, the join screen and every device
    /// read this one; the local store mirrors it.
    public Task Rename(string name) => Change(p => PlayerIdentity.Renamed(p, name), p => new { name = p.Name });
    public Task RerollAvatar() => Change(PlayerIdentity.Reseeded, p => new { avatarSeed = p.AvatarSeed });

    private async Task AdoptLocalName()
    {
        if (Profile is not { } p || !PlayerIdentity.IsDefaultName(p.Name)) return;
        if (LocalNameHint is not { Length: > 0 } hint || PlayerIdentity.IsDefaultName(hint) || hint == "Player") return;
        await Rename(hint);
    }

    /// One field at a time: a whole-profile write would undo games another device recorded.
    private async Task Change<T>(Func<PlayerIdentity.Profile, PlayerIdentity.Profile> f, Func<PlayerIdentity.Profile, T> field)
    {
        LastRecordError = null;
        var next = f(Profile ?? PlayerIdentity.Profile.New(SuggestedName()));
        Profile = next;                                   // local-first: the UI never waits on the network
        ProfileChanged?.Invoke();
        if (!_synced || ProfileId is not { } key) return;
        try { await db.Patch(PlayerIdentity.PublicPath(key), field(next)); }
        catch (Exception e) { LastRecordError = e.Message; }
    }

    /// Record a finished solo game into the portable profile (rating + streak + stats) —
    /// the Windows leg of the identity spine, which until 2026-09-10 loaded the profile
    /// and never wrote a game into it.
    /// `day` is the day a Daily was dealt, which may be yesterday by the time it ends.
    public Task RecordGame(int correct, int total, string? day = null) => Record(correct, total, live: false, day);

    /// Record a finished LIVE night (a night keeps the streak + grants a freeze; MCQ
    /// accuracy nudges the rating when there is any).
    public Task RecordLiveGame(int correct, int answered) => Record(correct, answered, live: true);

    /// A game is queued as a change, not a new total: applied to the server's copy it
    /// survives being offline, and another device's games survive it.
    private async Task Record(int correct, int total, bool live, string? day = null)
    {
        LastRecordError = null;
        var game = new PlayerIdentity.PendingGame
            { Key = ProfileId, Day = day ?? PlayerIdentity.TodayString(), Correct = correct, Total = total, Live = live };
        Profile = PlayerIdentity.Apply(Profile ?? PlayerIdentity.Profile.New(SuggestedName()), game);
        _pending.Add(game);
        SavePending();
        ProfileChanged?.Invoke();
        if (!_synced) await Bootstrap();
        await Flush();
    }

    /// Apply queued games to the server's profile. Anything that fails stays queued.
    private async Task Flush()
    {
        await _flushing.WaitAsync();
        try
        {
            if (!_synced || ProfileId is not { } key || Profile is not { } local) return;
            var batch = _pending.Where(g => g.BelongsTo(key)).ToList();
            if (batch.Count == 0) return;
            var path = PlayerIdentity.PublicPath(key);
            for (var attempt = 0; attempt < 5; attempt++)
            {
                var (cloud, etag) = await db.GetWithEtag<PlayerIdentity.Profile>(path);
                var next = cloud is null ? local : batch.Aggregate(cloud, PlayerIdentity.Apply);
                if (!await db.CasPut(path, next, etag)) continue;
                _pending.RemoveAll(g => batch.Any(b => b.Id == g.Id));
                SavePending();
                Profile = WithPending(next, key);
                ProfileChanged?.Invoke();
                return;
            }
            LastRecordError = "The profile kept changing; the games will be sent later.";
        }
        catch (Exception e) { LastRecordError = e.Message; }
        finally { _flushing.Release(); }
    }

    /// Google sign-in, then re-key the profile onto the verified email and merge whatever
    /// was played anonymously into the account record.
    public async Task<bool> SignInWithGoogle(CancellationToken ct = default)
    {
        if (SignedIn) return true;      // already durable — never re-merge the same records
        AuthError = null;
        try
        {
            var local = Profile ?? PlayerIdentity.Profile.New(SuggestedName());
            var res = await _signIn.SignInWithGoogle(ct);
            return await AdoptFederated(local, res.Email, res.DisplayName);
        }
        catch (OAuthDeniedException e) when (e.IsUserCancellation)
        {
            return false;                                   // a closed tab is not an error
        }
        catch (OAuthNotConfiguredException)
        {
            AuthError = "Google sign-in isn't available in this build yet.";
            return false;
        }
        catch (Exception e)
        {
            AuthError = $"Sign-in couldn't complete. {e.Message}";
            return false;
        }
    }

    /// Sign in with Apple (docs/APPLE-SIGNIN-WINDOWS.md) — same re-keying as Google, so
    /// Apple and Google with the same verified email converge on ONE profile.
    public async Task<bool> SignInWithApple(CancellationToken ct = default)
    {
        if (SignedIn) return true;
        AuthError = null;
        try
        {
            var local = Profile ?? PlayerIdentity.Profile.New(SuggestedName());
            var res = await _signIn.SignInWithApple(ct);
            return await AdoptFederated(local, res.Email, res.DisplayName);
        }
        catch (OAuthDeniedException e) when (e.IsUserCancellation) { return false; }
        catch (OAuthNotConfiguredException)
        {
            AuthError = "Apple sign-in isn't available in this build yet.";
            return false;
        }
        catch (Exception e)
        {
            AuthError = $"Sign-in couldn't complete. {e.Message}";
            return false;
        }
    }

    /// Sign out → a fresh anonymous identity. Local play continues untouched.
    public async Task SignOut()
    {
        tokens.Delete(EmailKey);
        SignedIn = false;
        AccountEmail = null;
        AuthError = null;
        var uid = await db.SignOut();
        ProfileId = uid;
        var fresh = PlayerIdentity.Profile.New(SuggestedName());
        Profile = fresh;                                    // never the old account's totals
        _synced = false;
        try
        {
            var existing = await db.Get<PlayerIdentity.Profile>(PlayerIdentity.PublicPath(uid));
            if (existing is null) await db.Put(PlayerIdentity.PublicPath(uid), fresh);
            else Profile = existing;
            _synced = true;
        }
        catch (Exception e) { LastRecordError = e.Message; }
    }

    /// Records keyed by the auth uid that other stores know about (daily boards,
    /// standings, duel slots), as database paths.
    public Func<string, Task<IEnumerable<string>>>? OwnedPaths { get; set; }

    /// Set when [DeleteAccount] fails, so the UI can say WHY instead of silently doing nothing.
    public string? DeleteError { get; private set; }

    /// Permanently delete this player's account and its data, then start fresh.
    ///
    /// Twin of Swift `PlayerIdentityStore.deleteAccount()`, and deliberately in the SAME order
    /// (Decision 048): account-keyed nodes, then auth-uid-keyed nodes, then `emailOwners` LAST
    /// because other rules read it as the ownership proof, then the credential itself. Every
    /// node delete is best-effort — a stale standings row must not strand a player mid-deletion
    /// — but the credential delete is authoritative and is what this returns on.
    ///
    /// Shared records are not ours to delete: a duel drops only OUR player slot, never the
    /// whole node, or the opponent loses their game too.
    public async Task<bool> DeleteAccount()
    {
        DeleteError = null;
        // The check below reads the token, so there has to be one: with none loaded, a
        // Google sign-in read as anonymous and was erased.
        try { await db.EnsureAuth(); }
        catch (Exception e)
        {
            DeleteError = $"Nothing was deleted. Check your connection and try again. {e.Message}";
            return false;
        }

        // Firebase refuses to delete an old sign-in, and only after every record was gone.
        if (!db.IsAnonymous() && !(db.SinceSignIn() < TimeSpan.FromMinutes(5)))
        {
            DeleteError = "Nothing was deleted. To confirm it is you, sign out, sign in again, then delete your account.";
            return false;
        }

        // Launched offline, no profile was ever read: without its key the profile and daily
        // log would outlive an account the player was told is gone.
        if (ProfileId is null) await Bootstrap();
        var key = ProfileId;
        var authUid = db.Uid;
        if (key is null)
        {
            DeleteError = "Nothing was deleted. Check your connection and try again.";
            return false;
        }

        // Published quizzes, boards, and duel slots: only this credential can remove them.
        if (authUid is not null)
        {
            foreach (var bucket in new[] { "published", "quizzes" })
            {
                try
                {
                    var ids = await db.Get<Dictionary<string, JsonElement>>($"{PlayerIdentity.PrivatePath(authUid)}/{bucket}");
                    foreach (var id in ids?.Keys ?? Enumerable.Empty<string>()) await Swallow(db.Delete($"quizzes/{id}"));
                }
                catch (Exception e) { LastRecordError = e.Message; }
            }
            if (OwnedPaths is not null)
            {
                try { foreach (var path in await OwnedPaths(authUid)) await Swallow(db.Delete(path)); }
                catch (Exception e) { LastRecordError = e.Message; }
            }
        }

        if (key is not null)
        {
            await Swallow(db.Delete(PlayerIdentity.PublicPath(key)));
            await Swallow(db.Delete($"dailyLog/{key}"));
        }
        if (authUid is not null)
        {
            await Swallow(db.Delete(PlayerIdentity.PrivatePath(authUid)));
            await Swallow(db.Delete($"pushTokens/{authUid}"));
        }
        // LAST of the nodes — the ownership proof other rules read.
        if (key is not null) await Swallow(db.Delete($"emailOwners/{key}"));

        try
        {
            var fresh = await db.DeleteAccount();
            tokens.Delete(EmailKey);
            SignedIn = false;
            AccountEmail = null;
            AuthError = null;
            ProfileId = fresh;
            _pending.Clear();
            SavePending();
            _synced = true;
            var profile = PlayerIdentity.Profile.New(SuggestedName());
            Profile = profile;
            await Swallow(db.Put(PlayerIdentity.PublicPath(fresh), profile));
            return true;
        }
        catch (Exception ex)
        {
            DeleteError = $"Couldn't delete your account. {ex.Message}";
            return false;
        }
    }

    private static async Task Swallow(Task t)
    {
        try { await t; } catch { /* best effort: the caller carries on */ }
    }

    /// The shared tail of ANY federated sign-in (Google or Apple): re-key the profile onto
    /// the verified email and merge this device's anonymous play into the account record.
    /// Kept in one place so the two providers can never drift — that convergence is the
    /// whole point of the email-keyed spine.
    private async Task<bool> AdoptFederated(PlayerIdentity.Profile local, string? providerEmail, string? displayName)
    {
        var email = FirstNonEmpty(providerEmail, db.CurrentEmail());
        if (email is null || !db.CurrentEmailVerified())
        {
            // Signed in, but not with a verified email — the RTDB rules would reject every
            // email-keyed write, so stay uid-keyed and say so honestly rather than
            // promising a sync that would silently fail.
            AuthError = "Signed in, but that account has no verified email — "
                      + "your records will stay on this device.";
            return false;
        }

        var key = PlayerIdentity.AccountKey(email);
        await db.ClaimEmailKey(key, email);
        var existing = await db.Get<PlayerIdentity.Profile>(PlayerIdentity.PublicPath(key));
        var merged = existing is null ? local : PlayerIdentity.Merge(local, existing);

        if (PlayerIdentity.IsDefaultName(merged.Name) && FirstNonEmpty(displayName) is { } n)
            merged = merged with { Name = n.Length > 24 ? n[..24] : n };

        await db.Put(PlayerIdentity.PublicPath(key), merged);
        _pending.Clear();                                   // counted in `merged`
        SavePending();
        Profile = merged;
        ProfileId = key;
        AccountEmail = email;
        _synced = true;
        tokens.Set(EmailKey, email);
        SignedIn = true;
        return true;
    }

    /// Migrate an anonymous uid-keyed profile onto the email key the first time we see it.
    private async Task AdoptUidProfile(string uid, string key, string email)
    {
        var older = await db.Get<PlayerIdentity.Profile>(PlayerIdentity.PublicPath(uid));
        Profile = older is not null ? WithPending(older, key) : Profile ?? PlayerIdentity.Profile.New(SuggestedName());
        await db.ClaimEmailKey(key, email);
        await db.Put(PlayerIdentity.PublicPath(key), Profile);
        DropPending(key);
    }

    private static string? FirstNonEmpty(params string?[] xs) =>
        xs.Select(x => x?.Trim()).FirstOrDefault(x => !string.IsNullOrEmpty(x));

    private static string SuggestedName() =>
        $"Player {Random.Shared.Next(1000, 9999)}";
}
