package com.learningischange.tidbitstrivia.net

import android.content.Context
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import com.google.android.libraries.identity.googleid.GetGoogleIdOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseAuthUserCollisionException
import com.google.firebase.auth.GoogleAuthProvider
import com.google.firebase.database.DataSnapshot
import com.google.firebase.database.DatabaseError
import com.google.firebase.database.DatabaseReference
import com.google.firebase.database.FirebaseDatabase
import com.google.firebase.database.ServerValue
import com.google.firebase.database.MutableData
import com.google.firebase.database.Transaction
import com.google.firebase.database.ValueEventListener
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.concurrent.TimeUnit
import kotlin.random.Random

/**
 * Online Quick Match over Firebase Realtime Database (Decision 040) — the Android
 * twin of js/firebase.js. Same room model as local Trivia Night: a room code
 * gates entry, each device runs its own engine over the shared question set and
 * self-reports its score; a leader-elected coordinator paces. Anonymous auth
 * gives each device a uid so Security Rules scope writes; no accounts, no PII.
 * (Apple online rides GameKit instead — Decision 039.)
 */
object FirebaseNet {
    private val auth by lazy { FirebaseAuth.getInstance() }
    private val db by lazy { FirebaseDatabase.getInstance() }
    /** Always the SDK's answer: a cached copy went stale on every sign-in and sign-out. */
    val uid: String? get() = auth.currentUser?.uid

    private const val ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    private fun newCode() = (1..4).map { ALPHABET[Random.nextInt(ALPHABET.length)] }.joinToString("")

    /** Ensure an anonymous session; throws if the provider is disabled. */
    suspend fun ensureAuth(): String {
        // A restored session comes first. signInAnonymously() REPLACES a signed-in
        // Google user, which signed people out on every cold start.
        auth.currentUser?.let { return it.uid }
        return auth.signInAnonymously().await().user!!.uid
    }

    // ---- Saved quizzes (docs/QUIZ-CONTRACT.md §4/§5) ----
    // Publishing is an EXPLICIT user action, not a side effect of saving: a quiz you
    // never share never leaves your account. The bucket is world-readable so a share
    // link opens for someone who doesn't have the app, which is the whole point.

    suspend fun publishQuiz(id: String, wireJson: String) {
        // The contract JSON goes up VERBATIM as a map, so every stack writes the same
        // shape. Serialising a Kotlin data class here would create a second
        // representation of a format that already has four implementations.
        val map = com.learningischange.tidbitstrivia.data.jsonToMap(wireJson)
        db.getReference("quizzes/$id").setValue(map).await()
        // A private index, so deleting the account reaches quizzes shared from other devices.
        val me = uid ?: return
        runCatching { db.getReference("playersPrivate/$me/published/$id").setValue(true).await() }
    }

    /** `quizzes` is the Apple apps' private sync shelf; any of those may have been shared too. */
    suspend fun publishedQuizIds(uid: String): List<String> = listOf("published", "quizzes").flatMap { bucket ->
        db.getReference("playersPrivate/$uid/$bucket").get().await().children.mapNotNull { it.key }
    }

    suspend fun loadQuizJson(id: String): String? {
        val snap = db.getReference("quizzes/$id").get().await()
        if (!snap.exists()) return null
        return com.learningischange.tidbitstrivia.data.mapToJson(snap.value)
    }

    // ---- Portable player identity (players/{uid}) — see PlayerIdentity.kt ----

    /** null means there is no profile. A read that FAILS throws, so it can never be
     *  taken for an empty account and written over. */
    suspend fun loadProfile(uid: String): com.learningischange.tidbitstrivia.data.PlayerIdentity.Profile? {
        val s = db.getReference("players/$uid").get().await()
        return if (s.exists()) profileFrom(s.value) else null
    }

    private fun profileFrom(value: Any?): com.learningischange.tidbitstrivia.data.PlayerIdentity.Profile? {
        val s = value as? Map<*, *> ?: return null
        val r = s["rating"] as? Map<*, *>; val st = s["streak"] as? Map<*, *>; val stat = s["stats"] as? Map<*, *>
        fun i(m: Map<*, *>?, k: String) = (m?.get(k) as? Number)?.toInt() ?: 0
        return com.learningischange.tidbitstrivia.data.PlayerIdentity.Profile(
            name = s["name"] as? String ?: "",
            createdAt = (s["createdAt"] as? Number)?.toLong() ?: 0L,
            avatarSeed = s["avatarSeed"] as? String ?: "",
            rating = com.learningischange.tidbitstrivia.data.PlayerIdentity.Rating(
                (r?.get("value") as? Number)?.toDouble() ?: 1000.0, i(r, "games"),
                r?.get("provisional") as? Boolean ?: true),
            streak = com.learningischange.tidbitstrivia.data.PlayerIdentity.Streak(
                i(st, "current"), i(st, "longest"), st?.get("lastPlayedDay") as? String ?: "", i(st, "freezes")),
            stats = com.learningischange.tidbitstrivia.data.PlayerIdentity.Stats(
                i(stat, "gamesPlayed"), i(stat, "questionsAnswered"), i(stat, "correct"),
                i(stat, "liveNights"), i(stat, "venuesVisited")))
    }

    private fun wire(p: com.learningischange.tidbitstrivia.data.PlayerIdentity.Profile): Map<String, Any> = mapOf(
        "name" to p.name, "createdAt" to p.createdAt, "avatarSeed" to p.avatarSeed,
        "rating" to mapOf("value" to p.rating.value, "games" to p.rating.games, "provisional" to p.rating.provisional),
        "streak" to mapOf("current" to p.streak.current, "longest" to p.streak.longest, "lastPlayedDay" to p.streak.lastPlayedDay, "freezes" to p.streak.freezes),
        "stats" to mapOf("gamesPlayed" to p.stats.gamesPlayed, "questionsAnswered" to p.stats.questionsAnswered, "correct" to p.stats.correct, "liveNights" to p.stats.liveNights, "venuesVisited" to p.stats.venuesVisited))

