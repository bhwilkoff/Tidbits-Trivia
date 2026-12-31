import SwiftUI

/// The v1 single-player modes. Multiplayer modes (head-to-head, team,
/// living-room) layer on top in Phase 2 — they reuse the same GameEngine
/// loop, only the win condition and scoring shell differ.
enum GameMode: String, CaseIterable, Identifiable, Sendable, Codable {
    case classic     // 10 questions, accuracy + speed bonus
    case timeAttack  // as many as you can in 60s
    case survival    // keep going until one wrong answer
    case stake       // bet a fixed budget of confidence chips per question
    case sweep       // fill a themed set; beat your own best (count-scored)
    case pictureId   // identify the subject from its image (E1 enrichment)
    case thisOrThat  // binary pick — which came first (E1 chronology)
    case closestCall // estimate a number on a slider, scored by proximity (E1)
    case ordering    // arrange items chronologically, partial credit (E1)
    case matching    // link each key to its value, partial credit (E1)
    case typeAnswer  // free-text recall, alias-matched (E1); tvOS self-marks
    case oddOneOut   // which doesn't belong — plain MCQ, outlier is the answer
    case ladder      // questions climb easy→hard (F3 derived difficulty)
    case enumerate   // name as many of a set as you can in 60s; tvOS self-marks
    case barTrivia   // Trivia Night: a configurable multi-round "bar trivia" night
    case mix         // Custom Mix: the Customize sheet multi-select, shuffled together
    case daily       // one fixed daily set, streak-bearing, shareable
    case weakSpot    // Club: a round built from your own miss history (WeakSpotArena)
    case marathon    // Club: a 200-question graded endurance run, resumable across sessions

    var id: String { rawValue }

    /// The round title when this mode is used as a Trivia Night round type.
    var nightRoundTitle: String {
        switch self {
        case .classic:    return "General Knowledge"
        case .pictureId:  return "Picture Round"
        case .thisOrThat: return "Which Came First?"
        case .closestCall: return "Closest Wins"
        case .ordering:   return "Put Them In Order"
        case .matching:   return "Match-Up"
        case .typeAnswer: return "Name It"
        case .oddOneOut:  return "Odd One Out"
        case .enumerate:  return "Name As Many"
        default:          return title
        }
    }

    var title: String {
        switch self {
        case .classic:    return "Classic"
        case .timeAttack: return "Time Attack"
        case .survival:   return "Survival"
        case .stake:      return "Stake"
        case .sweep:      return "Sweep"
        case .pictureId:  return "Picture ID"
        case .thisOrThat: return "Which First?"
        case .closestCall: return "Closest Call"
        case .ordering:   return "In Order"
        case .matching:   return "Match Up"
        case .typeAnswer: return "Name It"
        case .oddOneOut:  return "Odd One Out"
        case .ladder:     return "Ladder"
        case .enumerate:  return "Name as Many"
        case .barTrivia:  return "Trivia Night"
        case .mix:        return "Custom Mix"
        case .daily:      return "Daily Tidbit"
        case .weakSpot:   return "Weak-Spot Arena"
        case .marathon:   return "Marathon"
        }
    }

    /// The line under a Trivia Night round's title. The screen counts that round's own
    /// questions beside it, so this never states a number of questions.
    var nightBlurb: String { self == .classic ? "Speed counts." : blurb }

    var blurb: String {
        switch self {
        case .classic:    return "Ten questions. Speed counts."
        case .timeAttack: return "How many in 60 seconds?"
        case .survival:   return "One wrong answer ends it."
        case .stake:      return "Bet your confidence. No risk."
        case .sweep:      return "Fill the set. Beat your best."
        case .pictureId:  return "Name what you see."
        case .thisOrThat: return "Which came first?"
        case .closestCall: return "How close can you get?"
        case .ordering:   return "Arrange them in time."
        case .matching:   return "Link each pair."
        case .typeAnswer: return "Type the answer."
        case .oddOneOut:  return "Which doesn't belong?"
        case .ladder:     return "Climb from easy to hard."
        case .enumerate:  return "How many can you name?"
        case .barTrivia:  return "Host a night. Every kind of round."
        case .mix:        return "Your picked modes, shuffled together."
        case .daily:      return "Everyone's puzzle. Keep your streak."
        case .weakSpot:   return "Turn your misses into a round."
        case .marathon:   return "200 questions. Play it across as many sittings as you like."
        }
    }

    var symbol: String {
        switch self {
        case .classic:    return "list.number"
        case .timeAttack: return "timer"
        case .survival:   return "heart.fill"
        case .stake:      return "chart.bar.fill"
        case .sweep:      return "square.grid.3x3.fill"
        case .pictureId:  return "photo.fill"
        case .thisOrThat: return "arrow.left.arrow.right"
        case .closestCall: return "target"
        case .ordering:   return "arrow.up.arrow.down"
        case .matching:   return "link"
        case .typeAnswer: return "keyboard"
        case .oddOneOut:  return "questionmark.diamond.fill"
        case .ladder:     return "chart.line.uptrend.xyaxis"
        case .enumerate:  return "list.bullet.rectangle.fill"
        case .barTrivia:  return "party.popper.fill"
        case .mix:        return "rectangle.stack.fill"
        case .daily:      return "sun.max.fill"
        case .weakSpot:   return "scope"
        case .marathon:   return "flag.checkered"
        }
    }

