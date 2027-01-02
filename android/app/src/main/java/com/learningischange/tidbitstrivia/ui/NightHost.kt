package com.learningischange.tidbitstrivia.ui

import android.graphics.Bitmap
import com.learningischange.tidbitstrivia.ui.theme.*
import android.graphics.Color as AColor
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material3.Icon
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import com.learningischange.tidbitstrivia.data.ScreenshotHooks
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.painter.BitmapPainter
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import com.learningischange.tidbitstrivia.data.Category
import com.learningischange.tidbitstrivia.data.Night
import com.learningischange.tidbitstrivia.data.Question
import com.learningischange.tidbitstrivia.data.Store
import com.learningischange.tidbitstrivia.data.buildNightQuestions
import com.learningischange.tidbitstrivia.data.TypeMatch
import com.learningischange.tidbitstrivia.net.FirebaseNet
import com.learningischange.tidbitstrivia.ui.theme.Pops
import kotlinx.coroutines.launch

/**
 * Host a casual **Trivia Night** from Android — on the SAME Firebase RTDB backend
 * as Tidbits Live (owner architecture). Build the night, show a join code + a
 * scannable QR, then run it: Reveal → Next while phones/web/other apps join (the
 * unified live player) and auto-score. Twin of iOS NightHostView + the web host.
 */
