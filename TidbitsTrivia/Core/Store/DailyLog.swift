import Foundation

/// Per-day Daily Tidbit results (rule R-DAILY-1, Decision 036): today's Daily
/// locks once played — the second run of a known set is memorization, not a
/// skill test — while previous days stay playable from the archive. The Daily
/// generator is deterministic by day key, so an old day's questions regenerate
/// from the date; only the outcome needs storing.
///
/// UserDefaults-backed, mirroring web localStorage and Android SharedPreferences
/// under the same conceptual key (four mirrors, one behavior).
enum DailyLog {
    private static let key = "tidbits.daily.results"

    /// "Today", "Yesterday", or a short weekday and date for the archive list.
    static func label(for day: String, today: String) -> String {
        if day == today { return "Today" }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        guard let date = f.date(from: day), let now = f.date(from: today) else { return day }
        if Calendar.current.dateComponents([.day], from: date, to: now).day == 1 { return "Yesterday" }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    /// How far back the archive reaches. Old enough to catch up a lapsed
    /// week or two; small enough that the list stays scannable.
    static let archiveDays = 30

    static func score(for day: String) -> Int? {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: Int])?[day]
    }

    static func played(_ day: String) -> Bool { score(for: day) != nil }

    /// The whole local map (dayKey → score) — for pushing anon plays to the synced log.
    static func all() -> [String: Int] { (UserDefaults.standard.dictionary(forKey: key) as? [String: Int]) ?? [:] }

    static var playedToday: Bool { played(QuestionProvider.dayKey()) }
    static var todayScore: Int? { score(for: QuestionProvider.dayKey()) }

    /// First completion wins — a locked day never re-records (play-once).
    static func record(day: String, score: Int) {
        var map = (UserDefaults.standard.dictionary(forKey: key) as? [String: Int]) ?? [:]
        guard map[day] == nil else { return }
        map[day] = score
        UserDefaults.standard.set(map, forKey: key)
    }

    /// Adopt the signed-in account's authoritative score for a day (overwrites). Used ONLY by
    /// the cross-device sync to reconcile a conflict — gameplay stays first-completion-wins.
    static func adopt(day: String, score: Int) {
        var map = (UserDefaults.standard.dictionary(forKey: key) as? [String: Int]) ?? [:]
        map[day] = score
        UserDefaults.standard.set(map, forKey: key)
    }

    /// Wipe every recorded day. Only for account deletion (App Store 5.1.1(v)) — the
    /// deleted account's play history must not survive on the device either.
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    /// The archive: today first, then the previous days, newest → oldest.
    static func recentDays(_ count: Int = archiveDays) -> [(day: String, score: Int?)] {
        let cal = Calendar.current
        return (0..<count).compactMap { offset in
            guard let d = cal.date(byAdding: .day, value: -offset, to: .now) else { return nil }
            let k = QuestionProvider.dayKey(d)
            return (day: k, score: score(for: k))
        }
    }
}