    var accent: Color { pop.fill }

    var pop: Pop {
        switch self {
        case .classic:    return .blue
        case .timeAttack: return .coral
        case .survival:   return .grape
        case .stake:      return .mint
        case .sweep:      return .teal
        case .pictureId:  return .pink
        case .thisOrThat: return .grape
        case .closestCall: return .yellow
        case .ordering:   return .blue
        case .matching:   return .coral
        case .typeAnswer: return .mint
        case .oddOneOut:  return .grape
        case .ladder:     return .coral
        case .enumerate:  return .teal
        case .barTrivia:  return .coral
        case .mix:        return .teal
        case .daily:      return .yellow
        case .weakSpot:   return .grape
        case .marathon:   return .teal
        }
    }

    /// Per-question time budget in seconds (nil = the mode's own clock).
    var perQuestionSeconds: Double? {
        switch self {
        case .classic:    return 20
        case .timeAttack: return nil   // global 60s clock
        case .survival:   return 15
        case .stake:      return 30    // generous — calibration shouldn't be rushed
        case .sweep:      return 12    // rapid-fire, but a clock that never punishes score
        case .pictureId:  return 20    // time to look at the image
        case .thisOrThat: return 12    // snap binary call
        case .closestCall: return 25   // estimation deserves a beat of thought
        case .ordering:   return 35    // reordering takes a moment
        case .matching:   return 40    // linking pairs takes thought
        case .typeAnswer: return 25
        case .oddOneOut:  return 20
        case .ladder:     return 20
        case .enumerate:  return 60    // the whole point: name as many as you can in 60s
        case .barTrivia:  return 20    // nominal — the engine picks a per-round clock by question shape
        case .mix:        return 20    // nominal — shape-driven clock, same as a night
        case .daily:      return 30
        case .weakSpot:   return 20
        case .marathon:   return 45   // endurance, not speed — generous, never a tight clock
        }
    }

    var questionCount: Int {
        switch self {
        case .classic:    return 10
        case .timeAttack: return 99    // bounded by the clock
        case .survival:   return 99    // bounded by a wrong answer
        case .stake:      return 8     // matches the confidence-chip budget
        case .sweep:      return 12    // a "set" to fill — the grid is the scoreboard
        case .pictureId:  return 10
        case .thisOrThat: return 10
        case .closestCall: return 8
        case .ordering:   return 6
        case .matching:   return 6
        case .typeAnswer: return 8
        case .oddOneOut:  return 8
        case .ladder:     return 10
        case .enumerate:  return 3     // three list puzzles per round, 60s each
        case .barTrivia:  return 20    // nominal — the plan's rounds determine the real count
        case .mix:        return 10
        case .daily:      return 7
        case .weakSpot:   return 10
        case .marathon:   return Marathon.runLength   // 200 in production; TIDBITS_MARATHON_LEN shortens for testing
        }
    }

    /// Stake mode only: the fixed budget of confidence chips for one round
    /// (sum of `count` == questionCount). Spending more on one question means
    /// fewer chips for the rest — that scarcity is what makes it calibration,
    /// not "stake max on everything." Adds-only: a wrong answer earns 0 but the
    /// chip is spent; the score can never go negative (Decision 022).
    static let stakeBudget: [(value: Int, label: String, count: Int)] = [
        (3, "Sure", 2), (2, "Likely", 3), (1, "Hunch", 3),
    ]

    var globalClockSeconds: Double? { self == .timeAttack ? 60 : nil }

    /// Whether spaced-review misses (plain corpus MCQ) may be woven into a
    /// round. Only the corpus-native MCQ modes qualify — the bundled-set modes
    /// have their own curated shapes (an estimation slider, a fill-grid, a
    /// matching board) that a stray corpus MCQ cannot render in, so weaving one
    /// in surfaces as an off-mode question (e.g. an MCQ inside a "name as many"
    /// list round).
    var acceptsReview: Bool {
        switch self {
        case .classic, .timeAttack, .survival, .stake, .sweep, .ladder: return true
        default: return false
        }
    }
}

/// Every Club feature, once. Each paywall and member page is built from this list.
nonisolated enum ClubFeature: String, CaseIterable, Identifiable {
    case linkWall, weakSpot, marathon, expeditions, storyArchive, atlas

    var id: String { rawValue }

    var title: String {
        switch self {
        case .linkWall: "Link Wall"
        case .weakSpot: "Weak-Spot Arena"
        case .marathon: "Marathon"
        case .expeditions: "Expeditions"
        case .storyArchive: "Story Archive"
        case .atlas: "Knowledge Atlas"
        }
    }

    var symbol: String {
        switch self {
        case .linkWall: "square.grid.3x3.fill"
        case .weakSpot: "target"
        case .marathon: "figure.run"
        case .expeditions: "map.fill"
        case .storyArchive: "books.vertical.fill"
        case .atlas: "chart.xyaxis.line"
        }
    }

    var blurb: String {
        switch self {
        case .linkWall: "Today's board: 16 facts, 4 hidden groups."
        case .weakSpot: "A round built entirely from the questions you've missed."
        case .marathon: "200 questions, graded by domain. Stop and resume anytime."
        case .expeditions: "Multi-week campaigns through one domain."
        case .storyArchive: "Every fact you've learned, kept forever and searchable."
        case .atlas: "What you actually know, by domain, over time."
        }
    }
}
