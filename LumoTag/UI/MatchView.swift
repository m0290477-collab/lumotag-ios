import AVFoundation
import RealityKit
import SwiftUI
import UIKit

struct ARContainer: UIViewRepresentable {
    let arena: Arena
    func makeUIView(context: Context) -> UIView { arena.makeView() }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct Floater: Identifiable {
    let id = UUID()
    let point: CGPoint
    let text: String
    var color: Color = Theme.teal
    var small = false
}

/// Gate moment (menu, while AR warms up) -> 3-2-1 -> clear camera with the player's own HUD layout.
/// Build 37: camera-permission screen, tracking banner + recalibrate, pause on background / interruption,
/// hit markers, damage numbers, damage direction, callouts, radar, edge arrows, dodge, weapon switch, FPS read-out.
struct MatchView: View {
    let mode: GameMode
    var preview = false
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var arena: Arena
    enum Phase { case gate, countdown, playing, paused, over, noCamera, editor }
    @State private var phase: Phase = .gate
    /// Build 40: when the match screen opened (play time counts the whole match, countdown and pauses included).
    @State private var opened = Date()
    @State private var count = 3
    @State private var gateProgress: Double = 0
    @State private var floaters: [Floater] = []
    @State private var hurt = false
    @State private var hurtAngle: Double = 0
    @State private var marker: HitEvent?
    @State private var markerID = 0
    @State private var callout: String?
    @State private var configured = false
    @State private var bloom = false
    // build 38
    @State private var aiming = false
    @State private var caption: String?
    /// First-match tutorial: 0 fire, 1 dodge, 2 zoom, 3 done (-1 = not shown).
    @State private var tut = -1
    @State private var emblems: [EmblemPop] = []
    @State private var mini: NetPlayer?

    init(mode: GameMode, preview: Bool = false, weapon: Weapon? = nil, skin: Skin? = nil, startPhase: Phase = .gate, level: Int = 1) {
        self.mode = mode
        self.preview = preview
        let w = MatchLogic.forcedWeapon(mode) ?? weapon ?? Catalog.weapon("vex")
        let sk = MatchLogic.forcedWeapon(mode) != nil ? Catalog.skin(w.defaultSkin) : (skin ?? Catalog.skin(w.defaultSkin))
        _arena = StateObject(wrappedValue: Arena(mode: mode, weapon: w, skin: sk, level: level))
        _phase = State(initialValue: startPhase)
    }