    /** Read-modify-write on the server's copy; returns what was committed. */
    suspend fun transactProfile(
        key: String,
        change: (com.learningischange.tidbitstrivia.data.PlayerIdentity.Profile?) -> com.learningischange.tidbitstrivia.data.PlayerIdentity.Profile,
    ): com.learningischange.tidbitstrivia.data.PlayerIdentity.Profile? {
        val done = kotlinx.coroutines.CompletableDeferred<com.learningischange.tidbitstrivia.data.PlayerIdentity.Profile?>()
        db.getReference("players/$key").runTransaction(object : Transaction.Handler {
            override fun doTransaction(current: MutableData): Transaction.Result {
                val next = wire(change(profileFrom(current.value)))
                next.forEach { (k, v) -> current.child(k).value = v }
                return Transaction.success(current)
            }
            override fun onComplete(error: DatabaseError?, committed: Boolean, snap: DataSnapshot?) {
                if (error != null || !committed) done.completeExceptionally(error?.toException() ?: IllegalStateException("not saved"))
                else done.complete(profileFrom(snap?.value))
            }
        }, false)
        return done.await()
    }

    /** One field (rename, avatar): a whole-object write would undo another device's games. */
    suspend fun patchProfile(key: String, patch: Map<String, Any>) {
        db.getReference("players/$key").updateChildren(patch).await()
    }

    /** Runs [onConnected] each time the database connection comes back. */
    fun onReconnect(onConnected: () -> Unit) {
        db.getReference(".info/connected").addValueEventListener(object : ValueEventListener {
            override fun onDataChange(snap: DataSnapshot) { if (snap.value == true) onConnected() }
            override fun onCancelled(e: DatabaseError) {}
        })
    }

    fun isSignedIn(): Boolean = auth.currentUser?.let { !it.isAnonymous } ?: false
    fun currentEmail(): String? = auth.currentUser?.takeIf { !it.isAnonymous }?.email

    /** Sign out of the federated account and return to a FRESH anonymous session (new
     *  uid). The account's records stay keyed by email; signing in again restores them. */
    suspend fun signOutUser(): String {
        auth.signOut()
        return auth.signInAnonymously().await().user!!.uid
    }

    /** Delete a node outright. Account deletion only — a `removeValue()` IS the delete the
     *  rules see (emailOwners/$key had to be taught to permit it). */
    suspend fun removePath(path: String) {
        db.getReference(path).removeValue().await()
    }

    /** Delete the credential itself, then return to a fresh anonymous session so the app
     *  still has a uid to write with. Play's user-data policy and App Store 5.1.1(v) both
     *  want the account actually gone, not just signed out of. Throws so the UI can SAY it
     *  failed — a delete affordance that silently no-ops is the thing review rejects. */
    suspend fun deleteAuthUser(): String {
        auth.currentUser?.delete()?.await()
        return auth.signInAnonymously().await().user!!.uid
    }

    /** Push token registry (docs/PUSH-CONTRACT.md) — owner-only, keyed by the auth uid. */
    suspend fun setPushToken(uid: String, platform: String, token: String) {
        db.getReference("pushTokens/$uid/$platform").setValue(token).await()
    }

    /** Ownership proof for the email-keyed profile — the players/{key} write rule requires
     *  emailOwners/{key} to match auth.token.email. The Worker proves the email (Decision
     *  072); the direct write covers a Worker that cannot be reached. */
    suspend fun setEmailOwner(accountKey: String, email: String) {
        if (claimThroughWorker()) return
        db.getReference("emailOwners/$accountKey").setValue(email).await()
    }

    private suspend fun claimThroughWorker(): Boolean = withContext(Dispatchers.IO) {
        try {
            val token = auth.currentUser?.getIdToken(false)?.await()?.token ?: return@withContext false
            val request = Request.Builder().url("https://tidbits-auth.benwilkoff.workers.dev/identity/claim")
                .post(token.toRequestBody()).build()
            claims.newCall(request).execute().use { it.isSuccessful }
        } catch (e: java.io.IOException) { false } catch (e: com.google.firebase.FirebaseException) { false }
    }
    private val claims by lazy { OkHttpClient.Builder().callTimeout(6, TimeUnit.SECONDS).build() }

    /** Synced daily log (dayKey → score) — so "done today" + the archive follow the identity. */
    suspend fun setDailyScore(key: String, day: String, score: Int) {
        db.getReference("dailyLog/$key/$day").setValue(score).await()
    }

    // Tidbits Club entitlement (MONETIZATION §7). Read-only for clients; the Worker is the
    // sole writer. Scoped by the RTDB rule to the email-verified owner of {key}.
    data class EntitlementRecord(val tier: String, val sources: List<String> = emptyList(), val since: Long? = null, val until: Long? = null, val ver: Int? = null)
    suspend fun loadEntitlement(key: String): EntitlementRecord? {
        val s = db.getReference("entitlements/$key").get().await()
        val tier = s.child("tier").getValue(String::class.java) ?: return null
        return EntitlementRecord(
            tier = tier,
            sources = s.child("sources").children.mapNotNull { it.getValue(String::class.java) },
            since = s.child("since").getValue(Long::class.java),
            until = s.child("until").getValue(Long::class.java),
            ver = s.child("ver").getValue(Long::class.java)?.toInt())
    }

