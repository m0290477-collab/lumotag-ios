import SwiftUI

final class PartyArenaBox: ObservableObject { @Published var arena: PartyArena? }

struct PartyView: View {
    @StateObject private var party: PartyController
    @StateObject private var box = PartyArenaBox()
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss

    init(store: ProfileStore) { _party = StateObject(wrappedValue: PartyController(store: store)) }

    private var inMatch: Bool {
        switch party.phase {
        case .sync, .countdown, .playing, .results: return true
        default: return false
        }
    }

    var body: some View {
        ZStack {
            if inMatch, let a = box.arena {
                MatchStage(party: party, arena: a, lefty: store.profile.settings.lefty)
            } else {
                NeonBackdrop()
                if party.role == .none {
                    PartyStart(party: party, close: close)
                } else if party.role == .guest && party.phase == .browsing {
                    RoomBrowser(party: party, close: close)
                } else {
                    LobbyScreen(party: party, close: close)
                }
            }
        }
        .onChange(of: inMatch) { _, now in
            if now {
                let a = PartyArena(party: party, store: store)
                box.arena = a
                a.start()
            } else {
                box.arena?.stop()
                box.arena = nil
            }
        }
        .onDisappear { box.arena?.stop(); party.leave() }
        .alert(party.notice ?? "", isPresented: Binding(get: { party.notice != nil }, set: { if !$0 { party.notice = nil } })) {
            Button(L.t("common.close")) { party.notice = nil }
        }
    }

    private func close() {
        party.leave()
        dismiss()
    }
}

// MARK: - Start (host or join)