    var body: some View {
        let s = store.profile.settings
        GeometryReader { g in
            ZStack {
                Group {
                    if Arena.arAvailable && !preview {
                        if configured { ARContainer(arena: arena).ignoresSafeArea() } else { Color.black.ignoresSafeArea() }
                    } else {
                        ZStack {
                            Backdrop(name: "room_preview")
                            if preview { PreviewDrones(size: g.size) }
                        }
                    }
                }
                // build 38 zoom: the whole camera view scales around the crosshair (the hit ray is unchanged)
                .scaleEffect(zoomNow, anchor: .center)
                .animation(.easeOut(duration: 0.18), value: aiming)
                .clipped()
                if aiming && arena.logic.weapon.scoped && phase == .playing {
                    ScopeOverlay(range: arena.range, tint: arena.logic.weapon.beamColor).transition(.opacity)
                }
                if aiming && !arena.logic.weapon.scoped && phase == .playing {
                    // build 39: a sight dot on the crosshair while aiming (the crosshair itself stays visible)
                    ADSDot(tint: arena.logic.weapon.beamColor).position(x: g.size.width / 2, y: g.size.height / 2).allowsHitTesting(false)
                }
                ForEach(emblems) { e in
                    KillEmblemView(look: KillEmblem.look(store.profile.level), points: e.points).position(e.point).allowsHitTesting(false)
                }
                if phase != .gate && phase != .noCamera {
                    MatchHUD(hud: arena.hud, mode: mode, settings: s, tags: preview ? PreviewDrones.tags(g.size) : arena.tags,
                             countdown: phase == .countdown ? count : nil, bloom: bloom, zoom: zoomNow, aiming: aiming,
                             scoped: aiming && arena.logic.weapon.scoped,
                             onFire: { down in arena.setTrigger(down && phase == .playing); if down { pulseBloom(); tutorialDid(0) } },
                             onReload: { setAim(false); arena.tapReload() },
                             onPause: { pause() },
                             onDodge: { arena.dodge(); tutorialDid(1) },
                             onSwitch: { setAim(false); arena.switchWeapon() },
                             onInspect: { arena.inspect() },
                             onZoom: { setAim(!aiming); tutorialDid(2) })
                    ForEach(floaters) { f in FloatText(text: f.text, color: f.color, small: f.small).position(f.point) }
                    if let m = marker, s.hitMarker != 2 {
                        HitMarker(kill: m.kill, ring: s.hitMarker == 1).id(markerID).position(x: g.size.width / 2, y: g.size.height / 2)
                    }
                    DamageEdge(on: hurt, angle: hurtAngle, color: Palette.danger(s.colorBlind))
                    LowHealthEdge(health: arena.hud.health, color: Palette.danger(s.colorBlind))
                    if let c = callout {
                        Text(c).font(Theme.title(30)).foregroundStyle(Palette.danger(s.colorBlind))
                            .shadow(color: .black.opacity(0.7), radius: 3)
                            .position(x: g.size.width / 2, y: g.size.height * 0.28)
                            .transition(.scale.combined(with: .opacity))
                    }
                    if phase == .playing && !arena.tracking.ok && arena.ready {
                        TrackingBanner(text: arena.tracking.text) { arena.recalibrate() }
                            .position(x: g.size.width / 2, y: g.size.height * 0.2)
                    }
                    if let c = caption {
                        Text(c).font(Theme.label(13, .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 10).padding(.vertical, 4).background(Capsule().fill(Color.black.opacity(0.6)))
                            .position(x: g.size.width / 2, y: g.size.height * 0.84)
                            .accessibilityIdentifier("hud.caption")
                    }
                    if tut >= 0 && tut < 3 && phase == .playing {
                        TutorialBanner(step: tut) { endTutorial() }
                            .position(x: g.size.width / 2, y: g.size.height * 0.2)
                    }
                    if Net39.shared.active {
                        PartyBoard { mini = $0 }
                            .frame(width: 170, alignment: .trailing)
                            .position(x: g.size.width - 100, y: g.size.height * 0.36)
                    }
                    if let m = mini {
                        MiniProfileView(player: m, blocked: store.profile.x.blocked.contains(m.id), isMe: m.id == store.profile.x.playerID,
                                        photo: store.profile.x40.hiddenPhotos.contains(m.id) ? nil : Net39.shared.photos[m.id].flatMap { UIImage(data: $0) },
                                        onClose: { mini = nil },
                                        onBlock: { store.block(m.id); Net39.shared.blocked.insert(m.id); mini = nil },
                                        onReport: { store.hidePhoto(of: m.id, report: true); Report40.open(m) })
                    }
                    if s.showFPS {
                        Text("\(arena.fps) FPS").font(Theme.number(11)).foregroundStyle(Theme.text.opacity(0.8))
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(Color.black.opacity(0.45)))
                            .position(x: g.size.width / 2, y: g.size.height - 14)
                    }
                }
                if phase == .gate {
                    LoadingView38(mode: mode, weapon: arena.logic.weapon, skin: arena.skin.id, progress: gateProgress).transition(.opacity)
                }
                if phase == .paused {
                    PauseSheet(resume: resume, quit: quit, editHUD: { phase = .editor }, recalibrate: { arena.recalibrate(); resume() })
                }
                if phase == .editor {
                    HUDEditorView(onClose: { phase = .paused })
                }
                if phase == .noCamera {
                    CameraDeniedView { app.go(.home) }
                }
            }
        }
        .ignoresSafeArea()
        .statusBarHidden(true)
        .onAppear(perform: start)
        .onDisappear { arena.stop(); SFX.shared.inMatch = false }
        .onChange(of: scenePhase) { _, p in
            // backgrounded, a call, Control Center: stop the match where it is
            if p != .active { pauseForSystem() }
        }
        .accessibilityIdentifier("screen.match")
    }

    private func start() {
        guard !preview else { return }
        guard Arena.arAvailable else { configure(); return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async { if ok { configure() } else { phase = .noCamera } }
            }
        default: phase = .noCamera
        }
    }

