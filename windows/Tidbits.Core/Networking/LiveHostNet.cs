using System.Text.Json;

namespace Tidbits.Core.Networking;

/// The SHARED Firebase RTDB host bridge (the live/{code} contract) — used by both the
/// Tidbits Live cockpit AND the cross-platform Trivia Night host. The host owns the
/// room: publishes `pub` as it advances, streams joined `teams` + their `answers`,
/// writes `scores`. Core — no UI. Port of MacLiveHostNet_macOS.swift.
///
/// Concurrency: SSE watchers run on background tasks and fold events into the state
/// dicts under a lock; `Changed` fires after each apply. The UI consumer marshals to
/// its thread (the dicts are read via snapshot accessors, also locked).
public sealed class LiveHostNet
{
    private readonly FirebaseRtdb _db;
    private readonly object _lock = new();

    public LiveHostNet(FirebaseRtdb? db = null) => _db = db ?? new FirebaseRtdb();

    public string Code { get; private set; } = "";
    public string HostUid { get; private set; } = "";
    public string? LastError { get; private set; }
    public bool IsOpen => Code.Length > 0;

    private readonly Dictionary<string, LiveRoom.Team> _teams = new();
    /// A3.12: the host's renames (`meta/names/{uid}` — under `meta`, which the deployed rules already hand the host) laid over the joiner-owned team names.
    private readonly Dictionary<string, string> _names = new();
    private string NameOf(string uid, string wire) => _names.TryGetValue(uid, out var n) && !string.IsNullOrWhiteSpace(n) ? n.Trim() : wire;
    private readonly Dictionary<string, int> _scores = new();
    /// A2.14: every table's joker pick (`jokers/{uid}`), live; the host locks a round's
    /// picks when it starts (`LiveJoker.Played`).
    private readonly Dictionary<string, LiveRoom.Joker> _jokers = new();
    public IReadOnlyDictionary<string, int> JokerPicks() { lock (_lock) return _jokers.ToDictionary(kv => kv.Key, kv => kv.Value.Round); }
    private readonly Dictionary<string, LiveRoom.Answer> _answers = new();

    /// Fires (off the UI thread) after any roster/score/answer change — the consumer marshals.
    public event Action? Changed;

    public readonly record struct Joined(string Id, string Name, int Score, string? Joker = null)
    {
        public bool HasJoker => Joker is not null;
        public bool IsPaper => Id.StartsWith("paper:", StringComparison.Ordinal);
    }

    /// A3.12: rename a joined team for the whole night — the projector, the standings,
    /// the answer sheet and the exports all read the merged name.
    public async Task Rename(string uid, string name)
    {
        var n = name.Trim();
        if (string.IsNullOrEmpty(Code) || string.IsNullOrEmpty(uid) || n.Length == 0) return;
        if (n.Length > 40) n = n[..40];
        try { await _db.Put($"{LiveRoom.Path(Code)}/meta/names/{uid}", n); } catch { return; }
        lock (_lock) _names[uid] = n;   // the stream echoes it; the cockpit should not wait
        Changed?.Invoke();
    }

    public IReadOnlyList<Joined> JoinedList()
    {
        lock (_lock)
            return _teams.Select(kv => new Joined(kv.Key, NameOf(kv.Key, kv.Value.Name), _scores.GetValueOrDefault(kv.Key)))
                         .OrderByDescending(j => j.Score).ThenBy(j => j.Name, StringComparer.Ordinal).ToList();
    }

    /// G7: the joins as roster members. The wire already carried what the roster
    /// needs — name and joinedAt keyed by uid — so several phones on one team was
    /// never a transport problem, only a grouping one. Mirrors Swift
    /// `LiveHostNet.members`.
    public IReadOnlyList<LiveMember> Members()
    {
        lock (_lock)
            return _teams.Select(kv => new LiveMember
            {
                Uid = kv.Key, TeamName = NameOf(kv.Key, kv.Value.Name), JoinedAt = kv.Value.JoinedAt,
            }).ToList();
    }

