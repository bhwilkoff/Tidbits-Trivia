package com.learningischange.tidbitstrivia.data

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.learningischange.tidbitstrivia.net.FirebaseNet
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.pow

/**
 * The portable Tidbits player identity on Android — ONE shared cross-platform profile
 * (players/{uid}) that spans solo + live, the twin of the Swift PlayerIdentity. The
 * Firebase SDK persists the anonymous session automatically, so the uid (hence the
 * profile) is stable across launches for free. Native Google Play Games links in later.
 * See docs/PLAYER-IDENTITY-CONTRACT.md.
 */
object PlayerIdentity {
    data class Rating(val value: Double = 1000.0, val games: Int = 0, val provisional: Boolean = true)
    data class Streak(val current: Int = 0, val longest: Int = 0, val lastPlayedDay: String = "", val freezes: Int = 0)
    data class Stats(val gamesPlayed: Int = 0, val questionsAnswered: Int = 0, val correct: Int = 0, val liveNights: Int = 0, val venuesVisited: Int = 0)
    data class Profile(val name: String, val createdAt: Long, val avatarSeed: String,
                       val rating: Rating, val streak: Streak, val stats: Stats)

    // L5 social graph: a person you've played with and added — a private "follow".
    data class Friend(val uid: String, val name: String, val avatarSeed: String = "", val since: Long = 0L)

    const val ESTABLISHED_AT = 15
    private val scope = CoroutineScope(Dispatchers.Main)

    var profileId: String? = null; private set
    var profile: Profile? by mutableStateOf(null); private set
    var friends: List<Friend> by mutableStateOf(emptyList()); private set

    /** The streak the UI should DISPLAY. Normally the profile's, but a screenshot seed pins
     *  it — assigning `profile` kept losing a race with bootstrap's write-back, and an
     *  override nothing else writes is immune to that ordering by construction. */
    var seededStreak: Streak? by mutableStateOf(null); private set
    val displayStreak: Streak get() = seededStreak ?: profile?.streak ?: Streak()

    /** Screenshot seeding only (docs/STORE-SCREENSHOTS.md §2): give the local profile a
     *  plausible streak + stats so the Records store shot doesn't read "0 days" beside a
     *  full game history. Local-only — never written to the shared plane. */
    fun seedForScreenshots(streak: Int, longest: Int, games: Int) {
        seededStreak = Streak(current = streak, longest = longest, lastPlayedDay = today(), freezes = 1)
        // On the emulator bootstrap() can leave `profile` null (no reachable backend), and a
        // `?: return` here silently produced the "0 days" Records shot. Synthesize one.
        val p = profile ?: Profile(
            name = "Player", createdAt = System.currentTimeMillis(), avatarSeed = "seed",
            rating = Rating(), streak = Streak(), stats = Stats(),
        )
        profile = p.copy(
            rating = Rating(value = 1180.0, games = games, provisional = false),
            streak = Streak(current = streak, longest = longest, lastPlayedDay = today(), freezes = 1),
            stats = Stats(gamesPlayed = games, questionsAnswered = games * 7,
                          correct = games * 7 * 3 / 4, liveNights = 2, venuesVisited = 1),
        )
    }
    /// True once promoted from anonymous via a federated sign-in (records roam + survive
    /// session loss). The Firebase SDK persists the session, so this is authoritative.
    var signedIn: Boolean by mutableStateOf(false); private set
    /// Bumped after the daily log syncs, so the daily card/lock recompose off the fresh data.
    var dailyLogRev: Int by mutableStateOf(0); private set

    /** One finished game, kept until the cloud profile has taken it. */
    data class Game(val id: String, val key: String?, val day: String, val correct: Int, val total: Int,
                    val live: Boolean, val liveNight: Boolean)

    private var prefs: android.content.SharedPreferences? = null
    private var pending: List<Game> = emptyList()
    private var loaded = false            // the cloud profile was read cleanly
    private var watching = false
    private val flushing = Mutex()