    private func configure() {
        let p = store.profile
        arena.settings = p.settings
        if let b = p.wearing(.beam), !Cosmetics.isDefault(b), let c = Cosmetics.item(b) { arena.beamOverride = c.rgb }
        if let h = p.wearing(.hit), let c = Cosmetics.item(h) { arena.hitColor = c.rgb }
        if let k = p.wearing(.kill), let c = Cosmetics.item(k) { arena.killColor = c.rgb }
        // build 40: laser trail, crosshair theme and HUD theme from the store
        if let t = p.wearing(.trail), !Cosmetics.isDefault(t), let c = Cosmetics.item(t) { arena.trailColor = c.rgb }
        CrossTheme40.crosshair = p.wearing(.crosshair).flatMap { Cosmetics.item($0) }.flatMap { Cosmetics.isDefault($0.id) ? nil : $0 }
        CrossTheme40.hud = p.wearing(.hud).flatMap { Cosmetics.item($0) }.flatMap { Cosmetics.isDefault($0.id) ? nil : $0 }
        if let gl = p.wearing(.glove), !Cosmetics.isDefault(gl), let c = Cosmetics.item(gl) {
            arena.gloveTint = UIColor(red: CGFloat(c.rgb.x), green: CGFloat(c.rgb.y), blue: CGFloat(c.rgb.z), alpha: 1)
        }
        if let w2 = p.ownedWeapons.reversed().first(where: { $0 != p.equippedWeapon.id }) {
            arena.secondary = (Catalog.weapon(w2), Catalog.skin(p.skin(for: w2)))
        }
        arena.onKill = { pt, pts in
            addFloater(Floater(point: CGPoint(x: pt.x, y: pt.y - 26), text: "+\(pts)"))
            let e = EmblemPop(point: CGPoint(x: pt.x, y: pt.y - 70), points: pts)
            emblems.append(e)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { emblems.removeAll { $0.id == e.id } }
            Net39.shared.localKill(points: pts)
        }
        arena.onHit = { e in
            markerID += 1
            marker = e
            let id = markerID
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { if markerID == id { marker = nil } }
            if p.settings.damageNumbers {
                let jitter = CGFloat.random(in: -18...18)
                addFloater(Floater(point: CGPoint(x: e.point.x + jitter, y: e.point.y), text: "\(e.damage)", color: e.crit ? Theme.amberHot : .white, small: true))
            }
        }
        arena.onDamage = { a in
            hurtAngle = a
            withAnimation(.easeOut(duration: 0.08)) { hurt = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { withAnimation(.easeIn(duration: 0.3)) { hurt = false } }
        }
        arena.onCallout = { text in
            withAnimation(.spring(duration: 0.25)) { callout = text }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { if callout == text { withAnimation { callout = nil } } }
        }
        arena.onInterrupted = { pauseForSystem() }
        arena.onCaption = { text in
            withAnimation(.easeOut(duration: 0.15)) { caption = text }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { if caption == text { withAnimation { caption = nil } } }
        }
        arena.onOver = { finish() }
        configured = true
        arena.start()
        withAnimation(.linear(duration: 1.5)) { gateProgress = 1 }
        waitForGate(started: Date())
    }

    private func addFloater(_ f: Floater) {
        withAnimation(.easeOut(duration: 0.15)) { floaters.append(f) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { floaters.removeAll { $0.id == f.id } }
    }

    private func pulseBloom() {
        bloom = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { bloom = false }
    }

    /// The gate stays at least 1.5 s and until tracking is ready (at most 4 s).
    private func waitForGate(started: Date) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            guard phase == .gate else { return }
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
                    if !store.profile.tutorialSeen { tut = 0 }
                    if store.profile.settings.musicInMatch { SFX.shared.inMatch = true; SFX.shared.playMusic(Foes41.music(mode)) }   // build 41: per-mode music
                    Haptics.shared.reward()
                }
            }
        }
    }

    private var zoomNow: CGFloat { aiming ? CGFloat(Arena.zoom(for: arena.logic.weapon)) : 1 }

    private func setAim(_ on: Bool) {
        let v = on && phase == .playing
        guard v != aiming else { return }
        aiming = v
        arena.setAim(v)
        Haptics.shared.tick()
    }

    /// The tutorial moves on when the player does the step (fire, dodge, zoom).
    private func tutorialDid(_ step: Int) {
        guard tut == step else { return }
        withAnimation(.spring(duration: 0.35)) { tut += 1 }
        if tut >= 3 { endTutorial() }
    }

    private func endTutorial() {
        withAnimation { tut = 3 }
        store.update { $0.tutorialSeen = true }
    }

    private func pauseForSystem() {
        if phase == .playing || phase == .countdown {
            arena.setPaused(true)
            phase = .paused
        }
    }

    private func pause() {
        guard phase == .playing else { return }
        setAim(false)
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
        store.after40(r, weapon: arena.logic.weapon.id, wallSeconds: Date().timeIntervalSince(opened))
        app.lastResult = r
        app.lastPlace = rec.place
        app.lastNewBest = rec.newBest
        app.lastLP = store.afterMatch(r, weekend: app.weekendRun && mode == .timeAttack)
        app.weekendRun = false
        // b46 (audit C2): never Easy, never an implausible score; a sealed run record backs every submission
        if let v = store.lastRankedBest { GameCenter.shared.submit(v, mode: r.mode) }
        Net39.shared.localFinished(score: r.score, kills: r.kills)
        DispatchQueue.main.async { arena.stop() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { app.go(r.ranked || r.score > 0 ? .results : .home) }
    }
}

/// Wraps MatchView so the real equipped weapon/skin reach the Arena (StateObject is built once from init values).
extension MatchView {
    init(mode: GameMode, store: ProfileStore) {
        self.init(mode: mode, weapon: store.profile.equippedWeapon, skin: Catalog.skin(store.profile.equippedSkin), level: store.profile.level)
    }
}

// MARK: - Camera permission denied (Apple 5.1.1: explain + Settings link, never a black game)

struct CameraDeniedView: View {
    let back: () -> Void
    var body: some View {
        ZStack {
            Backdrop(name: "bg_gate", dim: 0.55)
            GlassPanel(tint: Theme.teal) {
                VStack(spacing: 14) {
                    Image(systemName: "camera.fill").font(.system(size: 38, weight: .semibold)).foregroundStyle(Theme.teal)
                    Text(T("Camera access is off", "الكاميرا مقفولة")).font(Theme.title(30)).foregroundStyle(Theme.text)
                    Text(T("Babylon AR shows your room through the rear camera so drones can fly around you. Nothing is recorded or uploaded. Turn on Camera for Babylon AR in Settings to play.",
                           "بابل يعرض غرفتك من الكاميرا الخلفية حتى تطير الدرونات حولك. ما نسجل ولا نرفع أي شي. شغّل الكاميرا لبابل من الإعدادات حتى تلعب."))
                        .font(Theme.label(14)).foregroundStyle(Theme.dim).multilineTextAlignment(.center).frame(maxWidth: 460)
                    HStack(spacing: 12) {
                        GlassButton(title: T("Back", "رجوع"), tint: Theme.steel, height: 46, action: back).frame(width: 160)
                        AmberButton(title: T("OPEN SETTINGS", "افتح الإعدادات"), height: 46, minWidth: 220) {
                            if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                        }
                        .accessibilityIdentifier("camera.settings")
                    }
                }
                .padding(8)
            }
        }
        .accessibilityIdentifier("screen.nocamera")
    }
}