private struct PartyStart: View {
    @ObservedObject var party: PartyController
    var close: () -> Void
    var body: some View {
        VStack(spacing: 18) {
            HStack {
                CircleIconButton(symbol: "xmark") { close() }.accessibilityIdentifier("partyClose")
                Spacer()
            }
            Spacer()
            Image(systemName: "person.3.fill").font(.system(size: 54)).foregroundStyle(Theme.gradient)
            Text(L.t("home.party")).font(Theme.title(32))
            Text(L.t("lobby.offline")).font(Theme.body(14, .medium)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
            Spacer()
            Button { SFX.shared.play(.tap); party.openHost() } label: { Label(L.t("lobby.host"), systemImage: "antenna.radiowaves.left.and.right") }
                .buttonStyle(NeonButtonStyle(color: Theme.magenta))
                .accessibilityIdentifier("hostButton")
            Button { SFX.shared.play(.tap); party.openBrowser() } label: { Label(L.t("lobby.join"), systemImage: "dot.radiowaves.right") }
                .buttonStyle(NeonButtonStyle(color: Theme.cyan, filled: false))
                .accessibilityIdentifier("joinButton")
            Text(L.t("safety.3")).font(Theme.body(12, .medium)).foregroundStyle(Theme.amber).multilineTextAlignment(.center).padding(.top, 6)
        }
        .padding(22)
    }
}

// MARK: - Browse rooms

private struct RoomBrowser: View {
    @ObservedObject var party: PartyController
    var close: () -> Void
    @State private var code = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                CircleIconButton(symbol: "xmark") { close() }
                Spacer()
                Text(L.t("lobby.join")).font(Theme.title(22))
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            GlassCard {
                HStack {
                    TextField(L.t("lobby.code.enter"), text: $code)
                        .font(Theme.title(24))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight)
                        .onChange(of: code) { _, v in code = RoomCode.normalize(v) }
                        .accessibilityIdentifier("codeField")
                    Button(L.t("common.continue")) { party.join(code: code) }
                        .font(Theme.body(15, .heavy))
                        .disabled(!RoomCode.isValid(code))
                }
            }
            Text(L.t("lobby.nearby")).font(Theme.title(18))
            if party.rooms.isEmpty {
                HStack(spacing: 10) {
                    ProgressView().tint(Theme.cyan)
                    Text(L.t("lobby.searching")).font(Theme.body(15)).foregroundStyle(Theme.dim)
                }
                Text(L.t("lobby.none")).font(Theme.body(13)).foregroundStyle(Theme.dim)
            }
            ForEach(party.rooms) { r in
                Button { party.join(r) } label: {
                    HStack {
                        Text(r.code).font(Theme.title(22)).foregroundStyle(Theme.cyan).environment(\.layoutDirection, .leftToRight)
                        VStack(alignment: .leading) {
                            Text(r.host).font(Theme.body(15, .bold))
                            Text("\(r.mode.title) · \(r.count)/\(r.mode.maxPlayers)").font(Theme.body(12)).foregroundStyle(Theme.dim)
                        }
                        Spacer()
                        if party.joining == r.code { ProgressView() } else { Image(systemName: "arrow.right.circle.fill").foregroundStyle(Theme.cyan) }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(20)
    }
}

// MARK: - Lobby

private struct LobbyScreen: View {
    @ObservedObject var party: PartyController
    var close: () -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var showLoadout = false

    var body: some View {
        let lobby = party.lobby
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    CircleIconButton(symbol: "xmark") { close() }.accessibilityIdentifier("lobbyLeave")
                    Spacer()
                    VStack(spacing: 2) {
                        Text(L.t("lobby.code")).font(Theme.body(12, .bold)).foregroundStyle(Theme.dim)
                        Text(lobby?.code ?? "····").font(.system(size: 34, weight: .black, design: .monospaced)).foregroundStyle(Theme.gradient)
                            .environment(\.layoutDirection, .leftToRight)
                            .accessibilityIdentifier("roomCode")
                    }
                    Spacer()
                    CircleIconButton(symbol: "bolt.horizontal.fill", color: Theme.cyan) { showLoadout = true }
                }
                if let lobby {
                    Text(L.t("lobby.mode")).font(Theme.title(18))
                    HStack(spacing: 10) {
                        ForEach(GameMode.allCases, id: \.self) { m in
                            Button { party.setMode(m) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(m.title).font(Theme.body(15, .heavy))
                                    Text(m.subtitle).font(Theme.body(11, .medium)).foregroundStyle(Theme.dim)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 16).fill(lobby.rules.mode == m ? Theme.magenta.opacity(0.2) : Color.white.opacity(0.05)))
                                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(lobby.rules.mode == m ? Theme.magenta : .clear, lineWidth: 1.5))
                            }
                            .buttonStyle(.plain)
                            .disabled(!party.isHost)
                            .accessibilityIdentifier("mode_\(m.rawValue)")
                        }
                    }
                    if party.isHost {
                        Toggle(L.t("lobby.fair"), isOn: Binding(get: { lobby.rules.fairPlay }, set: { party.setFairPlay($0) }))
                            .font(Theme.body(14, .bold)).tint(Theme.lime)
                        HStack {
                            Text(L.t("lobby.time")).font(Theme.body(14, .bold))
                            Spacer()
                            Picker("", selection: Binding(get: { lobby.rules.timeLimit }, set: { party.setTimeLimit($0) })) {
                                Text("3:00").tag(180); Text("5:00").tag(300); Text("8:00").tag(480)
                            }
                            .pickerStyle(.segmented).frame(width: 200)
                        }
                        if lobby.rules.mode == .teams {
                            HStack {
                                Text(L.t("lobby.target")).font(Theme.body(14, .bold))
                                Spacer()
                                Picker("", selection: Binding(get: { lobby.rules.teamTarget }, set: { party.setTeamTarget($0) })) {
                                    Text("5").tag(5); Text("10").tag(10); Text("15").tag(15)
                                }
                                .pickerStyle(.segmented).frame(width: 200)
                            }
                        }
                    } else if lobby.rules.fairPlay {
                        PillLabel(text: L.t("lobby.fair"), color: Theme.lime)
                    }

                    HStack {
                        Text("\(L.t("lobby.players")) \(lobby.players.count)/\(lobby.rules.mode.maxPlayers)").font(Theme.title(18))
                        Spacer()
                        if lobby.rules.mode == .teams {
                            Button(L.t("lobby.swap")) { party.swapTeam() }.font(Theme.body(13, .heavy))
                                .accessibilityIdentifier("swapTeam")
                        }
                    }
                    ForEach(lobby.players) { p in PlayerRow(card: p, mode: lobby.rules.mode, isMe: p.id == party.myID) }