    /** Called from Application.onCreate, before anything reads the profile. */
    fun init(context: android.content.Context) {
        val p = context.applicationContext.getSharedPreferences("tidbits.identity", android.content.Context.MODE_PRIVATE)
        prefs = p
        pending = runCatching { gamesFrom(p.getString("pending", "[]")!!) }.getOrDefault(emptyList())
        profile = runCatching { profileFrom(p.getString("profile", null)!!) }.getOrNull()
    }

    private fun save() {
        val edit = prefs?.edit() ?: return
        edit.putString("pending", JSONArray(pending.takeLast(200).map {
            JSONObject().put("id", it.id).put("key", it.key).put("day", it.day).put("correct", it.correct)
                .put("total", it.total).put("live", it.live).put("liveNight", it.liveNight)
        }).toString())
        profile?.let { edit.putString("profile", profileJson(it)) }
        edit.apply()
    }

    private fun gamesFrom(json: String): List<Game> = JSONArray(json).let { a ->
        (0 until a.length()).map { a.getJSONObject(it) }.map {
            Game(it.getString("id"), if (it.has("key")) it.getString("key") else null, it.getString("day"),
                 it.getInt("correct"), it.getInt("total"), it.getBoolean("live"), it.getBoolean("liveNight"))
        }
    }

    private fun profileJson(p: Profile): String = JSONObject()
        .put("name", p.name).put("createdAt", p.createdAt).put("avatarSeed", p.avatarSeed)
        .put("value", p.rating.value).put("games", p.rating.games).put("provisional", p.rating.provisional)
        .put("current", p.streak.current).put("longest", p.streak.longest)
        .put("lastPlayedDay", p.streak.lastPlayedDay).put("freezes", p.streak.freezes)
        .put("gamesPlayed", p.stats.gamesPlayed).put("questionsAnswered", p.stats.questionsAnswered)
        .put("correct", p.stats.correct).put("liveNights", p.stats.liveNights)
        .put("venuesVisited", p.stats.venuesVisited).toString()

    private fun profileFrom(json: String): Profile = JSONObject(json).let { o ->
        Profile(o.getString("name"), o.getLong("createdAt"), o.getString("avatarSeed"),
            Rating(o.getDouble("value"), o.getInt("games"), o.getBoolean("provisional")),
            Streak(o.getInt("current"), o.getInt("longest"), o.getString("lastPlayedDay"), o.getInt("freezes")),
            Stats(o.getInt("gamesPlayed"), o.getInt("questionsAnswered"), o.getInt("correct"),
                  o.getInt("liveNights"), o.getInt("venuesVisited")))
    }

    /** One game applied to a profile, the server's or the local one. */
    fun applyGame(p: Profile, g: Game): Profile = p.copy(
        rating = if (g.total > 0) updatedRating(p.rating, g.correct.toDouble() / g.total, if (g.live) 1.5 else 1.0) else p.rating,
        // A game from before the last day already counted must not move the streak backward.
        streak = if (g.day >= p.streak.lastPlayedDay) playedStreak(p.streak, g.day, g.liveNight) else p.streak,
        stats = p.stats.copy(
            gamesPlayed = p.stats.gamesPlayed + 1,
            questionsAnswered = p.stats.questionsAnswered + g.total,
            correct = p.stats.correct + g.correct,
            liveNights = p.stats.liveNights + if (g.live) 1 else 0))

    private fun mine(g: Game, key: String) = g.key == null || g.key == key
    private fun withPending(p: Profile, key: String) = pending.filter { mine(it, key) }.fold(p, ::applyGame)

    private fun record(correct: Int, total: Int, live: Boolean, liveNight: Boolean, day: String? = null) {
        val p = profile ?: return
        val game = Game(java.util.UUID.randomUUID().toString(), profileId, day ?: today(), correct, total, live, liveNight)
        profile = applyGame(p, game)
        pending = pending + game
        save()
        scope.launch { flush() }
    }