struct TrackingBanner: View {
    let text: String
    let recalibrate: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "viewfinder").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.amberHot)
            Text(text).font(Theme.label(14, .semibold)).foregroundStyle(Theme.text)
            Button(action: { Haptics.shared.ui(); recalibrate() }) {
                Text(T("Recalibrate", "أعد المعايرة")).font(Theme.label(13, .bold)).foregroundStyle(.black)
                    .padding(.horizontal, 10).padding(.vertical, 5).background(Capsule().fill(Theme.amberHot))
            }
            .accessibilityIdentifier("hud.recalibrate")
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Capsule().fill(Color.black.opacity(0.6)))
        .overlay(Capsule().stroke(Theme.amber.opacity(0.6), lineWidth: 1))
        .accessibilityIdentifier("hud.tracking")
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

// MARK: - HUD (every control placed from the player's layout)

struct MatchHUD: View {
    let hud: HUDState
    let mode: GameMode
    let settings: GameSettings
    let tags: [DroneTag]
    let countdown: Int?
    var bloom = false
    var zoom: CGFloat = 1
    var aiming = false
    var scoped = false
    let onFire: (Bool) -> Void
    let onReload: () -> Void
    let onPause: () -> Void
    var onDodge: () -> Void = {}
    var onSwitch: () -> Void = {}
    var onInspect: () -> Void = {}
    var onZoom: () -> Void = {}

    var body: some View {
        GeometryReader { g in
            let layout = HUD37.layout(settings, size: g.size)
            // build 38 (owner 11:50 PST "everything too close to the eye"): the whole HUD 12 % smaller
            let k = g.size.height / 390 * CGFloat(settings.hudSize) * 0.88
            let cx = g.size.width / 2, cy = g.size.height / 2
            ZStack {
                if !settings.minimalHUD && settings.enemyTags {
                    ForEach(tags.filter { !$0.offscreen }) { t in
                        TagView(tag: t, danger: Palette.danger(settings.colorBlind))
                            .position(x: cx + (t.point.x - cx) * zoom + 30, y: cy + (t.point.y - cy) * zoom - 14)
                    }
                }
                if settings.offscreenArrows {
                    ForEach(tags.filter(\.offscreen)) { t in EdgeArrow(tag: t, size: g.size, color: t.boss ? Palette.danger(settings.colorBlind) : Theme.amberHot) }
                }
                if !scoped {
                    Group {
                        if let ct = CrossTheme40.crosshair {
                            Crosshair40(kind: ct.symbol, color: CrossTheme40.hud?.color ?? ct.color, size: 30 * CGFloat(settings.crossSize))
                                .scaleEffect(bloom ? 1.15 : 1)
                        } else {
                            Crosshair(style: settings.crosshair, color: CrossTheme40.hud?.color ?? CrossColors.color(settings.crossColor), size: CGFloat(settings.crossSize), bloom: bloom)
                        }
                    }
                        .position(x: g.size.width / 2, y: g.size.height / 2)
                        .onTapGesture(count: 2) { onInspect() }
                }
                if hud.overheated || (hud.reloading && !hud.overheats) || (hud.ammo == 0 && !hud.overheats) {
                    Text(hud.overheated ? T("OVERHEATED", "سخن السلاح") : T("RECHARGING", "شحن"))
                        .font(Theme.label(13, .bold)).foregroundStyle(hud.overheated ? Palette.danger(settings.colorBlind) : Theme.amberHot)
                        .position(x: g.size.width / 2, y: g.size.height / 2 + 34)
                } else if hud.overheats && settings.overheatWarning && Double(hud.ammo) < Double(hud.magazine) * 0.25 {
                    Text(T("HOT", "حار")).font(Theme.label(12, .bold)).foregroundStyle(Theme.amberHot)
                        .position(x: g.size.width / 2, y: g.size.height / 2 + 34)
                }
                ForEach(HUDControl.allCases) { c in
                    if let it = layout[c], it.shown, !(settings.minimalHUD && c == .radar) {
                        HUDControlView(control: c, hud: hud, mode: mode, settings: settings, tags: tags, countdown: countdown, aiming: aiming,
                                       onFire: onFire, onReload: onReload, onPause: onPause, onDodge: onDodge, onSwitch: onSwitch, onZoom: onZoom)
                            .scaleEffect(CGFloat(it.scale) * k * (c == .fire || c == .fire2 ? CGFloat(settings.fireSize) : 1))
                            .opacity(it.opacity * settings.hudOpacity)
                            .position(x: CGFloat(it.x) * g.size.width, y: CGFloat(it.y) * g.size.height)
                    }
                }
            }
        }
        .accessibilityIdentifier("hud")
    }
}

