import QuartzCore
import SwiftUI

final class PartyArenaBox: ObservableObject { @Published var arena: PartyArena? }

struct PartyView: View {
    @StateObject private var party: PartyController
    @StateObject private var box = PartyArenaBox()
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    let mode: GameMode

    init(store: ProfileStore, mode: GameMode = .ffa) {
        self.mode = mode
        _party = StateObject(wrappedValue: PartyController(store: store))
    }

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
                ArenaBackdrop()
                if party.role == .none || (party.role == .guest && party.phase == .browsing) {
                    PartyStart(party: party, mode: mode, close: close)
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
                Music.shared.play(.menu)
            }
        }
        .onDisappear { box.arena?.stop(); party.leave(); Music.shared.play(.menu) }
        .onAppear {
            // load both possible loadouts (own and fair-play) while you sit in the lobby, never mid-match
            let mine = [store.blaster, store.secondary].map { (model: $0.model, skin: store.skin(for: $0), gear: Optional($0.gearKey)) }
            let fair = [Blaster.base, Blaster.sidearm].map { (model: $0.model, skin: WeaponSkin?.none, gear: Optional($0.gearKey)) }
            // no RealityKit work where 3D is off (Simulator without a Metal GPU, UI tests); iPhones unchanged
            guard !AppEnv.no3D else { return }
            ModelLibrary.chooseTier(primaryModel: store.blaster.model)
            ModelLibrary.preloadAsync([], weapons: mine + fair) {}
        }
        .alert(party.notice ?? "", isPresented: Binding(get: { party.notice != nil }, set: { if !$0 { party.notice = nil } })) {
            Button(L.t("common.close")) { party.notice = nil }
        }
    }

    private func close() {
        party.leave()
        dismiss()
    }
}

// MARK: - Start: create a room, or enter a code / pick a nearby room

private struct PartyStart: View {
    @ObservedObject var party: PartyController
    let mode: GameMode
    var close: () -> Void
    @State private var code = ""

