import Testing
import Foundation

/// G6 — the host's phone remote. These pin the three rules that keep a
/// player-to-host command channel from wrecking a night.
@Suite("Live host remote")
struct LiveRemoteTests {

    private func cmd(_ id: Int, _ verb: String, _ pin: String = "123456") -> RemoteCommand {
        RemoteCommand(id: id, verb: verb, pin: pin)
    }

    @Test("a valid command is accepted")
    func valid() {
        #expect(LiveRemote.accepted(cmd(1, "next"), pin: "123456", lastExecutedID: 0))
    }

    @Test("the wrong PIN is refused — the room code is not authorisation")
    func wrongPIN() {
        // The code is printed on the projector; every player has it. Without a
        // separate PIN any table could reveal the answer.
        #expect(!LiveRemote.accepted(cmd(1, "next", "000000"), pin: "123456", lastExecutedID: 0))
    }

    @Test("a host with NO pin set accepts nothing")
    func noPIN() {
        // Not-yet-paired must fail closed, not open.
        #expect(!LiveRemote.accepted(cmd(1, "next", ""), pin: "", lastExecutedID: 0))
    }

    @Test("a REPLAYED command is refused, so a retry cannot skip a question")
    func replay() {
        #expect(LiveRemote.accepted(cmd(5, "next"), pin: "123456", lastExecutedID: 4))
        // The same command arriving again after it ran.
        #expect(!LiveRemote.accepted(cmd(5, "next"), pin: "123456", lastExecutedID: 5))
    }

    @Test("an out-of-order command from a stale remote is refused")
    func stale() {
        #expect(!LiveRemote.accepted(cmd(3, "next"), pin: "123456", lastExecutedID: 7))
    }

    @Test("an unknown verb is refused rather than guessed at")
    func unknownVerb() {
        #expect(!LiveRemote.accepted(cmd(1, "endnight"), pin: "123456", lastExecutedID: 0))
        #expect(!LiveRemote.accepted(cmd(1, ""), pin: "123456", lastExecutedID: 0))
    }

    @Test("the remote is a clicker, not a second cockpit")
    func verbSet() {
        // Anything that EDITS the night stays on the laptop, where it can be read
        // before it is changed.
        #expect(LiveRemote.verbs == ["reveal", "next", "skip", "scores", "board"])
        for v in ["setscore", "removeteam", "editquestion", "endnight"] {
            #expect(!LiveRemote.verbs.contains(v))
        }
    }

    @Test("a reconnecting remote resumes from the host's counter")
    func resume() {
        // A phone that lost its counter must not restart at 1 — every command
        // would be refused forever.
        #expect(LiveRemote.nextID(lastExecutedID: 9) == 10)
        #expect(LiveRemote.accepted(cmd(LiveRemote.nextID(lastExecutedID: 9), "reveal"),
                                    pin: "123456", lastExecutedID: 9))
    }

    @Test("a PIN is six digits")
    func pin() {
        for _ in 0..<50 {
            let p = LiveRemote.makePIN()
            #expect(p.count == 6)
            #expect(p.allSatisfy { $0.isNumber })
        }
    }

    /// A gate the expectations can call: #expect cannot take a mutating call itself.
    private final class Host {
        private var gate = RemoteGate()
        func admits(_ cmd: RemoteCommand, pin: String = "123456", ran: Int = 0, at seconds: TimeInterval = 0) -> Bool {
            gate.admits(cmd, pin: pin, lastExecutedID: ran, now: Date(timeIntervalSince1970: 1_000 + seconds))
        }
    }

    @Test("five wrong PINs rest the remote for a minute, then the right one works")
    func gate() {
        let host = Host()
        for i in 1...RemoteGate.tries { #expect(!host.admits(cmd(i, "next", "00000\(i)"))) }
        #expect(!host.admits(cmd(999, "next", ""), pin: "", at: 1))   // remote switched off
        #expect(!host.admits(cmd(9, "next"), at: 59))
        // The refused press stays refused; the next one runs.
        #expect(!host.admits(cmd(9, "next"), at: 61))
        #expect(host.admits(cmd(10, "next"), at: 62))
    }

    @Test("someone else's wrong PINs do not stop a phone that is already paired")
    func gateKeepsPairedPhone() {
        func press(_ id: Int, _ pin: String, _ from: String) -> RemoteCommand { RemoteCommand(id: id, verb: "next", pin: pin, from: from) }
        let host = Host()
        #expect(host.admits(press(1, "123456", "host")))
        for i in 1...RemoteGate.tries { #expect(!host.admits(press(i, "00000\(i)", "guest"), ran: 1)) }
        #expect(!host.admits(press(2, "123456", "guest"), ran: 1))
        #expect(host.admits(press(3, "123456", "host"), ran: 1))
    }

    @Test("a host who mistypes, or whose stream re-reads one bad command, is not locked out")
    func gateForgives() {
        let host = Host()
        for _ in 0..<20 { #expect(!host.admits(cmd(1, "next", "000000"))) }
        #expect(host.admits(cmd(2, "next")))
    }

    @Test("a source link opens only when it is a web page")
    func sourceLinks() {
        #expect(URL.webPage("https://en.wikipedia.org/wiki/Lydia") != nil)
        for bad in ["javascript:alert(1)", "file:///etc/hosts", "tel:911", "tidbitstrivia://quiz/x", "http://example.com", "https:", "/relative", ""] {
            #expect(URL.webPage(bad) == nil, "\(bad)")
        }
        #expect(URL.webPage(nil) == nil)
    }

    /// A refused PIN is answered, so the phone can say so.
    @Test func aWrongPinIsNamedAsRefused() {
        var gate = RemoteGate()
        #expect(gate.judge(cmd(1, "next", "000000"), pin: "123456", lastExecutedID: 0) == .wrongPIN)
        for i in 2...RemoteGate.tries { _ = gate.judge(cmd(i, "next", "00000\(i)"), pin: "123456", lastExecutedID: 0) }
        #expect(gate.judge(cmd(9, "next"), pin: "123456", lastExecutedID: 0) == .resting)
    }

    @Test func thePhoneSaysWhyItWasRefused() {
        let wrong = RemoteRefusal(id: 4, to: "me", reason: "pin")
        #expect(LiveRemote.refusalMessage(wrong, uid: "me", sentID: 4) == "The host refused that PIN.")
        #expect(LiveRemote.refusalMessage(RemoteRefusal(id: 4, to: "me", reason: "rest"), uid: "me", sentID: 4)
                == "Too many wrong PINs. Try again in a minute.")
        #expect(LiveRemote.refusalMessage(wrong, uid: "someone else", sentID: 4) == nil)
        #expect(LiveRemote.refusalMessage(wrong, uid: "me", sentID: 5) == nil)
    }
}