    /// G7: one row per TEAM, not per device. Only one member is ever scored for a
    /// question, so summing the members is the team's score. Mirrors Swift
    /// `joinedTeams`.
    public IReadOnlyList<Joined> JoinedTeams()
    {
        var members = Members();
        lock (_lock)
            return LiveTeamRoster.Teams(members).Select(t =>
                {
                    var score = t.Members.Sum(m => _scores.GetValueOrDefault(m.Uid));
                    return new Joined(t.Leader?.Uid ?? t.Key, t.Name, score);
                })
                .OrderByDescending(j => j.Score).ThenBy(j => j.Name, StringComparer.Ordinal).ToList();
    }

    /// Make the net look OPEN with a roster, without a network — the projector
    /// snapshot tests draw the join card, the team strip and the vote tally from
    /// this. Nothing here touches the database. Mirrors Swift `previewSeed`.
    public void PreviewSeed(string code, IReadOnlyDictionary<string, LiveRoom.Team> teams,
                            IReadOnlyDictionary<string, int> scores, IReadOnlyDictionary<string, LiveRoom.Answer> answers)
    {
        lock (_lock)
        {
            Code = code; HostUid = "preview-host";
            _teams.Clear(); foreach (var kv in teams) _teams[kv.Key] = kv.Value;
            _scores.Clear(); foreach (var kv in scores) _scores[kv.Key] = kv.Value;
            _answers.Clear(); foreach (var kv in answers) _answers[kv.Key] = kv.Value;
        }
        Changed?.Invoke();
    }

    public IReadOnlyDictionary<string, LiveRoom.Answer> AnswersSnapshot()
    {
        lock (_lock) return new Dictionary<string, LiveRoom.Answer>(_answers);
    }

    public int ScoreOf(string uid) { lock (_lock) return _scores.GetValueOrDefault(uid); }
    public int PlayerCount { get { lock (_lock) return _teams.Count; } }
    public int AnsweredCount { get { lock (_lock) return _answers.Count; } }

    /// G7: how many TEAMS have answered. `AnsweredCount` counts DEVICES, which was
    /// the same number until tables could group — a host watching for "everyone is
    /// in" would read 3 from one table of three phones and move on while two
    /// tables were still thinking. Mirrors Swift `answeredTeamCount`.
    public int AnsweredTeamCount
    {
        get
        {
            var members = Members();
            lock (_lock)
                return LiveTeamRoster.ScorableUids(
                    members, _answers.ToDictionary(kv => kv.Key, kv => kv.Value.OrderKey)).Count;
        }
    }

    private readonly List<CancellationTokenSource> _streamCts = new();
    private CancellationTokenSource? _answersCts;
    private string _currentQid = "";

    // MARK: Lifecycle

    /// Open a room and start streaming joins. Returns the code, or null on failure.
    /// The venue this room was opened for — kept so a finished night can be archived
    /// under it (A2.12); it was only ever written into the wire meta.
    public string Venue { get; private set; } = "";

    /// `resuming` is the ONE case where the previous scoreboard must survive: the host's
    /// app died mid-night and is picking the same room back up, so wiping scores would
    /// punish every table for a crash they did not cause (A2.13).
    public async Task<string?> Open(string name, string venue = "", string? code = null, bool resuming = false)
    {
        lock (_lock) _publishedMedia.Clear();
        try
        {
            var host = await _db.EnsureAuth();
            var room = code ?? Environment.GetEnvironmentVariable("TIDBITS_LIVE_CODE") ?? FirebaseRtdb.NewRoomCode();
            // A fresh night on a REUSED code must not inherit the last one's ledger (the
            // Mac hit this as F-006/F-008). A resume is the exception: that ledger is the
            // room's own, mid-night.
            if (!resuming)
            {
                try { await _db.Delete($"{LiveRoom.Path(room)}/answers"); } catch { }
                try { await _db.Delete($"{LiveRoom.Path(room)}/scores"); } catch { }
                try { await _db.Delete($"{LiveRoom.Path(room)}/jokers"); } catch { }   // A2.14: last night's picks are not this night's
                lock (_lock) { _scores.Clear(); _jokers.Clear(); }
            }
            Venue = venue;
            var meta = new LiveRoom.Meta { Host = host, CreatedAt = NowMs(), Name = name, Venue = venue, State = "lobby" };
            // A resume PATCHes meta so the host's renames (meta/names, A3.12) survive the
            // crash with the scores; a fresh night PUTs it and starts clean.
            if (resuming) await _db.Patch($"{LiveRoom.Path(room)}/meta", meta);
            else await _db.Put($"{LiveRoom.Path(room)}/meta", meta);
            Code = room;
            HostUid = host;
            _streamCts.Add(StartWatch($"{LiveRoom.Path(room)}/teams", _teams));
            _streamCts.Add(StartWatch($"{LiveRoom.Path(room)}/meta/names", _names));
            _streamCts.Add(StartWatch($"{LiveRoom.Path(room)}/scores", _scores));
            _streamCts.Add(StartWatch($"{LiveRoom.Path(room)}/jokers", _jokers));   // A2.14
            _streamCts.Add(StartRemoteWatch($"{LiveRoom.Path(room)}/control"));   // G6
            return room;
        }
        catch (Exception ex)
        {
            LastError = $"Couldn't open a networked room: {ex.Message}";
            return null;
        }
    }

