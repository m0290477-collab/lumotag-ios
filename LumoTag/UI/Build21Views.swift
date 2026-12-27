import Combine
import RealityKit
import SwiftUI
import UIKit

// Build 21: item-specific previews and Try it, equipped menu background, 3D charm, auto-fire range.

// MARK: - Equipped background behind the menus

/// The background the player equipped (Store › Backgrounds), shown behind Home / Armory / Store / Standings and the
/// gate. `preview` is set by Try it for a background and wins while it is open.
final class MenuBackground: ObservableObject {
    static let shared = MenuBackground()
    @Published private(set) var equipped: ProfileLook?
    @Published var preview: ProfileLook?
    var current: ProfileLook? { preview ?? equipped }
    func sync(_ l: ProfileLook?) { if equipped?.id != l?.id { equipped = l } }
}

/// Full-screen version of a background look with a slow drift and a dim layer so menu panels stay readable.
struct MenuLookBackdrop: View {
    let look: ProfileLook
    var animated = true
    @State private var drift = false
    var body: some View {
        GeometryReader { g in
            BackgroundArt(look: look)
                .frame(width: g.size.width * 1.08, height: g.size.height * 1.08)
                .offset(x: drift ? -g.size.width * 0.03 : g.size.width * 0.03)
                .frame(width: g.size.width, height: g.size.height)
                .clipped()
        }
        .overlay(LinearGradient(colors: [Color.black.opacity(0.30), Color.black.opacity(0.12), Color.black.opacity(0.38)], startPoint: .top, endPoint: .bottom))
        .ignoresSafeArea()
        .onAppear {
            guard animated, !MotionRule.current, !SnapshotEnv.active, !AppEnv.uiTest else { return }
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) { drift = true }
        }
        .accessibilityIdentifier("menuLookBackdrop_\(look.id)")
    }
}

// MARK: - Studio backdrop (lit room for previews)

struct StudioBackdrop: View {
    var tint: Color = Theme.cyan
    var body: some View {
        Canvas { g, size in
            let w = size.width, h = size.height
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [Color(hex: 0x1B2A66), Color(hex: 0x0D1638)]),
                                                                                    startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            // spotlight from above
            g.fill(Path(ellipseIn: CGRect(x: w * 0.15, y: -h * 0.5, width: w * 0.7, height: h * 1.2)),
                   with: .radialGradient(Gradient(colors: [Color.white.opacity(0.16), .clear]), center: CGPoint(x: w / 2, y: h * 0.1), startRadius: 0, endRadius: w * 0.45))
            // floor with perspective grid
            let horizon = h * 0.66
            g.fill(Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon)), with: .linearGradient(Gradient(colors: [Color(hex: 0x16245A), Color(hex: 0x0A1230)]),
                                                                                                      startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: 0, y: h)))
            var lines = Path()
            for i in -8...8 {
                let x = w / 2 + CGFloat(i) * w * 0.12
                lines.move(to: CGPoint(x: w / 2 + (x - w / 2) * 0.25, y: horizon)); lines.addLine(to: CGPoint(x: x * 1, y: h))
            }
            for k in 1..<6 {
                let p = CGFloat(k) / 6
                let y = horizon + (h - horizon) * p * p
                lines.move(to: CGPoint(x: 0, y: y)); lines.addLine(to: CGPoint(x: w, y: y))
            }
            g.stroke(lines, with: .color(Color(hex: 0x7FD4FF).opacity(0.2)), lineWidth: 0.8)
            g.fill(Path(ellipseIn: CGRect(x: w * 0.2, y: horizon - h * 0.06, width: w * 0.6, height: h * 0.2)),
                   with: .radialGradient(Gradient(colors: [tint.opacity(0.28), .clear]), center: CGPoint(x: w / 2, y: horizon + h * 0.04), startRadius: 0, endRadius: w * 0.3))
        }
    }
}

// MARK: - Store detail preview (2D, plays on its own, item-specific)

