#if os(iOS)
import SwiftUI

/// Unified "Join a game" on iPhone/iPad. One code box joins any room on the shared
/// Firebase RTDB backend (`live/{code}`) — a Mac-hosted **Tidbits Live** event OR a
/// casual **Trivia Night** hosted from any device (owner architecture: both ride one
/// backend). Renders on the shared `LivePlayerClient` (native twin of js/live.js).
/// Same verb; the player never has to know which product hosts them.
struct LiveJoinView: View {
    var initialCode: String = ""
    @Environment(\.dismiss) private var dismiss
    /// Regular width = iPad (and a wide iPhone in landscape). The live player was
    /// a phone layout stretched across 12.9 inches: full-bleed question text at a
    /// ludicrous measure, four options in one tall column, and everything jammed
    /// against the top with the bottom half of the display empty.
    @Environment(\.horizontalSizeClass) private var hSize
    private var isWide: Bool { hSize == .regular }
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var client = LivePlayerClient()
    @State private var code = ""
    @State private var team = ""
    /// G7: the teams already in the room, fetched once the code is complete.
    @State private var roomTeams: [RosterTeam] = []
    @State private var probing = false
    @State private var formError: String?
    /// G6: the host's phone as a remote (native twin of the web's Host remote link).
    @State private var showRemote = false
    /// iOS-DESIGN §13.5: the room the player has, the scroll view's height (to centre a
    /// short round without clipping a tall one), and where the fold crosses the columns.
    @State private var room: CGSize = .zero
    @State private var scrollHeight: CGFloat = 0
    @State private var formHeight: CGFloat = 0
    @State private var fold: ClosedRange<CGFloat>?
    /// The question beside its answers in a window that is regular width and wider than
    /// tall (the open iPhone Duo in landscape is 951 x 669): stacked, the answers fell
    /// below the first screen.
    private var twoColumns: Bool {
        ReadableWidth.allowsTwoColumns(hSize: hSize, width: room.width, typeSize: typeSize) && room.width > room.height
    }

    var body: some View {
        ZStack {
            Tidbits.Palette.bg.ignoresSafeArea()
            if client.joined { player } else { joinForm }
        }
        .onAppear {
            if code.isEmpty { code = initialCode.isEmpty ? LivePlayerClient.lastCode : initialCode.uppercased() }
            if team.isEmpty { team = LivePlayerClient.lastTeam }
        }
        .interactiveDismissDisabled(client.joined)
        .onChange(of: scenePhase) { _, phase in   // Wave C: flag leaving the app mid-question (soft cheat signal)
            if phase != .active, client.pub?.phase == LiveRoom.Phase.question, !client.hasAnswered { client.blurred = true }
        }
        .sheet(isPresented: $showRemote) { LiveRemoteView(initialCode: code) }
        .task { if DebugHooks.liveRemote != nil { showRemote = true } }   // G6 harness
        .task {
            // CI/device hook: auto-resolve a known room to verify the flow headless.
            if ProcessInfo.processInfo.environment["TIDBITS_LIVE_AUTOJOIN"] == "1",
               !initialCode.isEmpty, !client.joined {
                // TIDBITS_LIVE_NAME first: a hard-coded "iOS Tester" meant the iPhone
                // and the iPad joined a room under the SAME name — two rows the host
                // cannot tell apart, and a join count that read "3 of 4 landed" when
                // all four had. Android's twin (tidbits_live_name) already took a name.
                code = initialCode
                // Same rule as tvOS: the hook wins over whatever this device joined as
                // last time, or a device silently keeps an old identity.
                team = DebugHooks.liveJoinName ?? "iOS Tester"
                await resolve()
            }
        }
    }

    /// Confirm a room exists at this code, then join it (Live event or Trivia
    /// Night — same backend). A miss is a clear not-found, not a silent LAN search.
    private func resolve() async {
        let c = code.uppercased().filter { $0.isLetter || $0.isNumber }
        let t = team.trimmingCharacters(in: .whitespaces)
        guard c.count >= 4 else { formError = "Enter the 4-letter code from the screen."; return }
        guard !t.isEmpty else { formError = "Enter a team name."; return }
        formError = nil; probing = true
        let exists = (try? await FirebaseRTDB.shared.exists("\(LiveRoom.path(c))/meta")) ?? false
        probing = false
        if exists { await client.join(code: c, team: t) }
        else { formError = "No game found for that code. Check it and try again." }
    }

    // MARK: Join

