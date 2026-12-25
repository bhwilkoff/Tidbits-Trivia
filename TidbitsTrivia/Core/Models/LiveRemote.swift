import Foundation

/// G6 — the host's phone remote, so the emcee can walk the room instead of
/// standing over the laptop.
///
/// Every other Live wire path runs host -> players. This one runs the other way,
/// and that inverts the trust: the phone is now asking the show to advance. Three
/// rules make that safe, and each of them is a way the naive version breaks.
///
/// 1. **The remote REQUESTS; the desktop DECIDES.** The phone writes a command;
///    the host reads it and executes. It never writes `pub` itself. Two writers to
///    the show state is how a room ends up seeing question 4 while the host reads
///    question 5.
/// 2. **Commands carry a MONOTONIC id, not a timestamp.** A retried write or a
///    reconnect can deliver the same command twice, and "next" applied twice skips
///    a question the room never saw. The host runs a command only if its id is
///    strictly greater than the last one it ran, so a replay is a no-op.
/// 3. **The room code is NOT authorisation.** It is printed on the projector —
///    every player in the pub has it. A remote authorised by the code alone would
///    let any table reveal the answer. So the host shows a PIN on the LAPTOP only,
///    and a command without it is refused.
nonisolated struct RemoteCommand: Codable, Equatable, Sendable {
    var id: Int          // monotonic within a room
    var verb: String
    var pin: String
    /// The sending phone's uid, checked by the database rules. Older phones send none.
    var from: String? = nil
}

/// What the host writes to `remoteAck` when it refuses a phone.
nonisolated struct RemoteRefusal: Codable, Equatable, Sendable {
    var id: Int          // the refused command
    var to: String       // the phone's uid
    var reason: String   // "pin" or "rest"
}

enum RemoteVerdict: Equatable {
    case run, ignore, wrongPIN, resting

    /// The `RemoteRefusal.reason` the phone is told, when it is told anything.
    var refusal: String? {
        switch self {
        case .wrongPIN: "pin"
        case .resting: "rest"
        case .run, .ignore: nil
        }
    }
}

/// The host's memory of wrong PINs. Five in a row and it takes no new remote for a minute.
/// A phone that has already given the right PIN keeps working, and so does the laptop.
struct RemoteGate {
    static let tries = 5
    static let rest: TimeInterval = 60
    private var wrong = 0
    private var restingUntil = Date.distantPast
    private var last: RemoteCommand?
    private var paired: Set<String> = []
    private var refusedID = 0

    /// Should the host run this command, given when it arrived?
    mutating func judge(_ cmd: RemoteCommand, pin: String, lastExecutedID: Int, now: Date = Date()) -> RemoteVerdict {
        if now < restingUntil, !paired.contains(cmd.from ?? "") {
            // Refused for good: a dropped stream must not run it once the rest is over.
            if !pin.isEmpty, cmd.pin == pin { refusedID = max(refusedID, cmd.id) }
            return .resting
        }
        if !pin.isEmpty, cmd.pin != pin {
            // A dropped stream reads the same command again; that is not another try.
            if cmd != last { wrong += 1 }
            last = cmd
            if wrong >= Self.tries { restingUntil = now.addingTimeInterval(Self.rest); wrong = 0 }
            return .wrongPIN
        }
        if pin.isEmpty { return .wrongPIN }   // no remote is being taken
        guard LiveRemote.accepted(cmd, pin: pin, lastExecutedID: max(lastExecutedID, refusedID)) else { return .ignore }
        if let from = cmd.from, !from.isEmpty { paired.insert(from) }
        wrong = 0
        return .run
    }

    mutating func admits(_ cmd: RemoteCommand, pin: String, lastExecutedID: Int, now: Date = Date()) -> Bool {
        judge(cmd, pin: pin, lastExecutedID: lastExecutedID, now: now) == .run
    }
}

enum LiveRemote {

    /// What a host can do while walking the room. Deliberately small: this is a
    /// clicker, not a second cockpit. Anything that edits the night — scores,
    /// teams, the question list — stays on the laptop where it can be read
    /// properly before it is changed.
    static let verbs: Set<String> = ["reveal", "next", "skip", "scores", "board"]

    /// A 6-digit pairing PIN. Shown on the host's screen, typed into the phone
    /// once. Six digits because it is read across a room and typed by someone
    /// holding a drink, and because the code it guards is already public.
    static func makePIN() -> String {
        String(format: "%06d", Int.random(in: 0...999_999))
    }

    /// Should the host run this command?
    ///
    /// Returns false for a wrong PIN, an unknown verb, or an id that has already
    /// been run — the three ways a command arrives that must not move the show.
    static func accepted(_ cmd: RemoteCommand, pin: String, lastExecutedID: Int) -> Bool {
        guard !pin.isEmpty, cmd.pin == pin else { return false }
        guard verbs.contains(cmd.verb) else { return false }
        return cmd.id > lastExecutedID
    }

    /// What the phone says about a refusal, or nil when it is not about its last command.
    static func refusalMessage(_ r: RemoteRefusal, uid: String, sentID: Int) -> String? {
        guard r.to == uid, r.id == sentID else { return nil }
        return r.reason == "rest" ? "Too many wrong PINs. Try again in a minute." : "The host refused that PIN."
    }

    /// The id a remote should send next. The remote tracks its own counter, but a
    /// phone that reconnects has lost it — so it resumes from what the host has
    /// already run rather than restarting at 1, which would be refused forever.
    static func nextID(lastExecutedID: Int) -> Int { lastExecutedID + 1 }
}
