package com.learningischange.tidbitstrivia.shots

import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.getValue
import com.learningischange.tidbitstrivia.data.Corpus
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.currentComposer
import androidx.compose.runtime.reflect.asComposableMethod
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import com.learningischange.tidbitstrivia.data.Category
import com.learningischange.tidbitstrivia.data.ClosestSpec
import com.learningischange.tidbitstrivia.data.Difficulty
import com.learningischange.tidbitstrivia.data.Entitlement
import com.learningischange.tidbitstrivia.data.EnumSpec
import com.learningischange.tidbitstrivia.data.ExpeditionCertificate
import com.learningischange.tidbitstrivia.data.Expeditions
import com.learningischange.tidbitstrivia.data.MatchSpec
import com.learningischange.tidbitstrivia.data.Mode
import com.learningischange.tidbitstrivia.data.Question
import com.learningischange.tidbitstrivia.data.Store
import com.learningischange.tidbitstrivia.ui.GamePhase
import com.learningischange.tidbitstrivia.ui.GameState
import com.learningischange.tidbitstrivia.ui.MultiplayerSheet
import com.learningischange.tidbitstrivia.ui.PlayingScreen
import com.learningischange.tidbitstrivia.ui.SharedItemScreen
import com.learningischange.tidbitstrivia.ui.VersusScreen
import com.learningischange.tidbitstrivia.ui.theme.AppTheme
import kotlinx.coroutines.delay

/**
 * The screens no launch extra can reach, each drawn with invented data, for the screen pictures
 * (tools/shots.json, `app.android.gallery`). Only the `shots` build holds it. `APP_SHOW` names the screen.
 *
 * Most of them are private to AppRoot.kt, and are called by name: the app a person installs is not changed
 * for a picture. A renamed composable stops this screen, so its picture is refused, never wrong.
 */
class GalleryActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val show = intent.getStringExtra("APP_SHOW").orEmpty()
        val store = Store(applicationContext)
        store.setOnboarded(true)
        Entitlement.setDebugForceClub(true)
        setContent {
            AppTheme(darkTheme = false, dynamicColor = false) {
                Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
                    Surface(Modifier.safeDrawingPadding(), color = MaterialTheme.colorScheme.background) { Show(show, store) }
                }
            }
        }
    }
}

private typealias Questions = List<Question>

private val answers = listOf(
    Store.AnswerDetail("g1", "Which planet has the shortest day?", "science", true, "Jupiter"),
    Store.AnswerDetail("g2", "Which river runs through Cairo?", "science", false, "The Nile"),
    Store.AnswerDetail("g3", "Which metal is liquid at room temperature?", "science", true, "Mercury"),
)

private fun record(score: Int, day: String) =
    Store.Rec(Mode.CLASSIC.name, "science", score, 2, 3, 2, day, 1_780_000_000_000L, answers)

private val records = listOf(record(1480, "2026-06-16"), record(1210, "2026-06-15"), record(960, "2026-06-14"))

private fun question(id: String, prompt: String) =
    Question(id, prompt, listOf("Jupiter", "Saturn", "Mars", "Venus"), 0, "science", 2, "Jupiter turns once in under ten hours.", "Jupiter", "")

private val quiz = listOf(question("q1", "Which planet has the shortest day?"), question("q2", "Which planet is largest?"))

private fun shaped(prompt: String) = Question("s1", prompt, emptyList(), 0, "science", 2, "", "Sample", "")

/** The game screens and the panel of each question shape: one invented round each. */
private val rounds = mapOf(
    "PlayingScreen" to (Mode.CLASSIC to quiz),
    "ResultsScreen" to (Mode.CLASSIC to quiz),
    "MatchingPanel" to (Mode.MATCHING to listOf(shaped("Match each planet to its place from the Sun").copy(
        matching = MatchSpec(listOf("Mercury", "Venus", "Earth"), listOf("First", "Second", "Third"))))),
    "OrderingPanel" to (Mode.ORDERING to listOf(shaped("Put these inventions in order").copy(
        ordering = listOf("Printing press", "Steam engine", "Telephone")))),
    "ClosestPanel" to (Mode.CLOSEST_CALL to listOf(shaped("How many minutes does sunlight take to reach Earth?").copy(
        closest = ClosestSpec(8.0, 0.0, 30.0, 1.0, 5.0, "minutes")))),
    "EnumeratePanel" to (Mode.ENUMERATE to listOf(shaped("Name the planets of the solar system").copy(
        enumerate = EnumSpec(listOf(listOf("Mercury"), listOf("Venus"), listOf("Earth"), listOf("Mars")))))),
)