    /// Decision 060: write a clip to the room ONCE so every joiner can fetch it.
    /// Returns whether the node is in place (already written counts). The caller
    /// publishes the `pub` that references it only after this returns true.
    private readonly HashSet<string> _publishedMedia = new();
    public async Task<bool> PublishMedia(string id, LiveRoom.RoomMedia media)
    {
        if (!IsOpen) return false;
        lock (_lock) { if (_publishedMedia.Contains(id)) return true; }
        if (media.Bytes > LiveRoom.MediaMaxBytes) return false;
        try
        {
            await _db.Put(LiveRoom.MediaPath(Code, id), media);
            lock (_lock) _publishedMedia.Add(id);
            return true;
        }
        catch (Exception ex) { LastError = $"Couldn't send the clip to the room: {ex.Message}"; return false; }
    }

    public async Task Publish(LiveRoom.Pub pub)
    {
        if (!IsOpen) return;
        if (pub.Qid != _currentQid) // new question → re-key the answers watch
        {
            _currentQid = pub.Qid;
            lock (_lock) _answers.Clear();
            _answersCts?.Cancel();
            _answersCts = StartWatch($"{LiveRoom.Path(Code)}/answers/{pub.Qid}", _answers);
        }
        try { await _db.Put($"{LiveRoom.Path(Code)}/pub", pub); } catch { }
    }

    public async Task SetState(string state)
    {
        if (!IsOpen) return;
        try { await _db.Patch($"{LiveRoom.Path(Code)}/meta", new Dictionary<string, string> { ["state"] = state }); } catch { }
    }

    public async Task SetScore(string uid, int score)
    {
        if (!IsOpen) return;
        lock (_lock) _scores[uid] = Math.Max(0, score);   // the stream echoes it later; a re-score reads it now
        try { await _db.Put($"{LiveRoom.Path(Code)}/scores/{uid}", Math.Max(0, score)); } catch { }
    }

    public async Task JoinAsHost(string name)
    {
        if (!IsOpen || HostUid.Length == 0) return;
        try { await _db.Put($"{LiveRoom.Path(Code)}/teams/{HostUid}", new LiveRoom.Team { Name = name, JoinedAt = NowMs() }); } catch { }
    }

    public async Task SubmitHostAnswer(string qid, int choice)
    {
        if (!IsOpen || HostUid.Length == 0) return;
        try { await _db.Put($"{LiveRoom.Path(Code)}/answers/{qid}/{HostUid}", new LiveRoom.Answer { Choice = choice, Ts = NowMs() }); } catch { }
    }

    public async Task Close()
    {
        foreach (var cts in _streamCts) cts.Cancel();
        _answersCts?.Cancel();
        _streamCts.Clear(); _answersCts = null;
        var code = Code;
        Code = "";
        if (code.Length == 0) return;
        try { await _db.Delete(LiveRoom.Path(code)); } catch { }
    }

    // MARK: G6 — the host's phone remote