    // Wave E: per-venue season standing (standings/{season}/{venue}/{uid}) — keyed by AUTH uid.
    fun uid(): String? = auth.currentUser?.uid
    suspend fun loadStanding(path: String): Map<String, Any?>? {
        val snap = db.getReference(path).get().await()
        @Suppress("UNCHECKED_CAST")
        return snap.value as? Map<String, Any?>
    }
    // The Daily's global board (docs/DAILY-BOARD-CONTRACT.md): one write per player per day
    // to dailyBoard/{day}/{uid}. Keyed by the AUTH uid (rule: own-uid write only).
    suspend fun setDailyBoard(day: String, uid: String, obj: Map<String, Any?>) {
        db.getReference("dailyBoard/$day/$uid").setValue(obj).await()
    }
    suspend fun setStanding(path: String, obj: Map<String, Any?>) {
        db.getReference(path).setValue(obj).await()
    }
    // L5 social graph: private friends list under owner-only playersPrivate/{uid}/friends.
    suspend fun loadFriends(uid: String): List<com.learningischange.tidbitstrivia.data.PlayerIdentity.Friend> {
        val snap = db.getReference("playersPrivate/$uid/friends").get().await()
        return snap.children.mapNotNull { c ->
            val fuid = c.child("uid").getValue(String::class.java) ?: c.key ?: return@mapNotNull null
            com.learningischange.tidbitstrivia.data.PlayerIdentity.Friend(
                fuid, c.child("name").getValue(String::class.java) ?: "Player",
                c.child("avatarSeed").getValue(String::class.java) ?: "",
                c.child("since").getValue(Long::class.java) ?: 0L)
        }
    }
    suspend fun setFriend(uid: String, friendUid: String, obj: Map<String, Any?>) {
        db.getReference("playersPrivate/$uid/friends/$friendUid").setValue(obj).await()
    }
    suspend fun removeFriend(uid: String, friendUid: String) {
        db.getReference("playersPrivate/$uid/friends/$friendUid").removeValue().await()
    }
    // L5: read the live room roster once (uid → {name}) to capture co-players at night-end.
    suspend fun liveTeams(code: String): List<com.learningischange.tidbitstrivia.data.PlayerIdentity.Friend> {
        val snap = db.getReference("live/$code/teams").get().await()
        return snap.children.mapNotNull { c ->
            val uid = c.key ?: return@mapNotNull null
            com.learningischange.tidbitstrivia.data.PlayerIdentity.Friend(uid, c.child("name").getValue(String::class.java) ?: "Player")
        }
    }
    /** G7: one join in the room — the roster member behind the team grouping.
     *  Mirrors Swift `LiveMember` / C# `LiveMember`. */
    data class RoomMember(val uid: String, val teamName: String, val joinedAt: Long)

    /** G7: one team in the room, for the join screen's "tap your table" chips. */
    data class RoomTeam(val key: String, val name: String, val size: Int)

    /** G7: the room's joins WITH their join time.
     *
     *  `liveTeams` returns uid + name only, which is enough for the night-end
     *  co-player capture and NOT enough to group: picking the leader's spelling
     *  needs the join order, so without joinedAt two devices would disagree about
     *  which spelling names the row. */
    suspend fun liveMembers(code: String): List<RoomMember> {
        val snap = db.getReference("live/$code/teams").get().await()
        return snap.children.mapNotNull { c ->
            val uid = c.key ?: return@mapNotNull null
            RoomMember(uid,
                c.child("name").getValue(String::class.java) ?: "",
                c.child("joinedAt").getValue(Long::class.java) ?: 0L)
        }
    }

    /** G7: the room's teams, grouped by the SAME rule as the other five stacks —
     *  fold surrounding space, case and runs of whitespace, but NEVER punctuation
     *  ("St. Elmo" and "St Elmo" are plausibly different tables, and merging is
     *  destructive in a way splitting is not). The display name is the LEADER's
     *  spelling; a joinedAt tie breaks on uid so every stack agrees. */
    suspend fun liveRoomTeams(code: String): List<RoomTeam> {
        val byKey = LinkedHashMap<String, MutableList<RoomMember>>()
        for (m in liveMembers(code)) {
            val key = m.teamName.trim().lowercase().split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")
            if (key.isEmpty()) continue
            byKey.getOrPut(key) { mutableListOf() }.add(m)
        }
        return byKey.map { (key, ms) ->
            val ordered = ms.sortedWith(compareBy({ it.joinedAt }, { it.uid }))
            RoomTeam(key, ordered.first().teamName, ordered.size)
        }.sortedBy { it.name.lowercase() }
    }

    // L5 async friend duels.
    suspend fun createDuel(id: String, obj: Map<String, Any?>) { db.getReference("duels/$id").setValue(obj).await() }
    suspend fun loadDuel(id: String): com.google.firebase.database.DataSnapshot = db.getReference("duels/$id").get().await()
    suspend fun submitDuelPlayer(id: String, uid: String, obj: Map<String, Any?>) { db.getReference("duels/$id/players/$uid").setValue(obj).await() }
    suspend fun sendDuelInvite(toUid: String, duelId: String, obj: Map<String, Any?>) { db.getReference("duelInbox/$toUid/$duelId").setValue(obj).await() }
    suspend fun loadDuelInbox(uid: String): com.google.firebase.database.DataSnapshot = db.getReference("duelInbox/$uid").get().await()
    suspend fun clearDuelInvite(uid: String, duelId: String) { db.getReference("duelInbox/$uid/$duelId").removeValue().await() }
    suspend fun loadDailyLog(key: String): Map<String, Int> {
        val snap = db.getReference("dailyLog/$key").get().await()
        val out = HashMap<String, Int>()
        for (child in snap.children) child.getValue(Int::class.java)?.let { out[child.key!!] = it }
        return out
    }