@Composable
fun NightHostScreen(rounds: List<Pair<String, Int>>, category: Category, store: Store, onDone: () -> Unit) {
    var code by remember { mutableStateOf("") }
    var questions by remember { mutableStateOf<List<Question>>(emptyList()) }
    var index by remember { mutableStateOf(0) }
    var revealed by remember { mutableStateOf(false) }
    var locked by remember { mutableStateOf(false) }
    var stage by remember { mutableStateOf("lobby") }
    var teams by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var scores by remember { mutableStateOf<Map<String, Int>>(emptyMap()) }
    var answers by remember { mutableStateOf<Map<String, FirebaseNet.LiveAnswer>>(emptyMap()) }
    var hostPlays by remember { mutableStateOf(false) }
    var hostName by remember { mutableStateOf("Host") }
    var speedBonus by remember { mutableStateOf(false) }
    var hostChoice by remember { mutableStateOf<Int?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var attempt by remember { mutableStateOf(0) }
    var confirmEnd by remember { mutableStateOf(false) }
    var ansUnsub by remember { mutableStateOf<(() -> Unit)?>(null) }
    // Per-question shuffles, fixed once so publish + reveal agree (ordering/matching).
    var shuffledOrder by remember { mutableStateOf<List<String>>(emptyList()) }
    var shuffledValues by remember { mutableStateOf<List<String>>(emptyList()) }
    val scope = rememberCoroutineScope()

    fun qid(): String = questions.getOrNull(index)?.let { "r${it.roundIndex ?: 0}q$index" } ?: "end"

    fun prepareQuestion() {
        val q = questions.getOrNull(index)
        shuffledOrder = q?.ordering?.shuffled() ?: emptyList()
        shuffledValues = q?.matching?.values?.shuffled() ?: emptyList()
    }

    fun pubMap(): Map<String, Any?> {
        val q = questions.getOrNull(index) ?: return mapOf(
            "round" to 0, "roundTitle" to "", "qid" to "end", "qNum" to 0, "qTotal" to 0,
            "phase" to "ended", "prompt" to "", "options" to emptyList<String>(), "format" to "")
        val ri = q.roundIndex ?: 0
        val inRound = questions.filter { (it.roundIndex ?: 0) == ri }
        val kind = rounds.getOrNull(ri)?.first ?: ""
        val mcq = liveIsMCQ(q)
        val m = mutableMapOf<String, Any?>(
            "round" to ri + 1, "roundTitle" to (Night.roundTitle[kind] ?: kind),
            "qid" to "r${ri}q$index", "qNum" to inRound.indexOf(q) + 1, "qTotal" to inRound.size,
            "phase" to if (revealed) "reveal" else "question",
            "prompt" to q.prompt, "format" to kind)
        if (mcq) { m["options"] = q.options; if (revealed) m["answerIndex"] = q.correctIndex }
        q.imageUrl?.let { m["imageURL"] = it }
        q.closest?.let { m["numeric"] = mapOf("min" to it.min, "max" to it.max, "step" to it.step, "unit" to it.unit) }
        if (q.ordering != null) m["orderItems"] = shuffledOrder
        q.matching?.let { m["matchKeys"] = it.keys; m["matchValues"] = shuffledValues }
        q.enumerate?.let { m["enumTarget"] = it.total }
        if (locked && !revealed) m["locked"] = true
        m["difficulty"] = q.difficulty
        m["now"] = System.currentTimeMillis()   // tick 33: the host's clock
        if (revealed) {   // the learning payoff: the story and its Wikipedia source, reveal only
            if (q.explanation.isNotBlank()) m["story"] = q.explanation.trim()
            if (q.sourceTitle.isNotBlank()) m["source"] = mapOf("title" to q.sourceTitle.trim(), "url" to q.sourceUrl.ifBlank { null })
            m["answer"] = liveAnswerLine(q)   // the answer as a line, every format — for the wrap
        }
        return m
    }
    fun watchAnswers() {
        ansUnsub?.invoke(); answers = emptyMap()
        ansUnsub = FirebaseNet.liveOnAnswers(code, qid()) { answers = it }
    }

    DisposableEffect(attempt) {
        error = null
        val unsubs = mutableListOf<() -> Unit>()
        val job = scope.launch {
            try {
                questions = buildNightQuestions(rounds, category.id, emptySet())
                // The screen-picture copy has no server: its lobby opens on a made-up code.
                if (com.learningischange.tidbitstrivia.BuildConfig.BUILD_TYPE == "shots") { code = "QKMT"; return@launch }
                // Offline, a database write never returns, so give the room a deadline.
                code = kotlinx.coroutines.withTimeout(15_000) {
                    FirebaseNet.liveHostOpen("Trivia Night", forceCode = ScreenshotHooks.forcedLiveCode)
                }
                unsubs += FirebaseNet.liveOnTeams(code) { teams = it }
                unsubs += FirebaseNet.liveOnScores(code) { scores = it }
            } catch (e: Exception) { error = "Couldn't open a room. Check your connection." }
        }
        onDispose {
            job.cancel(); unsubs.forEach { it() }; ansUnsub?.invoke()
            if (code.isNotEmpty()) FirebaseNet.liveClose(code)
        }
    }

    fun start() = scope.launch {
        if (questions.isEmpty() || code.isEmpty()) return@launch
        if (hostPlays) FirebaseNet.liveHostJoinAsTeam(code, hostName.ifBlank { "Host" })
        index = 0; revealed = false; locked = false; hostChoice = null; stage = "playing"
        prepareQuestion()
        FirebaseNet.liveSetState(code, "live")
        FirebaseNet.livePublish(code, pubMap()); watchAnswers()
    }
    fun reveal() = scope.launch {
        if (revealed) return@launch
        revealed = true
        FirebaseNet.livePublish(code, pubMap())
        val q = questions.getOrNull(index) ?: return@launch
        val base = answers.mapValues { liveScore(q, it.value, shuffledOrder, shuffledValues, 1) }
        val bonus = HashMap<String, Int>()
        if (speedBonus) {
            answers.filter { base[it.key]!! > 0 }.entries.sortedBy { it.value.rankedAt }
                .forEachIndexed { rank, e -> if (rank < 3) bonus[e.key] = 3 - rank }
        }
        base.forEach { (uid, pts) ->
            val total = pts + (bonus[uid] ?: 0)
            if (total > 0) FirebaseNet.liveSetScore(code, uid, (scores[uid] ?: 0) + total)
        }
    }
    fun lock() = scope.launch {
        if (revealed || locked) return@launch
        locked = true
        FirebaseNet.livePublish(code, pubMap())
    }
    fun next() = scope.launch {
        if (!revealed) return@launch
        revealed = false; locked = false; hostChoice = null; index++
        if (questions.getOrNull(index) == null) {
            stage = "ended"; FirebaseNet.liveSetState(code, "ended"); FirebaseNet.livePublish(code, pubMap())
        } else { prepareQuestion(); FirebaseNet.livePublish(code, pubMap()); watchAnswers() }
    }
    fun hostAnswer(i: Int) = scope.launch {
        if (!hostPlays || revealed || hostChoice != null) return@launch
        hostChoice = i; FirebaseNet.liveHostAnswer(code, qid(), i)
    }

    val standings = teams.map { (uid, name) -> Triple(uid, name, scores[uid] ?: 0) }
        .sortedWith(compareByDescending<Triple<String, String, Int>> { it.third }.thenBy { it.second })
    val ink = MaterialTheme.colorScheme.onSurface
    val soft = ink.copy(alpha = 0.6f)

    // Leaving closes the room for everyone, so ask once anyone is in it or a question is up.
    BackHandler(enabled = stage == "playing" || (stage == "lobby" && teams.isNotEmpty())) { confirmEnd = true }
    if (confirmEnd) ConfirmDialog(
        title = "End the night?", message = "This ends the night for everyone.",
        keep = "Keep playing", confirm = "End the night",
        onKeep = { confirmEnd = false }, onConfirm = { confirmEnd = false; onDone() },
    )

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).readable().screenPadding(20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        when (stage) {
            "ended" -> {
                val topScore = standings.maxOfOrNull { it.third }
                val won = standings.filter { it.third == topScore }.map { it.second }
                Text(
                    when {
                        won.isEmpty() -> "That's a night!"
                        won.size == 1 -> "${won.first()} wins!"
                        won.size == standings.size -> "It's a tie!"
                        else -> "Tie \u2014 ${won.joinToString(" & ")}"
                    },
                    fontSize = 28.sp, fontWeight = FontWeight.Black, color = ink
                )
                StandingsList(standings, ink)
                Button(onClick = { onDone() }, colors = ButtonDefaults.buttonColors(containerColor = Pops.coral, contentColor = onAccent(Pops.coral))) { Text("Done") }
            }
            "lobby" -> {
                Text("Trivia Night", fontSize = 28.sp, fontWeight = FontWeight.Black, color = ink)
                if (code.isEmpty()) error?.let { Text(it, color = accentText(Pops.coral), fontWeight = FontWeight.Bold) }
                // Code, address and QR appear only once the room is really open.
                if (code.isNotEmpty()) Column(Modifier.fillMaxWidth().border(2.dp, ink.copy(alpha = 0.12f), RoundedCornerShape(16.dp)).padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("SCAN TO JOIN", color = soft, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                    Spacer(Modifier.height(10.dp))
                    Image(BitmapPainter(qrBitmap("https://tidbitstrivia.com/live/$code")), contentDescription = "Join QR",
                        modifier = Modifier.size(220.dp).background(Color.White).padding(8.dp))
                    Spacer(Modifier.height(10.dp))
                    Text(code, fontSize = 36.sp, fontWeight = FontWeight.Black, fontFamily = FontFamily.Monospace, color = ink)
                    Text("tidbitstrivia.com/live", color = soft, fontSize = 13.sp)
                }
                Text("${teams.size} in the room", color = soft, fontWeight = FontWeight.Bold)
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("I'll play too", fontWeight = FontWeight.Bold, color = ink)
                        Text("Answer on this device and join the standings.", color = soft, fontSize = 13.sp)
                    }
                    Switch(checked = hostPlays, onCheckedChange = { hostPlays = it })
                }
                if (hostPlays) OutlinedTextField(value = hostName, onValueChange = { hostName = it }, label = { Text("Your name") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Speed bonus", fontWeight = FontWeight.Bold, color = ink)
                        Text("Fastest correct answers earn +3 / +2 / +1.", color = soft, fontSize = 13.sp)
                    }
                    Switch(checked = speedBonus, onCheckedChange = { speedBonus = it })
                }
                // tidbits_night_autostart — begin without the press. Keyed on `code`
                // so it fires once the room actually exists; starting before that
                // publishes into a room nobody can join.
                ScreenshotHooks.nightAutostart?.let { wait ->
                    LaunchedEffect(code) {
                        if (code.isNotEmpty()) {
                            kotlinx.coroutines.delay(wait * 1000L)
                            start()
                        }
                    }
                }
                val failed = code.isEmpty() && error != null
                Button(onClick = { if (failed) attempt++ else start() }, enabled = code.isNotEmpty() || failed, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Pops.coral, contentColor = onAccent(Pops.coral))) {
                    Text(if (code.isNotEmpty()) "Start the Night" else if (failed) "Try again" else "Opening room…", fontWeight = FontWeight.Bold)
                }
                Text("Players scan or open Tidbits → Join a game. You run the questions.", color = soft, fontSize = 13.sp)
            }
            else -> {
                val q = questions.getOrNull(index)
                if (q != null) {
                    val ri = q.roundIndex ?: 0
                    val inRound = questions.filter { (it.roundIndex ?: 0) == ri }
                    Text("ROUND ${ri + 1}/${rounds.size} · ${Night.roundTitle[rounds.getOrNull(ri)?.first ?: ""] ?: ""} — Q${inRound.indexOf(q) + 1}/${inRound.size} · ${answers.size} answered",
                        color = soft, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                    q.imageUrl?.let { url ->
                        AsyncImage(model = url, contentDescription = null, modifier = Modifier.fillMaxWidth().height(200.dp))
                    }
                    Text(q.prompt, fontSize = 22.sp, fontWeight = FontWeight.Black, color = ink)
                    if (liveIsMCQ(q)) {
                        q.options.forEachIndexed { i, opt ->
                            val chosen = hostChoice == i
                            val correct = revealed && i == q.correctIndex
                            val wrong = revealed && chosen && !correct
                            val bg = when { correct -> Pops.mint; wrong -> WrongTint; chosen -> Pops.blue.copy(alpha = 0.18f); else -> MaterialTheme.colorScheme.surface }
                            Row(Modifier.fillMaxWidth().background(bg, RoundedCornerShape(14.dp))
                                .border(2.dp, ink.copy(alpha = 0.12f), RoundedCornerShape(14.dp))
                                .clickable(enabled = hostPlays && !revealed && hostChoice == null) { hostAnswer(i) }
                                .padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                                Box(Modifier.sizeIn(minWidth = 26.dp, minHeight = 26.dp).background(ink, RoundedCornerShape(7.dp)).padding(horizontal = 4.dp),
                                    contentAlignment = Alignment.Center) {
                                    Text("${i + 1}", color = MaterialTheme.colorScheme.surface, fontWeight = FontWeight.Black)
                                }
                                Spacer(Modifier.width(12.dp))
                                Text(opt, color = if (correct) InkFixed else ink, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                                if (correct || wrong) Icon(if (correct) Icons.Filled.CheckCircle else Icons.Filled.Cancel,
                                    contentDescription = if (correct) "Correct answer" else "Chosen, wrong", tint = InkFixed)
                            }
                        }
                    } else {
                        Text("Players answer on their devices. Reveal when everyone's in.", color = soft)
                        if (revealed) {
                            Text("Answer: ${liveAnswerLine(q)}", color = ink, fontWeight = FontWeight.Bold,
                                modifier = Modifier.fillMaxWidth().background(Pops.mint, RoundedCornerShape(12.dp)).padding(12.dp))
                        }
                    }
                    if (!revealed && locked) Text("Answers locked — pencils down!", color = accentText(Pops.coral), fontWeight = FontWeight.Bold)
                    if (!revealed) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        if (!locked) OutlinedButton(onClick = { lock() }, modifier = Modifier.weight(1f)) { Text("Lock", fontWeight = FontWeight.Bold) }
                        Button(onClick = { reveal() }, modifier = Modifier.weight(1f), colors = ButtonDefaults.buttonColors(containerColor = Pops.blue, contentColor = onAccent(Pops.blue))) { Text("Reveal", fontWeight = FontWeight.Bold) }
                    }
                    else Button(onClick = { next() }, modifier = Modifier.fillMaxWidth(), colors = ButtonDefaults.buttonColors(containerColor = Pops.coral, contentColor = onAccent(Pops.coral))) { Text("Next", fontWeight = FontWeight.Bold) }
                }
                StandingsList(standings, ink)
            }
        }
    }
}