    private suspend fun flush() = flushing.withLock {
        val key = profileId ?: return@withLock
        val local = profile ?: return@withLock
        val batch = pending.filter { mine(it, key) }
        if (!loaded || batch.isEmpty()) return@withLock
        val saved = runCatching {
            FirebaseNet.transactProfile(key) { cur -> if (cur == null) local else batch.fold(cur, ::applyGame) }
        }.getOrNull() ?: return@withLock   // kept: the next launch or reconnect applies it
        pending = pending - batch.toSet()
        if (profileId == key) profile = withPending(saved, key)
        save()
    }

    /** Ensure identity: stable anon uid → load/create players/{uid}. Local-first: shows a
     *  profile immediately, persists best-effort (works offline / before rules deploy). */
    fun bootstrap() {
        if (!watching) {
            watching = true
            runCatching { FirebaseNet.onReconnect { if (loaded) scope.launch { flush() } else if (profileId != null) bootstrap() } }
        }
        loaded = false
        scope.launch {
            try {
                val uid = FirebaseNet.ensureAuth()
                val email = FirebaseNet.currentEmail()
                if (FirebaseNet.isSignedIn() && email != null) {   // signed in → key by verified email
                    signedIn = true
                    val key = accountKey(email)
                    profileId = key
                    val remote = FirebaseNet.loadProfile(key)
                    if (remote != null) {
                        profile = withPending(remote, key)
                        runCatching { FirebaseNet.setEmailOwner(key, email) }
                    } else {                                        // migrate an older uid-keyed profile
                        val base = FirebaseNet.loadProfile(uid) ?: newProfile()
                        runCatching { FirebaseNet.setEmailOwner(key, email) }
                        runCatching { FirebaseNet.saveProfile(key, base) }
                        profile = base
                    }
                } else {                                            // anonymous → key by uid
                    signedIn = false
                    profileId = uid
                    val remote = FirebaseNet.loadProfile(uid)
                    if (remote != null) profile = withPending(remote, uid)
                    else {
                        val fresh = profile ?: newProfile()
                        profile = fresh
                        pending = pending.filterNot { mine(it, uid) }   // already counted in `fresh`
                        runCatching { FirebaseNet.saveProfile(uid, fresh) }
                    }
                }
                loaded = true
                save()
                profileId?.let { watch(it) }                    // (B) live name sync
                flush()
            } catch (e: Exception) {
                // Offline: show the cached profile and write nothing until a clean read.
                if (profile == null) profile = newProfile()
            }
        }
    }

    /** Feed a finished game into the profile (rating + streak + stats). */
    /** [day] is the day a Daily was dealt, which may be yesterday by the time it ends. */
    fun recordGame(correct: Int, total: Int, live: Boolean = false, day: String? = null) {
        if (total <= 0) return
        record(correct, total, live, live, day)
    }

    /** A finished LIVE game — advances the cross-context streak (a live night, +freeze),
     *  counts the night, nudges the rating from MCQ accuracy when available. */
    fun recordLiveGame(correct: Int, answered: Int) {
        record(if (answered > 0) correct else 0, maxOf(answered, 0), live = true, liveNight = true)
    }

    /** Wave E: write this player's cumulative per-venue season standing after a live night —
     *  keyed by the AUTH uid (the standings rule requires auth.uid === $uid). The $0 cron
     *  aggregates these into the static cross-venue leaderboard. */
    fun recordStanding(venue: String, score: Int) {
        val vk = venueKey(venue); val name = profile?.name
        if (vk.isEmpty() || score <= 0 || name == null) return
        scope.launch {
            val uid = FirebaseNet.uid() ?: return@launch
            val path = "standings/${currentSeason()}/$vk/$uid"
            runCatching {
                val existing = FirebaseNet.loadStanding(path)
                val prevScore = (existing?.get("score") as? Number)?.toInt() ?: 0
                val prevNights = (existing?.get("nights") as? Number)?.toInt() ?: 0
                FirebaseNet.setStanding(path, mapOf(
                    "name" to name,
                    "score" to (prevScore + score).toLong(),
                    "nights" to (prevNights + 1).toLong(),
                    "updatedAt" to System.currentTimeMillis()))
            }
        }
    }