    /** (B) Live NAME sync — a remote name change on players/{key} fires cb. Returns an
     *  unsubscribe fn. Name-only so a game in progress elsewhere can't revert local stats. */
    fun observeName(key: String, cb: (String?) -> Unit): () -> Unit {
        val ref = db.getReference("players/$key")
        val listener = object : ValueEventListener {
            override fun onDataChange(snap: DataSnapshot) { cb(snap.child("name").getValue(String::class.java)) }
            override fun onCancelled(e: DatabaseError) {}
        }
        ref.addValueEventListener(listener)
        return { ref.removeEventListener(listener) }
    }

    data class FederatedResult(val uid: String, val email: String?, val displayName: String?)

    private suspend fun googleCredential(context: Context, webClientId: String): com.google.firebase.auth.AuthCredential {
        val option = GetGoogleIdOption.Builder()
            .setServerClientId(webClientId)
            .setFilterByAuthorizedAccounts(false)
            .build()
        val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
        val response = CredentialManager.create(context).getCredential(context, request)
        val googleCred = GoogleIdTokenCredential.createFrom(response.credential.data)
        return GoogleAuthProvider.getCredential(googleCred.idToken, null)
    }

    /** Google sign-in via Credential Manager → the Google Firebase account + its verified
     *  email. Identity keys the shared profile by the email so Apple + Google converge. */
    suspend fun signInGoogle(context: Context, webClientId: String): FederatedResult {
        val firebaseCred = googleCredential(context, webClientId)
        val res = auth.signInWithCredential(firebaseCred).await()
        return FederatedResult(res.user!!.uid, res.user!!.email, res.user!!.displayName)
    }

    suspend fun saveProfile(uid: String, p: com.learningischange.tidbitstrivia.data.PlayerIdentity.Profile) {
        db.getReference("players/$uid").setValue(wire(p)).await()
    }

    /** Firebase refuses to delete a Google account whose sign-in is not recent, so prove
     *  it again BEFORE any record is removed. */
    suspend fun reauthenticate(context: Context, webClientId: String) {
        val user = auth.currentUser ?: return
        if (user.isAnonymous) return
        user.reauthenticate(googleCredential(context, webClientId)).await()
    }

    data class Match(val roomId: String, val isLeader: Boolean)

    /** Claim an open room from the queue, else create + advertise one. */
    suspend fun quickMatch(name: String): Match {
        val me = ensureAuth()
        val queueRef = db.getReference("queue/mixed")
        val claimed = queueRef.claimOpenRoom(me, System.currentTimeMillis() + serverOffset())
        if (claimed != null) {
            db.getReference("rooms/$claimed/players/$me").setValue(mapOf("name" to name, "score" to 0L)).await()
            return Match(claimed, false)
        }
        val roomId = newCode()
        val now = System.currentTimeMillis()
        dropQueue()
        db.getReference("rooms/$roomId/meta").setValue(mapOf("host" to me, "createdAt" to now, "state" to "lobby")).await()
        // A reused code still holds the last match's players.
        runCatching { db.getReference("rooms/$roomId/players").removeValue().await() }
        db.getReference("rooms/$roomId/players/$me").setValue(mapOf("name" to name, "score" to 0L)).await()
        queueRef.setValue(mapOf("roomId" to roomId, "host" to me, "ts" to ServerValue.TIMESTAMP)).await()
        holdQueue(queueRef, roomId)
        return Match(roomId, true)
    }

    /** `.info` paths are read with a listener: they live in the SDK, so there is nothing
     *  on the server for get() to fetch. */
    private suspend fun serverOffset(): Long {
        val offset = kotlinx.coroutines.CompletableDeferred<Long>()
        db.getReference(".info/serverTimeOffset").addListenerForSingleValueEvent(object : ValueEventListener {
            override fun onDataChange(snap: DataSnapshot) { offset.complete((snap.value as? Number)?.toLong() ?: 0L) }
            override fun onCancelled(e: DatabaseError) { offset.complete(0L) }
        })
        return offset.await()
    }

    /** Transaction: if an open room (advertised by someone else) is waiting, take
     *  it and clear the slot; return its id. Otherwise leave the queue untouched. */
    private suspend fun DatabaseReference.claimOpenRoom(me: String, now: Long): String? {
        var claimedId: String? = null
        val txn = runTransaction { current ->
            @Suppress("UNCHECKED_CAST")
            val v = current.value as? Map<String, Any?>
            val roomId = v?.get("roomId") as? String
            val host = v?.get("host") as? String
            val ts = (v?.get("ts") as? Number)?.toLong() ?: 0L
            claimedId = null
            if (roomId != null && host != me && now - ts < QUEUE_STALE_MS) { claimedId = roomId; current.value = null }
            Transaction.success(current)
        }
        return if (txn) claimedId else null
    }

    // A waiting host refreshes its queue entry; one not refreshed for this long is abandoned.
    private const val QUEUE_STALE_MS = 120_000L
    private const val QUEUE_BEAT_MS = 45_000L
    private var releaseQueue: ((Boolean) -> Unit)? = null