    /// The remote writes to `control`; the desktop reads and DECIDES. Deliberately
    /// a separate node from `pub`: the phone never writes the show state, because
    /// two writers is how a room sees question 4 while the host reads question 5.
    public string RemotePin { get; private set; } = "";
    public int LastRemoteId { get; private set; }
    private readonly RemoteGate _remoteGate = new();
    /// Raised with a verb the host should run. The net layer does accept/refuse;
    /// the caller owns what the verbs MEAN.
    public event Action<string>? RemoteCommandReceived;

    /// Pair a remote. The PIN is shown on the LAPTOP only — the room code is
    /// printed on the projector, so it authorises nothing.
    public string StartRemote(string? pin = null)
    {
        if (pin is { Length: 6 }) RemotePin = pin;
        else if (RemotePin.Length == 0) RemotePin = LiveRemote.MakePin();
        return RemotePin;
    }
    public void StopRemote() => RemotePin = "";

    private CancellationTokenSource StartRemoteWatch(string path)
    {
        var cts = new CancellationTokenSource();
        _ = Task.Run(async () =>
        {
            while (!cts.IsCancellationRequested)
            {
                try
                {
                    await foreach (var ev in _db.Stream(path, cts.Token))
                    {
                        if (ev.DataJson is null) continue;
                        RemoteCommand? cmd = null;
                        try { cmd = JsonSerializer.Deserialize<RemoteCommand>(ev.DataJson); } catch { }
                        if (cmd is null) continue;
                        // Every refusal (wrong PIN, unknown verb, already-run id, too many
                        // wrong PINs) lives in Core and is tested there.
                        var verdict = _remoteGate.Judge(cmd, RemotePin, LastRemoteId, DateTime.UtcNow);
                        if (verdict is RemoteVerdict.WrongPin or RemoteVerdict.Resting && !string.IsNullOrEmpty(cmd.From))
                        {
                            var answer = new RemoteRefusal
                                { Id = cmd.Id, To = cmd.From, Reason = verdict == RemoteVerdict.Resting ? "rest" : "pin" };
                            // The path is `control`; the answer sits beside it.
                            try { await _db.Put(path[..^"control".Length] + "remoteAck", answer); } catch { }
                        }
                        if (verdict != RemoteVerdict.Run) continue;
                        LastRemoteId = cmd.Id;
                        RemoteCommandReceived?.Invoke(cmd.Verb);
                    }
                }
                catch { /* drop → back off + reconnect */ }
                if (!cts.IsCancellationRequested)
                {
                    try { await Task.Delay(1500, cts.Token); } catch { }
                }
            }
        }, cts.Token);
        return cts;
    }

    // MARK: Streams (self-reconnecting — RTDB resends the whole node on re-subscribe)

    private CancellationTokenSource StartWatch<T>(string path, Dictionary<string, T> dict)
    {
        var cts = new CancellationTokenSource();
        _ = Task.Run(async () =>
        {
            while (!cts.IsCancellationRequested)
            {
                try
                {
                    await foreach (var ev in _db.Stream(path, cts.Token))
                    {
                        Merge(ev, dict);
                        Changed?.Invoke();
                    }
                }
                catch { /* drop → back off + reconnect */ }
                if (!cts.IsCancellationRequested)
                {
                    try { await Task.Delay(1500, cts.Token); } catch { }
                }
            }
        }, cts.Token);
        return cts;
    }

    /// Fold an RTDB SSE event into a [uid: T] dict. Path "/" replaces the whole node;
    /// "/uid" upserts (or removes on null) one child.
    private void Merge<T>(FirebaseRtdb.StreamEvent ev, Dictionary<string, T> dict)
    {
        lock (_lock)
        {
            if (ev.Path == "/")
            {
                dict.Clear();
                if (ev.DataJson is not null)
                {
                    var map = JsonSerializer.Deserialize<Dictionary<string, T>>(ev.DataJson, Wire.Json);
                    if (map is not null) foreach (var kv in map) dict[kv.Key] = kv.Value;
                }
            }
            else
            {
                var key = ev.Path[1..];
                if (ev.DataJson is not null)
                {
                    var v = JsonSerializer.Deserialize<T>(ev.DataJson, Wire.Json);
                    if (v is not null) dict[key] = v;
                }
                else dict.Remove(key);
            }
        }
    }

    public static long NowMs() => DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
}