/// The Store detail panel preview. Every item shows its own asset: tracers auto-fire in that colour at a drone,
/// hit effects play that burst on the drone, finishes turn on the weapon (3D on iPhone), charms hang close up on the
/// weapon, Pro sets show everything together, and card looks show the player card.
struct StudioPreview: View {
    let item: StoreItem
    @EnvironmentObject var store: ProfileStore
    @ObservedObject private var gate = PreviewGate.shared
    var body: some View {
        let cfg = TryConfig.make(item)
        let spec = StudioPreview.spec(cfg, store: store)
        ZStack {
            switch cfg.mode {
            case .card:
                if case .look(let l) = item.kind, l.kind == .background {
                    ZStack(alignment: .bottom) {
                        MenuLookBackdrop(look: l, animated: false)
                        PlayerCardPreview(preview: l).padding(6).background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.35))).padding(8)
                    }
                    .clipped()
                } else {
                    ZStack {
                        StudioBackdrop()
                        PlayerCardPreview(preview: lookOf(item)).padding(.horizontal, 10)
                            .scaleEffect(1.12)
                    }
                }
            case .inspect:
                ZStack {
                    StudioBackdrop(tint: spec.finish?.glow.map { Color(hex: $0) } ?? Theme.cyan)
                    WeaponShowcase(blaster: store.blaster, skin: spec.finish, pauseInMatch: true, paused: gate.tryOpen)
                }
            case .closeUp:
                ZStack {
                    StudioBackdrop(tint: Color(hex: spec.charm?.hex ?? 0x3DF5FF))
                    if AppEnv.no3D || gate.tryOpen {
                        CharmCloseUp2D(blaster: store.blaster, skin: spec.finish, charm: spec.charm)
                    } else {
                        WeaponShowcase(blaster: store.blaster, skin: spec.finish, pauseInMatch: true, charm: spec.charm, closeUp: true)
                    }
                }
            case .range:
                StudioRange2D(spec: spec, renderer: CosmeticPreview.renderer(item) ?? .tracer, blaster: store.blaster, charm: spec.charm)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityIdentifier("studioPreview_\(cfg.mode.rawValue)")
    }

    private func lookOf(_ it: StoreItem) -> ProfileLook? { if case .look(let l) = it.kind { return l }; return nil }

    /// The look spec for a config: the item's own parts first, the player's current ones only where the item has none.
    static func spec(_ cfg: TryConfig, store: ProfileStore) -> LookSpec {
        let tracer = BeamColor.by(cfg.tracerID ?? store.profile.colorID)
        var s = LookSpec(tracer: tracer)
        s.finish = cfg.finishID.map { WeaponSkin.by($0) } ?? store.skin(for: store.blaster)
        if let e = cfg.effectID, let te = TagEffect(rawValue: e) { s.effect = te } else { s.effect = TagEffect(rawValue: store.profile.tagEffect) ?? .spark }
        s.proEffect = cfg.proEffectID.flatMap { ProCatalog.effect($0) }
        s.charm = cfg.charmID.flatMap { ProCatalog.charm(id: $0) }
        s.muzzle = cfg.finishID.flatMap { ProCatalog.muzzle(forFinish: $0) }
        s.look = cfg.lookID.flatMap { LookCatalog.by($0) }
        return s
    }
}

/// Weapon side view (muzzle right) firing at a drone in a lit studio, looping on its own.
struct StudioRange2D: View {
    let spec: LookSpec
    let renderer: PreviewRenderer
    let blaster: Blaster
    var charm: Charm?
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let gunH = min(h * 0.36, w * 0.22)
            let gunW = gunH * 2.0
            let gunC = CGPoint(x: w * 0.27, y: h * 0.64)
            let muzzle = CGPoint(x: gunC.x + gunW * 0.47, y: gunC.y - gunH * 0.12)
            let droneC = CGPoint(x: w * 0.78, y: h * 0.36)
            let effectRun = renderer == .hitEffect || renderer == .proEffect || renderer == .proSet
            ZStack {
                StudioBackdrop(tint: Color(uiColor: spec.tracer.ui))
                WeaponThumb(model: "d_quad", height: h * (effectRun ? 0.34 : 0.26)).position(droneC)
                Group {
                    if let f = spec.finish { FinishThumb(model: blaster.model, skin: f, height: gunH) } else { WeaponThumb(model: blaster.model, height: gunH) }
                }
                .position(gunC)
                if let c = charm { SwingingCharm(charm: c, size: gunH * 0.42).position(x: gunC.x - gunW * 0.05, y: gunC.y + gunH * 0.35) }
                TimelineView(.periodic(from: .now, by: 1.0 / 30)) { ctx in
                    // three quick rounds per loop for tracers (auto-fire), one big hit for effects
                    let period: Double = effectRun ? 1.3 : 0.42
                    let t = SnapshotEnv.active ? (effectRun ? 0.45 : 0.18) : ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
                    Canvas { g, size in
                        Preview2D.draw(g, size: size, t: t, renderer: renderer, spec: spec, small: false,
                                       muzzle: muzzle, target: droneC, scale: effectRun ? 2.4 : 1.4, drone: false)
                    }
                }
                .allowsHitTesting(false)
            }
        }
    }
}

