import RealityKit
import SwiftUI

struct ARContainer: UIViewRepresentable {
    let arena: Arena
    func makeUIView(context: Context) -> UIView { arena.makeView() }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct Floater: Identifiable {
    let id = UUID()
    let point: CGPoint
    let text: String
}

/// Gate moment (in the menu, while AR warms up) -> 3-2-1 in the score pill -> clear camera with a thin HUD.
struct MatchView: View {
    let mode: GameMode
    var preview = false
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @StateObject private var arena: Arena
    enum Phase { case gate, countdown, playing, paused, over }
    @State private var phase: Phase = .gate
    @State private var count = 3
    @State private var gateProgress: Double = 0
    @State private var floaters: [Floater] = []
    @State private var hurt = false
    @State private var firing = false

    init(mode: GameMode, preview: Bool = false, weapon: Weapon? = nil, skin: Skin? = nil, startPhase: Phase = .gate) {
        self.mode = mode
        self.preview = preview
        let w = weapon ?? Catalog.weapon("vex")
        _arena = StateObject(wrappedValue: Arena(mode: mode, weapon: w, skin: skin ?? Catalog.skin(w.defaultSkin)))
        _phase = State(initialValue: startPhase)
    }

    var body: some View {
        GeometryReader { g in
            ZStack {
                if Arena.arAvailable && !preview {
                    ARContainer(arena: arena).ignoresSafeArea()
                } else {
                    Backdrop(name: "room_preview")
                    if preview { PreviewDrones(size: g.size) }
                }
                if phase != .gate {
                    MatchHUD(hud: arena.hud, mode: mode, tags: preview ? PreviewDrones.tags(g.size) : arena.tags,
                             countdown: phase == .countdown ? count : nil, firing: $firing,
                             onFire: { down in arena.triggerDown = down && phase == .playing },
                             onReload: { arena.tapReload() },
                             onPause: { pause() })
                    ForEach(floaters) { f in FloatText(text: f.text).position(f.point) }
                    DamageEdge(on: hurt)
                }
                if phase == .gate || (preview && phase == .gate) {
                    GateView(mode: mode, progress: gateProgress).transition(.opacity)
                }
                if phase == .paused {
                    PauseSheet(resume: resume, quit: quit)
                }
            }
        }
        .ignoresSafeArea()
        .statusBarHidden(true)
        .onAppear(perform: start)
        .onDisappear { arena.stop() }
        .accessibilityIdentifier("screen.match")
    }

    private func start() {
        guard !preview else { return }
        let p = store.profile
        // the real loadout (init used a placeholder so the StateObject could be built before the environment)
        arena.onKill = { pt, pts in
            let f = Floater(point: pt, text: "+\(pts)")
            withAnimation(.easeOut(duration: 0.15)) { floaters.append(f) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { floaters.removeAll { $0.id == f.id } }
        }
        arena.onDamage = {
            withAnimation(.easeOut(duration: 0.08)) { hurt = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { withAnimation(.easeIn(duration: 0.3)) { hurt = false } }
        }
        arena.onOver = { finish() }
        _ = p
        arena.start()
        withAnimation(.linear(duration: 1.5)) { gateProgress = 1 }
        waitForGate(started: Date())
    }

    /// The gate stays at least 1.5 s and until tracking is ready (at most 4 s).
    private func waitForGate(started: Date) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            let t = Date().timeIntervalSince(started)
            if (t >= 1.5 && arena.ready) || t >= 4 {
                withAnimation(.easeInOut(duration: 0.45)) { phase = .countdown }
                countdown()
            } else {
                waitForGate(started: started)
            }
        }
    }

    private func countdown() {
        count = 3
        SFX.shared.play("ability_on", volume: 0.5)
        for i in 1...3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.7) {
                guard phase == .countdown else { return }
                if i < 3 { count = 3 - i; Haptics.shared.tick() } else {
                    phase = .playing
                    arena.begin()
                    SFX.shared.playMusic(mode == .bossRush ? "music_boss" : "music_match")
                    Haptics.shared.reward()
                }
            }
        }
    }

    private func pause() {
        guard phase == .playing else { return }
        arena.setPaused(true)
        phase = .paused
    }
    private func resume() {
        phase = .playing
        arena.setPaused(false)
    }
    private func quit() {
        arena.logic.leave()
        finish()
    }

    private func finish() {
        guard phase != .over else { return }
        phase = .over
        let r = arena.logic.result()
        app.lastSparksBefore = store.profile.sparks
        let rec = store.record(r)
        app.lastResult = r
        app.lastPlace = rec.place
        app.lastNewBest = rec.newBest
        if rec.newBest, let v = r.rankValue { GameCenter.shared.submit(v, mode: r.mode) }
        arena.stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { app.go(r.ranked || r.score > 0 ? .results : .home) }
    }
}

