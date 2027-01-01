package com.learningischange.tidbitstrivia.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.sizeIn
import com.learningischange.tidbitstrivia.ui.theme.*
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material3.FilterChip
import androidx.compose.foundation.horizontalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.TextButton
import coil3.compose.AsyncImage
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import kotlinx.coroutines.delay
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.learningischange.tidbitstrivia.net.FirebaseNet
import com.learningischange.tidbitstrivia.ui.theme.Pops
import kotlinx.coroutines.launch

/**
 * Tidbits Live player on Android — join a Mac-hosted pub event by code, answer on
 * your phone, watch your score. The native twin of the web player (js/live.js) and
 * the Swift LivePlayerClient, on the shared LiveRoom contract (FirebaseNet.live*).
 * Reached from the unified "Join a game" front once the RTDB probe confirms a
 * hosted event exists (a miss falls back to the LAN Trivia Night).
 */
@Composable
fun LiveRoomScreen(code: String, team: String, onDone: () -> Unit) {
    var pub by remember { mutableStateOf<FirebaseNet.LivePub?>(null) }
    // Tick 33: how far this device's clock is behind the HOST's. Every deadline on the
    // wire is absolute, so a skewed device counts down to the wrong moment.
    var skewMs by remember { mutableStateOf(0L) }
    var meta by remember { mutableStateOf<FirebaseNet.LiveMeta?>(null) }
    var score by remember { mutableStateOf(0) }
    var wager by remember { mutableStateOf(0) }   // Wave A: the player's stake for a wager question
    var jokerRound by remember { mutableStateOf<Int?>(null) }   // A2.14: the round this table's joker is on
    var blurred by remember { mutableStateOf(false) }   // Wave C: left the app mid-question (soft cheat signal)
    var joined by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var submittedQid by remember { mutableStateOf<String?>(null) }
    var chosen by remember { mutableStateOf<Int?>(null) }
    val recap = remember { com.learningischange.tidbitstrivia.data.LiveRecapBook() }   // the wrap's learning payoff
    var endedSticky by remember { mutableStateOf(false) }   // the host tears the room down after the wrap; the wrap stays
    var finalVenue by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()

    DisposableEffect(code) {
        val unsubs = mutableListOf<() -> Unit>()
        val job = scope.launch {
            // The screen-picture copy has no server, so a join never returns: show the seat as taken.
            if (com.learningischange.tidbitstrivia.BuildConfig.BUILD_TYPE == "shots") { joined = true; return@launch }
            try {
                FirebaseNet.liveJoin(code, team)
                joined = true
                jokerRound = runCatching { FirebaseNet.liveJokerGet(code) }.getOrNull()   // A2.14: a reload keeps the pick
                com.learningischange.tidbitstrivia.data.ScreenshotHooks.liveJoker?.let { r ->   // A2.14 harness: the pick, from the launch
                    jokerRound = r; runCatching { FirebaseNet.liveJoker(code, r) }
                }
                unsubs += FirebaseNet.liveOnMeta(code) {
                    // F-010: a host restart on the same code is a new session whose
                    // positional qids collide — reset qid-keyed submission state.
                    val old = meta
                    if (it != null && old != null && it.createdAt != old.createdAt) {
                        submittedQid = null; chosen = null; blurred = false
                    }
                    meta = it
                }
                unsubs += FirebaseNet.liveOnScore(code) {
                    if (endedSticky && it <= 0) return@liveOnScore   // the room being deleted at the end is not a zero on the wrap
                    score = it
                    if (endedSticky) recap.finish(it)                 // a late score write still settles the last question
                }
                unsubs += FirebaseNet.liveOnPub(code) { p ->
                    if (p != null && p.qid != pub?.qid) { submittedQid = null; chosen = null; blurred = false }   // Wave C: reset focus flag
                    p?.now?.let { skewMs = it - System.currentTimeMillis() }
                    pub = p
                    recap.observe(p, score)
                }
            } catch (e: Exception) {
                error = "Couldn't join. Check the code and your connection."
            }
        }
        onDispose {
            job.cancel()
            unsubs.forEach { it() }
            if (joined) FirebaseNet.liveLeave(code)
        }
    }

    // Wave C: flag if the player backgrounds the app mid-question before submitting.
    val lifecycleOwner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner) {
        val obs = androidx.lifecycle.LifecycleEventObserver { _, event ->
            if (event == androidx.lifecycle.Lifecycle.Event.ON_STOP && pub?.phase == "question" && submittedQid != pub?.qid) blurred = true
        }
        lifecycleOwner.lifecycle.addObserver(obs)
        onDispose { lifecycleOwner.lifecycle.removeObserver(obs) }
    }

    fun submitFields(fields: Map<String, Any?>) {
        val p = pub ?: return
        if (p.phase != "question" || submittedQid == p.qid || p.locked) return
        var fields = if (p.wager) fields + ("wager" to wager.coerceIn(0, score).toLong()) else fields   // Wave A: attach the stake
        if (blurred) fields = fields + ("blurred" to true)   // Wave C: flag mid-question app-switch
        submittedQid = p.qid
        scope.launch {
            try { FirebaseNet.liveSubmitAnswer(code, p.qid, fields) }
            catch (e: Exception) { submittedQid = null; chosen = null; error = "Answer didn't send — tap again." }
        }
    }
    fun submit(i: Int) { chosen = i; submitFields(mapOf("choice" to i.toLong())) }

    val ink = MaterialTheme.colorScheme.onSurface
    val soft = ink.copy(alpha = 0.6f)
    val p = pub
    val ended = endedSticky || meta?.state == "ended" || p?.phase == "ended"

    // Live→profile bridge: tally MCQ accuracy, feed the portable profile once at the end.
    var liveAnswered by remember { mutableStateOf(0) }
    var liveCorrect by remember { mutableStateOf(0) }
    var talliedQid by remember { mutableStateOf<String?>(null) }
    var recordedEnd by remember { mutableStateOf(false) }
    var coplayers by remember { mutableStateOf<List<com.learningischange.tidbitstrivia.data.PlayerIdentity.Friend>>(emptyList()) }   // L5 social graph
    LaunchedEffect(p?.qid, p?.phase) {
        val pub = p ?: return@LaunchedEffect
        if (pub.phase == "reveal" && talliedQid != pub.qid) {
            talliedQid = pub.qid
            if (pub.options != null && submittedQid == pub.qid) {
                liveAnswered++
                if (chosen == pub.answerIndex) liveCorrect++
            }
        }
    }
    LaunchedEffect(ended) {
        if (ended && joined && !recordedEnd) {
            recordedEnd = true
            endedSticky = true; finalVenue = meta?.venue ?: ""; recap.finish(score)
            com.learningischange.tidbitstrivia.data.PlayerIdentity.recordLiveGame(liveCorrect, liveAnswered)
            com.learningischange.tidbitstrivia.data.PlayerIdentity.recordStanding(meta?.venue ?: "", score)   // Wave E: per-venue season standing
            val me = com.learningischange.tidbitstrivia.net.FirebaseNet.uid()   // L5: capture co-players
            coplayers = runCatching { com.learningischange.tidbitstrivia.net.FirebaseNet.liveTeams(code).filter { it.uid != me } }.getOrDefault(emptyList())
        }
    }

    // ANDROID-DESIGN §9.4: only a question on screen may take the two-column width. A changed
    // cap, not a second branch, so nothing below is rebuilt when the window changes shape.
    val asking = !ended && p != null && meta?.state != "lobby" && !p.onBreak && p.phase != "board"
    val cap = if (asking && wideWindow()) ReadableWidth.twoColumn else ReadableWidth.content
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).readable(cap).padding(20.dp)) {
        if (joined) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(bottom = 16.dp)) {
                Column(Modifier.weight(1f)) {
                    Text(team.ifBlank { "Your team" }, fontSize = 20.sp, fontWeight = FontWeight.Black, color = ink)
                    Text("CODE $code", fontSize = 12.sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace, color = soft)
                }
                Column(horizontalAlignment = Alignment.End) {
                    Text("$score", fontSize = 26.sp, fontWeight = FontWeight.Black, color = ink)
                    Text("POINTS", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = soft)
                }
            }
        }

        when {
            error != null && !joined -> Centered {
                Text(error!!, color = accentText(Pops.coral), fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
                Spacer(Modifier.height(16.dp))
                Button(onClick = onDone) { Text("Back") }
            }
            !joined -> Centered {
                CircularProgressIndicator()
                Spacer(Modifier.height(14.dp))
                Text("Joining $code…", color = soft, fontWeight = FontWeight.Bold)
            }
            ended -> Centered {
                Badge("THAT'S A WRAP", Pops.coral)
                Spacer(Modifier.height(12.dp))
                Text("Final score: $score", fontSize = 26.sp, fontWeight = FontWeight.Black, color = ink)
                LiveRecapSection(recap, ink, soft)   // the learning payoff, before the social one
                if (coplayers.isNotEmpty()) {   // L5: "Add the people you played with"
                    Spacer(Modifier.height(16.dp))
                    Text("Add the people you played with", fontSize = 13.sp, color = soft)
                    Spacer(Modifier.height(6.dp))
                    coplayers.forEach { c ->
                        Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(c.name, fontWeight = FontWeight.SemiBold, color = ink, modifier = Modifier.weight(1f))
                            if (com.learningischange.tidbitstrivia.data.PlayerIdentity.isFriend(c.uid)) Text("Added", fontSize = 13.sp, color = soft)
                            else TextButton(colors = linkButtonColors(), onClick = { com.learningischange.tidbitstrivia.data.PlayerIdentity.addFriend(c.uid, c.name) }) { Text("Add", color = accentText(Pops.blue)) }
                        }
                    }
                }
                Spacer(Modifier.height(16.dp))
                Button(onClick = onDone, colors = ButtonDefaults.buttonColors(containerColor = Pops.coral, contentColor = onAccent(Pops.coral))) { Text("Done") }
            }
            p == null || meta?.state == "lobby" -> Centered {
                Badge("YOU'RE IN", Pops.mint)
                Spacer(Modifier.height(12.dp))
                Text("Waiting for the host to start…", fontSize = 22.sp, fontWeight = FontWeight.Black, color = ink, textAlign = TextAlign.Center)
                Spacer(Modifier.height(6.dp))
                Text("Keep this open — questions appear here.", color = soft, textAlign = TextAlign.Center)
            }
            // A3.14: on a break the question is GONE, not merely covered. A prompt still
            // on screen is a prompt a table answers late, and the host has to un-score it.
            p.onBreak -> Centered { LiveBreakCard(p.breakUntil, skewMs) }
            else -> {
                val revealed = p.phase == "reveal"
                // §9.4: in a wide, short window the question and picture sit beside the answers
                // and the reveal. One ColumnsLayout in every window, so a resize, rotation or
                // text-size change keeps a typed or half-made answer.
                ColumnsLayout(requireWide = true, allowTwo = p.phase != "board", spacing = 0.dp) {
                    Column(Modifier.fillMaxWidth()) {
                        Text("ROUND ${p.round} · ${p.roundTitle.uppercase()} — Q${p.qNum}/${p.qTotal}",
                            fontSize = 13.sp, fontWeight = FontWeight.Bold, color = soft)
                        // G4: a player who joined mid-round never heard the host announce
                        // the letter, so the rule rides the wire, not the room's memory.
                        // G5: the grid is up, so no question is being asked.
                        p.board?.takeIf { p.phase == "board" }?.let { b ->
                            Text(b.chooser?.let { "$it picks" } ?: "Pick a category",
                                fontSize = 20.sp, fontWeight = FontWeight.Black,
                                color = MaterialTheme.colorScheme.primary)
                            Spacer(Modifier.height(6.dp))
                            Text("${b.remaining} left · ${b.points} points on the board",
                                fontSize = 13.sp, color = soft)
                        }
                        p.letter?.firstOrNull()?.let { ch ->
                            Text("EVERY ANSWER BEGINS WITH ${ch.uppercaseChar()}",
                                fontSize = 13.sp, fontWeight = FontWeight.Black,
                                color = MaterialTheme.colorScheme.primary)
                        }
                        Spacer(Modifier.height(10.dp))
                        if (p.imageUrl != null || p.picture != null) {
                            // A host may publish the picture itself as a data URL (a picture that
                            // lives only in the host's package — LIVE-PACKAGE-FORMAT §5.3). Coil
                            // takes the decoded bytes as a model; a URL stays a URL. Decision 060:
                            // when the FULL picture is a room node, fetch it once and swap it in;
                            // the small fallback shows meanwhile.
                            val fallback: Any? = p.imageUrl?.let { url ->
                                if (url.startsWith("data:")) runCatching { android.util.Base64.decode(url.substringAfter(",", ""), android.util.Base64.DEFAULT) }.getOrNull() ?: url else url
                            }
                            val ctx = androidx.compose.ui.platform.LocalContext.current
                            var full by remember(p.qid, p.picture?.url) { mutableStateOf<java.io.File?>(null) }
                            LaunchedEffect(p.qid, p.picture?.url) {
                                val pic = p.picture ?: return@LaunchedEffect
                                full = runCatching { LiveMediaCache.uriFor(ctx, code, pic).path?.let { java.io.File(it) } }.getOrNull()
                            }
                            val model: Any? = full ?: fallback
                            if (model != null) {
                                // A phone on its side is under 480dp tall: a shorter picture keeps the question on screen.
                                val short = androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp < 480
                                AsyncImage(model = model, contentDescription = null, modifier = Modifier.fillMaxWidth().height(if (short) 150.dp else 220.dp))
                                Spacer(Modifier.height(12.dp))
                            }
                        }
                        p.media?.let { m ->   // Decision 060: the host's clip, offered here too
                            androidx.compose.runtime.key(p.qid, m.url) { LiveClipCard(m, code) }
                            Spacer(Modifier.height(12.dp))
                        }
                        p.points?.takeIf { it > 1 }?.let { pts ->   // A2.11: a double-points round
                            Text("WORTH $pts PTS", fontSize = 12.sp, fontWeight = FontWeight.Black, color = MaterialTheme.colorScheme.onPrimary,
                                 modifier = Modifier.background(MaterialTheme.colorScheme.primary, RoundedCornerShape(999.dp)).padding(horizontal = 10.dp, vertical = 3.dp))
                            Spacer(Modifier.height(8.dp))
                        }
                        Text(p.prompt, fontSize = 24.sp, fontWeight = FontWeight.Black, color = ink)
                        Spacer(Modifier.height(12.dp))
                        if (!revealed && p.deadline != null) {   // Wave A: on-screen timer
                            Countdown(p.deadline, skewMs)
                            Spacer(Modifier.height(12.dp))
                        }
                    }
                    Column(Modifier.fillMaxWidth().secondColumn()) {
                        if (!revealed && p.wager) {   // Wave A: wager input
                            WagerInput(score, wager) { wager = it }
                            Spacer(Modifier.height(12.dp))
                        }
                        JokerInput(p.jokerRounds ?: emptyList(), jokerRound) { r ->   // A2.14: the joker
                            val before = jokerRound; jokerRound = r
                            scope.launch {
                                try { FirebaseNet.liveJoker(code, r) }
                                catch (e: Exception) { jokerRound = before; error = "Joker didn't send — try again." }
                            }
                        }
                        val locked = revealed || submittedQid == p.qid || p.locked
                        when {
                            // G1: on a BUZZ round the whole answer UI is ONE button, and the
                            // normal options must be GONE — a player who can both buzz and
                            // pick an option has two ways to answer and the host adjudicates
                            // the wrong one. Empty payload: the answer is spoken out loud, so
                            // the wire only carries who was first (ordered by the server stamp).
                            // G5: the grid is up, so no question is being asked and the
                            // answer buttons must be GONE, not merely disabled — otherwise
                            // the room can answer the PREVIOUS question while the host
                            // waits for a pick.
                            p.phase == "board" -> {}
                            p.buzz && !revealed -> {
                                if (submittedQid == p.qid) {
                                    Text("Buzzed — wait for the host",
                                         style = MaterialTheme.typography.titleLarge,
                                         fontWeight = FontWeight.Black, color = Pops.mint,
                                         modifier = Modifier.fillMaxWidth(), textAlign = TextAlign.Center)
                                } else {
                                    Button(onClick = { submitFields(emptyMap()) },
                                           modifier = Modifier.fillMaxWidth().height(120.dp)) {
                                        Text("BUZZ", style = MaterialTheme.typography.displaySmall,
                                             fontWeight = FontWeight.Black)
                                    }
                                }
                            }
                            p.numeric != null -> NumericAnswer(p.numeric, p.qid, locked) { submitFields(mapOf("number" to it)) }
                            p.options != null -> androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxWidth()) {
                                // On a TV or a tablet four rows of buttons pushed the reveal's story and
                                // source below the fold; two columns keep them on the glass.
                                val columns = if (maxWidth > 720.dp) 2 else 1
                                val rows = p.options.withIndex().chunked(columns)
                                Column(Modifier.fillMaxWidth()) {
                                    rows.forEach { row ->
                                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                            row.forEach { (i, opt) ->
                                                val isChosen = chosen == i
                                                val correct = revealed && !p.poll && p.answerIndex == i
                                                val wrong = revealed && !p.poll && isChosen && p.answerIndex != i
                                                Box(Modifier.weight(1f)) { OptionRow(i, opt, isChosen, correct, wrong, enabled = !locked) { submit(i) } }
                                            }
                                            if (row.size < columns) Spacer(Modifier.weight(1f))
                                        }
                                        Spacer(Modifier.height(12.dp))
                                    }
                                }
                            }
                            p.orderItems != null -> OrderingAnswer(p.orderItems, p.qid, locked) { o -> submitFields(mapOf("order" to o.map { it.toLong() })) }
                            p.matchKeys != null && p.matchValues != null -> MatchingAnswer(p.matchKeys, p.matchValues, p.qid, locked) { pr -> submitFields(mapOf("pairs" to pr.map { it.toLong() })) }
                            p.enumTarget != null -> EnumerateAnswer(p.enumTarget, p.qid, locked) { submitFields(mapOf("list" to it)) }
                            else -> TextAnswer(p.qid, locked) { submitFields(mapOf("text" to it)) }
                        }
                        Spacer(Modifier.height(6.dp))
                        // G1: a buzz round has no per-player answer, so the ordinary note
                        // reads its own state wrong -- `chosen` stays null even when the
                        // player HAS buzzed, and the reveal then told them "No answer
                        // submitted." The host calls a buzz round out loud, so the note
                        // just says who speaks next.
                        val note = when {
                            p.buzz && revealed -> "The host has the answer." to soft
                            p.buzz && submittedQid == p.qid -> "Buzzed — wait for the host." to Pops.mint
                            p.buzz -> "First to buzz answers out loud." to soft
                            revealed && p.poll -> "Thanks for voting — the room's pick is on the big screen." to Pops.mint   // A2.10
                            revealed && chosen == p.answerIndex -> "Correct!" to Pops.mint
                            revealed && chosen == null -> "No answer submitted." to soft
                            revealed -> "Not this time." to Pops.coral
                            submittedQid == p.qid -> "Locked in — waiting for the reveal…" to Pops.mint
                            p.locked -> "Answers locked — pencils down!" to Pops.coral
                            else -> (if (isTv()) "Choose your answer." else "Tap your answer.") to soft
                        }
                        Text(note.first, color = note.second, fontWeight = FontWeight.Bold, fontSize = 16.sp, modifier = Modifier.fillMaxWidth(), textAlign = TextAlign.Center)
                        if (revealed && !p.story.isNullOrBlank()) {   // Wave A: the story behind the answer
                            Spacer(Modifier.height(10.dp))
                            Text(p.story!!, fontSize = 15.sp, lineHeight = 21.sp, textAlign = TextAlign.Center,
                                color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.85f),
                                modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp))
                        }
                        if (revealed && p.source != null && p.source.title.isNotBlank()) {   // the charter: where the fact came from
                            val uriHandler = androidx.compose.ui.platform.LocalUriHandler.current
                            val src = p.source
                            val link = com.learningischange.tidbitstrivia.data.webLink(src.url)
                            Spacer(Modifier.height(8.dp))
                            Text(if (link != null) "Learn more on Wikipedia · ${src.title} ↗" else "From Wikipedia · ${src.title}",
                                fontSize = 14.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center,
                                color = if (link != null) Pops.blue else soft,
                                modifier = Modifier.fillMaxWidth().then(if (link != null) Modifier.clickable { runCatching { uriHandler.openUri(link) } } else Modifier))
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Countdown(deadlineMs: Long, skewMs: Long = 0) {   // Wave A: ticks to the host's deadline, coral at ≤5s
    // Tick 33: compare against the HOST's clock — this device's may be minutes off.
    var now by remember { mutableStateOf(System.currentTimeMillis() + skewMs) }
    LaunchedEffect(deadlineMs, skewMs) {
        while (System.currentTimeMillis() + skewMs < deadlineMs) { now = System.currentTimeMillis() + skewMs; delay(500) }
        now = deadlineMs
    }
    val secs = (((deadlineMs - now).coerceAtLeast(0) + 999) / 1000).toInt()
    val txt = if (secs >= 60) "%d:%02d".format(secs / 60, secs % 60) else "${secs}s"
    Text(txt, fontSize = 30.sp, fontWeight = FontWeight.Black,
        color = if (secs <= 5) Pops.coral else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f))
}