                    if party.isHost {
                        Button(L.t("lobby.start")) { SFX.shared.play(.go); party.startMatch() }
                            .buttonStyle(NeonButtonStyle(color: lobby.canStart ? Theme.lime : .gray, filled: lobby.canStart))
                            .disabled(!lobby.canStart)
                            .accessibilityIdentifier("startMatch")
                        if !lobby.canStart {
                            Text(lobby.players.count > lobby.rules.mode.maxPlayers ? L.t("lobby.full") : L.t("lobby.need"))
                                .font(Theme.body(13)).foregroundStyle(Theme.dim).frame(maxWidth: .infinity)
                        }
                    } else {
                        HStack { ProgressView().tint(Theme.cyan); Text(L.t("lobby.waiting")).font(Theme.body(15)) }
                            .frame(maxWidth: .infinity)
                    }
                    Text(L.t("safety.2") + " " + L.t("safety.3")).font(Theme.body(12, .medium)).foregroundStyle(Theme.amber)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(40)
                }
            }
            .padding(20)
        }
        .sheet(isPresented: $showLoadout, onDismiss: { party.refreshMyCard() }) {
            LoadoutView()
                .environmentObject(store)
                .environment(\.layoutDirection, store.profile.settings.lang.isRTL ? .rightToLeft : .leftToRight)
                .presentationBackground(Theme.bg)
        }
        .accessibilityIdentifier("lobbyScreen")
    }
}

private struct PlayerRow: View {
    let card: PlayerCard
    let mode: GameMode
    let isMe: Bool
    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(card.color.color).frame(width: 16, height: 16).shadow(color: card.color.color, radius: 6)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(card.name).font(Theme.body(16, .heavy))
                    if isMe { PillLabel(text: L.t("lobby.you"), color: Theme.cyan) }
                    if card.isHost { PillLabel(text: L.t("lobby.host.tag"), color: Theme.amber) }
                }
                HStack(spacing: 6) {
                    Image(systemName: card.blaster.symbol)
                    Text(card.blaster.name)
                    ForEach(card.cores) { c in Image(systemName: c.symbol) }
                }
                .font(Theme.body(12, .medium)).foregroundStyle(Theme.dim)
            }
            Spacer()
            if mode == .teams {
                PillLabel(text: L.t(card.team == 0 ? "lobby.team.a" : "lobby.team.b"), color: card.team == 0 ? Theme.cyan : Theme.amber)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(isMe ? 0.09 : 0.05)))
    }
}

// MARK: - Match

private struct MatchStage: View {
    @ObservedObject var party: PartyController
    @ObservedObject var arena: PartyArena
    var lefty: Bool
    @State private var focusDown = false
    @State private var glare = false
    @State private var lastDrag: CGSize = .zero