    private var joinForm: some View {
        // A scroll view, centred: in a short window with the keyboard up (the open iPhone
        // Duo on its side) a fixed column of Spacers squeezed the fields off screen.
        ScrollView {
        VStack(spacing: 16) {
            Text("TIDBITS LIVE")
                .font(Tidbits.TypeRamp.l5).foregroundStyle(Pop.coral.on)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(Capsule().fill(Tidbits.Palette.coral))
                .overlay(Capsule().strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
            Text("Join the game").scaledFont(30, weight: .black, design: .rounded).foregroundStyle(Tidbits.Palette.ink)
            Text("Enter a host's code — a Tidbits Live event or a nearby Trivia Night.").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft).multilineTextAlignment(.center)
            TextField("CODE", text: $code)
                .textInputAutocapitalization(.characters).autocorrectionDisabled()
                .multilineTextAlignment(.center).scaledFont(30, weight: .black, design: .monospaced)
                .kerning(8).padding(16)
                .background(RoundedRectangle(cornerRadius: 14).fill(Tidbits.Palette.surface))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
                .onChange(of: code) { _, v in
                    let c = v.uppercased().filter { $0.isLetter || $0.isNumber }
                    if c != v { code = String(c.prefix(4)) } else if c.count > 4 { code = String(c.prefix(4)) }
                }
            TextField("Your team name", text: $team)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 14).fill(Tidbits.Palette.surface))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
                .onChange(of: code) { _, v in
                    // Look the room up as soon as the code is complete, so the
                    // teams are on screen BEFORE the player commits to a name.
                    guard v.count == 4 else { roomTeams = []; return }
                    Task { roomTeams = await client.existingTeams(code: v) }
                }
            // G7: the teams already in the room. Without this a second phone at a
            // table has no way to know its table is here — it types the name
            // slightly differently, or does not think to type it at all, and the
            // table plays as two teams with a split score.
            if !roomTeams.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Already playing — tap to join your table")
                        .font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(roomTeams) { t in
                                Button {
                                    team = t.name   // the LEADER's spelling, so the row stays one team
                                } label: {
                                    Text(t.size == 1 ? t.name : "\(t.name) · \(t.size)")
                                        .font(Tidbits.TypeRamp.l6)
                                        .padding(.horizontal, 12).padding(.vertical, 8)
                                        .background(Capsule().fill(Tidbits.Palette.surface))
                                        .overlay(Capsule().strokeBorder(Tidbits.Palette.border, lineWidth: 2))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            if let e = formError ?? client.errorText {
                Text(e).font(Tidbits.TypeRamp.l5).foregroundStyle(.red)
            }
            Button {
                Task { await resolve() }
            } label: {
                Text(probing || client.joining ? "Joining…" : "Join").frame(maxWidth: .infinity)
            }
            .buttonStyle(ChunkyButtonStyle(fill: Tidbits.Palette.coral, textColor: Pop.coral.on))
            .disabled(client.joining || probing)
            Button { dismiss() } label: { Text("Cancel").expandedHitTarget() }
                .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft).padding(.top, 4)
            Button { showRemote = true } label: {   // G6: the host drives the night from this phone
                Label("Hosting? Drive the night from this device", systemImage: "iphone.radiowaves.left.and.right")
                    .font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.blueText)
                    .expandedHitTarget()
            }
            .accessibilityIdentifier("live.hostRemote")
        }
        .padding(24)
        .readableColumn(ReadableWidth.control)
        .centredInScroll(formHeight)
        }
        .scrollBounceBehavior(.basedOnSize)
        .readsHeight($formHeight)
    }

    // MARK: Play

    private var player: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 16) {
                    if client.ended {
                        endedView
                    } else if let p = client.pub, p.phase != LiveRoom.Phase.ended, client.meta?.state != "ended" {
                        questionView(p)
                    } else if client.meta?.state == "ended" || client.pub?.phase == LiveRoom.Phase.ended {
                        endedView
                    } else {
                        lobbyView
                    }
                }
                .padding(isWide ? 32 : 20)
                // A capped measure, centred. Reading a clue set across the full
                // width of a 12.9" display is the classic stretched-phone tell.
                .frame(maxWidth: isWide ? (twoColumns ? ReadableWidth.twoColumns : 900) : .infinity)
                .frame(maxWidth: .infinity)
                // Centre the column in the window instead of pinning it to the
                // top over an empty lower half. A minimum height, never a fixed one:
                // the fixed one clipped a round taller than a short window, and as a
                // conditional modifier it rebuilt the answer field (and lost a typed
                // answer) whenever the size class changed on a fold (§13.3).
                .centredInScroll(isWide ? scrollHeight : 0)
            }
            .readsHeight($scrollHeight)
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { room = $0 }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(team.isEmpty ? "Your team" : team).font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink).lineLimit(2)
                Text("CODE \(client.code)").scaledFont(12, weight: .heavy, design: .monospaced).foregroundStyle(Tidbits.Palette.inkSoft)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                Text("\(client.score)").scaledFont(26, weight: .black, design: .rounded).foregroundStyle(Tidbits.Palette.ink)
                Text("points").font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft)
            }
            Button { Task { await client.leave(); dismiss() } } label: {
                Image(systemName: "xmark").scaledFont(13, weight: .bold).foregroundStyle(Tidbits.Palette.ink)
                    .frame(width: 34, height: 34).background(Circle().fill(Tidbits.Palette.surface)).overlay(Circle().strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
                    .padding(5).contentShape(Rectangle()).padding(-5)   // §14.6: a 44pt target
            }
            .accessibilityLabel("Leave game")
        }
        .padding(16)
        // §14.3: a dense strip over the question; it stops growing at AX2.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var lobbyView: some View {
        VStack(spacing: 10) {
            Text("YOU'RE IN").font(Tidbits.TypeRamp.l5).foregroundStyle(Pop.mint.on)
                .padding(.horizontal, 12).padding(.vertical, 5).background(Capsule().fill(Tidbits.Palette.mint))
            Text("Waiting for the host to start…").scaledFont(22, weight: .black, design: .rounded).foregroundStyle(Tidbits.Palette.ink).multilineTextAlignment(.center)
            Text("Keep this open — questions appear here.").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
        }
        .padding(.top, 40)
    }

    private var endedView: some View {
        VStack(spacing: 10) {
            Text("THAT'S A WRAP").font(Tidbits.TypeRamp.l5).foregroundStyle(Pop.coral.on)
                .padding(.horizontal, 12).padding(.vertical, 5).background(Capsule().fill(Tidbits.Palette.coral))
            Text("Final score: \(client.score)").scaledFont(26, weight: .black, design: .rounded).foregroundStyle(Tidbits.Palette.ink)
            LiveRecapView(book: client.recap)   // the learning payoff, before the social one
            if !client.coplayers.isEmpty { coplayersView }
            Button("Done") { Task { await client.leave(); dismiss() } }
                .buttonStyle(ChunkyButtonStyle(fill: Tidbits.Palette.coral, textColor: Pop.coral.on)).padding(.top, 8)
        }
        .padding(.top, 40)
    }

    /// L5 social graph: "Add the people you played with" — the captured co-players → the private friend graph.
    private var coplayersView: some View {
        let store = PlayerIdentityStore.shared
        return VStack(spacing: 6) {
            Text("Add the people you played with").font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft)
            ForEach(client.coplayers) { c in
                HStack {
                    Text(c.name).fontWeight(.semibold).foregroundStyle(Tidbits.Palette.ink)
                    Spacer()
                    if store.isFriend(c.uid) {
                        Text("Added").font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft)
                    } else {
                        Button("Add") { Task { await store.addFriend(uid: c.uid, name: c.name) } }
                            .buttonStyle(.borderless).foregroundStyle(Tidbits.Palette.blueText)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Tidbits.Palette.surface))
            }
        }
        .frame(maxWidth: 320).padding(.top, 6)
    }

    @ViewBuilder private func questionView(_ p: LiveRoom.Pub) -> some View {
        let revealed = p.phase == LiveRoom.Phase.reveal
        // A3.14: on a break the question is GONE, not merely covered. A prompt still on
        // screen is a prompt a table answers late, and the host has to un-score it.
        if p.onBreak == true {
            LiveBreakCard(until: p.breakUntil, offsetMS: client.hostOffsetMS)
        } else {
        // ONE layout in every window (§13.3): the answer side keeps its identity, and a
        // typed or half-ordered answer with it, when the Duo folds or unfolds.
        ColumnsLayout(twoColumns: twoColumns, spacing: 14, alignment: .leading, fold: twoColumns ? fold : nil) {
        VStack(alignment: .leading, spacing: 14) {
            Text("ROUND \(p.round) · \(p.roundTitle.uppercased()) — Q\(p.qNum)/\(p.qTotal)")
                .scaledFont(isWide ? 16 : 15, weight: isWide ? .heavy : .bold, design: .rounded,
                            relativeTo: .subheadline, monospacedDigit: !isWide)
                .foregroundStyle(Tidbits.Palette.inkSoft)
            // G4: a player who joined mid-round never heard the host announce the
            // letter, so the rule rides the wire rather than the room's memory.
            if let l = p.letter, let ch = l.first {
                Text(LiveLetterRound.banner(for: ch))
                    .font(Tidbits.TypeRamp.l6.weight(.heavy))
                    .foregroundStyle(Tidbits.Palette.coralText)
            }
            if p.picture != nil || p.imageURL != nil {   // Decision 060: the full picture from the room node, the small fallback meanwhile
                LivePictureView(picture: p.picture, fallback: p.imageURL, code: client.code, maxHeight: 240)
            }
            // Decision 060: the host's clip, offered here too. Keyed on the
            // question + url so a new question gets a fresh player.
            if let m = p.media {
                LiveClipView(media: m, code: client.code).id(p.qid + m.url)
            }
            // 24pt is a phone size read at arm's length; a 12.9" iPad is held
            // further away and usually shared, so the clue carries at 34.
            if let pts = p.points, pts > 1 {   // A2.11: a double-points round
                Text("WORTH \(pts) PTS").font(.caption.weight(.heavy)).foregroundStyle(Pop.coral.on)
                    .padding(.horizontal, 10).padding(.vertical, 3).background(Capsule().fill(Tidbits.Palette.coral))
                    .accessibilityIdentifier("live.worth")
            }
            Text(p.prompt)
                .scaledFont(twoColumns ? 28 : (isWide ? 34 : 24), weight: .black, design: .rounded, relativeTo: .title)
                .foregroundStyle(Tidbits.Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let d = p.deadline, !revealed { countdownView(d) }   // Wave A: on-screen timer
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        VStack(alignment: .leading, spacing: 14) {
            if p.wager == true, !revealed { wagerStepper() }        // Wave A: wager round
            jokerCard(p)                                             // A2.14: the joker
            answerSurface(p, revealed: revealed)
            statusNote(p, revealed: revealed)
            if revealed, let story = p.story, !story.isEmpty {   // Wave A: the story behind the answer
                Text(story)
                    .font(Tidbits.TypeRamp.l4).foregroundStyle(Tidbits.Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Tidbits.Palette.surface))
            }
            if revealed, let src = p.source, !src.title.isEmpty {   // the charter: where the fact came from
                LiveSourceLine(source: src)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .secondColumn()
        }
        .readsFold($fold)
        }
    }

    /// A2.14: the joker — ONE round of the night this table doubles, named before it
    /// starts. A menu of the rounds still ahead while the host offers any; once the
    /// pick's round has begun it reads as played and cannot move.
    @ViewBuilder private func jokerCard(_ p: LiveRoom.Pub) -> some View {
        let rounds = p.jokerRounds ?? []
        let cur = client.jokerRound
        if let cur, !rounds.contains(where: { $0.index == cur }) {
            VStack(alignment: .leading, spacing: 4) {
                Text("YOUR JOKER").font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.coralText)
                Text("Played on Round \(cur + 1) — every point there counts double.")
                    .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).stroke(Tidbits.Palette.border, style: StrokeStyle(lineWidth: 2, dash: [6])))
            .accessibilityIdentifier("live.jokerPlayed")
        } else if !rounds.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(cur.map { "YOUR JOKER · ROUND \($0 + 1)" } ?? "YOUR JOKER").font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.coralText)
                Menu {
                    ForEach(rounds, id: \.index) { r in
                        Button(r.title) { Task { await client.playJoker(r.index) } }
                    }
                } label: {
                    HStack {
                        Text(cur.flatMap { c in rounds.first { $0.index == c } }?.title ?? "Pick a round to double…")
                            .scaledFont(17, weight: .bold, design: .rounded).foregroundStyle(Tidbits.Palette.ink)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").foregroundStyle(Tidbits.Palette.inkSoft)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Tidbits.Palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Tidbits.Palette.ink, lineWidth: 2))
                }
                .accessibilityIdentifier("live.joker")
                Text("Every point your table scores in that round counts double. Pick before it starts.")
                    .font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Tidbits.Palette.yellow.opacity(0.25)))
        }
    }

    /// Wave A: the stake input on a wager question — bet 0…your score.
    @ViewBuilder private func wagerStepper() -> some View {
        let maxBet = max(0, client.score)
        VStack(alignment: .leading, spacing: 6) {
            Text("YOUR WAGER").font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.coralText)
            Stepper(value: Binding(get: { min(client.wager, maxBet) }, set: { client.wager = $0 }),
                    in: 0...maxBet, step: max(1, maxBet / 10)) {
                Text("\(min(client.wager, maxBet)) of \(maxBet) pts")
                    .scaledFont(22, weight: .black, design: .rounded).foregroundStyle(Tidbits.Palette.ink)
            }
            .disabled(maxBet == 0)
            if maxBet == 0 { Text("No points to wager yet.").font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft) }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Tidbits.Palette.coral.opacity(0.12)))
    }

    /// G5 — what a phone shows while the room picks a cell. A table at the back
    /// cannot always see the projector, so the grid rides the wire too.
    @ViewBuilder private func boardWait(_ b: LiveRoom.BoardPub) -> some View {
        VStack(spacing: 12) {
            Text(b.chooser.map { "\($0) picks" } ?? "Pick a category")
                .font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.coralText)
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow {
                    ForEach(b.categories, id: \.self) { c in
                        Text(c).font(Tidbits.TypeRamp.l6).lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(Tidbits.Palette.inkSoft)
                    }
                }
                ForEach(b.tiers, id: \.self) { t in
                    GridRow {
                        ForEach(Array(b.categories.enumerated()), id: \.offset) { i, _ in
                            let played = b.taken.contains("\(i):\(t)")
                            Text("\(t * 100)")
                                .font(Tidbits.TypeRamp.l4).monospacedDigit()
                                .foregroundStyle(played ? Tidbits.Palette.inkSoft.opacity(0.4) : Tidbits.Palette.ink)
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Tidbits.Palette.surface))
                        }
                    }
                }
            }
            Text("\(b.remaining) left · \(b.points) points on the board")
                .font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft)
        }
        // §14.3: a categories x tiers board cannot reflow without stopping being a
        // board; it stops growing at AX1 (the big screen carries the same grid).
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// Wave A: the shared countdown, ticking to the host's deadline (coral at ≤5s).
    @ViewBuilder private func countdownView(_ deadlineMs: Int) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let remaining = (LiveClock.secondsRemaining(deadlineMS: deadlineMs, offsetMS: client.hostOffsetMS) ?? 0) * 1000
            let secs = Int((Double(remaining) / 1000).rounded(.up))
            Text(secs >= 60 ? String(format: "%d:%02d", secs / 60, secs % 60) : "\(secs)s")
                .scaledFont(32, weight: .black, design: .rounded).monospacedDigit()
                .foregroundStyle(secs <= 5 ? Tidbits.Palette.coral : Tidbits.Palette.inkSoft)
        }
    }

    /// The right input for the question's type. The host auto-scores each on reveal.
    @ViewBuilder private func answerSurface(_ p: LiveRoom.Pub, revealed: Bool) -> some View {
        let locked = revealed || client.hasAnswered || p.locked == true
        // G5: the pick-a-category grid is up, so no question is being asked. The
        // answer UI must be GONE, not merely disabled — before this the phones kept
        // the PREVIOUS question with its buttons live while the room was choosing.
        if let b = p.board, p.phase == LiveRoom.Phase.board {
            boardWait(b)
        } else
        // G1: on a BUZZ round the whole answer UI is ONE button, and the normal
        // answer UI must be GONE — a player who can both buzz and answer has two
        // ways in and the host adjudicates the wrong one. Empty payload: the answer
        // is said out loud to the room, so the wire carries only who was first,
        // ordered by the SERVER stamp.
        if p.buzz == true, !revealed {
            if locked {
                Text("Buzzed — wait for the host")
                    .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.mintText)
                    .frame(maxWidth: .infinity).padding(.vertical, 28)
            } else {
                Button { Task { await client.submitBuzz() } } label: {
                    Text("BUZZ")
                        .scaledFont(46, weight: .black, design: .rounded)
                        .frame(maxWidth: .infinity).padding(.vertical, 34)
                }
                .buttonStyle(.borderedProminent).tint(Tidbits.Palette.coral)
            }
        } else if let n = p.numeric {
            LiveNumericAnswer(spec: n, locked: locked) { v in Task { await client.submit(number: v) } }.id(p.qid)
        } else if let items = p.orderItems, !items.isEmpty {
            LiveOrderingAnswer(items: items, locked: locked) { o in Task { await client.submit(order: o) } }.id(p.qid)
        } else if let keys = p.matchKeys, let values = p.matchValues, !keys.isEmpty {
            LiveMatchingAnswer(keys: keys, values: values, locked: locked) { pr in Task { await client.submit(pairs: pr) } }.id(p.qid)
        } else if p.enumTarget != nil {
            LiveEnumerateAnswer(target: p.enumTarget ?? 0, locked: locked) { l in Task { await client.submit(list: l) } }.id(p.qid)
        } else if let options = p.options, !options.isEmpty {
            // Two columns on iPad. Four full-width rows down a 12.9" screen is a
            // lot of travel for a tap and reads as a phone list that grew; a 2x2
            // grid is the shape a quiz answer set actually wants at this size.
            if isWide && !twoColumns {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14),
                                    GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    ForEach(Array(options.enumerated()), id: \.offset) { i, opt in
                        optionButton(i, opt, p: p, revealed: revealed)
                    }
                }
            } else {
                ForEach(Array(options.enumerated()), id: \.offset) { i, opt in
                    optionButton(i, opt, p: p, revealed: revealed)
                }
            }
        } else {
            LiveTextAnswer(locked: locked) { t in Task { await client.submit(text: t) } }.id(p.qid)
        }
    }

    private func optionButton(_ i: Int, _ opt: String, p: LiveRoom.Pub, revealed: Bool) -> some View {
        let chosen = client.chosen == i
        let correct = revealed && p.poll != true && p.answerIndex == i
        let wrong = revealed && p.poll != true && chosen && p.answerIndex != i
        let fill: Color = correct ? Tidbits.Palette.mint : wrong ? Tidbits.Palette.wrongTint : chosen ? Tidbits.Palette.blue.opacity(0.18) : Tidbits.Palette.surface
        return Button { Task { await client.submit(choice: i) } } label: {
            HStack(spacing: 12) {
                Text("\(i + 1)").scaledFont(isWide ? 19 : 15, weight: .black, relativeTo: .subheadline).glyphGrowthCap().foregroundStyle(Tidbits.Palette.onInk)
                    .frame(width: 26, height: 26).background(RoundedRectangle(cornerRadius: 8).fill(Tidbits.Palette.ink))
                Text(opt)
                    .scaledFont(isWide ? 24 : 17, weight: isWide ? .semibold : .bold, design: .rounded,
                                relativeTo: .headline)
                    .foregroundStyle(correct ? Pop.mint.on : Tidbits.Palette.ink)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).chunkyCard(fill: fill)
        }
        .buttonStyle(.plain)
        .disabled(revealed || client.hasAnswered || p.locked == true)
    }

    @ViewBuilder private func statusNote(_ p: LiveRoom.Pub, revealed: Bool) -> some View {
        // G1: a buzz round has no per-player answer, so the ordinary note reads
        // its own state wrong -- `chosen` stays nil even when the player HAS
        // buzzed, and the reveal then told them "No answer submitted." The host
        // calls a buzz round out loud, so the note just says who speaks next.
        let note: (String, Color) = p.buzz == true
            ? (revealed ? ("The host has the answer.", Tidbits.Palette.inkSoft)
               : client.hasAnswered ? ("Buzzed — wait for the host.", Tidbits.Palette.mint)
               : ("First to buzz answers out loud.", Tidbits.Palette.inkSoft))
            : revealed && p.poll == true ? ("Thanks for voting — the room's pick is on the big screen.", Tidbits.Palette.mint)   // A2.10
            : revealed
            ? (p.options == nil   // a typed / numeric / ordered answer is scored by the HOST — nil == nil read as "Correct!" on an unanswered Name-It
               ? (client.hasAnswered ? ("Answer sent — the host scores it.", Tidbits.Palette.mint) : ("No answer submitted.", Tidbits.Palette.inkSoft))
               : client.chosen == p.answerIndex ? ("Correct!", Tidbits.Palette.mint) : client.chosen == nil ? ("No answer submitted.", Tidbits.Palette.inkSoft) : ("Not this time.", .red))
            : (client.hasAnswered ? ("Locked in — waiting for the reveal…", Tidbits.Palette.mint)
               : p.locked == true ? ("Answers locked — pencils down!", Tidbits.Palette.coral) : ("Tap your answer.", Tidbits.Palette.inkSoft))
        Text(note.0).font(Tidbits.TypeRamp.l4).foregroundStyle(note.1).frame(maxWidth: .infinity).padding(.top, 6)
    }
}

#endif