/** A2.14: the joker — ONE round of the night this table doubles, named before it starts.
 *  A row of chips (M3 first) while the host offers rounds; a quiet line once the pick's
 *  round has begun. Nothing at all when there is nothing to play. */
@Composable
private fun JokerInput(rounds: List<FirebaseNet.JokerRound>, current: Int?, onPick: (Int) -> Unit) {
    val played = current != null && rounds.none { it.index == current }
    if (played) {
        Text("Your joker: played on Round ${current!! + 1} — every point there counts double.",
            fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f))
        Spacer(Modifier.height(12.dp))
        return
    }
    if (rounds.isEmpty()) return
    Column(Modifier.fillMaxWidth()
        .background(Pops.yellow.copy(alpha = 0.25f), RoundedCornerShape(12.dp)).padding(12.dp)) {
        Text(if (current != null) "YOUR JOKER · ROUND ${current + 1}" else "YOUR JOKER", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = accentText(Pops.coral))
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            rounds.forEach { r ->
                FilterChip(selected = current == r.index, onClick = { onPick(r.index) }, label = { Text(r.title) })
            }
        }
        Text("Every point your table scores in that round counts double. Pick before it starts.",
            fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f))
    }
    Spacer(Modifier.height(12.dp))
}

@Composable
private fun WagerInput(score: Int, wager: Int, onChange: (Int) -> Unit) {   // Wave A: stake 0…your score
    val maxBet = score.coerceAtLeast(0)
    Column(Modifier.fillMaxWidth()
        .background(Pops.coral.copy(alpha = 0.12f), RoundedCornerShape(12.dp)).padding(12.dp)) {
        Text("YOUR WAGER", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = accentText(Pops.coral))
        if (maxBet == 0) {
            Text("No points to wager yet.", fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f))
        } else {
            Slider(value = wager.coerceIn(0, maxBet).toFloat(), onValueChange = { onChange(it.toInt()) }, valueRange = 0f..maxBet.toFloat())
            Text("${wager.coerceIn(0, maxBet)} of $maxBet pts", fontSize = 20.sp, fontWeight = FontWeight.Black, color = MaterialTheme.colorScheme.onSurface)
        }
    }
}