/// Charm close-up (2D fallback): the back half of the weapon, big, with the charm hanging and swinging from its slot.
struct CharmCloseUp2D: View {
    let blaster: Blaster
    var skin: WeaponSkin?
    var charm: Charm?
    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let gunH = h * 0.62
            ZStack {
                Group {
                    if let s = skin { FinishThumb(model: blaster.model, skin: s, height: gunH) } else { WeaponThumb(model: blaster.model, height: gunH) }
                }
                .position(x: geo.size.width * 0.62, y: h * 0.36)
                if let c = charm {
                    SwingingCharm(charm: c, size: h * 0.34)
                        .position(x: geo.size.width * 0.42, y: h * 0.62)
                        .shadow(color: Color(hex: c.hex).opacity(0.8), radius: 10)
                }
            }
        }
        .clipped()
        .accessibilityIdentifier("charmCloseUp")
    }
}

/// Try it for a background: the menu as it will look with it (top bar, player card, weapon, play).
struct MenuPreviewMock: View {
    let look: ProfileLook
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let ar = L.lang == .ar
        ZStack {
            MenuLookBackdrop(look: look)
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    LumoMark(size: 24)
                    ForEach(ar ? ["الرئيسية", "الأسلحة", "المتجر", "الترتيب"] : ["HOME", "ARMORY", "STORE", "STANDINGS"], id: \.self) { t in
                        Text(t).font(Theme.body(12, .heavy)).foregroundStyle(.white.opacity(0.85))
                    }
                    Spacer()
                }
                .padding(.horizontal, 60).padding(.top, 14)
                Spacer()
                HStack(alignment: .center, spacing: 20) {
                    PlayerCardPreview(preview: look).frame(width: 220).padding(10).background(MenuPanel())
                    Spacer()
                    WeaponThumb(model: store.blaster.model, height: 90)
                    Spacer()
                    Text(ar ? "العب" : "PLAY").font(Theme.display(26)).foregroundStyle(.black)
                        .frame(width: 150, height: 64).background(RoundedRectangle(cornerRadius: 14).fill(Theme.lime))
                }
                .padding(.horizontal, 60)
                Spacer()
            }
        }
    }
}

// MARK: - 3D charm (weapon charm slot)

enum CharmModel {
    private static var texCache: [String: TextureResource] = [:]

    /// A small charm: gold clip + chain + a coloured plate with the charm's symbol on both faces, inside a gold rim.
    /// `pivot` is what swings; the returned root sits on the charm slot. Sizes in the parent's units.
    static func build(_ c: Charm, radius r: Float) -> (root: Entity, pivot: Entity) {
        let root = Entity()
        root.name = "charm"
        let pivot = Entity()
        root.addChild(pivot)
        let gold = SimpleMaterial(color: UIColor(hex: 0xE2B04A), roughness: 0.22, isMetallic: true)
        let len = r * 1.5
        let clip = ModelEntity(mesh: .generateSphere(radius: r * 0.2), materials: [gold])
        clip.scale = [0.6, 1, 1]
        pivot.addChild(clip)
        let chain = ModelEntity(mesh: .generateBox(width: r * 0.07, height: len, depth: r * 0.07), materials: [gold])
        chain.position = [0, -len / 2, 0]
        pivot.addChild(chain)
        let centre = SIMD3<Float>(0, -len - r, 0)
        let rim = ModelEntity(mesh: .generateSphere(radius: r * 1.1), materials: [gold])
        rim.scale = [0.22, 1, 1]
        rim.position = centre
        pivot.addChild(rim)
        let face = ModelEntity(mesh: .generateSphere(radius: r), materials: [FX.glow(UIColor(hex: c.hex), alpha: 1)])
        face.scale = [0.3, 0.92, 0.92]
        face.position = centre
        pivot.addChild(face)
        if let tex = symbolTexture(c.symbol) {
            var m = UnlitMaterial()
            m.color = PhysicallyBasedMaterial.BaseColor(tint: UIColor(white: 0.08, alpha: 1), texture: MaterialParameters.Texture(tex))
            m.blending = .transparent(opacity: PhysicallyBasedMaterial.Opacity(scale: 1, texture: MaterialParameters.Texture(tex)))
            for side: Float in [-1, 1] {
                let p = ModelEntity(mesh: .generatePlane(width: r * 1.25, height: r * 1.25), materials: [m])
                p.orientation = simd_quatf(angle: side * .pi / 2, axis: [0, 1, 0])
                p.position = centre + SIMD3<Float>(side * (r * 0.3 + 0.0006), 0, 0)
                pivot.addChild(p)
            }
        }
        return (root, pivot)
    }

