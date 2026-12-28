import Combine
import RealityKit
import SwiftUI

// Build 20: live previews for every cosmetic. On the iPhone the Store detail panel runs ONE small preview scene
// built with the same game code a match uses (ArenaCore: the real weapon, beam, hit effect, muzzle light), firing at
// a real drone model on a loop. In the Simulator / tests (no 3D) an animated 2D version shows the same idea.
// "Try it" opens a ~10 s free test-fire with the item. Nothing here ever grants or equips an item.

enum PreviewRenderer: String, CaseIterable {
    /// Finish on the rotating 3D weapon (free finishes, animated Pro finishes).
    case turntable
    /// Tracer fired from the weapon at a drone.
    case tracer
    /// Hit effect played on a drone.
    case hitEffect
    /// Pro effect: tracer + animated hit.
    case proEffect
    /// Pro set: finish + tracer + hit + muzzle + charm together, with captions.
    case proSet
    /// Charm on the weapon.
    case charm
    /// Player card look (frame / background / avatar).
    case card
}

/// Everything a preview needs to draw an item, taken from the item itself (never from what the player owns).
struct LookSpec: Equatable {
    var finish: WeaponSkin?
    var tracer: BeamColor
    var effect: TagEffect = .spark
    var proEffect: ProPack?
    var charm: Charm?
    var muzzle: UInt32?
    var look: ProfileLook?
}

enum CosmeticPreview {
    /// The renderer for an item, or nil if the item lacks what that renderer needs (unit-tested for every item).
    static func renderer(_ it: StoreItem) -> PreviewRenderer? {
        switch it.kind {
        case .finish(let s): return s.id.isEmpty ? nil : .turntable
        case .tracer(let c): return c.id.isEmpty ? nil : .tracer
        case .effect: return .hitEffect
        case .proEffect(let p): return ProCatalog.effect(p.effectID ?? "") != nil ? .proEffect : nil
        case .proSet(let p): return (p.finishID.map { WeaponSkin.by($0).id == $0 } ?? false) ? .proSet : nil
        case .charm(let c): return c.id.isEmpty ? nil : .charm
        case .look(let l): return l.id.isEmpty ? nil : .card
        }
    }

    static func spec(_ it: StoreItem, current tracer: BeamColor) -> LookSpec {
        switch it.kind {
        case .finish(let s): return LookSpec(finish: s, tracer: tracer, muzzle: ProCatalog.muzzle(forFinish: s.id))
        case .tracer(let c): return LookSpec(tracer: c)
        case .effect(let e): return LookSpec(tracer: tracer, effect: e)
        case .proEffect(let p):
            return LookSpec(tracer: BeamColor.by(p.tracerID ?? tracer.id), proEffect: ProCatalog.effect(p.effectID ?? ""))
        case .proSet(let p):
            let f = WeaponSkin.by(p.finishID ?? "")
            return LookSpec(finish: f, tracer: BeamColor.by(p.tracerID ?? tracer.id), proEffect: ProCatalog.effect(p.effectID ?? ""),
                            charm: ProCatalog.charm(p), muzzle: p.b)
        case .charm(let c): return LookSpec(tracer: tracer, charm: c)
        case .look(let l): return LookSpec(tracer: tracer, look: l)
        }
    }

    /// Caption lines for a Pro set demo.
    static func captions(_ it: StoreItem) -> [String] {
        guard case .proSet = it.kind else { return [] }
        let ar = L.lang == .ar
        return ar ? ["الطلاء", "الشعاع", "الإصابة", "الباعث", "الميدالية"] : ["Finish", "Beam", "Hit", "Emitter", "Charm"].map(L.tr)
    }
}

/// The one live preview allowed at a time: the detail panel gives way while "Try it" is open.
final class PreviewGate: ObservableObject {
    static let shared = PreviewGate()
    @Published var tryOpen = false
}

// MARK: - Detail panel preview