    /** Byte-identical to Swift/JS: calendar-quarter season id + a path-safe venue key. */
    fun currentSeason(): String {
        val c = java.util.Calendar.getInstance()
        return "${c.get(java.util.Calendar.YEAR)}-S${c.get(java.util.Calendar.MONTH) / 3 + 1}"
    }
    fun venueKey(v: String): String = v.trim().lowercase().replace(Regex("[^a-z0-9]+"), "-").trim('-')

    /** Google sign-in → key the profile by the verified email so Apple + Google (and every
     *  device) share one record set. Merges this device's anonymous activity in; the guard
     *  prevents ever re-merging. Returns true if it merged into an existing account. */
    suspend fun linkGoogle(context: android.content.Context, webClientId: String): Boolean {
        if (signedIn) return false   // already on a durable account — never re-merge the same records
        val local = profile ?: newProfile()
        val res = FirebaseNet.signInGoogle(context, webClientId)
        val email = res.email
        if (email == null) {                                    // no email (rare) — uid-keyed fallback
            profileId = res.uid
            runCatching { FirebaseNet.saveProfile(res.uid, local) }
            signedIn = true
            watch(res.uid)
            return false
        }
        val key = accountKey(email)
        runCatching { FirebaseNet.setEmailOwner(key, email) }
        val existing = FirebaseNet.loadProfile(key)
        var merged = if (existing != null) merge(local, existing) else local
        val dn = res.displayName?.trim()
        if (isDefaultName(merged.name) && !dn.isNullOrEmpty()) merged = merged.copy(name = dn.take(24))   // (A) adopt provider name
        profile = merged
        profileId = key
        pending = emptyList()   // counted in `merged`
        loaded = true
        save()
        runCatching { FirebaseNet.saveProfile(key, merged) }
        signedIn = true
        watch(key)   // (B) live name sync
        return existing != null
    }

    private var unwatch: (() -> Unit)? = null
    /** (B) Live cross-device NAME sync — a rename elsewhere updates this device in place. */
    private fun watch(key: String) {
        unwatch?.invoke(); unwatch = null
        unwatch = FirebaseNet.observeName(key) { name ->
            val p = profile
            if (name != null && p != null && name != p.name) profile = p.copy(name = name)
        }
    }

    /** (L2) Daily log sync — when signed in, a daily completion also lands in dailyLog/{key}
     *  so "done today" + the archive follow the identity across devices. */
    fun syncDailyScore(day: String, score: Int) {
        if (!signedIn) return
        val key = profileId ?: return
        scope.launch { runCatching { FirebaseNet.setDailyScore(key, day, score) } }
    }

    /** The Daily's global board (docs/DAILY-BOARD-CONTRACT.md): after finishing TODAY's
     *  Daily, write this player's one row so the hourly cron ranks the field. Keyed by the
     *  AUTH uid (like standings). Free — sign-in not required. `marks` is the 7-char hit
     *  string, aligned to the shared pickDaily order by the caller (which has the answers),
     *  so per-question accuracy is comparable across players. */
    fun submitDailyBoard(day: String, marks: String, score: Int, correct: Int, ms: Long) {
        val name = profile?.name ?: "Player"
        val seed = profile?.avatarSeed ?: ""
        scope.launch {
            val uid = FirebaseNet.uid() ?: return@launch
            runCatching {
                FirebaseNet.setDailyBoard(day, uid, mapOf(
                    "name" to name, "avatarSeed" to seed,
                    "score" to score.toLong(), "correct" to correct.toLong(),
                    "marks" to marks, "ms" to ms, "at" to System.currentTimeMillis()))
            }
        }
    }
    /** Reconcile the local daily log with the synced one. On sign-in, push local (anon)
     *  plays first so nothing is lost; then pull the union into the local store. */
    suspend fun syncDailyLog(store: Store, pushLocal: Boolean = false) {
        if (!signedIn) return
        val key = profileId ?: return
        // A failed read is not an empty account: pushing then would overwrite its scores.
        val remote = runCatching { FirebaseNet.loadDailyLog(key) }.getOrNull() ?: return
        // Push only days the account doesn't already have — an established daily score is
        // never overwritten, so replaying a day while logged out can't beat it.
        if (pushLocal) store.allDaily().forEach { (day, score) ->
            if (!remote.containsKey(day)) runCatching { FirebaseNet.setDailyScore(key, day, score) }
        }
        // The account is authoritative — adopt its value for every day (reconciles cross-device).
        remote.forEach { (day, score) -> store.adoptDaily(day, score) }
        dailyLogRev++   // trigger recomposition of the daily card/lock
    }