/// Wraps MatchView so the real equipped weapon/skin reach the Arena (StateObject is built once from init values).
extension MatchView {
    init(mode: GameMode, store: ProfileStore) {
        self.init(mode: mode, weapon: store.profile.equippedWeapon, skin: Catalog.skin(store.profile.equippedSkin))
    }
}

// MARK: - D3 gate (menu screen, never over the camera during play)

struct GateView: View {
    let mode: GameMode
    let progress: Double
    @State private var open = false
    var body: some View {
        GeometryReader { g in
            ZStack {
                Backdrop(name: "bg_gate")
                    .scaleEffect(open ? 1.12 : 1)
                    .animation(.easeIn(duration: 1.6), value: open)
                Embers(tint: Color(hex: 0xFFC060), smoke: true)
                VStack(spacing: 4) {
                    Spacer()
                    VStack(spacing: 2) {
                        Text(mode.title).font(Theme.label(18, .medium)).foregroundStyle(Theme.text.opacity(0.85))
                        Text(T("ENTERING ARENA", "دخول الساحة")).font(Theme.title(min(48, g.size.width * 0.05))).foregroundStyle(Theme.teal)
                            .shadow(color: Theme.teal.opacity(0.7), radius: 8)
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.12))
                            Capsule().fill(LinearGradient(colors: [Theme.amberDeep, Theme.amberHot], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(8, (min(460, g.size.width * 0.42) - 4) * CGFloat(progress)))
                        }
                        .frame(width: min(460, g.size.width * 0.42), height: 8)
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(.top, 8)
                        Text(T("Clear a space around you and keep your eyes on the room.", "فضّي مكان حولك وانتبه للغرفة."))
                            .font(Theme.label(12)).foregroundStyle(Theme.dim).padding(.top, 6)
                    }
                    .padding(.horizontal, 34).padding(.vertical, 16)
                    .background(Plate(cut: 10, cutTopLeading: true, cutBottomTrailing: true, cutTopTrailing: true, cutBottomLeading: true).fill(Color(hex: 0x0B1418, alpha: 0.85)))
                    .overlay(Plate(cut: 10, cutTopLeading: true, cutBottomTrailing: true, cutTopTrailing: true, cutBottomLeading: true).stroke(Theme.teal.opacity(0.7), lineWidth: 1.2))
                    .padding(.bottom, g.size.height * 0.07)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear { open = true }
        .accessibilityIdentifier("screen.gate")
    }
}

// MARK: - D8 HUD (thin, at the edges)

struct MatchHUD: View {
    let hud: HUDState
    let mode: GameMode
    let tags: [DroneTag]
    let countdown: Int?
    @Binding var firing: Bool
    let onFire: (Bool) -> Void
    let onReload: () -> Void
    let onPause: () -> Void