    static func symbolTexture(_ name: String) -> TextureResource? {
        if let t = texCache[name] { return t }
        let cfg = UIImage.SymbolConfiguration(pointSize: 90, weight: .bold)
        guard let sym = UIImage(systemName: name, withConfiguration: cfg)?.withTintColor(.white, renderingMode: .alwaysOriginal) else { return nil }
        let size = CGSize(width: 128, height: 128)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = false
        let img = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
            let s = sym.size
            let k = min(100 / max(1, s.width), 100 / max(1, s.height))
            let rs = CGSize(width: s.width * k, height: s.height * k)
            sym.draw(in: CGRect(x: (size.width - rs.width) / 2, y: (size.height - rs.height) / 2, width: rs.width, height: rs.height))
        }
        guard let cg = img.cgImage, let t = try? TextureResource.generate(from: cg, options: .init(semantic: .color)) else { return nil }
        texCache[name] = t
        return t
    }
}

// MARK: - Try it range (3D): auto-fire bursts with auto-aim at three drones in a lit room

final class RangeDirector {
    private var core: ArenaCore?
    private struct Target {
        let parts: DroneFactory.Parts
        let base: SIMD3<Float>
        let phase: Double
        var hp: Int
        var downUntil: Double
        var flashUntil: Double = 0
    }
    private var targets: [Target] = []
    private var clock: Double = 0
    private var nextBurst: Double = 0.5
    private var burstLeft = 0
    private var nextShot: Double = 0
    private var aim = 0
    private var pending: [(at: Double, idx: Int)] = []
    private var spec = LookSpec(tracer: BeamColor.all[0])
    private var cls: WeaponClass = .rifle
    var auto = true
    private(set) var shots = 0
    private(set) var hits = 0
    var onHit: ((Bool) -> Void)?

    func start(in host: UIView, blaster: Blaster, spec: LookSpec) {
        let c = ArenaCore(preferAR: false)
        c.view.frame = host.bounds
        c.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(c.view)
        core = c
        self.spec = spec
        cls = blaster.cls
        c.ballistic = true
        c.tracerSpeedScale = 0.22
        c.impactScale = 2.2
        c.weapon.set(blaster, skin: spec.finish, animated: false)
        c.weapon.charm = spec.charm
        c.tagEffect = spec.effect
        c.proEffect = spec.proEffect
        buildRoom(c)
        let spots: [SIMD3<Float>] = [[-0.8, -0.12, -2.5], [0.1, 0.22, -3.0], [0.9, -0.28, -2.3]]
        for (i, p) in spots.enumerated() {
            let d = DroneFactory.drone(.stinger)
            d.eye.isEnabled = false
            d.root.position = p
            c.root.addChild(d.root)
            targets.append(Target(parts: d, base: p, phase: Double(i) * 2.1, hp: 3, downUntil: 0))
        }
        c.onFrame = { [weak self] dt in self?.tick(Double(dt)) }
    }