    /** Stable, non-reversible profile key from the verified email — mirror of JS/Swift. */
    fun accountKey(email: String): String =
        java.security.MessageDigest.getInstance("SHA-256")
            .digest(email.trim().lowercase().toByteArray())
            .joinToString("") { "%02x".format(it) }

    /** Sign out → back to a fresh anonymous profile on this device. The account's records
     *  stay in the cloud; signing in again (Google) restores + merges them. */
    suspend fun signOut() {
        Entitlement.clearOnSignOut()   // next person on this device isn't you — drop cached Club
        val uid = FirebaseNet.signOutUser()
        signedIn = false
        profileId = uid
        val fresh = newProfile()
        profile = fresh                                         // never the old account's totals
        loaded = false
        val read = runCatching { FirebaseNet.loadProfile(uid) }
        read.getOrNull()?.let { profile = it }
        if (read.isSuccess) {
            loaded = true
            if (read.getOrNull() == null) runCatching { FirebaseNet.saveProfile(uid, fresh) }
        }
        save()
        watch(uid)                                              // (B) re-point to the fresh anon
    }

    /** Push (docs/PUSH-CONTRACT.md): store this device's FCM token under the owner-only
     *  `pushTokens/{authUid}/android` node. Keyed by the AUTH uid because a token is
     *  per-device, and a device authenticates as a uid. */
    fun savePushToken(token: String, platform: String) {
        if (token.isEmpty()) return
        scope.launch {
            val uid = FirebaseNet.uid() ?: return@launch
            runCatching { FirebaseNet.setPushToken(uid, platform, token) }
        }
    }

    /** Reminders off — delete the token node (the in-app opt-out the contract requires). */
    fun clearPushToken(platform: String) {
        scope.launch {
            val uid = FirebaseNet.uid() ?: return@launch
            runCatching { FirebaseNet.removePath("pushTokens/$uid/$platform") }
        }
    }

    /** Surfaced to the delete-account UI so a failure is VISIBLE rather than a silent no-op. */
    var deleteError: String? by mutableStateOf(null); private set