    var body: some View {
        VStack(spacing: 12) {
            MenuHeader(title: mode.title, back: close).accessibilityIdentifier("partyClose")
            HStack(alignment: .top, spacing: 16) {
                // create
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: "antenna.radiowaves.left.and.right").font(.system(size: 34, weight: .bold)).foregroundStyle(Theme.lime)
                    Text(L.t("lobby.host")).font(Theme.title(17))
                    Text(mode.subtitle).font(Theme.body(13, .medium)).foregroundStyle(Theme.dim)
                    Text(L.t("lobby.offline")).font(Theme.body(12, .medium)).foregroundStyle(Theme.dim)
                    Spacer()
                    Button { SFX.shared.play(.tap); party.openHost(); party.setMode(mode) } label: { Text(L.t("lobby.create")) }
                        .buttonStyle(PlayButtonStyle())
                        .accessibilityIdentifier("hostButton")
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(MenuPanel())
                // join
                VStack(alignment: .leading, spacing: 10) {
                    Text(L.t("lobby.code")).font(Theme.title(16))
                    HStack {
                        TextField(L.t("lobby.code.enter"), text: $code)
                            .font(.system(size: 26, weight: .black, design: .monospaced))
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .onChange(of: code) { _, v in code = RoomCode.normalize(v) }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.35)))
                            .accessibilityIdentifier("codeField")
                        Button(L.t("lobby.joinBtn")) {
                            if party.role == .none { party.openBrowser() }
                            party.join(code: code)
                        }
                        .font(Theme.body(15, .heavy))
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(RoomCode.isValid(code) ? Theme.lime : Color.white.opacity(0.12)))
                        .foregroundStyle(RoomCode.isValid(code) ? .black : Theme.dim)
                        .disabled(!RoomCode.isValid(code))
                        .accessibilityIdentifier("joinCode")
                    }
                    HStack {
                        Text(L.t("lobby.nearby")).font(Theme.body(14, .heavy))
                        Spacer()
                        if party.role == .none {
                            Button(L.t("lobby.scan")) { party.openBrowser() }.font(Theme.body(13, .heavy)).foregroundStyle(Theme.cyan)
                                .accessibilityIdentifier("joinButton")
                        } else if party.rooms.isEmpty {
                            ProgressView().tint(Theme.cyan)
                        }
                    }
                    ScrollView {
                        VStack(spacing: 8) {
                            if party.role != .none && party.rooms.isEmpty {
                                Text(L.t("lobby.none")).font(Theme.body(12)).foregroundStyle(Theme.dim)
                            }
                            ForEach(party.rooms) { r in
                                Button { party.join(r) } label: {
                                    HStack {
                                        Text(r.code).font(.system(size: 20, weight: .black, design: .monospaced)).foregroundStyle(Theme.cyan)
                                        VStack(alignment: .leading) {
                                            Text(r.host).font(Theme.body(14, .bold))
                                            Text("\(r.mode.title) · \(r.count)/\(r.mode.maxPlayers)").font(Theme.body(11)).foregroundStyle(Theme.dim)
                                        }
                                        Spacer()
                                        if party.joining == r.code { ProgressView() } else { Image(systemName: "arrow.right.circle.fill").foregroundStyle(Theme.lime) }
                                    }
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(MenuPanel())
            }
            Text(L.t("safety.3")).font(Theme.body(11, .medium)).foregroundStyle(Theme.amber).lineLimit(2)
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
    }
}

// MARK: - Lobby: numbered player slots

private struct LobbyScreen: View {
    @ObservedObject var party: PartyController
    var close: () -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var showLoadout = false

    var body: some View {
        let lobby = party.lobby
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button { close() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 16, weight: .heavy)).frame(width: 38, height: 38)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.1)))
                }
                .foregroundStyle(.white)
                .accessibilityIdentifier("lobbyLeave")
                VStack(alignment: .leading, spacing: 0) {
                    Text(lobby?.rules.mode.title ?? "").font(Theme.title(18))
                    Text(L.t("lobby.code")).font(Theme.body(10, .bold)).foregroundStyle(Theme.dim)
                }
                Text(lobby?.code ?? "····").font(.system(size: 30, weight: .black, design: .monospaced)).foregroundStyle(Theme.lime)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("roomCode")
                Spacer()
                Button { showLoadout = true } label: {
                    Label(L.t("home.armory"), systemImage: "scope").font(Theme.body(13, .heavy))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                }
                .foregroundStyle(.white)
            }
            if let lobby {
                let slots = lobby.rules.mode.maxPlayers
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(0..<slots, id: \.self) { i in
                            if i < lobby.players.count {
                                let card = lobby.players[i]
                                SlotCard(index: i, card: card, mode: lobby.rules.mode, isMe: card.id == party.myID)
                                    // build 23: host can remove a player; anyone can block (kept on this phone only)
                                    .contextMenu {
                                        if card.id != party.myID {
                                            if party.isHost {
                                                Button(role: .destructive) { party.kick(card.id) } label: {
                                                    Label(L.lang == .ar ? "طلّعه من الغرفة" : L.tr("Remove from room"), systemImage: "person.fill.xmark")
                                                }
                                            }
                                            Button(role: .destructive) { party.block(card.id) } label: {
                                                Label(L.lang == .ar ? "احظر هذا اللاعب" : L.tr("Block this player"), systemImage: "hand.raised.fill")
                                            }
                                        }
                                    }
                            } else {
                                EmptySlot(index: i, code: lobby.code)
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                }
                .frame(height: 188)
                HStack(alignment: .bottom, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        if party.isHost {
                            HStack(spacing: 8) {
                                ForEach(GameMode.allCases, id: \.self) { m in
                                    Button { party.setMode(m) } label: {
                                        Text(m.title).font(Theme.body(12, .heavy)).padding(.horizontal, 10).padding(.vertical, 6)
                                            .background(Capsule().fill(lobby.rules.mode == m ? Theme.cyan.opacity(0.35) : Color.white.opacity(0.08)))
                                    }
                                    .foregroundStyle(.white)
                                    .accessibilityIdentifier("mode_\(m.rawValue)")
                                }
                                Toggle(L.t("lobby.fair.short"), isOn: Binding(get: { lobby.rules.fairPlay }, set: { party.setFairPlay($0) }))
                                    .font(Theme.body(12, .bold)).tint(Theme.lime).fixedSize()
                            }
                            HStack(spacing: 10) {
                                Text(L.t("lobby.time")).font(Theme.body(12, .bold))
                                Picker("", selection: Binding(get: { lobby.rules.timeLimit }, set: { party.setTimeLimit($0) })) {
                                    Text("3:00").tag(180); Text("5:00").tag(300); Text("8:00").tag(480)
                                }
                                .pickerStyle(.segmented).frame(width: 170)
                                if lobby.rules.mode == .teams {
                                    // build 18: team elimination by default; respawn is a host switch
                                    Toggle(L.lang == .ar ? "رجوع بعد 5 ثواني" : L.tr("Respawn (5 s)"), isOn: Binding(get: { lobby.rules.respawn }, set: { party.setRespawn($0) }))
                                        .font(Theme.body(12, .bold)).tint(Theme.cyan).fixedSize()
                                        .accessibilityIdentifier("respawnToggle")
                                    if lobby.rules.respawn {
                                        Text(L.t("lobby.target")).font(Theme.body(12, .bold))
                                        Picker("", selection: Binding(get: { lobby.rules.teamTarget }, set: { party.setTeamTarget($0) })) {
                                            Text("5").tag(5); Text("10").tag(10); Text("15").tag(15)
                                        }
                                        .pickerStyle(.segmented).frame(width: 120)
                                    }
                                }
                            }
                        } else if lobby.rules.fairPlay {
                            PillLabel(text: L.t("lobby.fair"), color: Theme.lime)
                        }
                        Text(SquadCopy.rulesLine(lobby.rules)).font(Theme.body(10, .heavy)).foregroundStyle(.white.opacity(0.8)).lineLimit(2)
                            .accessibilityIdentifier("squadRules")
                        if lobby.rules.mode == .teams {
                            Button(L.t("lobby.swap")) { party.swapTeam() }.font(Theme.body(12, .heavy)).foregroundStyle(Theme.cyan)
                                .accessibilityIdentifier("swapTeam")
                        }
                        Text(L.t("safety.3")).font(Theme.body(10, .medium)).foregroundStyle(Theme.amber).lineLimit(2)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        if party.isHost {
                            if !lobby.canStart {
                                Text(lobby.players.count > lobby.rules.mode.maxPlayers ? L.t("lobby.full") : L.t("lobby.need"))
                                    .font(Theme.body(11)).foregroundStyle(Theme.dim)
                            }
                            Button(L.t("lobby.start")) { SFX.shared.play(.go); party.startMatch() }
                                .buttonStyle(PlayButtonStyle(enabled: lobby.canStart))
                                .disabled(!lobby.canStart)
                                .accessibilityIdentifier("startMatch")
                        } else {
                            let ready = lobby.players.first { $0.id == party.myID }?.ready == true
                            Text(L.t("lobby.waiting")).font(Theme.body(11)).foregroundStyle(Theme.dim)
                            Button(ready ? L.t("lobby.ready.on") : L.t("lobby.ready")) { party.toggleReady() }
                                .buttonStyle(PlayButtonStyle(enabled: !ready))
                                .accessibilityIdentifier("readyButton")
                        }
                    }
                    .frame(width: 230)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
        .sheet(isPresented: $showLoadout, onDismiss: { party.refreshMyCard() }) {
            ArmoryView(isSheet: true)
                .environmentObject(store)
                .environment(\.layoutDirection, store.profile.settings.lang.isRTL ? .rightToLeft : .leftToRight)
                .presentationBackground(Theme.bg)
        }
    }
}