@Composable
private fun sampleRound(store: Store, mode: Mode, questions: Questions, finish: Boolean = false) {
    val game = remember { GameState(mode, Category.byId("science"), store, questions, null) }
    LaunchedEffect(Unit) {
        game.start()
        while (finish && game.phase != GamePhase.FINISHED) {
            delay(100)
            if (game.phase == GamePhase.PLAYING) game.submit(game.current?.correctIndex)
            else if (game.phase == GamePhase.REVEAL) game.advance()
        }
    }
    if (game.phase == GamePhase.FINISHED) byName("ResultsScreen", game, none, none, null)
    else PlayingScreen(game)
}

private val none: () -> Unit = {}
private val open: (Any?) -> Unit = {}
private val two: (Any?, Any?) -> Unit = { _, _ -> }

/** Draw one of AppRoot.kt's private composables, with every argument in its order. */
@Composable
private fun byName(name: String, vararg args: Any?) {
    val method = remember(name) {
        Class.forName("com.learningischange.tidbitstrivia.ui.AppRootKt").declaredMethods.first { it.name == name }
            .apply { isAccessible = true }.asComposableMethod() ?: error("$name is not a composable")
    }
    method.invoke(currentComposer, null, *args)
}

@Composable
private fun Show(show: String, store: Store) {
    val context = androidx.compose.ui.platform.LocalContext.current
    LaunchedEffect(Unit) { if (!Difficulty.loaded) runCatching { Difficulty.load(context) } }
    val expedition = Expeditions.all.first()
    when (show) {
        "AllGamesDialog" -> byName("AllGamesDialog", records, open, none)
        "BestAttemptsDialog" -> byName("BestAttemptsDialog", Mode.CLASSIC, records, open, none)
        "DomainDrillDialog" -> byName("DomainDrillDialog", "science", records, none)
        "RecapDialog" -> byName("RecapDialog", records.first(), none)
        "StoryDetailSheet" -> byName("StoryDetailSheet", 
            store,
            Store.SeenStory("g1", "Which planet has the shortest day?", "Jupiter", "Jupiter turns once in under ten hours.",
                "science", "", 0, 1_780_000_000_000L, 1_780_000_000_000L, true, false),
            none, none, open,
        )
        "CustomizeSheet" -> byName("CustomizeSheet", store, Mode.CLASSIC to Category.byId("mixed"), none, two)
        "DailyArchiveSheet" -> byName("DailyArchiveSheet", store, none, open)
        "NightEntrySheet" -> byName("NightEntrySheet", none, none, none)
        "MultiplayerSheet" -> MultiplayerSheet(store, onDismiss = {}, onPickBot = {}, onQuickMatch = {})
        "NightJoinScreen" -> byName("NightJoinScreen", "", "", two, none, open, two)
        "VersusScreen" -> {
            // The app loads the questions at launch; opened alone, the match has to.
            var ready by remember { mutableStateOf(Corpus.loaded) }
            LaunchedEffect(Unit) { if (!Corpus.loaded) runCatching { Corpus.load(context) }; ready = true }
            if (ready) VersusScreen("regular", store, onDone = {})
        }
        "ExpeditionMapScreen" -> byName("ExpeditionMapScreen", store, expedition.id, none, none, two)
        "ExpeditionStageResultScreen" -> byName("ExpeditionStageResultScreen", 
            expedition, expedition.stages.first(), 8,
            true to ExpeditionCertificate(expedition.id, "history", expedition.title, 1_780_000_000_000L, 42, 5),
            none, none,
        )
        "SharedItemScreen" -> SharedItemScreen("chron:P571:102765173615", onBack = {}, onPlay = {})
    }
    rounds[show]?.let { (mode, questions) -> sampleRound(store, mode, questions, finish = show == "ResultsScreen") }
}