    /** Delete the account for real — Play's user-data policy and App Store 5.1.1(v) ask the
     *  same thing, and it applies whether or not the player ever signed in, because Tidbits
     *  provisions a real anonymous account for everyone and that account holds their rating,
     *  streak and board rows. Mirror of Swift PlayerIdentityStore.deleteAccount() / JS
     *  Identity.deleteAccount().
     *
     *  The node deletes are best-effort; the credential delete is not. An orphaned node
     *  nobody can read is untidy, but a credential that survives is an account that was not
     *  deleted, so only THAT failure is reported. */
    suspend fun deleteAccount(store: Store, context: android.content.Context, webClientId: String): Boolean {
        deleteError = null
        val key = profileId
        val authUid = FirebaseNet.uid()
        suspend fun drop(path: String) { runCatching { FirebaseNet.removePath(path) } }

        // First, so that a refused or cancelled sign-in deletes nothing.
        try { FirebaseNet.reauthenticate(context, webClientId) }
        catch (e: Exception) {
            deleteError = "Nothing was deleted. Sign in again with the same account to confirm, then retry."
            android.util.Log.e("Identity", "reauthentication failed", e)
            return false
        }

        // Published quizzes are public and carry the name; only this credential can remove them.
        if (authUid != null) {
            val shared = QuizStore.all().filter { it.creatorId == authUid }.map { it.id }.toMutableSet()
            runCatching { shared += FirebaseNet.publishedQuizIds(authUid) }
            shared.forEach { drop("quizzes/$it") }
        }

        if (key != null) {
            drop("players/$key"); drop("dailyLog/$key"); drop("emailOwners/$key")
        }
        if (authUid != null) {
            drop("playersPrivate/$authUid")
            drop("pushTokens/$authUid")
            store.allDaily().keys.forEach { drop("dailyBoard/$it/$authUid") }
            leaderboardIndex().forEach { (season, venues) ->
                venues.forEach { drop("standings/$season/$it/$authUid") }
            }
            // A duel record is SHARED with the opponent — drop only my own slot, never theirs.
            Duels.trackedIds().forEach { id ->
                drop("duels/$id/players/$authUid"); drop("duelInbox/$authUid/$id")
            }
        }

        return try {
            val fresh = FirebaseNet.deleteAuthUser()
            unwatch?.invoke(); unwatch = null
            resetLocalState(store)
            profileId = fresh
            val p = newProfile()
            profile = p
            runCatching { FirebaseNet.saveProfile(fresh, p) }
            watch(fresh)
            true
        } catch (e: Exception) {
            deleteError = "Couldn't delete your account. ${e.message ?: e}"
            android.util.Log.e("Identity", "account deletion failed", e)
            false
        }
    }

    /** Forget everything this device remembers about the deleted account. */
    private fun resetLocalState(store: Store) {
        Entitlement.clearOnSignOut()
        signedIn = false
        friends = emptyList()
        pending = emptyList()
        prefs?.edit()?.clear()?.apply()
        Duels.clearLocal()
        store.clearAccountData()
    }

    /** {season: [venue, ...]} from the static leaderboard the hourly cron commits — a player
     *  can only hold a standing under a venue listed there, so it is the whole search space. */
    private suspend fun leaderboardIndex(): Map<String, List<String>> = kotlinx.coroutines.withContext(Dispatchers.IO) {
        runCatching {
            val txt = java.net.URL("https://tidbitstrivia.com/data/leaderboard/index.json")
                .openStream().bufferedReader().use { it.readText() }
            val o = org.json.JSONObject(txt)
            o.keys().asSequence().associateWith { s ->
                val arr = o.optJSONArray(s) ?: org.json.JSONArray()
                (0 until arr.length()).map { arr.getString(it) }
            }
        }.getOrDefault(emptyMap())
    }

    fun rename(name: String) {
        val p = profile ?: return; val uid = profileId ?: return
        val t = name.trim().take(24); if (t.isEmpty()) return
        profile = p.copy(name = t); save()
        scope.launch { runCatching { FirebaseNet.patchProfile(uid, mapOf("name" to t)) } }
    }

    /** L4 cosmetics: re-roll the avatar seed -> a new deterministic color. Persists + syncs like rename. */
    fun rerollAvatar() {
        val p = profile ?: return; val uid = profileId ?: return
        val seed = java.util.UUID.randomUUID().toString().take(8).lowercase()
        profile = p.copy(avatarSeed = seed); save()
        scope.launch { runCatching { FirebaseNet.patchProfile(uid, mapOf("avatarSeed" to seed)) } }
    }

    // --- Social graph (L5): a private "people I've played with" list ---
    fun isFriend(uid: String) = friends.any { it.uid == uid }

    fun addFriend(uid: String, name: String, avatarSeed: String = "") {
        val me = FirebaseNet.uid() ?: return
        if (uid.isEmpty() || uid == me || isFriend(uid)) return
        val f = Friend(uid, name.ifEmpty { "Player" }, avatarSeed, System.currentTimeMillis())
        friends = listOf(f) + friends
        scope.launch { runCatching { FirebaseNet.setFriend(me, uid, mapOf("uid" to f.uid, "name" to f.name, "avatarSeed" to f.avatarSeed, "since" to f.since)) } }
    }