    private func buildRoom(_ c: ArenaCore) {
        c.view.environment.background = .color(UIColor(hex: 0x101C48))
        let fy = ArenaCore.previewFloorY
        let floorMat = SimpleMaterial(color: UIColor(hex: 0x1C2858), roughness: 0.8, isMetallic: false)
        let wallMat = SimpleMaterial(color: UIColor(hex: 0x18234E), roughness: 0.9, isMetallic: false)
        let floor = ModelEntity(mesh: .generatePlane(width: 8, depth: 10), materials: [floorMat])
        floor.position = [0, fy - 0.003, -2]
        let back = ModelEntity(mesh: .generatePlane(width: 8, height: 4.4), materials: [wallMat])
        back.position = [0, fy + 2.2, -6]
        let left = ModelEntity(mesh: .generatePlane(width: 10, height: 4.4), materials: [wallMat])
        left.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        left.position = [-3.6, fy + 2.2, -1]
        let right = ModelEntity(mesh: .generatePlane(width: 10, height: 4.4), materials: [wallMat])
        right.orientation = simd_quatf(angle: -.pi / 2, axis: [0, 1, 0])
        right.position = [3.6, fy + 2.2, -1]
        let ceil = ModelEntity(mesh: .generatePlane(width: 8, depth: 10), materials: [wallMat])
        ceil.orientation = simd_quatf(angle: .pi, axis: [1, 0, 0])
        ceil.position = [0, fy + 4.4, -2]
        for e in [floor, back, left, right, ceil] { c.root.addChild(e) }
        // light strips and a soft grid on the back wall
        let strip = FX.glow(UIColor(hex: 0xBFEFFF), alpha: 0.9)
        for x: Float in [-1.6, 0, 1.6] {
            let s = ModelEntity(mesh: .generateBox(width: 0.12, height: 0.01, depth: 5), materials: [strip])
            s.position = [x, fy + 4.38, -2.5]
            c.root.addChild(s)
        }
        let line = FX.glow(UIColor(hex: 0x3DF5FF), alpha: 0.22)
        for i in -5...5 {
            let v = ModelEntity(mesh: .generateBox(width: 0.01, height: 4.4, depth: 0.01), materials: [line])
            v.position = [Float(i) * 0.7, fy + 2.2, -5.98]
            c.root.addChild(v)
        }
        for k in 1...5 {
            let hz = ModelEntity(mesh: .generateBox(width: 8, height: 0.01, depth: 0.01), materials: [line])
            hz.position = [0, fy + Float(k) * 0.75, -5.98]
            c.root.addChild(hz)
        }
        let lamp = PointLight()
        lamp.light.intensity = 60000
        lamp.light.attenuationRadius = 9
        lamp.position = [0, fy + 3.6, -2.4]
        c.root.addChild(lamp)
    }

    private func tick(_ dt: Double) {
        guard let c = core else { return }
        clock += dt
        for i in targets.indices {
            let t = targets[i]
            let up = clock >= t.downUntil
            if t.parts.root.isEnabled != up { t.parts.root.isEnabled = up }
            t.parts.root.position = t.base + SIMD3<Float>(Float(sin(clock * 0.8 + t.phase)) * 0.22, Float(sin(clock * 1.3 + t.phase)) * 0.07, 0)
            let flash = clock < t.flashUntil
            if let hg = t.parts.hitGlow, hg.isEnabled != flash { hg.isEnabled = flash }
        }
        // rounds that arrived
        let due = pending.filter { clock >= $0.at }
        pending.removeAll { clock >= $0.at }
        for p in due { land(p.idx, core: c) }
        guard auto else { return }
        if burstLeft == 0, clock >= nextBurst {
            burstLeft = 3
            aim = nextAlive(after: aim)
        }
        if burstLeft > 0, clock >= nextShot {
            fire(at: aim)
            burstLeft -= 1
            nextShot = clock + 0.13
            if burstLeft == 0 { nextBurst = clock + 0.85 }
        }
    }

    private func nextAlive(after i: Int) -> Int {
        guard !targets.isEmpty else { return 0 }
        for k in 1...targets.count {
            let j = (i + k) % targets.count
            if clock >= targets[j].downUntil { return j }
        }
        return i
    }

    /// Optional manual shot: goes to the drone closest to the crosshair.
    func fireAtAim() {
        guard let c = core, !targets.isEmpty else { return }
        let pose = c.pose()
        var best = 0
        var bestDot: Float = -2
        for (i, t) in targets.enumerated() where clock >= t.downUntil {
            let d = simd_normalize(t.parts.root.position(relativeTo: c.root) - pose.pos)
            let k = simd_dot(d, pose.fwd)
            if k > bestDot { bestDot = k; best = i }
        }
        fire(at: best)
    }

    private func fire(at i: Int) {
        guard let c = core, targets.indices.contains(i), clock >= targets[i].downUntil else { return }
        shots += 1
        let m = c.muzzle(c.pose())
        let at = targets[i].parts.root.position(relativeTo: c.root)
        c.beam(from: m, to: at, color: spec.tracer.ui, width: 0.009)
        c.weapon.fire()
        SFX.shared.play(Self.shotSound(cls), volume: 0.35)
        pending.append((at: clock + c.roundTime(simd_length(at - m)), idx: i))
    }

    private func land(_ i: Int, core c: ArenaCore) {
        guard targets.indices.contains(i), clock >= targets[i].downUntil else { return }
        let at = targets[i].parts.root.position(relativeTo: c.root)
        c.impact(at: at, color: spec.tracer.ui)
        targets[i].flashUntil = clock + 0.08
        SFX.shared.play(.hitmark, volume: 0.5)
        hits += 1
        targets[i].hp -= 1
        if targets[i].hp <= 0 {
            c.explosion(at: at, color: spec.tracer.ui, big: false, wreck: false)
            SFX.shared.play(.explosion, volume: 0.6)
            targets[i].hp = 3
            targets[i].downUntil = clock + 0.9
            onHit?(true)
        } else {
            onHit?(false)
        }
    }

