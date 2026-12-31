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
        // build 33: a deeper veil so an equipped background never fights the obsidian & gold panels
        .overlay(LinearGradient(colors: [Color.black.opacity(0.50), Color.black.opacity(0.32), Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom))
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
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [Color(hex: 0x17171B), Color(hex: 0x09090B)]),   // build 33 obsidian (b21 blue)
                                                                                    startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            // spotlight from above
            g.fill(Path(ellipseIn: CGRect(x: w * 0.15, y: -h * 0.5, width: w * 0.7, height: h * 1.2)),
                   with: .radialGradient(Gradient(colors: [Color.white.opacity(0.16), .clear]), center: CGPoint(x: w / 2, y: h * 0.1), startRadius: 0, endRadius: w * 0.45))
            // floor with perspective grid
            let horizon = h * 0.66
            g.fill(Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon)), with: .linearGradient(Gradient(colors: [Color(hex: 0x111114), Color(hex: 0x060607)]),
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
            g.stroke(lines, with: .color(Color(hex: 0xD4AF5A).opacity(0.16)), lineWidth: 0.7)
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
                        PlayerCardPreview(preview: l).padding(6).background(ChamferRect33(cut: 3.6).fill(Color.black.opacity(0.35))).padding(8)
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
        .clipShape(ChamferRect33(cut: 3.6))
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
                    if let f = spec.finish { FinishThumb(model: blaster.gearKey, skin: f, height: gunH) } else { WeaponThumb(model: blaster.gearKey, height: gunH) }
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
            let h = geo.size.height, w = geo.size.width
            // build 22: the whole gun with margin (it was cropped at the top / left) and the charm under its slot
            let gunH = min(h * 0.44, w * 0.2)
            ZStack {
                Group {
                    if let s = skin { FinishThumb(model: blaster.gearKey, skin: s, height: gunH) } else { WeaponThumb(model: blaster.gearKey, height: gunH) }
                }
                .position(x: w * 0.52, y: h * 0.36)
                if let c = charm {
                    SwingingCharm(charm: c, size: h * 0.3)
                        .position(x: w * 0.56, y: h * 0.36 + gunH * 0.3 + h * 0.2)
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
                    ForEach(ar ? ["الرئيسية", "الأسلحة", "المتجر", "الترتيب"] : ["HOME", "ARMORY", "STORE", "STANDINGS"].map(L.tr), id: \.self) { t in
                        Text(t).font(Theme.body(12, .heavy)).foregroundStyle(.white.opacity(0.85))
                    }
                    Spacer()
                }
                // build 22: below the "Free try" chip and the close button (build 21 drew the tab names over the chip)
                .padding(.horizontal, 60).padding(.top, 64)
                Spacer()
                HStack(alignment: .center, spacing: 20) {
                    PlayerCardPreview(preview: look).frame(width: 220).padding(10).background(MenuPanel())
                    Spacer()
                    WeaponThumb(model: store.blaster.gearKey, height: 90)
                    Spacer()
                    Text(ar ? "العب" : L.tr("PLAY")).font(Theme.display(26)).foregroundStyle(.black)
                        .frame(width: 150, height: 64).background(ChamferRect33(cut: 3.6).fill(Theme.lime))
                }
                .padding(.horizontal, 60)
                Spacer()
            }
        }
    }
}

// MARK: - 3D charm (weapon charm slot)