    var body: some View {
        GeometryReader { g in
            let W = g.size.width, H = g.size.height
            ZStack {
                ForEach(tags) { t in TagView(tag: t).position(x: t.point.x + 30, y: t.point.y - 14) }
                Crosshair().position(x: W / 2, y: H / 2)
                if hud.reloading || hud.ammo == 0 {
                    Text(T("RELOADING", "تعبئة")).font(Theme.label(13, .bold)).foregroundStyle(Theme.amberHot)
                        .position(x: W / 2, y: H / 2 + 34)
                }
                // health (top leading)
                HStack(spacing: 8) {
                    Image(systemName: "shield.lefthalf.filled").font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.teal)
                    ZStack(alignment: .leading) {
                        Plate(cut: 5, cutTopLeading: false, cutBottomTrailing: true).stroke(Theme.teal.opacity(0.7), lineWidth: 1)
                        Plate(cut: 5, cutTopLeading: false, cutBottomTrailing: true).fill(hud.health > 30 ? Theme.teal.opacity(0.85) : Theme.danger)
                            .frame(width: max(4, W * 0.2 * CGFloat(hud.health) / 100))
                            .padding(2)
                            .animation(.easeOut(duration: 0.25), value: hud.health)
                    }
                    .frame(width: W * 0.2, height: 14)
                }
                .environment(\.layoutDirection, .leftToRight)
                .position(x: W * 0.03 + (W * 0.2 + 28) / 2, y: H * 0.03 + 16)
                // score + timer pill (top centre)
                VStack(spacing: 4) {
                    Text(countdown.map { "\($0)" } ?? hud.score.grouped)
                        .font(Theme.number(countdown == nil ? 24 : 28)).foregroundStyle(Theme.text)
                        .contentTransition(.numericText())
                        .frame(minWidth: 110).padding(.vertical, 4)
                        .background(Capsule().fill(Theme.tealDeep.opacity(0.45)))
                        .overlay(Capsule().stroke(Theme.teal.opacity(0.7), lineWidth: 1))
                    Text(mode == .waves ? T("WAVE ", "موجة ") + "\(hud.wave)" : hud.timeText)
                        .font(Theme.number(14)).foregroundStyle(Theme.text.opacity(0.9))
                        .padding(.horizontal, 12).padding(.vertical, 2)
                        .background(Capsule().fill(Color.black.opacity(0.35)))
                    if let b = hud.bossHP {
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(0.4))
                            Capsule().fill(Theme.danger).frame(width: 150 * CGFloat(b))
                        }
                        .frame(width: 150, height: 5)
                        .environment(\.layoutDirection, .leftToRight)
                    }
                }
                .position(x: W / 2, y: H * 0.03 + 34)
                // pause (top trailing)
                Button(action: onPause) {
                    Image(systemName: "pause.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.text.opacity(0.85))
                        .frame(width: 38, height: 34).background(Plate(cut: 6).fill(Color.black.opacity(0.3)))
                }
                .position(x: W * 0.955, y: H * 0.03 + 17)
                .accessibilityIdentifier("hud.pause")
                // ammo (bottom leading)
                Button(action: onReload) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            Text("\(hud.ammo)").font(.system(size: 34, weight: .bold).width(.condensed)).foregroundStyle(hud.ammo == 0 ? Theme.danger : Theme.teal)
                            Text("/\(hud.magazine)").font(.system(size: 22, weight: .semibold).width(.condensed)).foregroundStyle(Theme.teal.opacity(0.8))
                        }
                        AmmoArc(fraction: hud.magazine == 0 ? 0 : Double(hud.ammo) / Double(hud.magazine)).frame(width: 74, height: 16)
                    }
                }
                .buttonStyle(.plain)
                .environment(\.layoutDirection, .leftToRight)
                .position(x: W * 0.03 + 44, y: H * 0.86)
                // fire (bottom trailing)
                FireButton(firing: $firing, onFire: onFire)
                    .frame(width: min(124, H * 0.27), height: min(124, H * 0.27))
                    .position(x: W * 0.905, y: H * 0.80)
            }
        }
        .accessibilityIdentifier("hud")
    }
}

struct Crosshair: View {
    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { i in
                Capsule().fill(Theme.teal).frame(width: 9, height: 2)
                    .offset(x: 10)
                    .rotationEffect(.degrees(Double(i) * 90))
            }
            Circle().fill(Theme.teal).frame(width: 3, height: 3)
        }
        .shadow(color: .black.opacity(0.6), radius: 1)
        .frame(width: 30, height: 30)
        .allowsHitTesting(false)
    }
}

struct TagView: View {
    let tag: DroneTag
    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            Path { p in p.move(to: CGPoint(x: 0, y: 16)); p.addLine(to: CGPoint(x: 12, y: 2)); p.addLine(to: CGPoint(x: 40, y: 2)) }
                .stroke(Theme.teal.opacity(0.8), lineWidth: 1)
                .frame(width: 40, height: 16)
                .overlay(alignment: .topTrailing) {
                    Text("\(tag.meters) M").font(Theme.label(12, .semibold)).foregroundStyle(tag.boss ? Theme.danger : Theme.teal)
                        .fixedSize().offset(x: -2, y: -14)
                }
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
    }
}

struct AmmoArc: View {
    let fraction: Double
    var body: some View {
        ZStack {
            ArcShape().stroke(Theme.teal.opacity(0.25), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            ArcShape().trim(from: 0, to: CGFloat(max(0, min(1, fraction)))).stroke(Theme.teal, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .animation(.easeOut(duration: 0.15), value: fraction)
        }
    }
    struct ArcShape: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.minX + 4, y: r.minY + 4))
            p.addQuadCurve(to: CGPoint(x: r.maxX - 4, y: r.minY + 4), control: CGPoint(x: r.midX, y: r.maxY + 2))
            return p
        }
    }
}