struct LivePreview: View {
    let item: StoreItem
    var body: some View {
        // build 21: one item-specific preview per kind (see StudioPreview); Pro sets keep their captions
        ZStack(alignment: .bottom) {
            StudioPreview(item: item)
            let caps = CosmeticPreview.captions(item)
            if !caps.isEmpty {
                HStack(spacing: 3) {
                    ForEach(caps, id: \.self) { c in
                        Text(c).font(Theme.body(8, .heavy)).foregroundStyle(.black)
                            .padding(.horizontal, 4).padding(.vertical, 1).background(Capsule().fill(Color(hex: 0xFFE7A0)))
                    }
                }
                .padding(.bottom, 3)
            }
        }
        .accessibilityIdentifier("livePreview_\(TryConfig.make(item).mode.rawValue)")
    }
}

/// A charm hanging and swinging (2D overlay used on the weapon picture).
struct SwingingCharm: View {
    var charm: Charm?
    var size: CGFloat = 30
    @State private var swing = false
    var body: some View {
        if let c = charm {
            VStack(spacing: 0) {
                Capsule().fill(Color(hex: 0xE8C35A)).frame(width: 1.5, height: size * 0.5)
                CharmChip(charm: c, size: size)
            }
            .rotationEffect(.degrees(swing ? 14 : -14), anchor: .top)
            .onAppear { if !MotionRule.current && !SnapshotEnv.active { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { swing = true } } }
        }
    }
}

// MARK: - 2D animated preview (Simulator, tests, Try-it gate, grid hints)