    var body: some View {
        let hud = arena.hud
        let me = party.snapshot?.players.first { $0.id == party.myID }
        let color = BeamColor.by(party.myCard?.colorID ?? "cyan").color
        ZStack {
            ARContainer(view: arena.core.view).ignoresSafeArea()
                .gesture(DragGesture().onChanged { v in
                    arena.look(dx: Float(v.translation.width - lastDrag.width), dy: Float(v.translation.height - lastDrag.height))
                    lastDrag = v.translation
                }.onEnded { _ in lastDrag = .zero }, including: arena.core.isAR ? .none : .all)
            HurtFlash(pulse: hud.hurtPulse)
            if party.phase == .playing {
                Reticle(locked: hud.lockedOn != nil, focus: focusDown, color: color, pulse: hud.hitPulse)
            }
            VStack {
                topBar(me: me, color: color)
                if let t = hud.tracking { PillLabel(text: t, color: Theme.amber).padding(.top, 6) }
                if !arena.core.isAR {
                    Text(L.t("common.preview")).font(Theme.body(12)).foregroundStyle(Theme.dim)
                        .padding(8).background(Capsule().fill(Color.black.opacity(0.4)))
                }
                if let last = party.snapshot?.feed.last { feedLine(last) }
                Spacer()
                if let me, party.phase == .playing {
                    if me.isOut {
                        PillLabel(text: L.t("match.out.you"), color: Theme.violet)
                    } else if me.recoverAt != nil {
                        PillLabel(text: L.t("match.tagged.you"), color: Theme.amber)
                    }
                }
                Spacer()
                if party.phase == .playing { controls(hud: hud, color: color) }
            }
            if party.phase == .sync { syncCard(hud: hud) }
            if let n = countdownValue {
                Text("\(n)").font(.system(size: 120, weight: .black, design: .rounded)).foregroundStyle(Theme.gradient)
                    .shadow(color: Theme.cyan, radius: 20)
                    .transition(.scale)
                    .id(n)
            }
            if party.phase == .results { results() }
            if glare {
                Color.white.opacity(0.92).ignoresSafeArea().allowsHitTesting(false)
                    .overlay(Text(L.t("match.glare")).font(Theme.title(30)).foregroundStyle(.black.opacity(0.5)))
            }
        }
        .onChange(of: party.glareUntil) { _, _ in
            withAnimation(.easeOut(duration: 0.1)) { glare = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { withAnimation(.easeIn(duration: 0.4)) { glare = false } }
        }
        .onDisappear { arena.trigger = false }
    }

    private var countdownValue: Int? {
        if case .countdown(let n) = party.phase { return n }
        return nil
    }

    private func topBar(me: MatchPlayer?, color: Color) -> some View {
        HStack(alignment: .top) {
            ShieldBar(value: me?.shield ?? 100, max: party.start?.rules.startShield ?? 100, color: color)
            Spacer()
            VStack(spacing: 4) {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    let t = Int(party.timeLeft())
                    Text(String(format: "%d:%02d", t / 60, t % 60)).font(.system(size: 22, weight: .heavy, design: .monospaced))
                        .environment(\.layoutDirection, .leftToRight)
                }
                if party.start?.rules.mode == .teams, let s = party.snapshot {
                    HStack(spacing: 8) {
                        Text("\(s.teamScores[0])").foregroundStyle(Theme.cyan)
                        Text("–")
                        Text("\(s.teamScores[1])").foregroundStyle(Theme.amber)
                    }
                    .font(Theme.title(20)).environment(\.layoutDirection, .leftToRight)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                ForEach(party.snapshot?.players.filter { $0.id != party.myID } ?? []) { p in
                    HStack(spacing: 6) {
                        Circle().fill(BeamColor.by(p.colorID).color).frame(width: 8, height: 8)
                        Text(p.name).font(Theme.body(11, .bold)).lineLimit(1)
                        Text(p.isOut ? "—" : "\(p.shield)").font(Theme.body(11, .heavy)).foregroundStyle(p.isOut ? Theme.dim : .white)
                    }
                    .opacity(p.isOut ? 0.5 : 1)
                }
            }
            .frame(width: 110, alignment: .trailing)
        }
        .padding(.horizontal, 14).padding(.top, 10)
    }

    private func feedLine(_ raw: String) -> some View {
        let parts = raw.split(separator: ">").map(String.init)
        let a = parts.first.flatMap { party.card($0)?.name } ?? "?"
        let b = parts.count > 1 ? (party.card(parts[1])?.name ?? "?") : "?"
        return Text(L.f("match.feed", a, b)).font(Theme.body(14, .heavy))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(Color.black.opacity(0.5)))
            .padding(.top, 6)
            .id(raw + "\(party.snapshot?.feed.count ?? 0)")
            .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func controls(hud: PartyArena.HUD, color: Color) -> some View {
        let cores = arena.cores
        let fire = HoldButton(onChange: { arena.trigger = $0 }) { pressed in
            FireButtonFace(pressed: pressed, heat: hud.heat, overheated: hud.overheated, color: color)
        }
        let focus = HoldButton(onChange: { d in focusDown = d; arena.focus = d }) { pressed in
            ZStack {
                Circle().fill(Color.black.opacity(0.45))
                Circle().strokeBorder(Theme.violet, lineWidth: 2)
                Image(systemName: "scope").font(.system(size: 22, weight: .bold)).foregroundStyle(Theme.violet)
            }
            .frame(width: 66, height: 66).scaleEffect(pressed ? 0.92 : 1)
        }
        let coreButtons = VStack(spacing: 10) {
            ForEach(cores) { c in
                let used = hud.usedCores.contains(c)
                Button { arena.useCore(c) } label: {
                    VStack(spacing: 2) {
                        Image(systemName: c.symbol).font(.system(size: 18, weight: .bold))
                        Text(c.name).font(Theme.body(9, .heavy)).lineLimit(1)
                    }
                    .foregroundStyle(used ? Theme.dim : Theme.lime)
                    .frame(width: 60, height: 54)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.5)))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(used ? .clear : Theme.lime.opacity(0.6)))
                }
                .disabled(used)
            }
            if hud.overchargeLeft > 0 { PillLabel(text: "⚡︎×\(hud.overchargeLeft)", color: Theme.amber) }
        }
        return HStack(alignment: .bottom, spacing: 14) {
            if lefty { fire; Spacer(); coreButtons; focus } else { focus; coreButtons; Spacer(); fire }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 20).padding(.bottom, 24)
    }

    private func syncCard(hud: PartyArena.HUD) -> some View {
        let others = max(0, (party.start?.players.count ?? 1) - 1)
        return VStack(spacing: 14) {
            Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 40)).foregroundStyle(Theme.gradient)
            Text(L.t("match.sync.title")).font(Theme.title(24))
            Text(L.t("match.sync.body")).font(Theme.body(14, .medium)).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.9))
            Text(L.f("match.sync.linked", hud.linked, others)).font(Theme.body(16, .heavy)).foregroundStyle(hud.linked >= others ? Theme.lime : Theme.amber)
            Text(L.t("safety.3")).font(Theme.body(12)).foregroundStyle(Theme.amber).multilineTextAlignment(.center)
            if party.isHost {
                Button(L.t("match.sync.go")) { party.hostBegin() }.buttonStyle(NeonButtonStyle(color: Theme.lime))
            } else {
                HStack { ProgressView(); Text(L.t("match.sync.wait")) }
            }
        }
        .padding(22)
        .background(RoundedRectangle(cornerRadius: 26).fill(Theme.bg.opacity(0.88)))
        .padding(22)
    }

    private func results() -> some View {
        let s = party.snapshot
        let ranked = (s?.players ?? []).sorted { a, b in
            let aw = s?.winners.contains(a.id) == true, bw = s?.winners.contains(b.id) == true
            if aw != bw { return aw }
            return a.tags > b.tags
        }
        let title: String = {
            guard let s else { return L.t("match.results") }
            if s.winners.contains(party.myID) { return L.t("match.win.you") }
            if let t = s.winningTeam { return L.f("match.win.team", L.t(t == 0 ? "lobby.team.a" : "lobby.team.b")) }
            if let w = s.winners.first, let n = party.card(w)?.name { return L.f("match.win", n) }
            return L.t("match.draw")
        }()
        return VStack(spacing: 14) {
            Text(title).font(Theme.title(32)).foregroundStyle(Theme.gradient)
            // podium
            HStack(alignment: .bottom, spacing: 10) {
                ForEach([1, 0, 2].filter { ranked.indices.contains($0) }, id: \.self) { rank in
                    let p = ranked[rank]
                    VStack(spacing: 6) {
                        Circle().fill(BeamColor.by(p.colorID).color).frame(width: 30, height: 30).shadow(color: BeamColor.by(p.colorID).color, radius: 8)
                        Text(p.name).font(Theme.body(13, .heavy)).lineLimit(1)
                        RoundedRectangle(cornerRadius: 10).fill(LinearGradient(colors: [BeamColor.by(p.colorID).color.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom))
                            .frame(width: 80, height: [110, 80, 60][rank])
                            .overlay(Text("\(rank + 1)").font(Theme.title(30)).foregroundStyle(.white))
                    }
                }
            }
            ForEach(ranked) { p in
                HStack {
                    Circle().fill(BeamColor.by(p.colorID).color).frame(width: 10, height: 10)
                    Text(p.name).font(Theme.body(15, .bold))
                    Spacer()
                    Text("\(L.t("match.tags")) \(p.tags)").font(Theme.body(14, .heavy)).foregroundStyle(Theme.amber)
                }
            }
            if let a = party.lastAward {
                HStack {
                    PillLabel(text: L.f("match.xp", a.xp), color: Theme.violet)
                    PillLabel(text: L.f("match.sparks", a.sparks), color: Theme.amber)
                    if a.caches > 0 { PillLabel(text: "📦 ×\(a.caches)", color: Theme.magenta) }
                }
            }
            Button(L.t("match.rematch")) { party.backToLobby() }.buttonStyle(NeonButtonStyle(color: Theme.lime))
        }
        .padding(22)
        .frame(maxWidth: 360)
        .background(RoundedRectangle(cornerRadius: 28).fill(Theme.bg.opacity(0.94)))
    }
}