enum CharmModel {
    /// Build 22: the charm is its own shape: the emblem art (EmblemArt) extruded in gold, with the enamel art on both
    /// faces, hanging from a gold clip and chain. `pivot` is what swings; the root sits on the charm slot.
    static func build(_ c: Charm, radius r: Float) -> (root: Entity, pivot: Entity) {
        let root = Entity()
        root.name = "charm"
        let pivot = Entity()
        root.addChild(pivot)
        let gold = SimpleMaterial(color: UIColor(hex: 0xE2B04A), roughness: 0.22, isMetallic: true)
        let len = r * 1.3
        let clip = ModelEntity(mesh: .generateSphere(radius: r * 0.2), materials: [gold])
        clip.scale = [0.6, 1, 1]
        pivot.addChild(clip)
        let chain = ModelEntity(mesh: .generateBox(width: r * 0.07, height: len, depth: r * 0.07), materials: [gold])
        chain.position = [0, -len / 2, 0]
        pivot.addChild(chain)
        let bail = ModelEntity(mesh: .generateSphere(radius: r * 0.13), materials: [gold])
        bail.position = [0, -len, 0]
        pivot.addChild(bail)
        let art = EmblemArt.id(for: c)
        guard let d = EmblemArt.design(art) else { return (root, pivot) }
        let bb = d.bounds
        let span = Float(max(bb.width, bb.height)) / 2
        let s = r * 1.25 / max(0.5, span)        // the art's longest side = 2.5 charm radii
        let depth = r * 0.26
        let holder = Entity()
        holder.name = "charmArt"
        // top of the art just under the bail, centred under the chain
        holder.position = [0, -len - r * 0.08 + Float(bb.minY) * s, -Float(bb.midX) * s]
        pivot.addChild(holder)
        if let mesh = EmblemMeshCache.mesh(art: art, scale: s, depth: depth) {
            holder.addChild(ModelEntity(mesh: mesh, materials: [gold]))
        }
        // enamel faces: the texture maps the art's span to 94% of its side, centred on the art's box
        let plane = span * s / 0.47
        let centre = SIMD3<Float>(0, -Float(bb.midY) * s, Float(bb.midX) * s)
        for side: Float in [-1, 1] {
            // the +x face sees the art from behind: mirror its picture so it lines up with the gold shape
            guard let tex = EmblemTexture.texture(art: art, hex: c.hex, mirrored: side > 0) else { continue }
            var m = PhysicallyBasedMaterial()
            m.baseColor = .init(tint: .white, texture: .init(tex))
            m.emissiveColor = .init(color: .white, texture: .init(tex))
            m.emissiveIntensity = 0.35
            m.metallic = .init(floatLiteral: 0.35)
            m.roughness = .init(floatLiteral: 0.3)
            m.blending = .transparent(opacity: .init(scale: 1, texture: .init(tex)))
            m.opacityThreshold = 0.35
            let p = ModelEntity(mesh: .generatePlane(width: plane, height: plane), materials: [m])
            p.orientation = simd_quatf(angle: side * .pi / 2, axis: [0, 1, 0])
            p.position = centre + SIMD3<Float>(side * (depth / 2 + r * 0.015), 0, 0)
            holder.addChild(p)
        }
        return (root, pivot)
    }
}

// MARK: - Try it range (3D): auto-aim locks a drone, leads it, every round lands, drones are destroyed and respawn

final class RangeDirector {
    private var core: ArenaCore?
    /// Build 22: the range rules live in RangeSim (pure, unit-tested); this class only draws what it reports.
    private(set) var sim = RangeSim()
    private var drones: [DroneFactory.Parts] = []
    private var flash: [Double] = []
    private var spec = LookSpec(tracer: BeamColor.all[0])
    private var cls: WeaponClass = .rifle
    private var shot: SFX.Sound = .shotRifle   // build 27: each weapon's own voice in Try it
    private var manualUntil: Double = 0
    var auto: Bool {
        get { sim.auto }
        set { sim.auto = newValue }
    }
    var stats: TryStats { sim.stats }
    var shots: Int { sim.stats.shots }
    var hits: Int { sim.stats.hits }
    var onHit: ((Bool) -> Void)?
    /// True while the camera is on the locked drone (the crosshair shows locked).
    private(set) var locked = false

    func start(in host: UIView, blaster: Blaster, spec: LookSpec) {
        let c = ArenaCore(preferAR: false)
        c.view.frame = host.bounds
        c.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(c.view)
        core = c
        self.spec = spec
        cls = blaster.cls
        shot = Self.shotSound(blaster)
        c.ballistic = true
        c.tracerSpeedScale = 0.3
        c.impactScale = 2.2
        c.weapon.set(blaster, skin: spec.finish, animated: false)
        c.weapon.charmScale = 1.7
        c.weapon.charm = spec.charm
        c.tagEffect = spec.effect
        c.proEffect = spec.proEffect
        buildRoom(c)
        for i in sim.drones.indices {
            let d = makeDrone(at: sim.position(i, at: 0), core: c)
            drones.append(d)
            flash.append(0)
        }
        c.onFrame = { [weak self] dt in self?.tick(Double(dt)) }
    }

    private func makeDrone(at p: SIMD3<Float>, core c: ArenaCore) -> DroneFactory.Parts {
        let d = DroneFactory.drone(.stinger)
        d.eye.isEnabled = false
        d.root.position = p
        c.root.addChild(d.root)
        return d
    }