/// One HUD control drawn at its base size (the layout scales and places it). Also used by the HUD editor.
struct HUDControlView: View {
    let control: HUDControl
    let hud: HUDState
    let mode: GameMode
    let settings: GameSettings
    var tags: [DroneTag] = []
    var countdown: Int?
    var aiming = false
    var editing = false
    var onFire: (Bool) -> Void = { _ in }
    var onReload: () -> Void = {}
    var onPause: () -> Void = {}
    var onDodge: () -> Void = {}
    var onSwitch: () -> Void = {}
    var onZoom: () -> Void = {}

    var body: some View {
        let b = control.base
        Group {
            switch control {
            case .health: HealthBar(health: hud.health, danger: Palette.danger(settings.colorBlind))
            case .score: ScorePill(hud: hud, mode: mode, countdown: countdown, minimal: settings.minimalHUD)
            case .pause:
                RoundIcon(symbol: "pause.fill", tint: Theme.text, plate: true)
                    .onTapGesture { if !editing { onPause() } }
                    .accessibilityIdentifier("hud.pause")
            case .radar: RadarView(tags: tags)
            case .ammo:
                AmmoView(hud: hud)
                    .onTapGesture { if !editing { onReload() } }
            case .reload:
                RoundIcon(symbol: hud.overheats ? "wind" : "arrow.clockwise", tint: Theme.teal)
                    .onTapGesture { if !editing { onReload() } }
                    .accessibilityIdentifier("hud.reload")
            case .fire, .fire2:
                FireButton(title: T("FIRE", "إطلاق"), enabled: !editing, onFire: onFire)
                    .accessibilityIdentifier(control == .fire ? "hud.fire" : "hud.fire2")
            case .dodge:
                CooldownIcon(symbol: "arrow.left.and.right", ready: hud.dodgeReady, tint: Theme.teal)
                    .onTapGesture { if !editing { onDodge() } }
                    .accessibilityIdentifier("hud.dodge")
            case .switchW:
                RoundIcon(symbol: "arrow.triangle.2.circlepath", tint: hud.canSwitch || editing ? Theme.amberHot : Theme.dim)
                    .onTapGesture { if !editing { onSwitch() } }
                    .accessibilityIdentifier("hud.switch")
            case .zoom:
                RoundIcon(symbol: aiming ? "scope" : "plus.magnifyingglass", tint: aiming ? Theme.amberHot : Theme.teal)
                    .onTapGesture { if !editing { onZoom() } }
                    .accessibilityIdentifier("hud.zoom")
            }
        }
        .frame(width: b.width, height: b.height)
    }
}

struct HealthBar: View {
    let health: Int
    let danger: Color
    var body: some View {
        GeometryReader { g in
            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled").font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.teal)
                ZStack(alignment: .leading) {
                    Plate(cut: 5, cutTopLeading: false, cutBottomTrailing: true).stroke(Theme.teal.opacity(0.7), lineWidth: 1)
                    Plate(cut: 5, cutTopLeading: false, cutBottomTrailing: true).fill(health > 30 ? Theme.teal.opacity(0.85) : danger)
                        .frame(width: max(4, (g.size.width - 32) * CGFloat(health) / 100))
                        .padding(2)
                        .animation(.easeOut(duration: 0.25), value: health)
                }
                .frame(height: 14)
            }
            .frame(maxHeight: .infinity)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

struct ScorePill: View {
    let hud: HUDState
    let mode: GameMode
    let countdown: Int?
    var minimal = false
    var body: some View {
        VStack(spacing: 4) {
            Text(countdown.map { "\($0)" } ?? hud.score.grouped)
                .font(Theme.number(countdown == nil ? 24 : 28)).foregroundStyle(Theme.text)
                .contentTransition(.numericText())
                .frame(minWidth: 110).padding(.vertical, 4)
                .background(Capsule().fill(Theme.tealDeep.opacity(0.45)))
                .overlay(Capsule().stroke(Theme.teal.opacity(0.7), lineWidth: 1))
            if !minimal {
                Text(hud.objective.isEmpty ? (mode == .waves ? T("WAVE ", "موجة ") + "\(hud.wave)" : hud.timeText)
                     : (hud.timed ? hud.timeText + "  ·  " + hud.objective : hud.objective))
                    .font(Theme.number(14)).foregroundStyle(Theme.text.opacity(0.9))
                    .padding(.horizontal, 12).padding(.vertical, 2)
                    .background(Capsule().fill(Color.black.opacity(0.35)))
            }
            if let b = hud.bossHP {
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.4))
                    Capsule().fill(Theme.danger).frame(width: 150 * CGFloat(b))
                }
                .frame(width: 150, height: 5)
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .fixedSize()
    }
}

struct AmmoView: View {
    let hud: HUDState
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // build 41: the charge beam's charge and the minigun's spin-up
            if hud.charge > 0 {
                Text(hud.charge >= 1 ? T("FULL CHARGE", "شحنة كاملة") : T("CHARGING", "يشحن")).font(Theme.label(11, .bold))
                    .foregroundStyle(hud.charge >= 1 ? Theme.amberHot : Color(hex: 0xC9A0FF))
                AmmoArc(fraction: hud.charge, tint: hud.charge >= 1 ? Theme.amberHot : Color(hex: 0xC9A0FF)).frame(width: 74, height: 16)
            } else if hud.spin > 0 && hud.spin < 1 {
                Text(T("SPIN-UP", "يدور")).font(Theme.label(11, .bold)).foregroundStyle(Theme.teal)
            }
            if hud.overheats {
                Text(T("HEAT", "حرارة")).font(Theme.label(11, .bold)).foregroundStyle(hud.overheated ? Theme.danger : Theme.amberHot)
                AmmoArc(fraction: hud.magazine == 0 ? 0 : 1 - Double(hud.ammo) / Double(hud.magazine), tint: hud.overheated ? Theme.danger : Theme.amberHot)
                    .frame(width: 74, height: 16)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("\(hud.ammo)").font(.system(size: 34, weight: .bold).width(.condensed)).foregroundStyle(hud.ammo == 0 ? Theme.danger : Theme.teal)
                    Text("/\(hud.magazine)").font(.system(size: 22, weight: .semibold).width(.condensed)).foregroundStyle(Theme.teal.opacity(0.8))
                }
                AmmoArc(fraction: hud.magazine == 0 ? 0 : Double(hud.ammo) / Double(hud.magazine)).frame(width: 74, height: 16)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .contentShape(Rectangle())
        .accessibilityIdentifier("hud.ammo")
    }
}

