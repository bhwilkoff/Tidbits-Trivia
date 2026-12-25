package com.learningischange.tidbitstrivia.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.learningischange.tidbitstrivia.data.*
import kotlin.math.max

enum class GamePhase { LOADING, ROUND_INTRO, PLAYING, REVEAL, FINISHED, ERROR }
enum class AnswerVisual { IDLE, CORRECT, WRONG, DIM }

data class Answered(val q: Question, val chosen: Int?, val correct: Boolean, val taken: Double)

/**
 * The Android game loop — a Compose state holder mirroring the Apple
 * GameEngine. Same scoring, streak, clock, and reveal flow; the UI just
 * observes the snapshot state.
 */
class GameState(
    val mode: Mode,
    val category: Category,
    private val store: Store,
    private var custom: List<Question>?,
    val label: String?,
    private val nightRounds: List<Pair<String, Int>>? = null,
    // Networked Trivia Night (Decision 033): answers don't auto-reveal — they lock
    // and wait for the host, who calls releaseReveal()/goToQuestion() for everyone.
    val hostPaced: Boolean = false,
    /** Archive plays of a past Daily pass their day key (R-DAILY-1). */
    private val dailyDay: String? = null,
    /** Custom Mix: the modes behind a multi-select Customize launch. */
    private val mixModes: List<Mode>? = null,
    /** Weak-Spot Arena (Club): per-question "why you're seeing this" reason, keyed
     *  by question id. Empty outside [Mode.WEAK_SPOT]. */
    initialWeakSpotReasons: Map<String, String> = emptyMap(),
    /** Settings > Relaxed timer (Decision 065), already resolved by the caller: true only for
     *  solo play (never the Daily, a duel, a CPU or online match). The clock doubles; the
     *  speed bonus is still measured against [standardBudget], so it never adds points. */
    private val relaxed: Boolean = false,
) {
    var weakSpotReasons: Map<String, String> = initialWeakSpotReasons
        private set

    /** Weak-Spot Arena's "Play Again": rebuild fresh from the CURRENT miss store
     *  (misses just changed this round) rather than replay the exact same stale
     *  set — mirror of iOS/web's rebuild-on-replay. */
    fun rebuildWeakSpot(round: WeakSpotRound) {
        custom = round.questions
        weakSpotReasons = round.reasons
    }

    /** Count of this round's TRUE-miss questions (not category-fill) answered
     *  correctly — the Weak-Spot payoff (docs/CLUB-FEATURES-BUILD.md "Feature 1").
     *  0 outside [Mode.WEAK_SPOT]. */
    val weakSpotGapsClosed: Int get() {
        if (mode != Mode.WEAK_SPOT) return 0
        val trueMissIds = weakSpotReasons.filterValues { it.startsWith("Missed") }.keys
        return answered.count { it.correct && trueMissIds.contains(it.q.id) }
    }

    /** Marathon only (Club — docs/CLUB-FEATURES-BUILD.md "Feature 3"): how many
     *  questions were already answered in EARLIER sessions of this same run — set
     *  once by the container right after resolving/creating the run, so the HUD shows
     *  the true position out of 200 (e.g. "84 / 200"), not this session's local
     *  (resumed-slice) index. 0 outside [Mode.MARATHON]. */
    var marathonOffset by mutableIntStateOf(0)

    /** Marathon's "Start a new Marathon": swap in a FRESH run's remaining questions
     *  (a brand-new custom set) rather than replay the just-finished one — mirror of
     *  [rebuildWeakSpot]. */
    fun rebuildMarathon(questions: List<Question>) { custom = questions }

    /** Expedition (Club) "Try Again": swap in a freshly-drawn stage question set — a
     *  stage is replayable on a miss, mirrors [rebuildWeakSpot]/[rebuildMarathon]. */
    fun rebuildExpeditionStage(questions: List<Question>) { custom = questions }
    /** Fired when this device locks an answer (networked night → report to host). */
    var onLocalAnswer: ((score: Int, correct: Boolean) -> Unit)? = null
    /** Host-paced: answered this question, holding until the host reveals. */
    var awaitingReveal by mutableStateOf(false)
    var phase by mutableStateOf(GamePhase.LOADING)
    var index by mutableIntStateOf(0)
    var score by mutableIntStateOf(0)
    var streak by mutableIntStateOf(0)
    var maxStreak by mutableIntStateOf(0)
    var remaining by mutableDoubleStateOf(0.0)
    var chosen by mutableStateOf<Int?>(null)
    var lastCorrect by mutableStateOf(false)
    val answered = mutableListOf<Answered>()

    // Stake: the remaining confidence-chip budget + the chip on this question (0 = unset).
    var stakeTiers by mutableStateOf<List<StakeTier>>(emptyList())
    var currentStake by mutableIntStateOf(0)
    val stakeLabel: String get() = stakeTiers.firstOrNull { it.value == currentStake }?.label ?: ""
    // F1 calibration: per-tier [hits, total] for this round.
    private val stakeOutcomes = mutableMapOf<Int, IntArray>()
    // Closest Call (M5): the live slider value + points the last guess earned.
    var currentGuess by mutableDoubleStateOf(0.0)
    var lastGuessPoints by mutableIntStateOf(0)
    // Ordering (Q4): the player's working arrangement + points earned.
    var currentOrder by mutableStateOf<List<String>>(emptyList())
    var lastOrderPoints by mutableIntStateOf(0)
    // Matching (Q5): shuffled values, per-key assignment, selected key, points.
    var matchValues by mutableStateOf<List<String>>(emptyList())
    var matchAssign by mutableStateOf<List<Int?>>(emptyList())
    var matchSelectedKey by mutableStateOf<Int?>(null)
    var lastMatchPoints by mutableIntStateOf(0)
    // Type-the-answer (Q6): the typed input.
    var typedText by mutableStateOf("")
    // Enumeration (Q8): named group indices, canonical names found, last-hit flag.
    var enumFilled by mutableStateOf<Set<Int>>(emptySet())
    var enumNamed by mutableStateOf<List<String>>(emptyList())
    var enumLastHit by mutableStateOf(false)

    // State, because a skipped question changes the list under the same index.
    var questions: List<Question> by mutableStateOf(emptyList()); private set
    // Reasons the clock is stopped: the quit dialog, a picture still loading.
    private val holds = mutableSetOf<String>()
    private var heldAt = 0L
    private val skipped = mutableSetOf<String>()
    // Fixed when first read, at start: a Daily that crosses midnight stays that day's.
    private val startedOn by lazy { dayKey() }
    private val runDay by lazy { startedOn.let { dailyDay ?: it } }
    private val archiveRun by lazy { runDay != startedOn }
    private var budget = 30.0
    private var standardBudget = 30.0
    private var qStart = 0L
    private var globalDeadline: Long? = null
    private var recorded = false

    val current: Question? get() = questions.getOrNull(index)

    fun hold(reason: String) {
        if (holds.isEmpty()) heldAt = now()
        holds.add(reason)
    }

    fun release(reason: String) {
        if (!holds.remove(reason) || holds.isNotEmpty()) return
        val held = now() - heldAt
        qStart += held
        globalDeadline = globalDeadline?.plus(held)
    }

    /** A question that can't be shown leaves the round; it is not counted wrong. */
    fun skipQuestion() {
        if (phase != GamePhase.PLAYING) return
        val q = current ?: return
        if (currentStake != 0) {
            stakeTiers = stakeTiers.map { it.copy() }.also { t -> t.firstOrNull { it.value == currentStake }?.let { it.remaining++ } }
            currentStake = 0
        }
        release("picture")
        questions = questions.toMutableList().also { it.removeAt(index) }
        skipped.add(q.id)
        saveDaily()
        if (index >= questions.size) end() else begin()
    }

    /** R-DAILY-1: a Daily left half way resumes at the next question with the same score. */
    private fun restoreDaily() {
        val run = store.dailyRun(runDay) ?: return
        skipped.addAll(run.skipped)
        questions = questions.filterNot { it.id in skipped }
        val byId = questions.associateBy { it.id }
        run.answers.forEach { a -> byId[a.id]?.let { answered.add(Answered(it, a.chosen, a.correct, a.taken)) } }
        score = run.score; streak = run.streak; maxStreak = run.maxStreak
        index = answered.size
    }

    private fun saveDaily() {
        if (mode != Mode.DAILY || hostPaced) return
        store.saveDailyRun(runDay, Store.DailyRun(
            answered.map { Store.DailyAnswer(it.q.id, it.chosen, it.correct, it.taken) },
            skipped.toList(), score, streak, maxStreak,
        ))
    }
    val correctCount: Int get() = answered.count { it.correct }
    val isLast: Boolean get() = mode != Mode.TIME_ATTACK && mode != Mode.SURVIVAL && index + 1 >= questions.size
    val progressLabel: String get() = when {
        mode == Mode.MARATHON -> "${marathonOffset + index + 1} / ${marathonOffset + questions.size}"
        mode == Mode.TIME_ATTACK || mode == Mode.SURVIVAL -> "#${index + 1}"
        else -> "${index + 1} / ${questions.size}"
    }
    val clockFraction: Double get() = if (budget <= 0) 0.0 else (remaining / budget).coerceIn(0.0, 1.0)

    fun answerState(i: Int): AnswerVisual {
        if (phase != GamePhase.REVEAL) return AnswerVisual.IDLE
        val q = current ?: return AnswerVisual.IDLE
        return when {
            i == q.correctIndex -> AnswerVisual.CORRECT
            i == chosen -> AnswerVisual.WRONG
            else -> AnswerVisual.DIM
        }
    }

    suspend fun start() {
        phase = GamePhase.LOADING
        reset()
        val fixedCustom = custom
        val qs = when {
            fixedCustom != null -> fixedCustom
            mode == Mode.BAR_TRIVIA -> loadNight()
            // Custom Mix: pull from EVERY selected mode, shuffle together — the
            // shape-driven clock/guards (built for the night) render each shape.
            mode == Mode.MIX -> {
                val modes = mixModes?.ifEmpty { null } ?: listOf(Mode.CLASSIC)
                val per = maxOf(2, (Mode.MIX.count + modes.size - 1) / modes.size + 1)
                modes.flatMap { m -> sourceFor(m, per) }.distinctBy { it.id }
                    .shuffled().take(Mode.MIX.count)
            }
            mode == Mode.DAILY -> Corpus.daily(runDay, 7)
            mode == Mode.PICTURE_ID -> filled(Pictures, mode.count)
            mode == Mode.THIS_OR_THAT -> filled(ThisOrThat, mode.count)
            mode == Mode.CLOSEST_CALL -> filled(ClosestCall, mode.count)
            mode == Mode.ORDERING -> filled(OrderingSet, mode.count)
            mode == Mode.MATCHING -> filled(MatchingSet, mode.count)
            mode == Mode.TYPE_ANSWER -> filled(TypeAnswerSet, mode.count)
            mode == Mode.ODD_ONE_OUT -> filled(OddOneOutSet, mode.count)
            // A REPLAYABLE recall drill — ignore the seen-set (pass emptySet).
            mode == Mode.ENUMERATE -> filled(EnumerateSet, mode.count, emptySet())
            mode == Mode.LADDER -> {
                // The pool must come from the PICKED category: this asked for
                // "mixed" regardless, so a Ladder run in Geography delivered
                // whatever share of the mixed corpus happens to be geography —
                // measured on the shipped Apple build, 13%.
                val pool = Corpus.pull(category.id, store.seenSet, 80).sortedBy { Difficulty.get(it.sourceTitle) }
                val need = mode.count
                if (pool.size >= need) (0 until need).map { pool[it * (pool.size - 1) / maxOf(1, need - 1)] } else pool
            }
            else -> loadStandard()
        }
        questions = if (mode.count == 99 || mode == Mode.BAR_TRIVIA) qs else qs.take(mode.count)
        // (MIX already built to exactly its count above.)
        store.markSeen(questions.map { it.id })
        if (mode == Mode.DAILY) restoreDaily()   // reads runDay, fixing the day
        if (questions.isEmpty()) { phase = GamePhase.ERROR; return }
        if (mode == Mode.DAILY && index >= questions.size) { end(); return }
        if (mode.globalClock != null) globalDeadline = now() + mode.globalClock * 1000L
        begin()
    }

    /** One mode's questions, the same way start() sources each mode (for MIX). */
    private suspend fun sourceFor(m: Mode, need: Int): List<Question> = when (m) {
        Mode.PICTURE_ID -> filled(Pictures, need)
        Mode.THIS_OR_THAT -> filled(ThisOrThat, need)
        Mode.CLOSEST_CALL -> filled(ClosestCall, need)
        Mode.ORDERING -> filled(OrderingSet, need)
        Mode.MATCHING -> filled(MatchingSet, need)
        Mode.TYPE_ANSWER -> filled(TypeAnswerSet, need)
        Mode.ODD_ONE_OUT -> filled(OddOneOutSet, need)
        Mode.ENUMERATE -> filled(EnumerateSet, need, emptySet())
        else -> Corpus.pull(category.id, store.seenSet, need)
    }

    /** Never-empty per-type pull: picked category → whole type pool ("mixed") →
     *  Classic corpus backstop, so a coverage hole (e.g. sports×matching = 0 rows)
     *  plays a full round instead of the ERROR screen. Keeps the MODE pure. */
    private suspend fun filled(set: JsonQuestionSet, need: Int, seen: Set<String> = store.seenSet): List<Question> {
        // Load the set HERE, the moment a mode actually needs it. Loading all of them at
        // boot is what put 17.5MB of JSON on the launch path (see JsonQuestionSet.ensure).
        // A set that is not loaded pulls nothing, which is the documented
        // "No questions yet" bug — so this must run before the pull, not beside it.
        set.ensure()
        var qs = set.pull(category.id, seen, need)
        if (qs.size < need && category.id != "mixed") {
            val have = seen + qs.map { it.id }.toSet()
            qs = qs + set.pull("mixed", have, need - qs.size)
        }
        if (qs.isEmpty()) qs = Corpus.pull(category.id, store.seenSet, need)
        return qs
    }

    suspend fun restart() = start()

    private suspend fun loadStandard(): List<Question> {
        // Store-screenshot runs must never roll dice (R-SHOT-3, docs/STORE-SCREENSHOTS.md):
        // a random draw put a Holocaust question in a listing's reveal slot. Inert in release.
        if (ScreenshotHooks.screened) {
            val screened = ScreenshotQuestions.pick(Corpus.pull("mixed", emptySet(), 6000), mode.count)
            if (screened.isNotEmpty()) return screened
        }
        var pulled = Corpus.pull(category.id, store.seenSet, mode.count)
        if (pulled.size < mode.count) {
            val topic = if (category.id == "mixed") "popular" else category.name
            pulled = pulled + Wikipedia.generate(topic, category.id, mode.count - pulled.size)
        }
        // Spaced re-asking of missed questions (opt-out in Records → Settings).
        // loadStandard only serves the corpus-MCQ modes, so weaving is safe here.
        if (store.reviewEnabled()) {
            val review = store.dueReview(30).mapNotNull { Corpus.byId(it) }
                .filter { category.id == "mixed" || it.categoryId == category.id }
                .take(2)
            pulled = weave(pulled, review)
        }
        return pulled
    }

    /** Trivia Night: build the round-tagged mixed list from the plan's rounds. */
    private suspend fun loadNight(): List<Question> {
        val rounds = nightRounds ?: Night.presets[1].rounds
        val all = mutableListOf<Question>()
        val picked = mutableSetOf<String>()
        // Identity is the ANSWER, not the id. Deduping on the id let one night ask
        // the same thing twice: 4,261 (prompt, answer) pairs sit on more than one
        // corpus row, "United States" answers 1,025 rows, and 23,159 answers are
        // used more than once — simulated over the real corpus a 40-question night
        // repeated an answer 17.1% of the time. Apple and Windows key the same way.
        val asked = mutableSetOf<String>()
        rounds.forEachIndexed { ri, (kind, count) ->
            var taken = 0
            // Ask for more than the round needs so a dropped repeat is REPLACED
            // rather than leaving the round short — a short round is worse.
            var attempt = 0
            while (attempt < 3 && taken < count) {
                val excl = store.seenSet + picked
                val want = (count - taken) * (if (attempt == 0) 1 else 3)
                val qs = sourceType(kind, want, excl)
                if (qs.isEmpty()) break
                for (q in qs) {
                    picked.add(q.id)
                    if (taken >= count) continue
                    val key = (q.answerText ?: q.id).trim().lowercase()
                    if (!asked.add(key)) continue
                    all.add(q.copy(roundIndex = ri))
                    taken++
                }
                attempt++
            }
        }
        return all
    }

    /** Source `count` questions of one TYPE — same loaders the standard game uses.
     *
     *  Trivia Night builds its rounds here, straight from the sets, BYPASSING filled() —
     *  so each set is loaded here too. Miss this and a night round of any shape comes
     *  back empty now that nothing is preloaded at boot (`also` is inline, so the
     *  suspend call is legal inside it). */
    private suspend fun sourceType(kind: String, count: Int, seen: Set<String>): List<Question> = when (kind) {
        "pictureId" -> Pictures.also { it.ensure() }.pull(category.id, seen, count)
        "thisOrThat" -> ThisOrThat.also { it.ensure() }.pull(category.id, seen, count)
        "closestCall" -> ClosestCall.also { it.ensure() }.pull(category.id, seen, count)
        "ordering" -> OrderingSet.also { it.ensure() }.pull(category.id, seen, count)
        "matching" -> MatchingSet.also { it.ensure() }.pull(category.id, seen, count)
        "typeAnswer" -> TypeAnswerSet.also { it.ensure() }.pull(category.id, seen, count)
        "oddOneOut" -> OddOneOutSet.also { it.ensure() }.pull("mixed", seen, count)
        "enumerate" -> EnumerateSet.also { it.ensure() }.pull("mixed", emptySet(), count)
        else -> {
            var pulled = Corpus.pull(category.id, seen, count)
            if (pulled.size < count) {
                val topic = if (category.id == "mixed") "popular" else category.name
                pulled = pulled + Wikipedia.generate(topic, category.id, count - pulled.size)
            }
            pulled.take(count)
        }
    }

    // Round interstitial (owner: rounds must be FELT). Solo/pass nights hold on
    // an intro beat when a new round begins; host-paced nights are host-paced.
    private var introducedRound: Int? = null
    val introRoundCount: Int get() = current?.roundIndex?.let { ri ->
        (nightRounds ?: Night.presets[1].rounds).getOrNull(ri)?.second } ?: 0
    fun startRound() {
        if (phase != GamePhase.ROUND_INTRO) return
        introducedRound = current?.roundIndex
        begin()
    }

    // Trivia Night round helpers (for the round banner + end-of-round beat).
    private val nightMeta: List<Pair<String, String>> get() =
        (nightRounds ?: Night.presets[1].rounds).map { it.first to (Night.roundTitle[it.first] ?: it.first) }
    val roundCount: Int get() = if (mode == Mode.BAR_TRIVIA) nightMeta.size else 0
    val currentRoundNumber: Int get() = (current?.roundIndex ?: 0) + 1
    val currentRoundTitle: String? get() = current?.roundIndex?.let { nightMeta.getOrNull(it)?.second }
    val nextRoundTitle: String? get() {
        val ri = current?.roundIndex ?: return null
        val nx = questions.getOrNull(index + 1)?.roundIndex ?: return null
        return if (nx != ri) nightMeta.getOrNull(nx)?.second else null
    }

    /** Interleave due review questions among fresh ones (mirror iOS/web _weave). */
    private fun weave(fresh: List<Question>, review: List<Question>): List<Question> {
        val ids = fresh.map { it.id }.toSet()
        val inject = review.filter { it.id !in ids }.take(maxOf(1, fresh.size / 4))
        if (inject.isEmpty() || fresh.size <= inject.size) return fresh
        val r = fresh.toMutableList()
        inject.forEachIndexed { i, q ->
            r[minOf(r.size - 1, (i + 1) * r.size / (inject.size + 1))] = q
        }
        return r
    }

    private fun reset() {
        index = 0; score = 0; streak = 0; maxStreak = 0; chosen = null
        answered.clear(); globalDeadline = null; recorded = false
        holds.clear(); skipped.clear()
        stakeTiers = if (mode == Mode.STAKE) STAKE_BUDGET else emptyList()
        currentStake = 0
    }

    /** Commit a confidence chip to the current question (Stake mode); re-pickable until answered. */
    fun setStake(value: Int) {
        if (mode != Mode.STAKE || phase != GamePhase.PLAYING) return
        val tiers = stakeTiers.map { it.copy() }
        val tier = tiers.firstOrNull { it.value == value } ?: return
        if (tier.remaining <= 0) return
        if (currentStake != 0) tiers.firstOrNull { it.value == currentStake }?.let { it.remaining++ }
        tier.remaining--
        stakeTiers = tiers
        currentStake = value
    }

    private fun begin() {
        val ri = current?.roundIndex
        if (mode == Mode.BAR_TRIVIA && !hostPaced && ri != null && ri != introducedRound) {
            phase = GamePhase.ROUND_INTRO
            return
        }
        chosen = null
        currentStake = 0
        current?.closest?.let { currentGuess = Math.round((it.min + it.max) / 2).toDouble() }
        current?.ordering?.let { order ->
            var s = order.shuffled()
            var tries = 0; while (s == order && tries++ < 6) s = order.shuffled()
            currentOrder = s
        }
        current?.matching?.let { m ->
            matchValues = m.values.shuffled()
            matchAssign = List(m.keys.size) { null }
            matchSelectedKey = null
        }
        if (current?.accepted != null) typedText = ""
        if (current?.enumerate != null) { enumFilled = emptySet(); enumNamed = emptyList(); enumLastHit = false; typedText = "" }
        phase = GamePhase.PLAYING
        qStart = now()
        val global = globalRemaining()
        standardBudget = global
            ?: if (mode == Mode.BAR_TRIVIA || mode == Mode.MIX) Night.shapeBudget(current) else (mode.perQuestion?.toDouble() ?: 30.0)
        // A shared or global clock (Time Attack, a hosted night) is never relaxed.
        budget = if (relaxed && global == null && !hostPaced) standardBudget * 2 else standardBudget
        remaining = budget
        // The clock waits for the picture. The screen releases it on load, or after 5 seconds.
        release("picture")
        if (current?.imageUrl != null && !hostPaced) hold("picture")
    }

    private fun globalRemaining(): Double? {
        val d = globalDeadline ?: return null
        return max(0.0, (d - now()) / 1000.0)
    }

    fun tick() {
        if (phase != GamePhase.PLAYING || awaitingReveal || holds.isNotEmpty()) return
        val g = globalRemaining()
        if (g != null) { remaining = g; if (g <= 0) end() }
        else { remaining = max(0.0, budget - (now() - qStart) / 1000.0); if (remaining <= 0) { val c = current; when { c?.closest != null -> submitGuess(); c?.ordering != null -> submitOrder(); c?.matching != null -> submitMatch(); c?.accepted != null -> submitText(); c?.enumerate != null -> finishEnum(); else -> submit(null) } } }
    }

    fun submitText() {
        if (phase != GamePhase.PLAYING) return
        val q = current ?: return; val acc = q.accepted ?: return
        val correct = TypeMatch.matches(typedText, acc)
        val taken = (now() - qStart) / 1000.0
        answered.add(Answered(q, if (correct) q.correctIndex else -1, correct, taken))
        lastCorrect = correct
        if (correct) { streak++; maxStreak = max(maxStreak, streak); score += Scoring.points(true, taken, mode.perQuestion?.toDouble() ?: 25.0, streak) } else streak = 0
        finishAnswer()
    }

    /**
     * TV parity with tvOS: recall-then-reveal self-mark.
     *
     * Free-recall answers are typed on phone, web and tablet, but text entry on
     * a ten-foot screen is a keyboard wall — the Apple TV build has always used
     * a self-mark here for exactly that reason, and a focus audit confirmed the
     * Android TV text field is not even reachable by D-pad (0 focusable). The
     * player recalls out loud, reveals, and marks themselves. Same bookkeeping
     * as submitText, minus the match the player just performed in their head.
     */
    fun submitSelfMark(correct: Boolean) {
        if (phase != GamePhase.PLAYING) return
        val q = current ?: return
        val taken = (now() - qStart) / 1000.0
        answered.add(Answered(q, if (correct) q.correctIndex else -1, correct, taken))
        lastCorrect = correct
        if (correct) {
            streak++; maxStreak = max(maxStreak, streak)
            score += Scoring.points(true, taken, mode.perQuestion?.toDouble() ?: 25.0, streak)
        } else streak = 0
        typedText = ""
        finishAnswer()
    }

    // Enumeration (Q8): type a guess; fill the first unfilled group it matches.
    // +1 per fill (count-scored, like Sweep). Returns whether it matched.
    fun submitEnumGuess(text: String): Boolean {
        if (phase != GamePhase.PLAYING) return false
        val spec = current?.enumerate ?: return false
        typedText = ""
        val n = text.trim()
        if (n.isEmpty()) { enumLastHit = false; return false }
        for (i in spec.groups.indices) {
            if (i in enumFilled) continue
            if (TypeMatch.matches(n, spec.groups[i])) {
                enumFilled = enumFilled + i
                enumNamed = enumNamed + (spec.groups[i].firstOrNull() ?: "")
                score += 1
                enumLastHit = true
                if (enumFilled.size == spec.groups.size) finishEnum()
                return true
            }
        }
        enumLastHit = false
        return false
    }
    fun finishEnum() {
        if (phase != GamePhase.PLAYING) return
        val q = current ?: return; val spec = q.enumerate ?: return
        val got = enumFilled.size
        val hit = got > 0 && got * 2 >= spec.groups.size
        answered.add(Answered(q, if (hit) q.correctIndex else -1, hit, budget - remaining))
        lastCorrect = hit
        finishAnswer()
    }

    fun selectMatchKey(i: Int) {
        if (phase != GamePhase.PLAYING || current?.matching == null) return
        matchSelectedKey = if (matchSelectedKey == i) null else i
    }
    fun assignMatchValue(j: Int) {
        if (phase != GamePhase.PLAYING || current?.matching == null) return
        val key = matchSelectedKey ?: return
        matchAssign = matchAssign.mapIndexed { i, v -> when { i == key -> j; v == j -> null; else -> v } }
        matchSelectedKey = null
    }
    fun matchedValue(i: Int): String? = matchAssign.getOrNull(i)?.let { matchValues.getOrNull(it) }
    fun submitMatch() {
        if (phase != GamePhase.PLAYING) return
        val q = current ?: return; val m = q.matching ?: return
        var correct = 0
        for (i in m.keys.indices) if (matchedValue(i) == m.values[i]) correct++
        val pts = if (m.keys.isEmpty()) 0 else Math.round(40.0 * correct / m.keys.size).toInt()
        val perfect = correct == m.keys.size
        lastMatchPoints = pts
        val taken = (now() - qStart) / 1000.0
        answered.add(Answered(q, if (perfect) q.correctIndex else -1, perfect, taken))
        lastCorrect = perfect
        if (perfect) { streak++; maxStreak = max(maxStreak, streak) } else streak = 0
        score += pts
        finishAnswer()
    }

    fun moveOrderItem(i: Int, up: Boolean) {
        if (phase != GamePhase.PLAYING || current?.ordering == null) return
        val t = if (up) i - 1 else i + 1
        if (t !in currentOrder.indices) return
        currentOrder = currentOrder.toMutableList().also { java.util.Collections.swap(it, i, t) }
    }

    fun submitOrder() {
        if (phase != GamePhase.PLAYING) return
        val q = current ?: return; val correct = q.ordering ?: return
        val rank = correct.withIndex().associate { (i, n) -> n to i }
        var inv = 0
        for (i in currentOrder.indices) for (j in i + 1 until currentOrder.size)
            if ((rank[currentOrder[i]] ?: 0) > (rank[currentOrder[j]] ?: 0)) inv++
        val maxInv = correct.size * (correct.size - 1) / 2
        // Partial credit measured ABOVE CHANCE.
        // The old rule paid 40 * (1 - inversions/maxInversions), which starts a shuffled board at half marks: measured by playing every mode to lose, a player who never touched the board scored 93-154 of a possible 240.
        // The random baseline is now the zero.
        // Still adds-only (Decision 022).
        val share = if (maxInv == 0) 0.0 else 1 - inv.toDouble() / maxInv
        val pts = if (maxInv == 0) 0 else Math.round(40.0 * maxOf(0.0, (share - 0.5) / 0.5)).toInt()
        val perfect = inv == 0
        lastOrderPoints = pts
        val taken = (now() - qStart) / 1000.0
        answered.add(Answered(q, if (perfect) q.correctIndex else -1, perfect, taken))
        lastCorrect = perfect
        if (perfect) { streak++; maxStreak = max(maxStreak, streak) } else streak = 0
        score += pts
        finishAnswer()
    }

    fun setGuess(v: Double) {
        val s = current?.closest ?: return
        if (phase != GamePhase.PLAYING) return
        currentGuess = v.coerceIn(s.min, s.max)
    }

    fun submitGuess() {
        if (phase != GamePhase.PLAYING) return
        val q = current ?: return; val s = q.closest ?: return
        val pts = s.points(currentGuess); val close = s.isClose(currentGuess)
        lastGuessPoints = pts
        val taken = (now() - qStart) / 1000.0
        answered.add(Answered(q, if (close) q.correctIndex else -1, close, taken))
        lastCorrect = close
        if (close) { streak++; maxStreak = max(maxStreak, streak) } else streak = 0
        score += pts
        finishAnswer()
    }

    fun submit(choice: Int?) {
        if (phase != GamePhase.PLAYING) return
        // Stake: a chip must be committed before a manual answer (a timeout, choice == null, still resolves).
        if (mode == Mode.STAKE && currentStake == 0 && choice != null) return
        val q = current ?: return
        chosen = choice
        val taken = (now() - qStart) / 1000.0
        val correct = choice == q.correctIndex
        answered.add(Answered(q, choice, correct, taken))
        lastCorrect = correct
        if (mode == Mode.STAKE && currentStake != 0) {
            val o = stakeOutcomes.getOrPut(currentStake) { intArrayOf(0, 0) }
            o[1]++; if (correct) o[0]++
        }
        if (correct) {
            streak++; maxStreak = max(maxStreak, streak)
            // Stake: the reward IS the chip (calibration). Sweep: +1 per correct —
            // the score is the count of the set you filled (no speed bonus). Else speed-aware.
            score += when (mode) {
                Mode.STAKE -> currentStake
                Mode.SWEEP -> 1
                Mode.LADDER -> Scoring.points(true, taken, mode.perQuestion?.toDouble() ?: standardBudget, streak) + (Difficulty.get(q.sourceTitle) - 1) * 10
                else -> Scoring.points(true, taken, mode.perQuestion?.toDouble() ?: standardBudget, streak)
            }
        } else streak = 0
        finishAnswer()
    }

    fun advance() {
        if (mode == Mode.SURVIVAL && answered.isNotEmpty() && !answered.last().correct) { end(); return }
        val g = globalRemaining()
        if (g != null && g <= 0) { end(); return }
        index++
        if (index >= questions.size) { end(); return }
        begin()
    }

    private fun end() {
        phase = GamePhase.FINISHED
        if (!recorded) {
            recorded = true
            if (answered.isEmpty() && skipped.isNotEmpty() && mode != Mode.DAILY) return   // every picture skipped: no game to record
            // Marathon writes NO GameRecord/miss/seen-story/identity update — a single
            // session's slice of a multi-session run would misreport lifetime stats
            // (deliberate; mirrors the Apple/web reference). It writes its own permanent
            // MarathonScore instead, the instant the run reaches its TRUE end — driven by
            // the container (GameScreen), not here, since a run's true total spans however
            // many sessions it took to finish, not just this one.
            if (mode == Mode.MARATHON) return
            if (mode == Mode.DAILY) {
                val dk = runDay; store.recordDaily(dk, score); store.clearDailyRun(dk); com.learningischange.tidbitstrivia.data.PlayerIdentity.syncDailyScore(dk, score)
                // Contribute to the global Daily board (today only) — an Android player is
                // ranked worldwide. marks are aligned to the shared pickDaily order (by qid,
                // not play order) so per-question accuracy is comparable. Board-VIEWING UI is
                // a fast-follow.
                if (!archiveRun) {
                    val qids = Corpus.daily(dk, Mode.DAILY.count).map { it.id }
                    val correctById = answered.associate { it.q.id to it.correct }
                    val marks = qids.joinToString("") { if (correctById[it] == true) "1" else "0" }
                    val ms = (answered.sumOf { it.taken } * 1000).toLong()
                    com.learningischange.tidbitstrivia.data.PlayerIdentity.submitDailyBoard(dk, marks, score, correctCount, ms)
                }
            }
            // Only TODAY'S daily feeds the streak — archive catch-ups don't (R-DAILY-1).
            val details = answered.map { Store.AnswerDetail(it.q.id, it.q.prompt, it.q.categoryId, it.correct, it.q.answerText) }
            store.addRecord(Store.Rec(mode.name, category.id, score, correctCount, answered.size, maxStreak, dayKey(), answers = details),
                countsForStreak = !archiveRun, streakDay = runDay)
            store.recordTelemetry(mode, answered.map { it.q to it.chosen })
            store.recordMisses(answered.map { it.q.id to it.correct })   // for spaced review
            store.recordSeen(answered.map { it.q to it.correct })   // Club Story Archive (Feature 2)
            if (mode == Mode.STAKE) store.addCalibration(stakeOutcomes.mapValues { it.value[0] to it.value[1] })
            // Feed the portable identity: solo play moves the Tidbits Rating + streak.
            com.learningischange.tidbitstrivia.data.PlayerIdentity.recordGame(correctCount, answered.size,
                day = if (mode == Mode.DAILY && !archiveRun) runDay else null)
        }
    }

    // Self-paced: reveal immediately. Host-paced (networked night): lock + report,
    // then hold on a "waiting for the host" beat until releaseReveal().
    private fun finishAnswer() {
        release("picture")
        saveDaily()
        if (hostPaced) { awaitingReveal = true; onLocalAnswer?.invoke(score, lastCorrect) }
        else phase = GamePhase.REVEAL
    }

    // ---- Networked Trivia Night control (Decision 033) ----

    /** Everyone reveals now. If this device never locked an answer, lock a miss
     *  first so its self-report still reaches the host. */
    fun releaseReveal() {
        if (phase == GamePhase.REVEAL) return
        if (answered.size <= index) lockCurrentIfUnanswered()
        awaitingReveal = false
        phase = GamePhase.REVEAL
    }

    /** Jump to question i (the host's begin signal; or the host's own Next). */
    fun goToQuestion(i: Int) {
        if (i < 0 || i >= questions.size) { finishExternally(); return }
        index = i; awaitingReveal = false; begin()
    }

    /** The host ended the night — show the final standings. */
    fun finishExternally() { awaitingReveal = false; phase = GamePhase.FINISHED }

    private fun lockCurrentIfUnanswered() {
        if (answered.size > index) return
        val c = current
        when {
            c?.closest != null -> submitGuess()
            c?.ordering != null -> submitOrder()
            c?.matching != null -> submitMatch()
            c?.accepted != null -> submitText()
            c?.enumerate != null -> finishEnum()
            else -> submit(null)
        }
    }

    private fun now() = System.currentTimeMillis()
}