struct Preview2D: View {
    let renderer: PreviewRenderer
    let spec: LookSpec
    var small = false
    var body: some View {
        TimelineView(.periodic(from: .now, by: small ? 1.0 / 12 : 1.0 / 30)) { ctx in
            let t = SnapshotEnv.active ? 0.42 : ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2) / 1.2
            Canvas { g, size in Self.draw(g, size: size, t: t, renderer: renderer, spec: spec, small: small) }
        }
    }

    /// One loop: 0-0.3 beam travels to the target, 0.3-1 hit effect grows and fades.
    static func draw(_ g: GraphicsContext, size: CGSize, t: Double, renderer: PreviewRenderer, spec: LookSpec, small: Bool,
                     muzzle m: CGPoint? = nil, target tg: CGPoint? = nil, scale sc: CGFloat = 1, drone: Bool = true) {
        let w = size.width, h = size.height
        let muzzle = m ?? CGPoint(x: w * 0.12, y: h * 0.72)
        let target = tg ?? CGPoint(x: w * 0.78, y: h * 0.42)
        let tc = Color(uiColor: ShotLook.halo(spec.tracer.ui))
        if !small && !drone && t < 0.08 {
            let mc = Color(hex: spec.muzzle ?? 0xFFC27A)
            g.fill(Path(ellipseIn: CGRect(x: muzzle.x - 12 * sc, y: muzzle.y - 12 * sc, width: 24 * sc, height: 24 * sc)), with: .color(mc.opacity(0.9)))
        }
        // target drone silhouette
        if !small && drone {
            var d = Path()
            d.addEllipse(in: CGRect(x: target.x - 16, y: target.y - 7, width: 32, height: 14))
            d.addRect(CGRect(x: target.x - 26, y: target.y - 2, width: 52, height: 3))
            g.fill(d, with: .color(Color(white: 0.35)))
            g.fill(Path(ellipseIn: CGRect(x: target.x - 4, y: target.y - 4, width: 8, height: 8)), with: .color(Theme.magenta))
            // muzzle flash
            if t < 0.08 {
                let mc = Color(hex: spec.muzzle ?? 0xFFC27A)
                g.fill(Path(ellipseIn: CGRect(x: muzzle.x - 10, y: muzzle.y - 10, width: 20, height: 20)), with: .color(mc.opacity(0.85)))
            }
        }
        // beam: thin hot core + faint halo, short life
        if t < 0.3 {
            let k: CGFloat = min(1, CGFloat(t / 0.3) * 1.6)
            let ex: CGFloat = muzzle.x + (target.x - muzzle.x) * k
            let ey: CGFloat = muzzle.y + (target.y - muzzle.y) * k
            let end = CGPoint(x: ex, y: ey)
            var b = Path(); b.move(to: muzzle); b.addLine(to: end)
            g.stroke(b, with: .color(tc.opacity(0.5)), lineWidth: (small ? 4 : 7) * sc)
            g.stroke(b, with: .color(Color(uiColor: ShotLook.hotCore(spec.tracer.ui))), lineWidth: (small ? 1.2 : 1.8) * sc)
        } else if renderer == .tracer {
            // afterimage
            var b = Path(); b.move(to: muzzle); b.addLine(to: target)
            g.stroke(b, with: .color(tc.opacity(0.18 * (1 - (t - 0.3) / 0.7))), lineWidth: 2 * sc)
        }
        // hit
        if t >= 0.28 {
            let k: CGFloat = CGFloat((t - 0.28) / 0.72)
            let c: Color = spec.proEffect.map { Color(hex: $0.b) } ?? tc
            let c2: Color = spec.proEffect.map { Color(hex: $0.c) } ?? .white
            let r: CGFloat = (small ? 10 : 22) * (0.3 + k) * sc
            let fade: Double = Double(1 - k)
            g.fill(Path(ellipseIn: CGRect(x: target.x - r * 0.5, y: target.y - r * 0.5, width: r, height: r)), with: .color(c.opacity(0.5 * fade)))
            let style = spec.proEffect != nil ? 9 : (renderer == .hitEffect ? spec.effect.hashIndex : 0)
            switch style {
            case 1: // prism: four colours
                for (i, col) in [Theme.magenta, Theme.cyan, Theme.lime, Theme.amber].enumerated() {
                    let a: CGFloat = CGFloat(i) * .pi / 2 + k
                    let px: CGFloat = target.x + cos(a) * r - 2
                    let py: CGFloat = target.y + sin(a) * r - 2
                    g.fill(Path(ellipseIn: CGRect(x: px, y: py, width: 4, height: 4)), with: .color(col.opacity(fade)))
                }
            case 2: // nova ring
                g.stroke(Path(ellipseIn: CGRect(x: target.x - r, y: target.y - r, width: r * 2, height: r * 2)), with: .color(c.opacity(fade)), lineWidth: 2)
            case 3: // star
                let s = StarShape(points: 4, inner: 0.3).path(in: CGRect(x: target.x - r, y: target.y - r, width: r * 2, height: r * 2))
                g.fill(s, with: .color(c.opacity(fade)))
            case 9: // pro: ring + spin flash + two-colour sparks
                g.stroke(Path(ellipseIn: CGRect(x: target.x - r * 1.3, y: target.y - r * 1.3, width: r * 2.6, height: r * 2.6)), with: .color(c.opacity(fade)), lineWidth: 2.5)
                let s = StarShape(points: 6, inner: 0.35).path(in: CGRect(x: target.x - r * 0.8, y: target.y - r * 0.8, width: r * 1.6, height: r * 1.6))
                g.fill(s, with: .color(c2.opacity(fade)))
            default: break
            }
            // hot sparks falling with gravity
            for i in 0..<(small ? 4 : 8) {
                let a: CGFloat = CGFloat(i) / 8 * 2 * .pi
                let v: CGFloat = (small ? 14 : 30) * k * sc
                let px: CGFloat = target.x + cos(a) * v
                let py: CGFloat = target.y + sin(a) * v * 0.6 + 40 * k * k * sc
                let p = CGPoint(x: px, y: py)
                g.fill(Path(ellipseIn: CGRect(x: p.x - 1.2 * sc, y: p.y - 1.2 * sc, width: 2.4 * sc, height: 2.4 * sc)), with: .color((i % 2 == 0 ? Color.white : Color(hex: 0xFFB45A)).opacity(fade)))
            }
        }
    }
}

extension TagEffect {
    var hashIndex: Int { TagEffect.allCases.firstIndex(of: self) ?? 0 }
}

// MARK: - 3D fire preview (real game code)

struct FirePreview: UIViewRepresentable {
    let spec: LookSpec
    let blaster: Blaster

    func makeCoordinator() -> PreviewDirector { PreviewDirector() }
    func makeUIView(context: Context) -> UIView {
        let host = UIView()
        host.backgroundColor = .clear
        context.coordinator.start(in: host, blaster: blaster, spec: spec)
        return host
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.update(spec: spec, blaster: blaster) }
    static func dismantleUIView(_ v: UIView, coordinator: PreviewDirector) { coordinator.stop() }
}