private struct SlotCard: View {
    let index: Int
    let card: PlayerCard
    let mode: GameMode
    let isMe: Bool
    var body: some View {
        let teamColor: Color = mode == .teams ? (card.team == 0 ? Color(hex: 0x3DA9FF) : Theme.amber) : card.color.color
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(String(format: "%02d", index + 1)).font(Theme.display(26)).foregroundStyle(teamColor)
                Spacer()
                if card.ready == true || card.isHost { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.lime) }
            }
            HStack(spacing: 6) {
                // build 21: everyone sees each player's avatar + frame (unknown ids from other versions are ignored)
                CardBadge(card: card, size: 30)
                TierName(name: card.name, tier: card.nameTier, pro: card.pro == true, size: 14)   // build 24: level colour + PRO
            }
            HStack(spacing: 4) {
                if isMe { PillLabel(text: L.t("lobby.you"), color: Theme.cyan) }
                if card.isHost { PillLabel(text: L.t("lobby.host.tag"), color: Theme.amber) }
            }
            Spacer(minLength: 0)
            WeaponThumb(model: card.blaster.gearKey, height: 36)
                .frame(maxWidth: .infinity)
            Text(card.blaster.name).font(Theme.body(10, .bold)).foregroundStyle(Theme.dim).lineLimit(1)
            if mode == .teams {
                Text(L.t(card.team == 0 ? "lobby.team.a" : "lobby.team.b")).font(Theme.body(10, .heavy)).foregroundStyle(teamColor)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(width: 140, height: 182)
        .background(alignment: .center) {
            if let bg = LookCatalog.by(card.bgID), bg.kind == .background {
                BackgroundArt(look: bg).opacity(0.35).clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .background(HoloFrame(color: teamColor, strong: isMe))
        .environment(\.layoutDirection, L.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}

/// Empty slot as a hologram frame that "scans" while waiting, with how to join.
private struct EmptySlot: View {
    let index: Int
    let code: String
    @State private var pulse = false
    var body: some View {
        VStack(spacing: 6) {
            Text(String(format: "%02d", index + 1)).font(Theme.num(22)).foregroundStyle(Theme.gold.opacity(0.6))
            Image(systemName: "person.crop.circle.badge.questionmark").font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Theme.teal.opacity(pulse ? 0.95 : 0.35))
            Text(L.lang == .ar ? "بانتظار لاعب…" : L.tr("Waiting for a player…")).font(Theme.body(11, .heavy)).foregroundStyle(.white.opacity(0.8))
            Text(L.lang == .ar ? "صديقك يفتح «انضم» ويكتب الرمز" : L.tr("Friend taps Join and enters the code")).font(Theme.body(9)).foregroundStyle(Theme.dim)
                .multilineTextAlignment(.center).lineLimit(2)
            Text(code).font(Theme.num(15)).foregroundStyle(Theme.goldHi.opacity(0.8)).environment(\.layoutDirection, .leftToRight)
        }
        .padding(8)
        .frame(width: 140, height: 182)
        .background(HoloFrame(color: Theme.teal, strong: false, scanning: true))
        .onAppear { if !AppEnv.uiTest { withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulse = true } } }
    }
}

/// Hologram slot frame: arch-topped glass with a gold edge and a slow scan line (scanning slots only).
private struct HoloFrame: View {
    var color: Color
    var strong: Bool
    var scanning = false
    @State private var scan = false
    var body: some View {
        ZStack {
            Chamfer(cut: 12).fill(LinearGradient(colors: [color.opacity(0.22), Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom))
            if scanning {
                GeometryReader { g in
                    LinearGradient(colors: [.clear, color.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 24)
                        .offset(y: scan ? g.size.height - 24 : 0)
                }
                .clipShape(Chamfer(cut: 12))
                .onAppear { if !AppEnv.uiTest { withAnimation(.linear(duration: 2.2).repeatForever(autoreverses: false)) { scan = true } } }
            }
            Chamfer(cut: 12).strokeBorder(strong ? Theme.goldHi : Theme.gold.opacity(0.55), lineWidth: strong ? 2 : 1)
        }
    }
}

// MARK: - Match

private struct MatchStage: View {
    @EnvironmentObject var store: ProfileStore
    @ObservedObject var party: PartyController
    @ObservedObject var arena: PartyArena
    var lefty: Bool
    @State private var glare = false
    @State private var lastDrag: CGSize = .zero

    var body: some View {
        let hud = arena.hud
        let me = party.snapshot?.players.first { $0.id == party.myID }
        ZStack {
            ARContainer(view: arena.core.view)
                .ignoresSafeArea()
                .gesture(DragGesture().onChanged { v in
                    arena.look(dx: Float(v.translation.width - lastDrag.width), dy: Float(v.translation.height - lastDrag.height))
                    lastDrag = v.translation
                }.onEnded { _ in lastDrag = .zero }, including: arena.core.isAR ? .none : .all)
            CinematicEdges(slowmo: hud.letterbox)
            if hud.scope { ScopeOverlay(lens: arena.core.isAR) }
            RedFlash(pulse: hud.hurtPulse, hpFrac: Double(me?.shield ?? 100) / Double(max(1, party.start?.rules.startShield ?? 100)), knocked: me?.isOut == true, amount: hud.hurtAmount)
            if store.profile.settings.showFPS {
                FPSMeter(perf: arena.core.perf)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, 8).padding(.bottom, 4)
            }
            if party.phase == .playing {
                Crosshair(locked: hud.lockedOn != nil, spread: CGFloat(hud.spread) * 3 + (hud.aiming ? 0 : 4), hitPulse: hud.hitPulse, hidden: hud.scope, killPulse: hud.killPulse)
                // build 18: the rival under the crosshair, with their HP (players asked to see enemy health)
                if let id = hud.lockedOn, let p = party.snapshot?.players.first(where: { $0.id == id }) {
                    RivalTagLabel(name: p.name, hp: p.shield, max: party.start?.rules.startShield ?? 100, color: BeamColor.by(p.colorID).color)
                        .offset(y: 54)
                        .allowsHitTesting(false)
                }
            }
            DamageIndicatorLayer(marks: hud.damage)
            PopupLayer(popups: hud.popups)
            Letterbox(on: hud.letterbox || countdownValue != nil)
            if let st = hud.streak { StreakBannerView(call: st).id(st.id).offset(y: -96) }
            VStack(spacing: 6) {
                topBar(me: me, hud: hud)
                if let t = hud.tracking { PillLabel(text: t, color: Theme.amber) }
                if hud.tooDark && party.phase == .playing {
                    PillLabel(text: L.lang == .ar ? "الغرفة مظلمة — شغّل ضوء أكثر حتى الكاميرا تشوف اللاعبين" : L.tr("Too dark — add light so the camera can see players"), color: Theme.amber)
                        .accessibilityIdentifier("tooDark")
                }
                if !arena.core.isAR {
                    Text(L.t("common.preview.short")).font(Theme.body(10)).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                if let me, party.phase == .playing {
                    if me.isOut {
                        // build 18: tag card of who knocked you out (team elimination / FFA), then the out pill
                        if let by = party.snapshot?.feed.last(where: { $0.hasSuffix(">" + me.id) })?.split(separator: ">").first.map(String.init),
                           let card = party.card(by) {
                            CallingCard(name: card.name, card: card)
                        }
                        PillLabel(text: L.t("match.out.you"), color: Theme.violet)
                    } else if me.recoverAt != nil {
                        if let by = party.snapshot?.feed.last(where: { $0.hasSuffix(">" + me.id) })?.split(separator: ">").first.map(String.init),
                           let card = party.card(by) {
                            CallingCard(name: card.name, card: card)
                        } else {
                            PillLabel(text: L.t("match.tagged.you"), color: Theme.amber)
                        }
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 14).padding(.top, 8)
            if party.phase == .playing { controls(hud: hud, me: me) }   // build 20: results hide the whole HUD (backdrop is opaque)
            if party.phase == .sync { syncCard(hud: hud) }
            CountdownCinematic(value: countdownValue)
            CaptionsLayer()   // build 17: optional sound captions
            if party.phase == .results { results() }
            if hud.flashUntil > CACurrentMediaTime() {
            TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                let left = hud.flashUntil - CACurrentMediaTime()
                if left > 0 {
                    // build 18: flash gear (reduce motion = a dim grey wash instead of bright white)
                    (MotionRule.current ? Color.gray : Color.white)
                        .opacity(min(MotionRule.current ? 0.6 : 0.95, left / GearRules.flashSeconds + 0.3))
                        .ignoresSafeArea().allowsHitTesting(false)
                }
            }
            }
            if glare {
                Color.white.opacity(0.92).ignoresSafeArea().allowsHitTesting(false)
                    .overlay(Text(L.t("match.glare")).font(Theme.title(30)).foregroundStyle(.black.opacity(0.5)))
            }
        }
        .modifier(ShakeEffect(amount: MotionRule.shake(6, reduced: MotionRule.current), animatableData: CGFloat(hud.shake)))
        .animation(.linear(duration: 0.32), value: hud.shake)
        .environment(\.layoutDirection, .leftToRight)
        .onChange(of: party.glareUntil) { _, _ in
            withAnimation(.easeOut(duration: 0.1)) { glare = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { withAnimation(.easeIn(duration: 0.4)) { glare = false } }
        }
        .onDisappear { arena.trigger = false }
        .defersSystemGestures(on: .all)   // build 23: edge swipes never delay a corner control
        .persistentSystemOverlays(.hidden)
    }

    private var countdownValue: Int? {
        if case .countdown(let n) = party.phase { return n }
        return nil
    }

    private var feed: [FeedLine] {
        let raw = party.snapshot?.feed ?? []
        return raw.enumerated().map { i, line in
            let parts = line.split(separator: ">").map(String.init)
            let a = parts.first.flatMap { party.card($0) }
            let b = parts.count > 1 ? party.card(parts[1]) : nil
            return FeedLine(id: (line + "#\(i)").hashValue,
                            left: a?.name ?? "?", right: b?.name ?? "?", weapon: a?.blaster.gearKey ?? "w_ar",
                            color: b.map { BeamColor.by($0.colorID).hex } ?? 0xFFFFFF, mine: a?.id == party.myID)
        }
    }

    private func topBar(me: MatchPlayer?, hud: PartyArena.HUD) -> some View {
        HStack(alignment: .top) {
            RadarView(blips: hud.blips)
            Spacer()
            VStack(spacing: 4) {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    let t = Int(party.timeLeft())
                    Text(String(format: "%d:%02d", t / 60, t % 60)).font(.system(size: 20, weight: .heavy, design: .monospaced))
                }
                if party.start?.rules.mode == .teams, let s = party.snapshot {
                    HStack(spacing: 8) {
                        Text("\(s.teamScores[0])").foregroundStyle(Color(hex: 0x3DA9FF))
                        Text("–")
                        Text("\(s.teamScores[1])").foregroundStyle(Theme.amber)
                    }
                    .font(Theme.title(18))
                } else {
                    Text(L.f("match.alive", party.snapshot?.players.filter { !$0.isOut }.count ?? 0)).font(Theme.body(11, .heavy)).foregroundStyle(.white.opacity(0.8))
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.35)))
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                ForEach(party.snapshot?.players.filter { $0.id != party.myID } ?? []) { p in
                    HStack(spacing: 5) {
                        Circle().fill(BeamColor.by(p.colorID).color).frame(width: 7, height: 7)
                        Text(p.name).font(Theme.body(10, .bold)).lineLimit(1)
                        Text(p.isOut ? "—" : "\(p.shield)").font(Theme.body(10, .heavy)).foregroundStyle(p.isOut ? Theme.dim : .white)
                    }
                    .opacity(p.isOut ? 0.5 : 1)
                }
                TagFeedView(lines: feed)
            }
            .frame(width: 210, alignment: .trailing)
        }
    }

    /// Build 29: the HUD layout you saved in the editor (fire, aim, reload) applies here too: one layout per screen,
    /// shared by every mode. Without a saved layout the party HUD keeps its own arrangement.
    @ViewBuilder
    private func controls(hud: PartyArena.HUD, me: MatchPlayer?) -> some View {
        GeometryReader { g in
            let ins = (top: g.safeAreaInsets.top, left: g.safeAreaInsets.leading, bottom: g.safeAreaInsets.bottom, right: g.safeAreaInsets.trailing)
            let full = CGSize(width: g.size.width + ins.left + ins.right, height: g.size.height + ins.top + ins.bottom)
            let st = store.profile.settings
            let custom = HUDLayout28.hasLayout(st.hudLayout28, screen: full)
            ZStack {
                stackControls(hud: hud, me: me, custom: custom)
                if custom {
                    let tw = HUDLayout28.resolved(st.hudLayout28, screen: full)
                    let l0 = MinimalHUDLayout.make(screen: full, insets: ins, lefty: lefty, leftFire: st.minimalLeftFire, scale: CGFloat(st.hudScale))
                    let l = HUDLayout28.tweaked(l0, screen: full, safe: HUDLayout28.safeRect(screen: full, insets: ins), tweaks: tw)
                    let empty = hud.rounds == 0
                    ZStack {
                        FireButton(size: l.fire.width, empty: empty) { arena.setTrigger($0) }
                            .position(x: l.fire.midX, y: l.fire.midY)
                            .opacity(HUDLayout28.opacity(.fire, screen: full, tweaks: tw))
                        if let fl = l.fireLeft {
                            FireButton(size: fl.width, empty: empty) { arena.setTrigger($0) }
                                .position(x: fl.midX, y: fl.midY)
                                .opacity(HUDLayout28.opacity(.fireLeft, screen: full, tweaks: tw))
                        }
                        Button { arena.toggleAim() } label: {
                            HUDRound(size: l.aim.width, tint: Theme.cyan, active: hud.aiming) {
                                Image(systemName: hud.aiming ? "scope" : "viewfinder").font(.system(size: l.aim.width * 0.36, weight: .bold))
                            }
                        }
                        .position(x: l.aim.midX, y: l.aim.midY)
                        .opacity(HUDLayout28.opacity(.aim, screen: full, tweaks: tw))
                        Button { arena.reload() } label: {
                            HUDRound(size: max(40, l.reload.width), tint: Theme.amber) { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 16, weight: .bold)) }
                        }
                        .position(x: l.reload.midX, y: l.reload.midY)
                        .opacity(HUDLayout28.opacity(.reload, screen: full, tweaks: tw))
                    }
                    .frame(width: full.width, height: full.height)
                    .offset(x: -ins.left, y: -ins.top)
                    .accessibilityIdentifier("partyCustomHUD")
                }
            }
        }
    }

    private func stackControls(hud: PartyArena.HUD, me: MatchPlayer?, custom: Bool) -> some View {
        let empty = hud.rounds == 0
        let cores = arena.cores
        let left = VStack(spacing: 12) {
            HStack(spacing: 8) {
                ForEach(GearKind.allCases) { g in
                    let has = hud.gearLeft.contains(g)
                    Button { arena.throwGear(g) } label: {
                        HUDRound(size: 40, tint: has ? Theme.amber : Theme.dim) { Image(systemName: g.symbol).font(.system(size: 14, weight: .bold)) }
                            .opacity(has ? 1 : 0.4)
                    }
                    .disabled(!has)
                    .accessibilityIdentifier("gear_\(g.rawValue)")
                    .accessibilityLabel(g.name)
                }
            }
            ForEach(cores) { c in
                let used = hud.usedCores.contains(c)
                Button { arena.useCore(c) } label: {
                    HUDRound(size: 44, tint: used ? Theme.dim : Theme.lime) { Image(systemName: c.symbol).font(.system(size: 16, weight: .bold)) }
                }
                .disabled(used)
            }
            if !custom {
                FireButton(size: 70, empty: empty) { arena.setTrigger($0) }
                Button { arena.toggleAim() } label: {
                    HUDRound(size: 54, tint: Theme.cyan, active: hud.aiming) {
                        Image(systemName: hud.aiming ? "scope" : "viewfinder").font(.system(size: 20, weight: .bold))
                    }
                }
            }
        }
        let right = VStack(alignment: .trailing, spacing: 12) {
            if hud.overchargeLeft > 0 { PillLabel(text: "⚡︎×\(hud.overchargeLeft)", color: Theme.amber) }
            if !custom {
                HStack(spacing: 12) {
                    Button { arena.reload() } label: {
                        HUDRound(size: 46, tint: Theme.amber) { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 17, weight: .bold)) }
                    }
                    FireButton(size: 86, empty: empty) { arena.setTrigger($0) }
                }
            }
            AmmoView(rounds: hud.rounds, mag: hud.mag, reload: hud.reload, weapon: hud.weaponModel, name: hud.weaponName)
            Button { arena.switchWeapon() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.left.arrow.right").font(.system(size: 11, weight: .bold))
                    WeaponThumb(model: hud.otherModel, height: 22)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.4)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.3)))
            }
            .foregroundStyle(.white)
        }
        return VStack {
            Spacer()
            HStack(alignment: .bottom) {
                if lefty { right } else { left }
                Spacer()
                HealthBar(value: me?.shield ?? (party.start?.rules.startShield ?? 100), max: party.start?.rules.startShield ?? 100).padding(.bottom, 4)
                Spacer()
                if lefty { left } else { right }
            }
        }
        .padding(.horizontal, 22).padding(.bottom, 14)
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
        let won = s?.winners.contains(party.myID) == true
        let title: String = {
            guard let s else { return L.t("match.results") }
            if s.winners.contains(party.myID) { return L.lang == .ar ? "فوز!" : L.tr("VICTORY") }
            if s.winners.isEmpty { return L.t("match.draw").uppercased() }
            return L.lang == .ar ? "خسارة" : L.tr("DEFEAT")
        }()
        let subtitle: String = {
            guard let s else { return "" }
            if s.winners.contains(party.myID) { return L.t("match.win.you") }
            if let t = s.winningTeam { return L.f("match.win.team", L.t(t == 0 ? "lobby.team.a" : "lobby.team.b")) }
            if let w = s.winners.first, let n = party.card(w)?.name { return L.f("match.win", n) }
            return L.t("match.draw")
        }()
        let mvp = (s?.players ?? []).max { a, b in a.tags == b.tags ? a.timesTagged > b.timesTagged : a.tags < b.tags }
        let me = s?.players.first { $0.id == party.myID }
        var stats: [(String, String)] = []
        for (i, p) in ranked.prefix(4).enumerated() {
            stats.append(("\(i + 1). \(p.name)", "\(p.tags) \(L.t("match.tags"))"))
        }
        if let me {
            let acc = me.beamsFired == 0 ? 0 : Int((Double(me.beamsLanded) / Double(me.beamsFired) * 100).rounded())
            stats.append((L.lang == .ar ? "دقتك" : L.tr("Your accuracy"), "\(acc)%"))
        }
        let model = ResultModel(title: title, win: won, subtitle: subtitle,
                                mvpName: mvp.map { $0.name }, mvpLine: mvp.map { "\($0.tags) \(L.t("match.tags"))" },
                                stats: stats, award: party.lastAward, xpBefore: arena.xpBefore, xpAfter: party.store.profile.xp)
        return ResultCinematic(model: model, primary: (L.t("match.rematch"), { party.backToLobby() }), secondary: nil)
            .id(party.lastAward?.xp ?? -1)
    }
}


