package com.learningischange.tidbitstrivia.ui

// Wave E: the cross-venue / season leaderboard — reads the static JSON the hourly cron commits
// to tidbitstrivia.com/data/leaderboard (free/cacheable), never RTDB.

import androidx.compose.foundation.layout.Box
import com.learningischange.tidbitstrivia.ui.theme.*
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.material3.TextButton
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import kotlinx.coroutines.launch
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.learningischange.tidbitstrivia.data.PlayerIdentity
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

private const val LB_BASE = "https://tidbitstrivia.com/data/leaderboard"

private data class LbRow(val name: String, val score: Int, val uid: String)
private data class FR(val uid: String?, val name: String, val score: Int?, val me: Boolean)   // L5: a friend-board row

private suspend fun fetchText(url: String): String? =
    withContext(Dispatchers.IO) { runCatching { java.net.URL(url).readText() }.getOrNull() }

private fun parseRows(s: String?): List<LbRow> {
    val arr = runCatching { JSONArray(s ?: "[]") }.getOrNull() ?: return emptyList()
    return (0 until arr.length()).map { val o = arr.getJSONObject(it); LbRow(o.optString("name", "Player"), o.optInt("score"), o.optString("uid", "")) }
}

// L3 seasons: friendly name + the fresh-start countdown (calendar quarters, matching Core/JS).
private fun currentSeasonName(): String {
    val cal = java.util.Calendar.getInstance()
    return "Q${cal.get(java.util.Calendar.MONTH) / 3 + 1} ${cal.get(java.util.Calendar.YEAR)}"
}
private fun seasonResetDays(): Int {
    val now = java.util.Calendar.getInstance()
    val q = now.get(java.util.Calendar.MONTH) / 3 + 1
    val next = java.util.Calendar.getInstance().apply {
        clear(); set(now.get(java.util.Calendar.YEAR), q * 3, 1)
    }
    return maxOf(0, Math.ceil((next.timeInMillis - now.timeInMillis) / 86_400_000.0).toInt())
}

@Composable
fun LeaderboardScreen(onBack: () -> Unit) {
    var overall by remember { mutableStateOf<List<LbRow>>(emptyList()) }
    var venues by remember { mutableStateOf<List<Pair<String, List<LbRow>>>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var myUid by remember { mutableStateOf("") }
    val challenged = remember { mutableStateListOf<String>() }   // L5: friends I've challenged this view
    val scope = rememberCoroutineScope()
    val ink = MaterialTheme.colorScheme.onSurface
    val soft = ink.copy(alpha = 0.6f)

    LaunchedEffect(Unit) {
        myUid = com.learningischange.tidbitstrivia.net.FirebaseNet.uid() ?: ""   // Wave E: defendable titles
        com.learningischange.tidbitstrivia.data.PlayerIdentity.loadFriends()   // L5 social graph
        val idx = runCatching { JSONObject(fetchText("$LB_BASE/index.json") ?: "{}") }.getOrNull() ?: JSONObject()
        val season = idx.keys().asSequence().toList().sorted().lastOrNull()
        if (season != null) {
            overall = parseRows(fetchText("$LB_BASE/$season/_overall.json"))
            val arr = idx.optJSONArray(season)
            val vs = mutableListOf<Pair<String, List<LbRow>>>()
            if (arr != null) for (i in 0 until arr.length()) {
                val venue = arr.getString(i)
                val rows = parseRows(fetchText("$LB_BASE/$season/$venue.json"))
                if (rows.isNotEmpty()) vs.add(venue to rows)
            }
            venues = vs
        }
        loading = false
    }

    Column(Modifier.fillMaxSize().readable().screenPadding(20.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = headerGap()) {
            IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back") }
            Text("Leaderboard", fontSize = 28.sp, fontWeight = FontWeight.Black, color = ink)
        }
        when {
            loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
            overall.isEmpty() && venues.isEmpty() ->
                Text("No standings yet. Play a live Tidbits night while signed in and you'll climb the board here — it refreshes hourly.",
                    color = soft, modifier = Modifier.padding(top = 24.dp))
            else -> LazyColumn(Modifier.fillMaxSize()) {
                item {   // L3 seasons: the fresh-start banner
                    Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(currentSeasonName(), fontWeight = FontWeight.Black, color = ink, modifier = Modifier.weight(1f))
                        Text(seasonResetDays().let { "Resets in $it ${if (it == 1) "day" else "days"}" }, fontSize = 13.sp, color = soft)
                    }
                }
                val friends = PlayerIdentity.friends   // L5 social graph: your people, ranked by public standing
                if (friends.isNotEmpty()) {
                    val byUid = overall.associate { it.uid to it.score }
                    val meRow = overall.firstOrNull { it.uid == myUid }
                    val fr = (friends.map { FR(it.uid, it.name, byUid[it.uid], false) } +
                              (meRow?.let { listOf(FR(null, "${it.name} (you)", it.score, true)) } ?: emptyList()))
                        .sortedByDescending { it.score ?: -1 }
                    item { SectionHeader("Friends", ink) }
                    itemsIndexed(fr) { i, f ->
                        Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text("${i + 1}", fontWeight = FontWeight.Black, color = soft, modifier = Modifier.widthIn(min = 30.dp))
                            Text(f.name, fontWeight = FontWeight.SemiBold, color = ink, modifier = Modifier.weight(1f))
                            if (f.uid != null && !f.me) {
                                if (challenged.contains(f.uid)) Text("Sent", fontSize = 12.sp, color = soft, modifier = Modifier.padding(end = 8.dp))
                                else TextButton(colors = linkButtonColors(), onClick = {
                                    val uid = f.uid; val name = f.name
                                    scope.launch {
                                        val qs = buildDuelSet()
                                        if (qs.size >= 3 && com.learningischange.tidbitstrivia.data.Duels.challenge(uid, name, qs) != null) challenged.add(uid)
                                    }
                                }) { Text("Duel", fontSize = 12.sp, color = MaterialTheme.colorScheme.primary) }
                            }
                            Text(f.score?.toString() ?: "—", fontWeight = FontWeight.Black, color = if (f.score == null) soft else ink)
                        }
                    }
                }
                if (overall.isNotEmpty()) {
                    item { SectionHeader("This season · Overall", ink) }
                    itemsIndexed(overall) { i, r -> LbRowView(i, r, myUid, ink, soft) }
                }
                venues.forEach { (venue, rows) ->
                    item { SectionHeader(venue, ink) }
                    itemsIndexed(rows) { i, r -> LbRowView(i, r, myUid, ink, soft) }
                }
            }
        }
    }
}

@Composable
private fun SectionHeader(text: String, ink: Color) {
    Text(text, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = ink,
        modifier = Modifier.padding(top = 18.dp, bottom = 6.dp))
}

@Composable
private fun LbRowView(i: Int, r: LbRow, myUid: String, ink: Color, soft: Color) {
    val mine = r.uid.isNotEmpty() && r.uid == myUid   // Wave E: defendable titles
    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text("${i + 1}", fontWeight = FontWeight.Black, color = if (i == 0) ink else soft, modifier = Modifier.widthIn(min = 30.dp))
        Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
            Text(r.name, fontWeight = FontWeight.SemiBold, color = ink)
            if (mine) Text(" YOU", fontWeight = FontWeight.Black, color = MaterialTheme.colorScheme.primary, fontSize = 12.sp)
            if (i == 0) Text(" CHAMPION", fontWeight = FontWeight.Black, color = MaterialTheme.colorScheme.tertiary, fontSize = 12.sp)
        }
        Text("${r.score}", fontWeight = FontWeight.Black, color = ink)
    }
}