    static func shotSound(_ c: WeaponClass) -> SFX.Sound {
        switch c {
        case .pistol: return .shotPistol
        case .smg: return .shotSMG
        case .rifle: return .shotRifle
        case .shotgun: return .shotShotgun
        case .sniper: return .shotSniper
        case .launcher: return .shotLauncher
        }
    }

    func look(dx: Float, dy: Float) { core?.look(dx: dx, dy: dy) }

    func stop() {
        core?.onFrame = nil
        core?.view.removeFromSuperview()
        core = nil
    }
}

struct TryRangeArena: UIViewRepresentable {
    let spec: LookSpec
    let blaster: Blaster
    var ready: (RangeDirector) -> Void
    func makeCoordinator() -> RangeDirector { RangeDirector() }
    func makeUIView(context: Context) -> UIView {
        let host = UIView(frame: UIScreen.main.bounds)
        host.backgroundColor = .black
        context.coordinator.start(in: host, blaster: blaster, spec: spec)
        let d = context.coordinator
        DispatchQueue.main.async { ready(d) }
        return host
    }
    func updateUIView(_ v: UIView, context: Context) {}
    static func dismantleUIView(_ v: UIView, coordinator: RangeDirector) { coordinator.stop() }
}

/// 2D version of the range (Simulator / tests): three drones, auto-fire bursts in the item's colour, centred crosshair.
struct TryRange2D: View {
    let spec: LookSpec
    let renderer: PreviewRenderer
    let blaster: Blaster
    var charm: Charm?
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let drones = [CGPoint(x: w * 0.3, y: h * 0.4), CGPoint(x: w * 0.52, y: h * 0.3), CGPoint(x: w * 0.72, y: h * 0.44)]
            let gunH = h * 0.42
            let gunC = CGPoint(x: w * 0.8, y: h * 0.86)
            let muzzle = CGPoint(x: w * 0.66, y: h * 0.74)
            ZStack {
                StudioBackdrop(tint: Color(uiColor: spec.tracer.ui))
                ForEach(0..<3, id: \.self) { i in WeaponThumb(model: "d_quad", height: h * 0.16).position(drones[i]) }
                Group {
                    if let f = spec.finish { FinishThumb(model: blaster.model, skin: f, height: gunH) } else { WeaponThumb(model: blaster.model, height: gunH) }
                }
                .scaleEffect(x: -1, y: 1)
                .rotationEffect(.degrees(-12))
                .position(gunC)
                if let c = charm { SwingingCharm(charm: c, size: gunH * 0.3).position(x: gunC.x + gunH * 0.1, y: gunC.y - gunH * 0.05) }
                TimelineView(.periodic(from: .now, by: 1.0 / 30)) { ctx in
                    let tt = SnapshotEnv.active ? 1.45 : ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.0)
                    let idx = Int(tt) % 3
                    let t = tt - floor(tt)
                    Canvas { g, size in
                        Preview2D.draw(g, size: size, t: t, renderer: renderer, spec: spec, small: false, muzzle: muzzle, target: drones[idx], scale: 2.2, drone: false)
                    }
                }
                .allowsHitTesting(false)
            }
        }
        .accessibilityIdentifier("tryRange2D")
    }
}

// MARK: - Party: another player's card looks

/// Avatar inside its frame for any player card (lobby slots, "brought down by"). Unknown ids show a plain disc.
struct CardBadge: View {
    let card: PlayerCard
    var size: CGFloat = 30
    var body: some View {
        let av = LookCatalog.by(card.avatarID).flatMap { $0.kind == .avatar ? $0 : nil }
        let fr = LookCatalog.by(card.frameID).flatMap { $0.kind == .frame ? $0 : nil }
        ZStack {
            if let av { AvatarArt(look: av, size: size * 0.78) } else {
                Circle().fill(card.color.color.opacity(0.25)).frame(width: size * 0.78, height: size * 0.78)
                    .overlay(Image(systemName: "person.fill").font(.system(size: size * 0.36)).foregroundStyle(.white.opacity(0.8)))
            }
            if let fr { FrameArt(look: fr, size: size) }
        }
        .frame(width: size, height: size)
        .accessibilityIdentifier("cardBadge")
    }
}
