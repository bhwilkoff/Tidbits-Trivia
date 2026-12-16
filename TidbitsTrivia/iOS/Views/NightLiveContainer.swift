#if os(iOS)
import SwiftUI
import SwiftData

/// Runs a NETWORKED Trivia Night on this device (Decision 033) — host or joiner.
/// The `LiveNight` coordinator owns the role + transport and drives the shared
/// `GameEngine`; this view just renders the right stage: a join form (joiner,
/// pre-join), the lobby, the live game (the same `GamePlayView` every mode uses,
/// with `live` wired in), and the final standings.
struct NightLiveContainer: View {
    @State private var live: LiveNight
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var recorded = false
    @State private var didAutoJoin = false
    @State private var code = NightClient.lastCode
    @State private var name = NightClient.lastName
    /// When the unified "Join a game" front has already collected a code+name and
    /// the RTDB probe missed (so this is a LAN night), auto-submit the join so the
    /// player doesn't re-enter it. nil = show the join form as usual.
    private let autoJoin: (code: String, name: String)?

    /// Host a night others can join — opens the room immediately (the lobby shows
    /// the code while joiners arrive).
    init(hosting plan: NightPlan, category: TriviaCategory, engine: GameEngine, hostName: String) {
        _live = State(wrappedValue: LiveNight(hostingPlan: plan, category: category, hostName: hostName, engine: engine))
        self.autoJoin = nil
    }

    /// Join a night someone else is hosting.
    init(joining engine: GameEngine, autoJoin: (code: String, name: String)? = nil) {
        _live = State(wrappedValue: LiveNight(joiningEngine: engine))
        self.autoJoin = autoJoin
    }

    /// Run a prebuilt night (online Quick Match hands one over with GameKit
    /// transports already wired — Decision 039).
    init(live: LiveNight) {
        _live = State(wrappedValue: live)
        self.autoJoin = nil
    }

    private var game: GameEngine { live.engine }
    private var joinerNeedsToJoin: Bool {
        live.role == .joiner && live.client?.status != .joined
    }

    var body: some View {
        ZStack {
            Tidbits.Palette.bg.ignoresSafeArea()
            if joinerNeedsToJoin {
                joinFlow
            } else {
                switch live.stage {
                case .lobby:    lobby
                case .playing:  GamePlayView(game: game, live: live, onQuit: close)
                case .finished: finish
                }
            }
        }
        .task {
            guard let aj = autoJoin, !didAutoJoin else { return }
            didAutoJoin = true
            code = aj.code; name = aj.name
            live.join(code: aj.code, name: aj.name)
        }
    }

    // MARK: Joiner — find + join a room

    @ViewBuilder private var joinFlow: some View {
        switch live.client?.status ?? .idle {
        case .searching, .connecting: connecting
        default: joinForm
        }
    }