@Composable
private fun Centered(content: @Composable () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(top = 40.dp), horizontalAlignment = Alignment.CenterHorizontally) { content() }
}

@Composable
private fun Badge(text: String, color: Color) {
    Text(text, color = onAccent(color), fontWeight = FontWeight.Black, fontSize = 13.sp,
        modifier = Modifier.background(color, CircleShape).padding(horizontal = 14.dp, vertical = 6.dp))
}

@Composable
private fun OptionRow(i: Int, opt: String, chosen: Boolean, correct: Boolean, wrong: Boolean, enabled: Boolean, onClick: () -> Unit) {
    val bg = when {
        correct -> Pops.mint
        wrong -> WrongTint
        chosen -> Pops.blue.copy(alpha = 0.18f)
        else -> MaterialTheme.colorScheme.surface
    }
    val fg = if (correct) InkFixed else MaterialTheme.colorScheme.onSurface
    Row(
        Modifier.fillMaxWidth()
            .background(bg, RoundedCornerShape(16.dp))
            .border(2.dp, MaterialTheme.colorScheme.onSurface.copy(alpha = 0.12f), RoundedCornerShape(16.dp))
            .clickable(enabled = enabled, onClick = onClick)
            .padding(16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.sizeIn(minWidth = 26.dp, minHeight = 26.dp).background(MaterialTheme.colorScheme.onSurface, RoundedCornerShape(8.dp)).padding(horizontal = 4.dp),
            contentAlignment = Alignment.Center) {
            Text("${i + 1}", color = MaterialTheme.colorScheme.surface, fontWeight = FontWeight.Black, fontSize = 14.sp)
        }
        Spacer(Modifier.width(12.dp))
        Text(opt, color = fg, fontWeight = FontWeight.Bold, fontSize = 17.sp, modifier = Modifier.weight(1f))
        if (correct || wrong) Icon(if (correct) Icons.Filled.CheckCircle else Icons.Filled.Cancel,
            contentDescription = if (correct) "Correct answer" else "Your answer, wrong", tint = InkFixed)
    }
}