/// Drives a small non-AR ArenaCore: equips the weapon, puts a drone in front, fires every ~0.6 s with the item's
/// tracer, hit effect and muzzle light. Its own logic runs at 30 Hz; it stops (and frees the scene) when removed.
final class PreviewDirector {
    private var core: ArenaCore?
    private var target: Entity?
    private var spec: LookSpec?
    private var clock: Double = 0
    private var lastShot: Double = -1
    private var lastBlaster = ""
    private var interactive = false
    var shots = 0
    var hits = 0
    var onHit: (() -> Void)?

    func start(in host: UIView, blaster: Blaster, spec: LookSpec, interactive: Bool = false) {
        let c = ArenaCore(preferAR: false)
        c.view.frame = host.bounds
        c.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        c.view.contentScaleFactor = min(2, host.traitCollection.displayScale > 0 ? host.traitCollection.displayScale : 2)
        host.addSubview(c.view)
        core = c
        self.interactive = interactive
        let d = DroneFactory.drone(.stinger)
        d.root.position = SIMD3<Float>(0.15, -0.1, -2.4)
        c.root.addChild(d.root)
        target = d.root
        update(spec: spec, blaster: blaster)
        c.onFrame = { [weak self] dt in self?.tick(dt) }
    }

    func update(spec: LookSpec, blaster: Blaster) {
        guard let c = core else { return }
        if self.spec != spec || lastBlaster != blaster.id {
            self.spec = spec
            lastBlaster = blaster.id
            c.weapon.set(blaster, skin: spec.finish, animated: false)
            c.tagEffect = spec.effect
            c.proEffect = spec.proEffect
        }
    }

    private func tick(_ dt: Float) {
        clock += Double(dt)
        if let t = target {
            t.position.y = -0.1 + Float(sin(clock * 1.3)) * 0.06
            t.position.x = 0.15 + Float(sin(clock * 0.7)) * 0.25
        }
        guard !interactive, clock - lastShot > 0.6 else { return }
        fire()
    }

    func fire() {
        guard let c = core, let spec, let t = target else { return }
        lastShot = clock
        shots += 1
        let pose = c.pose()
        let at = t.position(relativeTo: c.root)
        let m = c.muzzle(pose)
        c.beam(from: m, to: at, color: spec.tracer.ui, width: 0.009)
        c.impact(at: at, color: spec.tracer.ui)
        c.weapon.fire()
        hits += 1
        onHit?()
        SFX.shared.play(.impact, volume: 0.25)
    }

    func stop() {
        core?.onFrame = nil
        core?.view.removeFromSuperview()
        core = nil
    }
}

// MARK: - Try it

/// Pure bookkeeping for a test-fire (unit-tested): it has a time limit and never touches the profile.
struct TryItSession {
    /// Build 22: 15 s (10 s felt short on the iPhone).
    static let seconds: Double = 15
    let itemID: String
    var started: Double
    var shots = 0
    /// Build 21: never more than the limit (a clock read before the first tick showed values like "344,737s").
    func left(now: Double) -> Double { max(0, min(Self.seconds, Self.seconds - (now - started))) }
    func over(now: Double) -> Bool { left(now: now) <= 0 }
}

struct TryItView: View {
    let item: StoreItem
    /// Snapshots: open as if this many seconds had already run (the range runs its rules for that long).
    var startOffset: Double = 0
    var close: () -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var session = TryItSession(itemID: "", started: 0)
    @State private var now: Double = 0
    @State private var director: RangeDirector?
    @State private var hitPulse = 0
    @State private var killPulse = 0
    @State private var fireTick = 0
    @State private var lastDrag: CGSize = .zero
    @State private var round = 0
    /// Build 22: the range rules for the 2D range (Simulator); the 3D range keeps its own in RangeDirector.
    @State private var sim2D = RangeSim()

    private var cfg: TryConfig { TryConfig.make(item) }
    private var isBackground: Bool { if case .look(let l) = item.kind { return l.kind == .background }; return false }
    /// The range and a background preview run 10 s; inspecting a finish / charm or a card has nothing to use up.
    private var timed: Bool { cfg.mode == .range || isBackground }