struct RoundIcon: View {
    let symbol: String
    let tint: Color
    var plate = false
    var body: some View {
        GeometryReader { g in
            ZStack {
                if plate {
                    Plate(cut: 6).fill(Color.black.opacity(0.3))
                } else {
                    Circle().fill(Color.black.opacity(0.32))
                    Circle().stroke(tint.opacity(0.8), lineWidth: 1.5)
                }
                Image(systemName: symbol).font(.system(size: min(g.size.width, g.size.height) * 0.42, weight: .bold)).foregroundStyle(tint)
            }
        }
        .contentShape(Rectangle())
    }
}

struct CooldownIcon: View {
    let symbol: String
    let ready: Double
    let tint: Color
    var body: some View {
        GeometryReader { g in
            ZStack {
                Circle().fill(Color.black.opacity(0.32))
                Circle().stroke(tint.opacity(0.25), lineWidth: 3)
                Circle().trim(from: 0, to: CGFloat(max(0, min(1, ready)))).stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: symbol).font(.system(size: g.size.width * 0.38, weight: .bold)).foregroundStyle(ready >= 1 ? tint : Theme.dim)
            }
        }
        .contentShape(Circle())
    }
}

/// Small top-down radar: you in the middle, drones as dots (5 m range), ahead = up.
struct RadarView: View {
    let tags: [DroneTag]
    var body: some View {
        GeometryReader { g in
            let r = g.size.width / 2
            ZStack {
                Circle().fill(Color.black.opacity(0.35))
                Circle().stroke(Theme.teal.opacity(0.5), lineWidth: 1)
                Circle().stroke(Theme.teal.opacity(0.2), lineWidth: 1).padding(r * 0.5)
                Path { p in p.move(to: CGPoint(x: r, y: r)); p.addLine(to: CGPoint(x: r - r * 0.5, y: r * 0.15)); p.move(to: CGPoint(x: r, y: r)); p.addLine(to: CGPoint(x: r + r * 0.5, y: r * 0.15)) }
                    .stroke(Theme.teal.opacity(0.25), lineWidth: 1)
                Circle().fill(Theme.teal).frame(width: 5, height: 5)
                ForEach(tags) { t in
                    let d = min(1, t.distance / 5) * Double(r - 5)
                    Circle().fill(t.boss ? Theme.danger : Theme.amberHot).frame(width: t.boss ? 8 : 6, height: t.boss ? 8 : 6)
                        .position(x: r + CGFloat(sin(t.bearing) * d), y: r - CGFloat(cos(t.bearing) * d))
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityIdentifier("hud.radar")
    }
}

/// Arrow at the screen edge pointing to a drone you cannot see.
struct EdgeArrow: View {
    let tag: DroneTag
    let size: CGSize
    let color: Color
    var body: some View {
        let rx = size.width * 0.44, ry = size.height * 0.4
        Image(systemName: "chevron.right").font(.system(size: 22, weight: .heavy)).foregroundStyle(color)
            .shadow(color: .black.opacity(0.7), radius: 2)
            .rotationEffect(.radians(tag.angle))
            .position(x: size.width / 2 + CGFloat(cos(tag.angle)) * rx, y: size.height / 2 + CGFloat(sin(tag.angle)) * ry)
            .allowsHitTesting(false)
    }
}

struct Crosshair: View {
    var style = 0
    var color: Color = Theme.teal
    var size: CGFloat = 1
    var bloom = false
    var body: some View {
        ZStack {
            switch style {
            case 1:
                Circle().fill(color).frame(width: 6, height: 6)
            case 2:
                Circle().stroke(color, lineWidth: 2).frame(width: bloom ? 26 : 20, height: bloom ? 26 : 20)
                Circle().fill(color).frame(width: 3, height: 3)
            case 3:
                Image(systemName: "chevron.up").font(.system(size: 16, weight: .heavy)).foregroundStyle(color).offset(y: 6)
                Circle().fill(color).frame(width: 3, height: 3)
            default:
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(color).frame(width: 9, height: 2)
                        .offset(x: bloom ? 14 : 10)
                        .rotationEffect(.degrees(Double(i) * 90))
                }
                Circle().fill(color).frame(width: 3, height: 3)
            }
        }
        .scaleEffect(size)
        .animation(.easeOut(duration: 0.1), value: bloom)
        .shadow(color: .black.opacity(0.6), radius: 1)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
}

struct HitMarker: View {
    let kill: Bool
    let ring: Bool
    @State private var go = false
    var body: some View {
        ZStack {
            if ring {
                Circle().stroke(kill ? Theme.danger : .white, lineWidth: 2.5).frame(width: 30, height: 30)
            } else {
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(kill ? Theme.danger : .white).frame(width: 10, height: 2.5)
                        .offset(x: 11)
                        .rotationEffect(.degrees(45 + Double(i) * 90))
                }
            }
        }
        .scaleEffect(go ? (kill ? 1.35 : 1.1) : 0.8)
        .opacity(go ? 0 : 1)
        .shadow(color: .black.opacity(0.7), radius: 1)
        .onAppear { withAnimation(.easeOut(duration: 0.18)) { go = true } }
        .allowsHitTesting(false)
        .accessibilityIdentifier("hud.hitmarker")
    }
}

struct TagView: View {
    let tag: DroneTag
    var danger: Color = Theme.danger
    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(alignment: .bottom, spacing: 0) {
                Path { p in p.move(to: CGPoint(x: 0, y: 16)); p.addLine(to: CGPoint(x: 12, y: 2)); p.addLine(to: CGPoint(x: 40, y: 2)) }
                    .stroke(Theme.teal.opacity(0.8), lineWidth: 1)
                    .frame(width: 40, height: 16)
                    .overlay(alignment: .topTrailing) {
                        Text("\(tag.meters) M").font(Theme.label(12, .semibold)).foregroundStyle(tag.boss ? danger : Theme.teal)
                            .fixedSize().offset(x: -2, y: -14)
                    }
            }
            if tag.hp < 0.999 {
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.5))
                    Capsule().fill(tag.hp > 0.35 ? Theme.teal : danger).frame(width: 34 * CGFloat(max(0, tag.hp)))
                }
                .frame(width: 34, height: 3)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
    }
}