// ---- Per-type answer surfaces (host auto-scores each on reveal) -------------

@Composable
private fun NumericAnswer(spec: FirebaseNet.LiveNumeric, qid: String, locked: Boolean, onSubmit: (Double) -> Unit) {
    var value by remember(qid) { mutableStateOf((spec.min + spec.max) / 2) }
    var sent by remember(qid) { mutableStateOf(false) }
    val ink = MaterialTheme.colorScheme.onSurface
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        val unit = if (spec.unit.isBlank()) "" else " ${spec.unit}"
        val label = if (value == kotlin.math.floor(value)) "${value.toInt()}$unit" else String.format("%.1f%s", value, unit)
        Text(label, fontSize = 28.sp, fontWeight = FontWeight.Black, color = ink)
        Slider(value = value.toFloat(), onValueChange = { value = it.toDouble() },
            valueRange = spec.min.toFloat()..spec.max.toFloat(), enabled = !locked && !sent)
        if (!sent) Button(onClick = { sent = true; onSubmit(value) }, enabled = !locked, modifier = Modifier.fillMaxWidth(),
            colors = ButtonDefaults.buttonColors(containerColor = Pops.coral, contentColor = onAccent(Pops.coral))) { Text("Submit", fontWeight = FontWeight.Bold) }
    }
}

