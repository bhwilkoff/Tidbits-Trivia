#if SHOTS
import Foundation
import SwiftData

/// Invented people, games, and facts. Nothing here is anyone's.
nonisolated enum ShotsData {
    static let questions: [Question] = [
        made("shots-1", "Which planet has the shortest day?", ["Jupiter", "Mars", "Venus", "Neptune"], "science",
             "Jupiter turns once in under ten hours."),
        made("shots-2", "Which river runs through Vienna?", ["The Danube", "The Rhine", "The Elbe", "The Seine"], "geography",
             "The Danube passes through four capital cities."),
        made("shots-3", "Who wrote the novel Middlemarch?", ["George Eliot", "Jane Austen", "Thomas Hardy", "Emily Brontë"], "arts",
             "George Eliot was the pen name of Mary Ann Evans."),
        made("shots-4", "Which metal is liquid at room temperature?", ["Mercury", "Gallium", "Lead", "Tin"], "science",
             "Mercury melts far below freezing."),
        made("shots-5", "In which city is the Alhambra?", ["Granada", "Seville", "Córdoba", "Toledo"], "history",
             "The Alhambra overlooks Granada from the Sabika hill."),
        made("shots-6", "How many strings does a standard violin have?", ["Four", "Five", "Six", "Three"], "music",
             "A violin is tuned in fifths."),
    ]

    private static func made(_ id: String, _ prompt: String, _ options: [String], _ category: String, _ story: String) -> Question {
        Question(id: id, prompt: prompt, options: options, correctIndex: 0, categoryID: category, difficulty: 3,
                 explanation: story, sourceTitle: "Made for pictures", sourceURL: nil, templateID: "shots")
    }

    static let quiz = SavedQuiz.from(questions: questions, topic: "Rivers and planets", creatorID: "shots-ana",
                                     creatorName: "Ana Whitfield", id: "2shotsquiz", createdAt: ShotsEnv.now)

    /// A question of the bundled corpus, as a shared link names one.
    static let sharedItemID = "chron:P571:102765173615"

    @MainActor static func marathonScore(_ ago: Double, _ correct: Int) -> MarathonScore {
        MarathonScore(date: ShotsEnv.now.addingTimeInterval(-ago * 86400), score: correct * 100, correct: correct, total: 200,
                      durationSeconds: 3900, domainBreakdown: [
                        .init(categoryID: "history", correct: 19, total: 25), .init(categoryID: "science", correct: 21, total: 25),
                        .init(categoryID: "geography", correct: 15, total: 25), .init(categoryID: "arts", correct: 12, total: 25),
                      ])
    }

    @MainActor static func seed(_ context: ModelContext) {
        for (i, q) in questions.enumerated() {
            let story = SeenStory(question: q, correct: i % 3 != 0, date: ShotsEnv.now.addingTimeInterval(-Double(i) * 86400))
            story.favorite = i == 1
            context.insert(story)
        }
        context.insert(marathonScore(2, 148))
        context.insert(marathonScore(19, 131))
        context.insert(SavedQuizRecord(quiz: quiz))
        try? context.save()
    }

    static let leaderboard: [LeaderboardRow] = [
        .init(uid: "shots-ana", name: "Ana Whitfield", score: 2140, nights: 6, venues: 2),
        .init(uid: "shots-sam", name: "Sam Rivera", score: 1985, nights: 5, venues: 1),
        .init(uid: "shots-noor", name: "Noor Haddad", score: 1630, nights: 4, venues: 1),
    ]

    static let duelInbox: [DuelInvite] = [.init(id: "shots-d1", from: "shots-ana", fromName: "Ana Whitfield", at: 1)]
    static let duels: [DuelStanding] = [
        .init(id: "shots-d2", oppName: "Ana Whitfield", oppUid: "shots-ana", myDone: true, myScore: 5, oppDone: true, oppScore: 4),
        .init(id: "shots-d3", oppName: "Noor Haddad", oppUid: "shots-noor", myDone: true, myScore: 3, oppDone: false, oppScore: 0),
    ]

    @MainActor static func board(day: String) -> DailyBoard.Board {
        .init(day: day, qids: questions.map(\.id), n: 48, hist: ["3": 8, "4": 12, "5": 18, "6": 10],
              perQ: [0.81, 0.64, 0.55, 0.72, 0.49, 0.9, 0.38],
              top: [.init(name: "Ana Whitfield", avatarSeed: "ana", score: 690, correct: 7),
                    .init(name: "Sam Rivera", avatarSeed: "sam", score: 610, correct: 6),
                    .init(name: "Noor Haddad", avatarSeed: "noor", score: 540, correct: 5)])
    }
}
#endif