    private fun holdQueue(queueRef: DatabaseReference, roomId: String) {
        queueRef.onDisconnect().removeValue()
        fun ifStillMine(change: (MutableData) -> Unit) = queueRef.runTransaction(object : Transaction.Handler {
            override fun doTransaction(current: MutableData): Transaction.Result {
                if ((current.value as? Map<*, *>)?.get("roomId") == roomId) change(current)
                return Transaction.success(current)
            }
            override fun onComplete(e: DatabaseError?, committed: Boolean, snap: DataSnapshot?) {}
        })
        val beat = kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.Main).launch {
            while (true) {
                kotlinx.coroutines.delay(QUEUE_BEAT_MS)
                ifStillMine { it.child("ts").value = ServerValue.TIMESTAMP }
            }
        }
        var listener: ValueEventListener? = null
        val release = { remove: Boolean ->
            beat.cancel()
            listener?.let { queueRef.removeEventListener(it) }
            queueRef.onDisconnect().cancel()
            releaseQueue = null
            if (remove) ifStillMine { it.value = null }
        }
        releaseQueue = release
        // Claimed or replaced: the entry is no longer ours to refresh or remove.
        listener = queueRef.addValueEventListener(object : ValueEventListener {
            override fun onDataChange(snap: DataSnapshot) {
                if (snap.child("roomId").value != roomId) release(false)
            }
            override fun onCancelled(e: DatabaseError) {}
        })
    }

    private fun dropQueue() { releaseQueue?.invoke(true) }

    suspend fun joinRoom(roomId: String, name: String): Match {
        val me = ensureAuth()
        db.getReference("rooms/$roomId/players/$me").setValue(mapOf("name" to name, "score" to 0L)).await()
        return Match(roomId, false)
    }

    /** The state of an online match room, or null when no match has that code. */
    suspend fun roomState(roomId: String): String? {
        ensureAuth()
        val meta = db.getReference("rooms/$roomId/meta").get().await()
        if (!meta.exists()) return null
        return meta.child("state").getValue(String::class.java) ?: "lobby"
    }

    suspend fun setMeta(roomId: String, patch: Map<String, Any?>) {
        if (patch["state"] == "playing") dropQueue()   // a friend who joined by code never claimed it
        db.getReference("rooms/$roomId/meta").updateChildren(patch).await()
    }

    suspend fun reportScore(roomId: String, score: Int, done: Boolean) {
        val me = uid ?: return
        db.getReference("rooms/$roomId/players/$me").updateChildren(mapOf("score" to score.toLong(), "done" to done)).await()
    }

    fun leave(roomId: String) {
        dropQueue()
        val me = uid ?: return
        db.getReference("rooms/$roomId/players/$me").removeValue()
    }

    /** Observe roster (uid -> {name, score, done}); returns an unsubscribe. */
    fun onRoster(roomId: String, cb: (Map<String, Player>) -> Unit): () -> Unit =
        listen("rooms/$roomId/players") { snap ->
            cb(snap.children.mapNotNull { c ->
                val id = c.key ?: return@mapNotNull null
                id to Player(
                    name = c.child("name").getValue(String::class.java) ?: "Player",
                    score = (c.child("score").getValue(Long::class.java) ?: 0L).toInt(),
                    done = c.child("done").getValue(Boolean::class.java) ?: false,
                )
            }.toMap())
        }

    fun onMeta(roomId: String, cb: (Map<String, Any?>) -> Unit): () -> Unit =
        listen("rooms/$roomId/meta") { snap ->
            cb(mapOf(
                "state" to snap.child("state").getValue(String::class.java),
                "questions" to snap.child("questions").getValue(String::class.java),
            ))
        }

    private fun listen(path: String, onData: (DataSnapshot) -> Unit): () -> Unit {
        val ref = db.getReference(path)
        val l = object : ValueEventListener {
            override fun onDataChange(snapshot: DataSnapshot) = onData(snapshot)
            override fun onCancelled(error: DatabaseError) {}
        }
        ref.addValueEventListener(l)
        return { ref.removeEventListener(l) }
    }

    data class Player(val name: String, val score: Int, val done: Boolean)

    // MARK: - Tidbits Live (Mac-hosted pub event; path `live/{code}`)
    //
    // The join half of the Tidbits Live room contract (docs/LIVE-ROOM-CONTRACT.md).
    // A separate room model from Quick Match (`rooms/`): the Mac host owns
    // meta/pub/scores; this player owns teams/{uid} + answers/{qid}/{uid}. Mirrors
    // js/firebase.js (liveJoin/liveOnPub/liveSubmit/…) and the Swift LivePlayerClient
    // exactly — the same keys, so a Mac host reaches Apple, web, AND Android players.

    data class LiveNumeric(val min: Double, val max: Double, val step: Double, val unit: String)
    /** A2.14: one round a joker can be played on, as the host lists it (display-ready title). */
    data class JokerRound(val index: Int, val title: String)
    data class LivePub(
        val round: Int, val roundTitle: String, val qid: String, val qNum: Int, val qTotal: Int,
        val phase: String, val prompt: String, val options: List<String>?, val format: String,
        val answerIndex: Int?,
        // Non-MCQ payloads (only the field for the current `format` is set).
        val imageUrl: String? = null, val numeric: LiveNumeric? = null,
        val orderItems: List<String>? = null, val matchKeys: List<String>? = null,
        val matchValues: List<String>? = null, val enumTarget: Int? = null,
        val locked: Boolean = false,
        val story: String? = null,   // Wave A: the story behind the answer (reveal only)
        val deadline: Long? = null,  // Wave A: epoch-ms countdown deadline (question phase)
        val wager: Boolean = false,  // Wave A: wager question — the joiner shows a stake input
        val jokerRounds: List<JokerRound>? = null,  // A2.14: the rounds a table can still play its joker on
        /** G1: a BUZZ question — one big BUZZ button instead of the answer UI, and
         *  the FIRST buzz the SERVER sees wins. Mirrors Swift `Pub.buzz`. */
        val buzz: Boolean = false,
        /** G4: this round's FIRST-LETTER theme — every answer in it begins with this
         *  letter. Published so a player who joined mid-round still knows the rule
         *  instead of relying on having heard the host say it. Mirrors Swift
         *  `Pub.letter`; null on every unthemed round. */
        val letter: String? = null,
        /** G5: the pick-a-category grid, published so a table at the back can read
         *  what is left without seeing the projector. Present ONLY on the "board"
         *  phase; null otherwise, so an older client never sees it.
         *  Mirrors Swift `Pub.board`. */
        val board: BoardPub? = null,
        /** Decision 060: the clip attached to this question, OFFERED to every joiner.
         *  Mirrors Swift `Pub.media`; null on a question without one. */
        val media: LiveMedia? = null,
        /** The wrap recap: the answer as a line (reveal only) and the difficulty (always). Mirrors Swift `Pub.answer/difficulty`. */
        val answer: String? = null,
        val difficulty: Int? = null,
        /** A2.11: what a correct answer is worth right now (null from an older host or on a poll). */
        val points: Int? = null,
        /** A3.14: the room is on a break, and when the host promised to be back. */
        val onBreak: Boolean = false,
        val breakUntil: Long? = null,
        /** The HOST's clock when it published this, epoch-ms (tick 33). */
        val now: Long? = null,
        /** A2.10: a poll — the room votes, no right answer, nobody scores. */
        val poll: Boolean = false,
        /** Decision 060 (pictures): the full picture as a room node; `imageUrl` is
         *  then a small fallback. Mirrors Swift `Pub.picture`. */
        val picture: LiveMedia? = null,
        /** The Wikipedia article the fact came from — title + link, reveal only.
         *  Mirrors Swift `Pub.source`. */
        val source: LiveSource? = null,
    )
    data class LiveSource(val title: String, val url: String? = null)

    /** Decision 060: a clip as the joiners are given it — an https FILE link, or
     *  `room:<id>` → the once-written `live/{code}/media/{id}` node. */
    data class LiveMedia(
        val kind: String, val url: String, val mime: String,
        val name: String? = null, val bytes: Int? = null, val startedAt: Long? = null,
    )

    /** G5: the grid as the joiners see it. Deliberately NOT the host's board —
     *  that carries every cell's question id, which would hand the room a map of
     *  the night's content. `taken` is "columnIndex:tier", positional. */
    data class BoardPub(
        val categories: List<String> = emptyList(),
        val tiers: List<Int> = emptyList(),
        val taken: List<String> = emptyList(),
        val chooser: String? = null,
        val remaining: Int = 0,
        val points: Int = 0,
    )
    /** A player's submission (any shape) — the host scores it locally on reveal. */
    data class LiveAnswer(
        val choice: Int? = null, val text: String? = null, val number: Double? = null,
        val order: List<Int>? = null, val pairs: List<Int>? = null, val list: List<String>? = null,
        val ts: Long = 0,
        /** Server arrival time. `ts` is the phone's clock, which must not decide the speed bonus. */
        val sv: Long? = null,
    ) {
        val rankedAt: Long get() = sv ?: ts
    }
    data class LiveMeta(val state: String, val venue: String, val createdAt: Long = 0L)

    /** True if a Mac host has opened `live/{code}` — the unified "Join a game"
     *  front probes this to tell a hosted Live event from a LAN Trivia Night. */
    suspend fun probeLive(code: String): Boolean {
        ensureAuth()
        return db.getReference("live/$code/meta").get().await().exists()
    }

    /** Register this device as a team in the room; returns the uid. */
    suspend fun liveJoin(code: String, team: String): String {
        val me = ensureAuth()
        db.getReference("live/$code/teams/$me")
            .setValue(mapOf("name" to team, "joinedAt" to System.currentTimeMillis())).await()
        return me
    }

    /** Submit an MCQ answer (host reveals + scores). */
    suspend fun liveSubmit(code: String, qid: String, choice: Int) {
        liveSubmitAnswer(code, qid, mapOf("choice" to choice.toLong()))
    }

    /** A2.14: play (or move) this table's joker — the round it doubles. Owned by the table
     *  like its answers; the host locks it when that round starts. */
    suspend fun liveJoker(code: String, round: Int) {
        val me = uid ?: return
        db.getReference("live/$code/jokers/$me").setValue(mapOf("round" to round.toLong(), "ts" to System.currentTimeMillis())).await()
    }
    suspend fun liveJokerGet(code: String): Int? {
        val me = uid ?: return null
        return db.getReference("live/$code/jokers/$me/round").get().await().getValue(Long::class.java)?.toInt()
    }

    /** Submit any answer shape (number/text/order/pairs/list) — see LiveAnswer. */
    suspend fun liveSubmitAnswer(code: String, qid: String, fields: Map<String, Any?>) {
        val me = uid ?: return
        db.getReference("live/$code/answers/$qid/$me")
            .setValue(fields + ("ts" to System.currentTimeMillis()) + SERVER_STAMP).await()
    }

    /// `sv` is stamped by the SERVER when the write lands, so the host orders
    /// submissions by ARRIVAL at one clock instead of by five different handsets.
    /// Android was the last sender still shipping only `ts` — its own phone clock —
    /// while web, Swift and C# had moved over, so an Android phone running a few
    /// seconds fast beat everyone to the speed bonus and to the buzzer without
    /// answering faster. Hosts read `sv ?? ts`, so an old client still sorts.
    private val SERVER_STAMP = mapOf("sv" to ServerValue.TIMESTAMP)

    fun liveLeave(code: String) {
        val me = uid ?: return
        db.getReference("live/$code/teams/$me").removeValue()
    }

    /** G6: the host's last executed command id, so a reconnecting remote resumes from the
     *  HOST's counter (a remote that restarts at 1 would be refused forever). */
    suspend fun liveRemoteLastId(code: String): Int =
        db.getReference("live/$code/control/id").get().await().getValue(Long::class.java)?.toInt() ?: 0
    /** G6: the phone remote's one write — the host READS and decides; never `pub`. */
    suspend fun liveRemoteSend(code: String, id: Int, verb: String, pin: String) {
        db.getReference("live/$code/control").setValue(mapOf("id" to id, "verb" to verb, "pin" to pin, "from" to ensureAuth())).await()
    }

    /** G6: the host's answer to a phone it refused. */
    fun liveOnRemoteAck(code: String, cb: (id: Int, to: String, reason: String) -> Unit): () -> Unit =
        listen("live/$code/remoteAck") { s ->
            val id = s.child("id").getValue(Long::class.java) ?: return@listen
            cb(id.toInt(), s.child("to").getValue(String::class.java) ?: "", s.child("reason").getValue(String::class.java) ?: "")
        }

    fun liveOnPub(code: String, cb: (LivePub?) -> Unit): () -> Unit =
        listen("live/$code/pub") { cb(parsePub(it)) }

    fun liveOnMeta(code: String, cb: (LiveMeta?) -> Unit): () -> Unit =
        listen("live/$code/meta") { snap ->
            cb(if (snap.exists()) LiveMeta(
                state = snap.child("state").getValue(String::class.java) ?: "lobby",
                venue = snap.child("venue").getValue(String::class.java) ?: "",
                createdAt = snap.child("createdAt").getValue(Long::class.java) ?: 0L,
            ) else null)
        }

    fun liveOnScore(code: String, cb: (Int) -> Unit): () -> Unit {
        val me = uid ?: return {}
        return listen("live/$code/scores/$me") { snap -> cb((snap.getValue(Long::class.java) ?: 0L).toInt()) }
    }

    private fun parsePub(snap: DataSnapshot): LivePub? {
        val qid = snap.child("qid").getValue(String::class.java) ?: return null
        val opts = snap.child("options").children.mapNotNull { it.getValue(String::class.java) }
        return LivePub(
            round = (snap.child("round").getValue(Long::class.java) ?: 0L).toInt(),
            roundTitle = snap.child("roundTitle").getValue(String::class.java) ?: "",
            qid = qid,
            qNum = (snap.child("qNum").getValue(Long::class.java) ?: 0L).toInt(),
            qTotal = (snap.child("qTotal").getValue(Long::class.java) ?: 0L).toInt(),
            phase = snap.child("phase").getValue(String::class.java) ?: "question",
            prompt = snap.child("prompt").getValue(String::class.java) ?: "",
            options = opts.ifEmpty { null },
            format = snap.child("format").getValue(String::class.java) ?: "classic",
            answerIndex = snap.child("answerIndex").getValue(Long::class.java)?.toInt(),
            imageUrl = snap.child("imageURL").getValue(String::class.java),
            numeric = snap.child("numeric").takeIf { it.exists() }?.let { n ->
                LiveNumeric(
                    (n.child("min").value as? Number)?.toDouble() ?: 0.0,
                    (n.child("max").value as? Number)?.toDouble() ?: 0.0,
                    (n.child("step").value as? Number)?.toDouble() ?: 1.0,
                    n.child("unit").getValue(String::class.java) ?: "")
            },
            orderItems = snap.child("orderItems").children.mapNotNull { it.getValue(String::class.java) }.ifEmpty { null },
            matchKeys = snap.child("matchKeys").children.mapNotNull { it.getValue(String::class.java) }.ifEmpty { null },
            matchValues = snap.child("matchValues").children.mapNotNull { it.getValue(String::class.java) }.ifEmpty { null },
            enumTarget = snap.child("enumTarget").getValue(Long::class.java)?.toInt(),
            locked = snap.child("locked").getValue(Boolean::class.java) ?: false,
            story = snap.child("story").getValue(String::class.java),
            answer = snap.child("answer").getValue(String::class.java),
            difficulty = snap.child("difficulty").getValue(Long::class.java)?.toInt(),
            points = snap.child("points").getValue(Long::class.java)?.toInt(),
            onBreak = snap.child("onBreak").getValue(Boolean::class.java) ?: false,
            breakUntil = snap.child("breakUntil").getValue(Long::class.java),
            now = snap.child("now").getValue(Long::class.java),
            poll = snap.child("poll").getValue(Boolean::class.java) ?: false,
            deadline = snap.child("deadline").getValue(Long::class.java),
            wager = snap.child("wager").getValue(Boolean::class.java) ?: false,
            jokerRounds = snap.child("jokerRounds").takeIf { it.exists() }?.children?.mapNotNull { r ->
                val idx = r.child("index").getValue(Long::class.java)?.toInt() ?: return@mapNotNull null
                JokerRound(idx, r.child("title").getValue(String::class.java) ?: "Round ${idx + 1}")
            },
            buzz = snap.child("buzz").getValue(Boolean::class.java) ?: false,
            // G4/G5 were in the data class but never PARSED, so an Android joiner
            // never saw the first-letter rule or the category board — the two
            // rounds rendered as plain questions. Found while adding `media`.
            letter = snap.child("letter").getValue(String::class.java),
            board = snap.child("board").takeIf { it.exists() }?.let { b ->
                BoardPub(
                    categories = b.child("categories").children.mapNotNull { it.getValue(String::class.java) },
                    tiers = b.child("tiers").children.mapNotNull { it.getValue(Long::class.java)?.toInt() },
                    taken = b.child("taken").children.mapNotNull { it.getValue(String::class.java) },
                    chooser = b.child("chooser").getValue(String::class.java),
                    remaining = (b.child("remaining").getValue(Long::class.java) ?: 0L).toInt(),
                    points = (b.child("points").getValue(Long::class.java) ?: 0L).toInt(),
                )
            },
            source = snap.child("source").takeIf { it.exists() }?.let { s ->
                val title = s.child("title").getValue(String::class.java) ?: return@let null
                if (title.isBlank()) null else LiveSource(title, s.child("url").getValue(String::class.java))
            },
            picture = snap.child("picture").takeIf { it.exists() }?.let { m ->
                val url = m.child("url").getValue(String::class.java) ?: return@let null
                LiveMedia(kind = "image", url = url, mime = m.child("mime").getValue(String::class.java) ?: "image/jpeg",
                    name = m.child("name").getValue(String::class.java), bytes = m.child("bytes").getValue(Long::class.java)?.toInt())
            },
            media = snap.child("media").takeIf { it.exists() }?.let { m ->
                val url = m.child("url").getValue(String::class.java) ?: return@let null
                LiveMedia(
                    kind = m.child("kind").getValue(String::class.java) ?: "audio",
                    url = url,
                    mime = m.child("mime").getValue(String::class.java) ?: "",
                    name = m.child("name").getValue(String::class.java),
                    bytes = m.child("bytes").getValue(Long::class.java)?.toInt(),
                    startedAt = m.child("startedAt").getValue(Long::class.java),
                )
            },
        )
    }

    /** Decision 060: read a clip the host wrote to the room ONCE (`room:<id>`).
     *  Returns (mime, kind, bytes) or null. Read, never streamed. */
    suspend fun liveMedia(code: String, id: String): Triple<String, String, ByteArray>? {
        val snap = db.getReference("live/$code/media/$id").get().await()
        if (!snap.exists()) return null
        val b64 = snap.child("b64").getValue(String::class.java) ?: return null
        val bytes = runCatching { android.util.Base64.decode(b64, android.util.Base64.DEFAULT) }.getOrNull() ?: return null
        return Triple(snap.child("mime").getValue(String::class.java) ?: "", snap.child("kind").getValue(String::class.java) ?: "audio", bytes)
    }

    // ---- HOST side (this device opens live/{code} and owns meta/pub/scores) ----
    // The Android app can now HOST a casual Trivia Night on the same backend as
    // Tidbits Live (owner architecture). Mirrors LiveNightHost (Swift) + the web.

    /** `forceCode` opens a room at a KNOWN code instead of a generated one.
     *
     *  Every other platform honours a pinned code; Android always generated its own,
     *  so a harness could only find the room by reading the code off the host's
     *  screen — and a leftover room from an earlier run is indistinguishable from the
     *  current one that way. Eight devices joined a stale room while the host
     *  published to a fresh one, and both halves looked healthy.
     *
     *  Test-only in practice, and inert unless a caller passes it. */
    suspend fun liveHostOpen(name: String, forceCode: String? = null): String {
        val me = ensureAuth()
        val code = forceCode?.takeIf { it.isNotBlank() }?.uppercase() ?: newCode()
        db.getReference("live/$code/meta").setValue(mapOf(
            "host" to me, "createdAt" to System.currentTimeMillis(),
            "name" to name, "venue" to "", "state" to "lobby")).await()
        return code
    }
    suspend fun livePublish(code: String, pub: Map<String, Any?>) {
        db.getReference("live/$code/pub").setValue(pub).await()
    }
    suspend fun liveSetState(code: String, state: String) {
        db.getReference("live/$code/meta").updateChildren(mapOf("state" to state)).await()
    }
    suspend fun liveSetScore(code: String, uid: String, score: Int) {
        db.getReference("live/$code/scores/$uid").setValue(maxOf(0, score).toLong()).await()
    }
    fun liveOnTeams(code: String, cb: (Map<String, String>) -> Unit): () -> Unit =
        listen("live/$code/teams") { snap ->
            cb(snap.children.mapNotNull { c ->
                val id = c.key ?: return@mapNotNull null
                id to (c.child("name").getValue(String::class.java) ?: "Team")
            }.toMap())
        }
    fun liveOnScores(code: String, cb: (Map<String, Int>) -> Unit): () -> Unit =
        listen("live/$code/scores") { snap ->
            cb(snap.children.mapNotNull { c ->
                val id = c.key ?: return@mapNotNull null
                id to (c.getValue(Long::class.java) ?: 0L).toInt()
            }.toMap())
        }
    fun liveOnAnswers(code: String, qid: String, cb: (Map<String, LiveAnswer>) -> Unit): () -> Unit =
        listen("live/$code/answers/$qid") { snap ->
            cb(snap.children.mapNotNull { c ->
                val id = c.key ?: return@mapNotNull null
                id to LiveAnswer(
                    choice = (c.child("choice").value as? Number)?.toInt(),
                    text = c.child("text").getValue(String::class.java),
                    number = (c.child("number").value as? Number)?.toDouble(),
                    order = c.child("order").children.mapNotNull { (it.value as? Number)?.toInt() }.ifEmpty { null },
                    pairs = c.child("pairs").children.mapNotNull { (it.value as? Number)?.toInt() }.ifEmpty { null },
                    list = c.child("list").children.mapNotNull { it.getValue(String::class.java) }.ifEmpty { null },
                    ts = (c.child("ts").value as? Number)?.toLong() ?: 0L,
                    sv = (c.child("sv").value as? Number)?.toLong(),
                )
            }.toMap())
        }
    // Host-plays-too: register as a team + answer under the host's own uid.
    suspend fun liveHostJoinAsTeam(code: String, name: String) {
        val me = uid ?: return
        db.getReference("live/$code/teams/$me").setValue(mapOf("name" to name, "joinedAt" to System.currentTimeMillis())).await()
    }
    suspend fun liveHostAnswer(code: String, qid: String, choice: Int) {
        val me = uid ?: return
        db.getReference("live/$code/answers/$qid/$me")
            .setValue(mapOf("choice" to choice.toLong(), "ts" to System.currentTimeMillis()) + SERVER_STAMP).await()
    }
    fun liveClose(code: String) { db.getReference("live/$code").removeValue() }
}

private suspend fun DatabaseReference.runTransaction(handler: (MutableData) -> Transaction.Result): Boolean {
    return kotlin.coroutines.suspendCoroutine { cont ->
        runTransaction(object : Transaction.Handler {
            override fun doTransaction(currentData: MutableData): Transaction.Result = handler(currentData)
            override fun onComplete(error: DatabaseError?, committed: Boolean, currentData: DataSnapshot?) {
                cont.resumeWith(Result.success(committed && error == null))
            }
        })
    }
}