struct FireButton: View {
    @Binding var firing: Bool
    let onFire: (Bool) -> Void
    var body: some View {
        GeometryReader { g in
            ZStack {
                Circle().fill(RadialGradient(colors: [Theme.teal.opacity(firing ? 0.4 : 0.18), Theme.tealDeep.opacity(0.12)], center: .center, startRadius: 0, endRadius: g.size.width / 2))
                Circle().stroke(Theme.teal.opacity(0.9), lineWidth: 2)
                Circle().inset(by: 7).stroke(Theme.teal.opacity(0.35), lineWidth: 1)
                Text(T("FIRE", "إطلاق")).font(Theme.title(g.size.width * 0.26)).foregroundStyle(Theme.teal)
            }
            .scaleEffect(firing ? 0.93 : 1)
            .shadow(color: Theme.teal.opacity(firing ? 0.6 : 0.25), radius: firing ? 14 : 6)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if !firing { firing = true; onFire(true) } }
                .onEnded { _ in firing = false; onFire(false) })
        }
        .accessibilityIdentifier("hud.fire")
    }
}

struct FloatText: View {
    let text: String
    @State private var go = false
    var body: some View {
        Text(text).font(.system(size: 34, weight: .heavy).width(.condensed)).foregroundStyle(Theme.teal)
            .shadow(color: Theme.teal.opacity(0.8), radius: 6)
            .offset(y: go ? -46 : 0)
            .opacity(go ? 0 : 1)
            .scaleEffect(go ? 1.1 : 0.8)
            .onAppear { withAnimation(.easeOut(duration: 0.75)) { go = true } }
            .allowsHitTesting(false)
    }
}

/// Thin red glow on the screen edges only (the middle of the camera stays clear).
struct DamageEdge: View {
    let on: Bool
    var body: some View {
        GeometryReader { g in
            let e = min(g.size.width, g.size.height) * HUDLayout.damageEdge
            Rectangle().strokeBorder(LinearGradient(colors: [Theme.danger.opacity(0.85), Theme.danger.opacity(0.2)], startPoint: .top, endPoint: .bottom), lineWidth: e)
                .blur(radius: e * 0.4)
                .opacity(on ? 1 : 0)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityIdentifier("damageEdge")
    }
}

struct PauseSheet: View {
    let resume: () -> Void
    let quit: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            GlassPanel(tint: Theme.teal) {
                VStack(spacing: 14) {
                    Text(T("PAUSED", "متوقف")).font(Theme.title(34)).foregroundStyle(Theme.text)
                    AmberButton(title: T("RESUME", "كمّل"), height: 50, minWidth: 220, action: resume)
                    GlassButton(title: T("Leave match", "اطلع من الجولة"), tint: Theme.steel, height: 44, action: quit)
                        .frame(width: 220)
                }
                .padding(10)
            }
        }
        .accessibilityIdentifier("pause")
    }
}

/// Snapshot / Simulator stand-in for the drones (pictures of the real 3D drone).
struct PreviewDrones: View {
    let size: CGSize
    static func tags(_ s: CGSize) -> [DroneTag] {
        [DroneTag(id: 1, point: CGPoint(x: s.width * 0.22, y: s.height * 0.25), meters: 3, boss: false, hp: 1),
         DroneTag(id: 2, point: CGPoint(x: s.width * 0.63, y: s.height * 0.33), meters: 4, boss: false, hp: 1)]
    }
    var body: some View {
        ZStack {
            Art.image("drone_preview").resizable().scaledToFit().frame(width: size.width * 0.17)
                .position(x: size.width * 0.21, y: size.height * 0.36)
            Art.image("drone_preview").resizable().scaledToFit().frame(width: size.width * 0.13)
                .position(x: size.width * 0.62, y: size.height * 0.43)
            Circle().fill(RadialGradient(colors: [Theme.amberHot, Theme.amber.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: 50))
                .frame(width: 100, height: 100).position(x: size.width * 0.62, y: size.height * 0.43).blendMode(.plusLighter)
            FloatText(text: "+100").position(x: size.width * 0.74, y: size.height * 0.32)
        }
    }
}