@Composable
private fun TextAnswer(qid: String, locked: Boolean, onSubmit: (String) -> Unit) {
    var text by remember(qid) { mutableStateOf("") }
    var sent by remember(qid) { mutableStateOf(false) }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        OutlinedTextField(value = text, onValueChange = { text = it }, label = { Text("Type your answer") },
            singleLine = true, enabled = !locked && !sent, modifier = Modifier.fillMaxWidth())
        if (!sent) Button(onClick = { val t = text.trim(); if (t.isNotEmpty()) { sent = true; onSubmit(t) } },
            enabled = !locked, modifier = Modifier.fillMaxWidth(),
            colors = ButtonDefaults.buttonColors(containerColor = Pops.coral, contentColor = onAccent(Pops.coral))) { Text("Submit", fontWeight = FontWeight.Bold) }
    }
}

@Composable
private fun EnumerateAnswer(target: Int, qid: String, locked: Boolean, onSubmit: (List<String>) -> Unit) {
    var entry by remember(qid) { mutableStateOf("") }
    var items by remember(qid) { mutableStateOf(listOf<String>()) }
    var sent by remember(qid) { mutableStateOf(false) }
    val ink = MaterialTheme.colorScheme.onSurface
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Name as many as you can (${items.size}${if (target > 0) "/$target" else ""})", color = ink.copy(alpha = 0.6f))
        if (items.isNotEmpty()) Text(items.joinToString(" · "), color = ink, fontWeight = FontWeight.Bold)
        if (!sent) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                OutlinedTextField(value = entry, onValueChange = { entry = it }, label = { Text("Add one…") }, singleLine = true, enabled = !locked, modifier = Modifier.weight(1f))
                Button(onClick = { val t = entry.trim(); if (t.isNotEmpty() && items.none { it.equals(t, true) }) { items = items + t; entry = "" } }, enabled = !locked && entry.isNotBlank()) { Text("Add") }
            }
            Button(onClick = { sent = true; onSubmit(items) }, enabled = !locked && items.isNotEmpty(), modifier = Modifier.fillMaxWidth(),
                colors = ButtonDefaults.buttonColors(containerColor = Pops.coral, contentColor = onAccent(Pops.coral))) { Text("Done", fontWeight = FontWeight.Bold) }
        }
    }
}