    private func buildRoom(_ c: ArenaCore) {
        c.view.environment.background = .color(UIColor(hex: 0x0B0B0D))   // build 33 obsidian (b21 blue 0x101C48)
        let fy = ArenaCore.previewFloorY
        let floorMat = SimpleMaterial(color: UIColor(hex: 0x161618), roughness: 0.8, isMetallic: false)
        let wallMat = SimpleMaterial(color: UIColor(hex: 0x121214), roughness: 0.9, isMetallic: false)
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
        let strip = FX.glow(UIColor(hex: 0xFFE2A8), alpha: 0.9)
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

    private func flight(_ c: ArenaCore) -> (SIMD3<Float>) -> Double {
        let m = c.muzzle(c.pose())
        return { p in c.roundTime(simd_length(p - m)) }
    }

    private func tick(_ dt: Double) {
        guard let c = core else { return }
        let fwd = c.pose().fwd
        let events = sim.step(dt, fwd: fwd, flight: flight(c))
        // drones follow the sim exactly (the lead point is computed from the same motion)
        for i in drones.indices where i < sim.drones.count {
            let up = sim.drones[i].up(sim.clock)
            if drones[i].root.parent != nil {
                drones[i].root.isEnabled = up
                drones[i].root.position = sim.position(i, at: sim.clock)
                for r in drones[i].rotors { r.orientation = simd_quatf(angle: Float(sim.clock * 38) + Float(i), axis: [0, 1, 0]) }
                let on = sim.clock < flash[i]
                if let hg = drones[i].hitGlow, hg.isEnabled != on { hg.isEnabled = on }
            }
        }
        for e in events { draw(e, core: c) }
        // auto-aim: the camera turns onto the locked drone (paused for a moment after you drag to look)
        locked = false
        if sim.auto, sim.clock >= manualUntil, let l = sim.lock, sim.drones[l].up(sim.clock) {
            let world = c.root.convert(position: sim.position(l, at: sim.clock), to: nil)
            c.aim(at: world, dt: Float(dt))
            let to = simd_normalize(world - c.pose().pos)
            locked = simd_dot(to, c.pose().fwd) > 0.995
        }
    }

    private func draw(_ e: RangeSim.Event, core c: ArenaCore) {
        switch e {
        case .shot(_, let point):
            let m = c.muzzle(c.pose())
            c.beam(from: m, to: point, color: spec.tracer.ui, width: 0.009)
            c.weapon.fire()
            SFX.shared.play(shot, volume: 0.35)
        case .hit(let i, let point, let kill):
            // the item's own hit effect on every hit
            c.impact(at: point, color: spec.tracer.ui)
            if flash.indices.contains(i) { flash[i] = sim.clock + 0.09 }
            SFX.shared.play(.hitmark, volume: 0.5)
            if kill {
                c.explosion(at: point, color: spec.proEffect.map { UIColor(hex: $0.b) } ?? spec.tracer.ui, big: false, wreck: true)
                c.impact(at: point, color: spec.tracer.ui)
                SFX.shared.play(.explosion, volume: 0.6)
                Haptics.shared.tap()
                if drones.indices.contains(i) {
                    // the drone breaks apart and falls; a fresh one is built when it respawns
                    let old = drones[i]
                    c.wreck(old.pieces, at: point, power: 0.9)
                    old.root.removeFromParent()
                }
            }
            onHit?(kill)
        case .miss:
            break
        case .respawn(let i, let at):
            guard drones.indices.contains(i) else { return }
            drones[i].root.removeFromParent()
            drones[i] = makeDrone(at: at, core: c)
            c.sprite("fx_ring", at: at, size: 0.25, color: spec.tracer.ui, alpha: 0.9, life: 0.35, grow: 2.6)
            c.lightFlash(at: at, color: spec.tracer.ui, intensity: 40000, radius: 2, life: 0.25)
        }
    }

    /// Optional manual shot: at the live drone closest to the crosshair (it lands too).
    func fireAtAim() {
        guard let c = core else { return }
        guard let i = sim.pickTarget(fwd: c.pose().fwd) ?? sim.drones.indices.first(where: { sim.drones[$0].up(sim.clock) }) else { return }
        if let e = sim.fire(at: i, flight: flight(c)) { draw(e, core: c) }
    }

    /// Build 27: the weapon's own sound file (every archetype has its own voice), else its class sound.
    static func shotSound(_ b: Blaster) -> SFX.Sound { SFX.Sound(rawValue: b.sound) ?? shotSound(b.cls) }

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

    func look(dx: Float, dy: Float) {
        manualUntil = sim.clock + 1.2
        core?.look(dx: dx, dy: dy)
    }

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
                    if let f = spec.finish { FinishThumb(model: blaster.gearKey, skin: f, height: gunH) } else { WeaponThumb(model: blaster.gearKey, height: gunH) }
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