struct AmmoArc: View {
    let fraction: Double
    var tint: Color = Theme.teal
    var body: some View {
        ZStack {
            ArcShape().stroke(tint.opacity(0.25), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            ArcShape().trim(from: 0, to: CGFloat(max(0, min(1, fraction)))).stroke(tint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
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

/// FIRE: a press that can never stick. @GestureState resets by itself when the touch ends OR is cancelled (a system
/// alert, a notification pull), which DragGesture.onEnded alone missed in build 36.
struct FireButton: View {
    var title: String = "FIRE"
    var enabled = true
    let onFire: (Bool) -> Void
    @GestureState private var pressed = false
    var body: some View {
        GeometryReader { g in
            ZStack {
                Circle().fill(RadialGradient(colors: [Theme.teal.opacity(pressed ? 0.4 : 0.18), Theme.tealDeep.opacity(0.12)], center: .center, startRadius: 0, endRadius: g.size.width / 2))
                Circle().stroke(Theme.teal.opacity(0.9), lineWidth: 2)
                Circle().inset(by: 7).stroke(Theme.teal.opacity(0.35), lineWidth: 1)
                Text(title).font(Theme.title(g.size.width * 0.26)).foregroundStyle(Theme.teal)
            }
            .scaleEffect(pressed ? 0.93 : 1)
            .shadow(color: Theme.teal.opacity(pressed ? 0.6 : 0.25), radius: pressed ? 14 : 6)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).updating($pressed) { _, state, _ in if enabled { state = true } })
            .onChange(of: pressed) { _, v in onFire(v) }
        }
    }
}

struct FloatText: View {
    let text: String
    var color: Color = Theme.teal
    var small = false
    @State private var go = false
    var body: some View {
        Text(text).font(.system(size: small ? 20 : 34, weight: .heavy).width(.condensed)).foregroundStyle(color)
            .shadow(color: color.opacity(0.8), radius: small ? 3 : 6)
            .shadow(color: .black.opacity(0.6), radius: 1)
            .offset(y: go ? (small ? -30 : -46) : 0)
            .opacity(go ? 0 : 1)
            .scaleEffect(go ? 1.1 : 0.8)
            .onAppear { withAnimation(.easeOut(duration: 0.75)) { go = true } }
            .allowsHitTesting(false)
    }
}

/// Red glow on the screen edge the hit came from (the middle of the camera stays clear).
struct DamageEdge: View {
    let on: Bool
    var angle: Double = 0
    var color: Color = Theme.danger
    var body: some View {
        GeometryReader { g in
            let e = min(g.size.width, g.size.height) * HUDLayout.damageEdge
            ZStack {
                Rectangle().strokeBorder(LinearGradient(colors: [color.opacity(0.55), color.opacity(0.15)], startPoint: .top, endPoint: .bottom), lineWidth: e * 0.6)
                    .blur(radius: e * 0.4)
                // directional arc toward the attacker (angle 0 = ahead, positive = right)
                Circle().trim(from: 0.42, to: 0.58).stroke(color.opacity(0.9), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(width: min(g.size.width, g.size.height) * 0.5, height: min(g.size.width, g.size.height) * 0.5)
                    .rotationEffect(.radians(angle + .pi / 2))
                    .position(x: g.size.width / 2, y: g.size.height / 2)
                    .blur(radius: 1)
            }
            .opacity(on ? 1 : 0)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityIdentifier("damageEdge")
    }
}

/// Low health: a slow red pulse on the edges below 25 HP.
struct LowHealthEdge: View {
    let health: Int
    var color: Color = Theme.danger
    @State private var pulse = false
    var body: some View {
        GeometryReader { g in
            let e = min(g.size.width, g.size.height) * 0.05
            Rectangle().strokeBorder(color.opacity(pulse ? 0.5 : 0.2), lineWidth: e).blur(radius: e * 0.5)
        }
        .opacity(health > 0 && health <= 25 ? 1 : 0)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear { withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { pulse = true } }
    }
}

struct PauseSheet: View {
    let resume: () -> Void
    let quit: () -> Void
    var editHUD: () -> Void = {}
    var recalibrate: () -> Void = {}
    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            GlassPanel(tint: Theme.teal) {
                VStack(spacing: 12) {
                    Text(T("PAUSED", "متوقف")).font(Theme.title(34)).foregroundStyle(Theme.text)
                    AmberButton(title: T("RESUME", "كمّل"), height: 50, minWidth: 240, action: resume)
                        .accessibilityIdentifier("pause.resume")
                    HStack(spacing: 10) {
                        GlassButton(title: T("Edit HUD", "عدّل الأزرار"), tint: Theme.teal, height: 42, icon: "rectangle.3.group", action: editHUD)
                            .accessibilityIdentifier("pause.edithud")
                        GlassButton(title: T("Recalibrate", "معايرة"), tint: Theme.teal, height: 42, icon: "viewfinder", action: recalibrate)
                    }
                    .frame(width: 360)
                    GlassButton(title: T("Leave match", "اطلع من الجولة"), tint: Theme.steel, height: 42, action: quit)
                        .frame(width: 240)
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
        [DroneTag(id: 1, point: CGPoint(x: s.width * 0.22, y: s.height * 0.25), meters: 3, boss: false, hp: 0.6, bearing: -0.5, distance: 3),
         DroneTag(id: 2, point: CGPoint(x: s.width * 0.63, y: s.height * 0.33), meters: 4, boss: false, hp: 1, bearing: 0.3, distance: 4),
         DroneTag(id: 3, point: .zero, meters: 2, boss: false, hp: 1, offscreen: true, angle: 0.2, bearing: 1.9, distance: 2)]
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
            FloatText(text: "71", color: Theme.amberHot, small: true).position(x: size.width * 0.66, y: size.height * 0.38)
        }
    }
}


// MARK: - Build 39: sight dot + kill emblem

struct EmblemPop: Identifiable { let id = UUID(); let point: CGPoint; let points: Int }

struct ADSDot: View {
    let tint: Color
    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.85), lineWidth: 1.5).frame(width: 22, height: 22)
            Circle().fill(Color.red).frame(width: 5, height: 5).shadow(color: .red, radius: 3)
        }
    }
}

/// The animated kill badge (owner 15:36 PST): its design grows with the player's level band (colour, emblem, rings,
/// spikes from band 11). Also shown in the friends kill feed.
struct KillEmblemView: View {
    let look: KillEmblem.Look
    var points: Int = 0
    var size: CGFloat = 54
    @State private var go = false
    var body: some View {
        ZStack {
            if look.spikes {
                ForEach(0..<8, id: \.self) { i in
                    Capsule().fill(look.band.color.opacity(0.85)).frame(width: 3, height: size * 0.32)
                        .offset(y: -size * 0.55).rotationEffect(.degrees(Double(i) * 45 + (go ? 22 : 0)))
                }
            }
            ForEach(0..<look.rings, id: \.self) { r in
                Circle().stroke(r == 0 ? look.band.color : look.band.color2, lineWidth: r == 0 ? 3 : 1.5)
                    .frame(width: size + CGFloat(r) * 10, height: size + CGFloat(r) * 10)
                    .opacity(go ? 1 - Double(r) * 0.25 : 0)
            }
            Circle().fill(look.band.gradient).frame(width: size * 0.78, height: size * 0.78)
            Image(systemName: look.symbol).font(.system(size: size * 0.34, weight: .bold)).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 2)
        }
        .scaleEffect(go ? 1 : 0.4)
        .opacity(go ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.32, dampingFraction: 0.55)) { go = true } }
        .accessibilityLabel(T("Kill emblem", "شارة التدمير") + " " + look.band.name)
    }
}
