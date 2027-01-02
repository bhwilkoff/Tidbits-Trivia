#if os(macOS)
import SwiftUI

/// "Join a game" on the Mac — the surface macOS never had.
///
/// PARITY.md has claimed "host from iOS/iPadOS/tvOS/Android AND web; **join from all
/// + the Mac**" since Decision 044. The Mac could not join anything: there was no
/// join view, no code box, and nothing that consumed `TIDBITS_LIVE_JOIN`. The Mac was
/// listed as a player in every cross-platform night run, sat on its Home screen, and
/// was reported as "device blind" — a false cell in the matrix, not a broken feature.
///
/// Deliberately the same Core client every other platform uses (`LivePlayerClient`,
/// the RTDB REST twin) rather than a Mac-specific path: a joiner that reached the room
/// by different code would prove nothing about what the other five platforms do.
///
/// Mac idiom, not the iPhone sheet resized (macOS-DESIGN §0): a real window-width
/// centred measure, keyboard-first (the code field takes focus, Return joins), and
/// Escape leaves. No `.plain` button styles — pointer hit targets stay chunky.
struct MacLiveJoinView_macOS: View {
    var initialCode: String = ""
    var onClose: () -> Void

    @State private var client = LivePlayerClient()
    @State private var code = ""
    @State private var team = ""
    @State private var formError: String?
    @FocusState private var codeFocused: Bool

    var body: some View {
        ZStack {
            Tidbits.Palette.bg.ignoresSafeArea()
            if client.joined { player } else { joinForm }
        }
        .frame(minWidth: 560, minHeight: 460)
        .onAppear {
            if code.isEmpty {
                code = initialCode.isEmpty ? LivePlayerClient.lastCode : initialCode.uppercased()
            }
            if team.isEmpty { team = LivePlayerClient.lastTeam }
            codeFocused = true
        }
        .task {
            // TIDBITS_LIVE_JOIN / TIDBITS_LIVE_NAME — the same driven-join hook every
            // other platform honours. Without it the Mac could be told to join and
            // would land on Home, which is exactly what a matrix run photographed.
            guard let c = DebugHooks.openLiveJoin, !client.joined else { return }
            code = c
            team = DebugHooks.liveJoinName ?? "Mac"
            // Retry the DRIVEN join. A person seeing "couldn't join" should be told
            // once and left to decide; a hook fires the instant the process launches,
            // which can be before the host's room has propagated — and a single
            // attempt then strands the Mac on an error screen while every other
            // device is in the room. Bounded, so a genuinely wrong code still fails.
            for attempt in 0..<5 {
                await resolve()
                if client.joined { break }
                if attempt < 4 { try? await Task.sleep(for: .seconds(3)) }
            }
        }
    }

    // MARK: - Join form

    private var joinForm: some View {
        VStack(spacing: 18) {
            Text("JOIN A GAME")
                .font(.system(size: 30, weight: .black, design: .rounded))
                .foregroundStyle(Tidbits.Palette.ink)
            Text("Enter the 4-letter code from the host's screen.")
                .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)

            TextField("CODE", text: $code)
                .textFieldStyle(.plain)
                .font(.system(size: 40, weight: .black, design: .monospaced))
                .multilineTextAlignment(.center)
                .focused($codeFocused)
                .frame(width: 260)
                .padding(.vertical, 10)
                .chunkyCard(fill: Tidbits.Palette.surface)
                .onChange(of: code) { _, new in
                    // The host shows an uppercase code; typing lowercase should still
                    // join rather than silently miss.
                    let clean = new.uppercased().filter { $0.isLetter || $0.isNumber }
                    if clean != new { code = String(clean.prefix(4)) }
                }

            TextField("Your team name", text: $team)
                .textFieldStyle(.plain)
                .font(Tidbits.TypeRamp.l3)
                .multilineTextAlignment(.center)
                .frame(width: 260)
                .padding(.vertical, 8)
                .chunkyCard(fill: Tidbits.Palette.surface)

            if let formError {
                Text(formError).font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.coralText)
            }

