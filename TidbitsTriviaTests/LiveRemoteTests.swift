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

    @Test("five wrong PINs rest the remote for a minute, then the right one works")
    func gate() {
        var gate = RemoteGate()
        let start = Date(timeIntervalSince1970: 1_000)
        for i in 1...RemoteGate.tries {
            #expect(!gate.admits(cmd(i, "next", "00000\(i)"), pin: "123456", lastExecutedID: 0, now: start))
        }
        #expect(!gate.admits(cmd(999, "next", ""), pin: "", lastExecutedID: 0, now: start.addingTimeInterval(1)))   // remote switched off
        #expect(!gate.admits(cmd(9, "next"), pin: "123456", lastExecutedID: 0, now: start.addingTimeInterval(59)))
        // The refused press stays refused; the next one runs.
        #expect(!gate.admits(cmd(9, "next"), pin: "123456", lastExecutedID: 0, now: start.addingTimeInterval(61)))
        #expect(gate.admits(cmd(10, "next"), pin: "123456", lastExecutedID: 0, now: start.addingTimeInterval(62)))
    }

    @Test("someone else's wrong PINs do not stop a phone that is already paired")
    func gateKeepsPairedPhone() {
        var gate = RemoteGate()
        let now = Date(timeIntervalSince1970: 1_000)
        func host(_ id: Int) -> RemoteCommand { RemoteCommand(id: id, verb: "next", pin: "123456", from: "host") }
        #expect(gate.admits(host(1), pin: "123456", lastExecutedID: 0, now: now))
        for i in 1...RemoteGate.tries {
            #expect(!gate.admits(RemoteCommand(id: i, verb: "next", pin: "00000\(i)", from: "guest"), pin: "123456", lastExecutedID: 1, now: now))
        }
        #expect(!gate.admits(RemoteCommand(id: 2, verb: "next", pin: "123456", from: "guest"), pin: "123456", lastExecutedID: 1, now: now))
        #expect(gate.admits(host(3), pin: "123456", lastExecutedID: 1, now: now))
    }

    @Test("a host who mistypes, or whose stream re-reads one bad command, is not locked out")
    func gateForgives() {
        var gate = RemoteGate()
        for _ in 0..<20 { #expect(!gate.admits(cmd(1, "next", "000000"), pin: "123456", lastExecutedID: 0)) }
        #expect(gate.admits(cmd(2, "next"), pin: "123456", lastExecutedID: 0))
    }

    @Test("a source link opens only when it is a web page")
    func sourceLinks() {
        #expect(URL.webPage("https://en.wikipedia.org/wiki/Lydia") != nil)
        for bad in ["javascript:alert(1)", "file:///etc/hosts", "tel:911", "tidbitstrivia://quiz/x", "http://example.com", "https:", "/relative", ""] {
            #expect(URL.webPage(bad) == nil, "\(bad)")
        }
        #expect(URL.webPage(nil) == nil)
    }
}