    private var joinForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Join a Night").font(Tidbits.TypeRamp.l1).foregroundStyle(Tidbits.Palette.ink)
                    Spacer()
                    Button("Close") { close() }.tint(Tidbits.Palette.inkSoft)
                }
                Text("Enter the code the host is showing").font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.inkSoft)
                TextField("CODE", text: $code)
                    .scaledFont(40, weight: .black, design: .rounded)
                    .multilineTextAlignment(.center)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .onChange(of: code) { _, v in code = String(v.uppercased().prefix(4)) }
                    .padding(16).chunkyCard(fill: Tidbits.Palette.surface).padding(.trailing, Tidbits.Metric.shadowOffset)
                TextField("Your name", text: $name)
                    .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                    .textInputAutocapitalization(.words)
                    .padding(16).chunkyCard(fill: Tidbits.Palette.surface).padding(.trailing, Tidbits.Metric.shadowOffset)
                if case .failed(let msg) = live.client?.status {
                    Label(msg, systemImage: "exclamationmark.triangle.fill")
                        .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.coralText)
                }
                Button("Join") { live.join(code: code, name: name) }
                    .buttonStyle(ChunkyButtonStyle(fill: Tidbits.Palette.coral, textColor: Pop.coral.on))
                    .disabled(code.count < 4)
                Text("On the same Wi-Fi as the host. You'll be asked to allow local-network access.")
                    .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
            }
            .padding(Tidbits.Metric.pad)
            .readableColumn(ReadableWidth.control)          // §13.6
        }
    }

    private var connecting: some View {
        VStack(spacing: 18) {
            ProgressView().controlSize(.large).tint(Tidbits.Palette.ink)
            Text(live.client?.status == .searching ? "Finding the room…" : "Connecting…")
                .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.inkSoft)
            Button("Cancel") { close() }.tint(Tidbits.Palette.inkSoft)
        }
    }

    // MARK: Lobby

    private var lobby: some View {
        ScrollView {
            VStack(spacing: 22) {
                HStack {
                    Button(action: close) {
                        Image(systemName: "xmark").scaledFont(16, weight: .black).expandedHitTarget(horizontal: 14, vertical: 14)
                    }
                    .tint(Tidbits.Palette.ink)
                    .accessibilityLabel("Leave")
                    Spacer()
                    Text("TRIVIA NIGHT").font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.inkSoft).kerning(1)
                    Spacer()
                    Color.clear.frame(width: 38, height: 1)
                }
                if live.role == .host && !live.autoPace {
                    VStack(spacing: 6) {
                        Text("SCAN-FREE JOIN CODE").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                        Text(live.roomCode).scaledFont(64, weight: .black, design: .rounded)
                            .foregroundStyle(Tidbits.Palette.ink).kerning(4)
                            .lineLimit(1).minimumScaleFactor(0.5)   // a code shrinks; it never truncates
                        Text("Others open Tidbits → Join a Night and enter this code.")
                            .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(20)
                    .chunkyCard(fill: Tidbits.Palette.bgDeep).padding(.trailing, Tidbits.Metric.shadowOffset)
                } else if live.autoPace {
                    Text("Match found").font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
                } else {
                    Text(live.roomName.isEmpty ? "You're in" : "You're in · \(live.roomName)")
                        .font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
                }

                rosterList

                if live.role == .host && live.autoPace {
                    HStack(spacing: 10) {
                        ProgressView().tint(Tidbits.Palette.inkSoft)
                        Text("Starting…").font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.inkSoft)
                    }
                } else if live.role == .host {
                    Button("Start the Night") { Task { await live.startNight() } }
                        .buttonStyle(ChunkyButtonStyle(fill: Tidbits.Palette.coral, textColor: Pop.coral.on))
                    Text("You'll play too — answer on this device, then reveal for everyone.")
                        .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft).multilineTextAlignment(.center)
                } else {
                    HStack(spacing: 10) {
                        ProgressView().tint(Tidbits.Palette.inkSoft)
                        Text("Waiting for the host to start…").font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.inkSoft)
                    }
                }
            }
            .padding(Tidbits.Metric.pad)
            .readableColumn()          // §13.4
        }
    }

    private var rosterList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(live.playerCount) IN THE ROOM").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
            ForEach(live.players) { p in
                HStack(spacing: 8) {
                    Image(systemName: p.isHost ? "star.fill" : "person.fill")
                        .scaledFont(13).foregroundStyle(p.isHost ? Tidbits.Palette.yellow : Tidbits.Palette.inkSoft)
                    Text(p.name).font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                    if p.seat == live.mySeat { Text("YOU").scaledFont(10, weight: .black).foregroundStyle(Tidbits.Palette.coralText) }
                    Spacer()
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .chunkyCard(fill: Tidbits.Palette.surface).padding(.trailing, Tidbits.Metric.shadowOffset)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Finish

    private var finish: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text(finishHeadline).font(Tidbits.TypeRamp.l1).foregroundStyle(Tidbits.Palette.ink)
                    .multilineTextAlignment(.center)
                NightStandingsCard(live: live)
                Text("You answered \(game.summary.correct) of \(game.summary.total) · \(game.summary.score) pts")
                    .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.inkSoft)
                Button("Done") { close() }
                    .buttonStyle(ChunkyButtonStyle(fill: Tidbits.Palette.ink, textColor: Tidbits.Palette.onInk, slab: Tidbits.Palette.inkSlab))
            }
            .padding(Tidbits.Metric.pad)
            .readableColumn()          // §13.4
        }
        .onAppear(perform: persistIfNeeded)
    }

    private var finishHeadline: String {
        guard let leader = live.players.max(by: { $0.score < $1.score }), leader.score > 0 else { return "That's a night!" }
        return leader.seat == live.mySeat ? "You won! 🎉" : "\(leader.name) takes it!"
    }

    private func persistIfNeeded() {
        guard !recorded else { return }
        recorded = true
        RecordsStore.record(game.summary, in: modelContext)
    }

    private func close() { live.end(); dismiss() }
}
#endif