// MARK: - Build 18 squad pieces

enum SquadCopy {
    static func rulesLine(_ r: MatchRules) -> String {
        let ar = L.lang == .ar
        let hp = "\(r.startShield)"
        switch r.mode {
        case .ffa:
            return ar ? "\(hp) صحة لكل لاعب · آخر واحد يبقى يفوز · قنبلة ووميض ودخان وحدة من كل نوع" : L.trf("{0} HP each · last one standing wins · one grenade, flash and smoke each", "\(hp)")
        case .teams:
            if r.respawn { return ar ? "\(hp) صحة · ترجع بعد 5 ثواني · أول فريق يوصل \(r.teamTarget) تاغ" : L.trf("{0} HP · respawn after 5 s · first team to {1} tags", "\(hp)", "\(r.teamTarget)") }
            return ar ? "\(hp) صحة · إقصاء الفريق: الفريق اللي يبقى منه أحد يفوز" : L.trf("{0} HP · team elimination: last team standing wins", "\(hp)")
        }
    }
}

/// Name + HP of the rival under the crosshair.
struct RivalTagLabel: View {
    let name: String
    let hp: Int
    let max: Int
    let color: Color
    var body: some View {
        VStack(spacing: 3) {
            Text(name).font(Theme.body(11, .heavy)).foregroundStyle(.white).lineLimit(1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.2))
                Capsule().fill(color).frame(width: 90 * CGFloat(Swift.max(0, Swift.min(1, Double(hp) / Double(Swift.max(1, max))))))
            }
            .frame(width: 90, height: 5)
            Text("\(hp)").font(Theme.num(10)).foregroundStyle(.white.opacity(0.85))
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.45)))
        .accessibilityIdentifier("rivalLabel")
    }
}