    var body: some View {
        let ar = L.lang == .ar
        let c = cfg
        let spec = StudioPreview.spec(c, store: store)
        ZStack {
            Color.black
            scene(c, spec: spec).id(round)
            if c.mode == .range {
                Crosshair(locked: director?.locked ?? false, spread: 2, hitPulse: hitPulse, hidden: false, killPulse: killPulse)
            }
            VStack {
                HStack {
                    Label(ar ? "تجربة مجانية: \(item.name)" : L.trf("Free try: {0}", "\(item.name)"), systemImage: "scope")
                        .font(Theme.body(13, .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 6).background(Capsule().fill(Color.black.opacity(0.4)))
                    Spacer()
                    if timed {
                        Text("\(Int(session.left(now: now).rounded(.up)))s").font(Theme.num(16)).foregroundStyle(Theme.amber)
                            .environment(\.layoutDirection, .leftToRight)
                            .accessibilityIdentifier("tryCountdown")
                    }
                    CircleIconButton(symbol: "xmark") { close() }.accessibilityIdentifier("tryClose")
                }
                // build 22: a Pro set shows every part it brings (the charm included) while the range plays
                if c.mode == .range, case .proSet = item.kind {
                    HStack { SetPartsStrip(spec: spec, blaster: store.blaster); Spacer() }
                }
                Spacer()
                if !(timed && session.over(now: now) && now > 0) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(hint(c.mode, ar: ar)).font(Theme.body(11, .heavy)).foregroundStyle(.white.opacity(0.9))
                        Text(ar ? "التجربة ما تعطيك الغرض. تشتريه من المتجر." : L.tr("Trying never gives you the item. Buy it in the Store."))
                            .font(Theme.body(10, .semibold)).foregroundStyle(Theme.dim)
                    }
                    .padding(8).background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.35)))
                    Spacer()
                    if c.mode != .card {
                        // optional: the range fires on its own; this adds a shot / makes the gun kick
                        Button {
                            guard !(timed && session.over(now: now)) else { return }
                            session.shots += 1
                            if c.mode == .range { if let d = director { d.fireAtAim() } else if let i = sim2D.pickTarget(fwd: [0, 0, -1]) { _ = sim2D.fire(at: i, flight: { p in Double(simd_length(p)) / 8 }) } } else { fireTick += 1; SFX.shared.play(RangeDirector.shotSound(store.blaster.cls), volume: 0.35) }
                            Haptics.shared.fire(store.blaster.cls, recoil: store.blaster.recoil)
                        } label: {
                            Image(systemName: "scope").font(.system(size: 24, weight: .bold)).foregroundStyle(.black)
                                .frame(width: 60, height: 60).background(Circle().fill(Theme.lime.opacity(0.85)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("tryFire")
                    }
                }
                }
            }
            .padding(.horizontal, 54).padding(.vertical, 16)
            if timed && session.over(now: now) && now > 0 {
                // build 22: a low card with shots / hits / kills, so the drones above stay in view
                VStack {
                    Spacer()
                    TryFinishedCard(stats: tryStats, showStats: c.mode == .range, again: { restart() }, back: close)
                        .padding(.horizontal, 54).padding(.bottom, 14)
                }
            }
        }
        .ignoresSafeArea()
        .statusBarHidden(true)
        .onAppear {
            PreviewGate.shared.tryOpen = true
            if case .look(let l) = item.kind, l.kind == .background { MenuBackground.shared.preview = l }
            restart()
        }
        .onDisappear {
            PreviewGate.shared.tryOpen = false
            MenuBackground.shared.preview = nil
        }
        .onReceive(Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()) { _ in
            let t = CACurrentMediaTime()
            if AppEnv.no3D, cfg.mode == .range, !(timed && session.over(now: t)) { step2D(t - now) }
            now = t
            if timed && session.over(now: now) { director?.auto = false; sim2D.auto = false }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityIdentifier("tryItView")
    }

    private func restart() {
        let t = CACurrentMediaTime()
        let ahead = round == 0 ? startOffset : 0
        session = TryItSession(itemID: item.id, started: t - ahead)
        now = t // never a huge countdown before the first timer tick
        if round > 0 { director = nil }
        sim2D = RangeSim()
        if AppEnv.no3D && cfg.mode == .range && ahead > 0 {
            var left = min(ahead, TryItSession.seconds)
            while left > 0 { step2D(min(0.05, left)); left -= 0.05 }
            sim2D.auto = false
        }
        round += 1
    }

    /// Shots / hits / kills of this try (3D range or the 2D range rules).
    private var tryStats: TryStats { director?.stats ?? sim2D.stats }

    private func step2D(_ dt: Double) {
        guard dt > 0 else { return }
        var left = min(dt, 1)
        while left > 0 {
            let d = min(0.05, left)
            let ev = sim2D.step(d, fwd: [0, 0, -1], flight: { p in Double(simd_length(p)) / 8 })
            for e in ev { if case .hit(_, _, let kill) = e { hitPulse += 1; if kill { killPulse += 1 } } }
            left -= d
        }
    }

    private func hint(_ m: TryMode, ar: Bool) -> String {
        switch m {
        case .range: return ar ? "يرمي تلقائياً على الدرونات بلون الطلقة وتأثير الإصابة" : L.tr("Auto-fire at the drones with this tracer and hit effect")
        case .inspect: return ar ? "اسحب حتى تدوّر السلاح · اضغط للرمي" : L.tr("Drag to turn the weapon · tap to fire")
        case .closeUp: return ar ? "الميدالية على سلاحك · اسحب للتدوير · اضغط للرمي وشوفها تتمرجح" : L.tr("The charm on your weapon · drag to turn · tap to fire and watch it swing")
        case .card: return ar ? "هيج تبين بطاقتك والقوائم" : L.tr("How your card and menus will look")
        }
    }

    @ViewBuilder private func scene(_ c: TryConfig, spec: LookSpec) -> some View {
        switch c.mode {
        case .range:
            if AppEnv.no3D {
                TryRange2D(spec: spec, renderer: CosmeticPreview.renderer(item) ?? .tracer, blaster: store.blaster, charm: spec.charm)
            } else {
                TryRangeArena(spec: spec, blaster: store.blaster) { d in
                    d.onHit = { kill in
                        hitPulse += 1
                        if kill { killPulse += 1 }
                    }
                    director = d
                }
                .gesture(DragGesture().onChanged { v in
                    director?.look(dx: Float(v.translation.width - lastDrag.width), dy: Float(v.translation.height - lastDrag.height))
                    lastDrag = v.translation
                }.onEnded { _ in lastDrag = .zero })
            }
        case .inspect:
            ZStack {
                StudioBackdrop(tint: spec.finish?.glow.map { Color(hex: $0) } ?? Theme.cyan)
                WeaponShowcase(blaster: store.blaster, skin: spec.finish, inspect: true, fireTick: fireTick)
                    .padding(.horizontal, 60).padding(.vertical, 50)
            }
        case .closeUp:
            ZStack {
                StudioBackdrop(tint: Color(hex: spec.charm?.hex ?? 0x3DF5FF))
                if AppEnv.no3D {
                    CharmCloseUp2D(blaster: store.blaster, skin: spec.finish, charm: spec.charm).padding(40)
                } else {
                    WeaponShowcase(blaster: store.blaster, skin: spec.finish, charm: spec.charm, closeUp: true, fireTick: fireTick)
                }
            }
        case .card:
            if case .look(let l) = item.kind, l.kind == .background {
                MenuPreviewMock(look: l)
            } else {
                ZStack {
                    if let bg = MenuBackground.shared.equipped { MenuLookBackdrop(look: bg) } else { BlueBackdrop() }
                    PlayerCardPreview(preview: spec.look).frame(width: 300).padding(14).background(MenuPanel()).scaleEffect(1.5)
                }
            }
        }
    }
}

// MARK: - Grid card hint (small moving preview)

struct CardHint: View {
    let item: StoreItem
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let r = CosmeticPreview.renderer(item) ?? .hitEffect
        let spec = CosmeticPreview.spec(item, current: BeamColor.by(store.profile.colorID))
        switch r {
        case .tracer, .hitEffect, .proEffect:
            Preview2D(renderer: r, spec: spec, small: true).allowsHitTesting(false)
        default:
            EmptyView()
        }
    }
}