    fun removeFriend(uid: String) {
        friends = friends.filterNot { it.uid == uid }
        val me = FirebaseNet.uid() ?: return
        scope.launch { runCatching { FirebaseNet.removeFriend(me, uid) } }
    }

    fun loadFriends() {
        val me = FirebaseNet.uid() ?: return
        scope.launch { runCatching { friends = FirebaseNet.loadFriends(me).sortedByDescending { it.since } } }
    }

    private fun newProfile() = Profile(
        "Player ${(1000..9999).random()}", System.currentTimeMillis(),
        java.util.UUID.randomUUID().toString().take(8).lowercase(), Rating(), Streak(), Stats())

    // --- rating + streak logic (mirror of the Swift PlayerIdentity extensions) ---

    /** Self-correcting bounded Elo: accuracy (0..1) is the score vs an implied field
     *  rating; provisional games move faster; live weighted higher. */
    fun updatedRating(r: Rating, accuracy: Double, weight: Double, field: Double = 1200.0): Rating {
        val expected = 1.0 / (1.0 + 10.0.pow((field - r.value) / 400.0))
        val k = (if (r.provisional) 64.0 else 24.0) * weight
        val n = r.games + 1
        val v = maxOf(100.0, Math.round(r.value + k * (accuracy - expected)).toDouble())
        return Rating(v, n, n < ESTABLISHED_AT)
    }

    /** Cross-context + forgiving: consecutive +1; a one-day gap spends a freeze; a bigger
     *  gap restarts at 1; a live night grants a freeze (cap 3). */
    fun playedStreak(s: Streak, today: String, liveNight: Boolean): Streak {
        var cur = s.current; var freezes = s.freezes; var longest = s.longest; var last = s.lastPlayedDay
        if (today != s.lastPlayedDay) {
            val gap = dayGap(s.lastPlayedDay, today)
            cur = when {
                s.lastPlayedDay.isEmpty() || gap == 1 -> cur + 1
                gap == 2 && freezes > 0 -> { freezes -= 1; cur + 1 }
                else -> 1
            }
            longest = maxOf(longest, cur); last = today
        }
        if (liveNight) freezes = minOf(freezes + 1, 3)
        return Streak(cur, longest, last, freezes)
    }

    fun isDefaultName(n: String) = n.startsWith("Player ")

    /** LOSSLESS merge of a local anon profile into an account profile (survivor) on
     *  sign-in conflict — stats summed, order-independent. Mirror of Swift/JS merge. */
    fun merge(local: Profile, account: Profile): Profile {
        val name = if (!isDefaultName(account.name)) account.name else if (!isDefaultName(local.name)) local.name else account.name
        val rGames = local.rating.games + account.rating.games
        val rating = Rating(maxOf(local.rating.value, account.rating.value), rGames, rGames < ESTABLISHED_AT)
        val streak = Streak(
            if (local.streak.lastPlayedDay >= account.streak.lastPlayedDay) local.streak.current else account.streak.current,
            maxOf(local.streak.longest, account.streak.longest),
            maxOf(local.streak.lastPlayedDay, account.streak.lastPlayedDay),
            maxOf(local.streak.freezes, account.streak.freezes))
        val stats = Stats(
            local.stats.gamesPlayed + account.stats.gamesPlayed,
            local.stats.questionsAnswered + account.stats.questionsAnswered,
            local.stats.correct + account.stats.correct,
            local.stats.liveNights + account.stats.liveNights,
            maxOf(local.stats.venuesVisited, account.stats.venuesVisited))
        return Profile(name, minOf(local.createdAt, account.createdAt), account.avatarSeed, rating, streak, stats)
    }

    private val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
    fun today(): String = fmt.format(Date())
    fun dayGap(from: String, to: String): Int {
        if (from.isEmpty()) return 1
        return try { ((fmt.parse(to)!!.time - fmt.parse(from)!!.time) / 86_400_000L).toInt() }
        catch (e: Exception) { 99 }
    }
}