            HStack(spacing: 12) {
                Button("Cancel", action: onClose)
                    .buttonStyle(CompactButtonStyle(prominent: true))
                Button(client.joining ? "Joining…" : "Join") { Task { await resolve() } }
                    .buttonStyle(CompactButtonStyle(fill: Tidbits.Palette.coral,
                                                    textColor: Pop.coral.on, prominent: true))
                    .keyboardShortcut(.defaultAction)     // Return joins
                    .disabled(client.joining)
            }
        }
        .padding(36)
    }

    /// Confirm the room exists, then join. A miss is a clear not-found — the same
    /// contract as every other platform's join, so a wrong code never looks like a
    /// network failure.
    private func resolve() async {
        let c = code.uppercased().filter { $0.isLetter || $0.isNumber }
        let t = team.trimmingCharacters(in: .whitespaces)
        guard c.count >= 4 else { formError = "Enter the 4-letter code from the screen."; return }
        guard !t.isEmpty else { formError = "Enter a team name."; return }
        formError = nil
        await client.join(code: c, team: t)
        if !client.joined { formError = client.errorText ?? "No game found with that code." }
    }

    // MARK: - Playing

    private var player: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(team).font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
                    Text("CODE \(client.code)")
                        .font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(client.score)")
                        .font(.system(size: 26, weight: .black, design: .rounded))
                        .foregroundStyle(Tidbits.Palette.ink).monospacedDigit()
                    Text("points").font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft)
                }
                Button("Leave") { Task { await client.leave(); onClose() } }
                    .buttonStyle(CompactButtonStyle())
                    .padding(.leading, 10)
            }
            .padding(20)

            Spacer(minLength: 0)
            if client.ended || client.meta?.state == "ended" || client.pub?.phase == LiveRoom.Phase.ended {
                // The Mac joiner had no wrap at all: an ended frame drew as a question
                // with no words. Now the same wrap as every other joiner.
                ScrollView {
                    VStack(spacing: 14) {
                        Text("THAT'S A WRAP").font(Tidbits.TypeRamp.l5).foregroundStyle(Pop.coral.on)
                            .padding(.horizontal, 12).padding(.vertical, 5).background(Capsule().fill(Tidbits.Palette.coral))
                        Text("Final score: \(client.score)").font(.system(size: 26, weight: .black, design: .rounded)).foregroundStyle(Tidbits.Palette.ink)
                        LiveRecapView(book: client.recap).frame(maxWidth: 640)
                        Button("Done") { Task { await client.leave(); onClose() } }
                            .buttonStyle(CompactButtonStyle(fill: Tidbits.Palette.coral, textColor: Pop.coral.on, prominent: true))
                    }
                    .padding(20)
                }
            } else if let pub = client.pub {
                question(pub)
            } else {
                VStack(spacing: 10) {
                    ProgressView().controlSize(.large)
                    Text("Waiting for the host to start…")
                        .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.inkSoft)
                }
            }
            Spacer(minLength: 0)
        }
        .onExitCommand { Task { await client.leave(); onClose() } }
    }

    /// A2.14: the joker — a Picker of the rounds still ahead (a menu is the Mac's
    /// native pick control); once the pick's round has begun, a quiet line.
    @ViewBuilder private func macJokerCard(_ pub: LiveRoom.Pub) -> some View {
        let rounds = pub.jokerRounds ?? []
        let cur = client.jokerRound
        if let cur, !rounds.contains(where: { $0.index == cur }) {
            Text("Your joker: played on Round \(cur + 1) — every point there counts double")
                .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                .accessibilityIdentifier("live.jokerPlayed")
        } else if !rounds.isEmpty {
            HStack(spacing: 10) {
                Text(cur.map { "YOUR JOKER · ROUND \($0 + 1)" } ?? "YOUR JOKER").font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.coralText)
                Picker("", selection: Binding(get: { cur ?? -1 }, set: { v in if v >= 0 { Task { await client.playJoker(v) } } })) {
                    Text("Pick a round to double…").tag(-1)
                    ForEach(rounds, id: \.index) { r in Text(r.title).tag(r.index) }
                }
                .labelsHidden().frame(width: 260)
                .accessibilityIdentifier("live.joker")
            }
            .padding(10).frame(maxWidth: 640)
            .background(RoundedRectangle(cornerRadius: 12).fill(Tidbits.Palette.yellow.opacity(0.25)))
        }
    }

    @ViewBuilder
    private func question(_ pub: LiveRoom.Pub) -> some View {
        VStack(spacing: 16) {
            // Same eyebrow the other joiners show, built from the wire fields rather
            // than a convenience the Pub does not have.
            Text("ROUND \(pub.round) · \(pub.roundTitle.uppercased()) — Q\(pub.qNum)/\(pub.qTotal)")
                .font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft)
            Text(pub.prompt)
                .font(.system(size: 26, weight: .black, design: .rounded))
                .foregroundStyle(Tidbits.Palette.ink)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 640)
            if pub.picture != nil || pub.imageURL != nil {   // the question's picture (Decision 060: full version from the room node)
                LivePictureView(picture: pub.picture, fallback: pub.imageURL, code: client.code, maxHeight: 300, cornerRadius: 16)
                    .frame(maxWidth: 640)
            }
            macJokerCard(pub)   // A2.14: the joker
            if pub.phase == LiveRoom.Phase.reveal, pub.poll == true {   // A2.10
                Text("Thanks for voting — the room's pick is on the big screen.").font(Tidbits.TypeRamp.l4).foregroundStyle(Tidbits.Palette.mintText)
            }
            if pub.phase == LiveRoom.Phase.reveal, let story = pub.story, !story.isEmpty {
                Text(story).font(Tidbits.TypeRamp.l4).foregroundStyle(Tidbits.Palette.inkSoft)
                    .multilineTextAlignment(.center).frame(maxWidth: 640)
            }
            if pub.phase == LiveRoom.Phase.reveal, let src = pub.source, !src.title.isEmpty {
                LiveSourceLine(source: src)
            }
            if let m = pub.media {   // Decision 060: the host's clip, offered on a Mac joiner too
                LiveClipView(media: m, code: client.code).id(pub.qid + m.url).frame(maxWidth: 640)
            }

            answerSurface(pub).frame(maxWidth: 640)

            Text(client.hasAnswered ? "Answer locked in."
                 : pub.locked == true ? "Answers locked — pencils down!"
                 : pub.options != nil ? "Click your answer." : "Answer below.")
                .font(Tidbits.TypeRamp.l5).foregroundStyle(pub.locked == true && !client.hasAnswered ? Tidbits.Palette.coral : Tidbits.Palette.inkSoft)
        }
        .padding(24)
    }

    /// Every answer shape, the same views the iPhone uses (Core `LiveAnswerViews`).
    /// Until 2026-09-10 the Mac joiner drew multiple choice and nothing else, so a
    /// Name It question read "Click your answer." over an empty space.
    @ViewBuilder private func answerSurface(_ pub: LiveRoom.Pub) -> some View {
        let revealed = pub.phase == LiveRoom.Phase.reveal
        let locked = revealed || client.hasAnswered || pub.locked == true
        if pub.board != nil, pub.phase == LiveRoom.Phase.board {
            Text("The room is picking a category — watch the big screen.").font(Tidbits.TypeRamp.l4).foregroundStyle(Tidbits.Palette.inkSoft)
        } else if pub.buzz == true, !revealed {
            if locked {
                Text("Buzzed — wait for the host").font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.mintText)
            } else {
                Button { Task { await client.submitBuzz() } } label: {
                    Text("BUZZ").font(.system(size: 40, weight: .black, design: .rounded)).frame(maxWidth: .infinity).padding(.vertical, 24)
                }
                .buttonStyle(ChunkyButtonStyle(fill: Tidbits.Palette.coral, textColor: Pop.coral.on))
            }
        } else if let n = pub.numeric {
            LiveNumericAnswer(spec: n, locked: locked) { v in Task { await client.submit(number: v) } }.id(pub.qid)
        } else if let items = pub.orderItems, !items.isEmpty {
            LiveOrderingAnswer(items: items, locked: locked) { o in Task { await client.submit(order: o) } }.id(pub.qid)
        } else if let keys = pub.matchKeys, let values = pub.matchValues, !keys.isEmpty {
            LiveMatchingAnswer(keys: keys, values: values, locked: locked) { pr in Task { await client.submit(pairs: pr) } }.id(pub.qid)
        } else if pub.enumTarget != nil {
            LiveEnumerateAnswer(target: pub.enumTarget ?? 0, locked: locked) { l in Task { await client.submit(list: l) } }.id(pub.qid)
        } else if let options = pub.options, !options.isEmpty {
            // Two columns: a Mac window is wide, and a single stacked column of four
            // options wastes the measure the platform actually has.
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                                GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(Array(options.enumerated()), id: \.offset) { i, opt in
                    let correct = revealed && pub.poll != true && pub.answerIndex == i
                    let chosen = client.chosen == i
                    Button { Task { await client.submit(choice: i) } } label: {
                        Text(opt).font(Tidbits.TypeRamp.l3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 12).padding(.horizontal, 14)
                    }
                    .buttonStyle(ChunkyButtonStyle(
                        fill: correct ? Tidbits.Palette.mint : chosen ? Tidbits.Palette.coral : Tidbits.Palette.surface,
                        textColor: correct ? Pop.mint.on : chosen ? Pop.coral.on : Tidbits.Palette.ink))
                    .disabled(locked)
                }
            }
        } else {
            LiveTextAnswer(locked: locked) { t in Task { await client.submit(text: t) } }.id(pub.qid)
        }
    }
}
#endif