@Composable
private fun OrderingAnswer(items: List<String>, qid: String, locked: Boolean, onSubmit: (List<Int>) -> Unit) {
    var order by remember(qid) { mutableStateOf(items.indices.toList()) }
    var sent by remember(qid) { mutableStateOf(false) }
    val ink = MaterialTheme.colorScheme.onSurface
    fun swap(pos: Int, d: Int) {
        val n = pos + d
        if (n in order.indices) order = order.toMutableList().apply { val t = this[pos]; this[pos] = this[n]; this[n] = t }
    }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("Put them in order (top = first).", color = ink.copy(alpha = 0.6f))
        order.forEachIndexed { pos, idx ->
            Row(Modifier.fillMaxWidth().border(2.dp, ink.copy(alpha = 0.12f), RoundedCornerShape(12.dp)).padding(horizontal = 12.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("${pos + 1}.", fontWeight = FontWeight.Black, color = ink.copy(alpha = 0.6f))
                Spacer(Modifier.width(8.dp))
                Text(items[idx], color = ink, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                if (!locked && !sent) {
                    IconButton(onClick = { swap(pos, -1) }, enabled = pos > 0) { Icon(Icons.Filled.KeyboardArrowUp, "Up") }
                    IconButton(onClick = { swap(pos, 1) }, enabled = pos < order.size - 1) { Icon(Icons.Filled.KeyboardArrowDown, "Down") }
                }
            }
        }
        if (!sent) Button(onClick = { sent = true; onSubmit(order) }, enabled = !locked, modifier = Modifier.fillMaxWidth(),
            colors = ButtonDefaults.buttonColors(containerColor = Pops.coral, contentColor = onAccent(Pops.coral))) { Text("Submit", fontWeight = FontWeight.Bold) }
    }
}

@Composable
private fun MatchingAnswer(keys: List<String>, values: List<String>, qid: String, locked: Boolean, onSubmit: (List<Int>) -> Unit) {
    var pairs by remember(qid) { mutableStateOf(List(keys.size) { -1 }) }
    var sent by remember(qid) { mutableStateOf(false) }
    val ink = MaterialTheme.colorScheme.onSurface
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("Match each to its pair.", color = ink.copy(alpha = 0.6f))
        keys.forEachIndexed { i, key ->
            var expanded by remember(qid, i) { mutableStateOf(false) }
            Row(Modifier.fillMaxWidth().border(2.dp, ink.copy(alpha = 0.12f), RoundedCornerShape(12.dp)).padding(horizontal = 12.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(key, color = ink, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                Box {
                    TextButton(colors = linkButtonColors(), onClick = { if (!locked && !sent) expanded = true }) {
                        Text(if (pairs[i] >= 0) values[pairs[i]] else "Choose…", color = if (pairs[i] >= 0) Pops.blue else ink.copy(alpha = 0.6f))
                    }
                    DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
                        values.forEachIndexed { vi, v ->
                            DropdownMenuItem(text = { Text(v) }, onClick = { pairs = pairs.toMutableList().also { it[i] = vi }; expanded = false })
                        }
                    }
                }
            }
        }
        if (!sent) Button(onClick = { sent = true; onSubmit(pairs) }, enabled = !locked && pairs.none { it < 0 }, modifier = Modifier.fillMaxWidth(),
            colors = ButtonDefaults.buttonColors(containerColor = Pops.coral, contentColor = onAccent(Pops.coral))) { Text("Submit", fontWeight = FontWeight.Bold) }
    }
}

/**
 * The wrap's learning payoff (macOS-DESIGN A3.7, every joiner): "Tough ones you
 * nailed" with the share line, and "Tidbits to remember" with the answer, the
 * story and the Wikipedia source. The Android twin of Swift LiveRecapView.
 */
@Composable
fun LiveRecapSection(book: com.learningischange.tidbitstrivia.data.LiveRecapBook, ink: androidx.compose.ui.graphics.Color, soft: androidx.compose.ui.graphics.Color) {
    val tough = book.tough; val remember = book.toRemember
    if (tough.isEmpty() && remember.isEmpty()) return
    val context = androidx.compose.ui.platform.LocalContext.current
    val uriHandler = androidx.compose.ui.platform.LocalUriHandler.current
    Column(Modifier.fillMaxWidth().padding(top = 16.dp), horizontalAlignment = Alignment.Start) {
        if (tough.isNotEmpty()) {
            Text("✨ Tough ones you nailed", fontSize = 18.sp, fontWeight = FontWeight.Black, color = ink)
            tough.forEach { e ->
                Column(Modifier.fillMaxWidth().padding(top = 8.dp).background(MaterialTheme.colorScheme.surfaceVariant, androidx.compose.foundation.shape.RoundedCornerShape(12.dp)).padding(12.dp)) {
                    Text(e.prompt, fontWeight = FontWeight.Bold, color = ink)
                    Text("You got it: ${e.answer ?: ""}", fontSize = 13.sp, color = soft)
                    TextButton(colors = linkButtonColors(), onClick = {
                        val send = android.content.Intent(android.content.Intent.ACTION_SEND).apply {
                            type = "text/plain"; putExtra(android.content.Intent.EXTRA_TEXT, com.learningischange.tidbitstrivia.data.LiveRecapBook.howDidYouKnowText(e))
                        }
                        runCatching { context.startActivity(android.content.Intent.createChooser(send, "How did you know that?")) }
                    }, contentPadding = androidx.compose.foundation.layout.PaddingValues(0.dp)) { Text("How did you know that? · Share", color = accentText(Pops.blue), fontWeight = FontWeight.Bold) }
                }
            }
        }
        if (remember.isNotEmpty()) {
            Spacer(Modifier.height(12.dp))
            Text("🧠 Tidbits to remember", fontSize = 18.sp, fontWeight = FontWeight.Black, color = ink)
            remember.forEach { e ->
                Column(Modifier.fillMaxWidth().padding(top = 8.dp).background(MaterialTheme.colorScheme.surfaceVariant, androidx.compose.foundation.shape.RoundedCornerShape(12.dp)).padding(12.dp)) {
                    Text(e.prompt, fontWeight = FontWeight.Bold, color = ink)
                    Text("Answer: ${e.answer ?: ""}", fontSize = 13.sp, color = soft)
                    if (!e.story.isNullOrBlank()) Text(e.story, fontSize = 13.sp, color = ink.copy(alpha = 0.8f), modifier = Modifier.padding(top = 4.dp))
                    if (!e.sourceTitle.isNullOrBlank()) {
                        val link = com.learningischange.tidbitstrivia.data.webLink(e.sourceUrl)
                        Text(if (link != null) "Learn more on Wikipedia · ${e.sourceTitle} ↗" else "From Wikipedia · ${e.sourceTitle}",
                            fontSize = 13.sp, fontWeight = FontWeight.Bold, color = if (link != null) Pops.blue else soft,
                            modifier = Modifier.padding(top = 4.dp).then(if (link != null) Modifier.clickable { runCatching { uriHandler.openUri(link) } } else Modifier))
                    }
                }
            }
        }
    }
}