@Composable
private fun StandingsList(standings: List<Triple<String, String, Int>>, ink: Color) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text("STANDINGS", color = ink.copy(alpha = 0.6f), fontWeight = FontWeight.Bold, fontSize = 13.sp)
        if (standings.isEmpty()) Text("Players appear here as they join.", color = ink.copy(alpha = 0.6f))
        standings.forEachIndexed { i, t ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text("${if (i == 0) "👑 " else ""}${t.second}", color = ink, fontWeight = FontWeight.Bold)
                Text("${t.third}", color = ink, fontWeight = FontWeight.Black)
            }
        }
    }
}

private fun qrBitmap(text: String, size: Int = 480): ImageBitmap {
    val matrix = QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, size, size)
    val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
    for (x in 0 until size) for (y in 0 until size) bmp.setPixel(x, y, if (matrix.get(x, y)) AColor.BLACK else AColor.WHITE)
    return bmp.asImageBitmap()
}

// ---- Host-side type helpers (mirror LiveNightHost.swift) --------------------

fun liveIsMCQ(q: Question): Boolean =
    q.closest == null && q.ordering == null && q.matching == null && q.accepted == null && q.enumerate == null

fun liveAnswerLine(q: Question): String = when {
    q.closest != null -> q.closest.formattedAnswer
    q.accepted != null -> q.accepted.firstOrNull() ?: q.answerText
    q.ordering != null -> q.ordering.joinToString(" → ")
    q.matching != null -> q.matching.keys.zip(q.matching.values).joinToString(", ") { (k, v) -> "$k = $v" }
    q.enumerate != null -> q.enumerate.displayNames.joinToString(", ")
    else -> q.answerText
}

/** Points for one submission, by question type (mirrors LiveNightHost.score). */
fun liveScore(q: Question, a: FirebaseNet.LiveAnswer, shuffledOrder: List<String>, shuffledValues: List<String>, mcqPoints: Int): Int {
    q.closest?.let { c -> return a.number?.let { c.points(it) } ?: 0 }
    q.ordering?.let { correct ->
        val order = a.order ?: return 0
        val seq = order.mapNotNull { shuffledOrder.getOrNull(it) }
        return seq.zip(correct).count { it.first == it.second }
    }
    q.matching?.let { m ->
        val pairs = a.pairs ?: return 0
        var pts = 0
        m.keys.forEachIndexed { i, _ ->
            val vi = pairs.getOrNull(i)
            if (vi != null && shuffledValues.getOrNull(vi) == m.values.getOrNull(i)) pts++
        }
        return pts
    }
    q.accepted?.let { acc -> return if (a.text != null && TypeMatch.matches(a.text, acc)) mcqPoints else 0 }
    q.enumerate?.let { e ->
        val list = a.list ?: return 0
        val filled = mutableSetOf<Int>()
        for (name in list) for ((gi, group) in e.groups.withIndex()) if (gi !in filled && TypeMatch.matches(name, group)) { filled.add(gi); break }
        return filled.size
    }
    return if (a.choice == q.correctIndex) mcqPoints else 0
}
