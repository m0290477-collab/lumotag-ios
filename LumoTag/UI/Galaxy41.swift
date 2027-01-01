import Combine
import CoreMotion
import RealityKit
import SwiftUI
import UIKit

// MARK: - Galaxy Play (build 41, owner 20:22 PST)
//
// A seated / lying-down friendly rail shooter through space: the ship rides a curving rail forward by itself like a
// roller coaster; the player aims by tilting the phone (gyro, relative to how they hold it, so it works lying down)
// or by dragging a finger, and holds FIRE. No camera, no ARKit (RealityKit non-AR view). Light: a few dozen shared
// low-poly entities, pooled effects, a drawn sky behind a transparent view. The rules live in GalaxyLogic41.

/// The aim alone (published every frame): only the crosshair watches it, so the rest of the screen stays still.
final class AimBox41: ObservableObject {
    @Published var v = SIMD2<Float>(0, 0)
}

/// Aim in -1...1 on both axes (right / up), from drag and tilt.
final class GalaxyScene41: NSObject, ObservableObject {
    struct HUD: Equatable {
        var score = 0
        var health = 100
        var timeLeft: Double?
        var elapsed: Double = 0
        var heat: Double = 0
        var overheated = false
        var bossHP: Double?
        var phase = 1
        var gates = 0
        var missed = 0
        var distance = 0
        var hitFlash = 0
    }
    @Published private(set) var hud = HUD()
    let aimBox = AimBox41()
    var aim = SIMD2<Float>(0, 0) { didSet { if simd_length(aim - aimBox.v) > 0.002 { aimBox.v = aim } } }
    @Published private(set) var over = false

    let logic: GalaxyLogic41
    let weapon: Weapon
    var tiltOn = true
    var tiltInvert = false
    var tiltSens: Float = 1
    var onHit: ((Bool) -> Void)?

    private var view: ARView?
    private var sub: Cancellable?
    private let world = AnchorEntity(world: .zero)
    private lazy var fx = FX37(world: world)
    private let cam = PerspectiveCamera()
    private var ship = Entity()
    private var boss: Entity?
    private let motion = CMMotionManager()
    private var s: Float = 0
    private var shipOff = SIMD2<Float>(0, 0)
    private var playing = false
    private var firing = false
    private var lastShot: Double = -10
    private var heat: Double = 0
    private var overheatLeft: Double = 0
    private var now: Double = 0
    private var hudClock: Double = 0
    private var spawnAt: Float = 30
    private var gateAt: Float = 60
    private var ringAt: Float = 10
    private var bossFire: Double = 2
    private var missileClock: Double = 0
    private var rng = StoreRotation.Seeded(s: 1)
    private var aspect: Float = 2.16
    static let vfov: Float = 60

    private enum Kind: Equatable { case rock, foe(Foe41), gate, orb, ring }
    private struct Obj {
        let id: Int
        let entity: Entity
        let kind: Kind
        var pos: SIMD3<Float>
        var radius: Float
        var hp: Int
        var side: SIMD2<Float>
        var trackS: Float
        var fireIn: Double
        var phase: Float
        var vel: SIMD3<Float> = .zero
        var passed = false
    }
    private var objs: [Obj] = []
    private var stars: [ModelEntity] = []
    private var sky: ModelEntity?
    private var trails: [ModelEntity] = []
    private let post = Realism42.PostFX()
    private var plasmaClock: Float = 0
    private var tunnelHex: UInt32 = 0x5AF0FF
    private var nextID = 1

    init(mode: GameMode, weapon: Weapon, level: Int) {
        logic = GalaxyLogic41(mode: mode, level: level)
        self.weapon = weapon
        super.init()
        let seed: UInt64 = mode == .route ? GalaxyLogic41.routeSeed() : UInt64(Date().timeIntervalSince1970 * 1000)
        rng = StoreRotation.Seeded(s: seed)
    }

    private func r01() -> Float { Float(rng.next()) }
    private func rr(_ a: Float, _ b: Float) -> Float { a + (b - a) * r01() }

    // MARK: track (a smooth curve along -Z)

    static func center(_ s: Float) -> SIMD3<Float> {
        SIMD3<Float>(3.0 * sin(s * 0.021) + 1.5 * sin(s * 0.047 + 1), 1.6 * sin(s * 0.033 + 0.5), -s)
    }
    static func frame(_ s: Float) -> (t: SIMD3<Float>, r: SIMD3<Float>, u: SIMD3<Float>) {
        let t = simd_normalize(center(s + 1) - center(s))
        let r = simd_normalize(simd_cross(t, [0, 1, 0]))
        let u = simd_normalize(simd_cross(r, t))
        return (t, r, u)
    }
    static func point(_ s: Float, _ side: SIMD2<Float>) -> SIMD3<Float> {
        let f = frame(s)
        return center(s) + f.r * side.x + f.u * side.y
    }

    // MARK: view

    func makeView() -> ARView {
        if let v = view { return v }
        let v = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        // build 42: a real nebula around the player (also the image-based light) instead of the flat backdrop
        let skyName = Realism42.skyName(logic.mode)
        if let sk = Realism42.skySphere(skyName) {
            sky = sk
            world.addChild(sk)
            v.environment.background = .color(.black)
            v.backgroundColor = .black
        } else {
            v.environment.background = .color(.clear)
            v.backgroundColor = .clear
            v.isOpaque = false
        }
        Realism42.applyEnvironment(skyName, to: v, exponent: 0.85)   // b42: brighter image light from the brighter sky
        if Quality.shared.tier != .saver && !SnapshotEnv.active { post.strength = Quality.shared.tier == .high ? 0.8 : 0.55; post.install(on: v) }
        v.renderOptions.insert(.disableMotionBlur)
        v.renderOptions.insert(.disableDepthOfField)
        v.renderOptions.insert(.disableGroundingShadows)
        cam.camera.fieldOfViewInDegrees = Self.vfov
        cam.camera.near = 0.05
        cam.camera.far = 220
        world.addChild(cam)
        let key = DirectionalLight()
        key.light.intensity = 3_200
        key.look(at: .zero, from: [0.6, 1, 0.8], relativeTo: nil)
        cam.addChild(key)
        let rim = DirectionalLight()
        rim.light.intensity = 900
        rim.light.color = UIColor(red: 0.7, green: 0.6, blue: 1, alpha: 1)
        rim.look(at: .zero, from: [-1, 0.3, -1], relativeTo: nil)
        cam.addChild(rim)
        let beamHex = (UInt32(max(0, min(1, weapon.beam.x)) * 255) << 16) | (UInt32(max(0, min(1, weapon.beam.y)) * 255) << 8) | UInt32(max(0, min(1, weapon.beam.z)) * 255)
        if let real = Realism42.ship(glow: beamHex) {
            ship = real
            ship.scale = [0.7, 0.7, 0.7]
            // engine glow trails (stretched light that flickers with the throttle)
            for x: Float in [-0.15, 0.15] {
                let t = ModelEntity(mesh: .generateBox(size: [0.09, 0.09, 0.9], cornerRadius: 0.04), materials: [Realism42.emissive(beamHex, 6.0)])
                t.position = [x, 0, 1.12]
                ship.addChild(t)
                trails.append(t)
            }
        } else {
            ship = Models41.ship(beam: weapon.beam)
            ship.scale = [0.55, 0.55, 0.55]
        }
        cam.addChild(ship)
        v.scene.addAnchor(world)
        fx.beamScale = 1.6
        fx.prewarm()
        // stars: small glowing chips recycled ahead of the ship
        let starMesh = MeshResource.generateBox(size: [0.035, 0.035, Quality.shared.tier == .saver ? 0.4 : 1.4])
        let count = Quality.shared.tier == .saver ? 40 : 80
        for i in 0..<count {
            let e = ModelEntity(mesh: starMesh, materials: [Models41.glow(i % 5 == 0 ? 0x9FE8FF : 0xFFFFFF)])
            world.addChild(e)
            stars.append(e)
            placeStar(e, ahead: Float(i) * 2.5)
        }
        if logic.hasBoss {
            let real = logic.mode == .station ? Realism42.station() : nil
            let b = real ?? Models41.station(raider: logic.mode == .nebula)
            if real != nil { b.scale = [1.7, 1.7, 1.7] }   // b42: the Etemen station fills the sky like a real capital ship
            world.addChild(b)
            boss = b
        }
        sub = v.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in self?.update(e.deltaTime) }
        view = v
        place()
        return v
    }

    private func placeStar(_ e: Entity, ahead: Float) {
        let a = r01() * 2 * .pi
        let d = rr(8, 40)
        let ts = s + 10 + ahead
        e.position = Self.point(ts, SIMD2<Float>(cos(a) * d, sin(a) * d * 0.6))
        e.orientation = simd_quatf(from: [0, 0, 1], to: Self.frame(ts).t)
    }

    func start() {
        playing = true
        if motion.isDeviceMotionAvailable && tiltOn {
            motion.deviceMotionUpdateInterval = 1.0 / 60
            motion.startDeviceMotionUpdates()
        }
    }

    func setPaused(_ p: Bool) {
        playing = !p && !logic.over
        if p { firing = false }
    }

    func stop() {
        playing = false
        motion.stopDeviceMotionUpdates()
        sub?.cancel(); sub = nil
        fx.clear()
        if let v = view { for a in Array(v.scene.anchors) { v.scene.removeAnchor(a) } }
        objs.removeAll()
        stars.removeAll()
        view = nil
    }

    func setFire(_ down: Bool) { firing = down && playing }
    func recentre() { aim = .zero }
    func drag(_ d: CGSize, in size: CGSize) {
        guard size.width > 10 else { return }
        aim.x = max(-1, min(1, aim.x + Float(d.width / (size.width * 0.32))))
        aim.y = max(-1, min(1, aim.y - Float(d.height / (size.height * 0.36))))
    }
    func setAspect(_ size: CGSize) { if size.height > 10 { aspect = Float(size.width / size.height) } }

    // MARK: loop

    private func update(_ dtRaw: TimeInterval) {
        let dt = min(dtRaw, 1.0 / 20)
        now += dt
        fx.update(Float(dt))
        guard playing else { place(); return }
        readTilt(Float(dt))
        logic.tick(dt)
        s += Float(logic.speed * dt)
        // the ship follows the aim (smooth), inside the view
        let want = SIMD2<Float>(aim.x * 1.5, aim.y * 0.85)
        shipOff += (want - shipOff) * min(1, Float(dt) * 6)
        place()
        spawn()
        move(Float(dt))
        weaponTick(dt)
        moveBoss(Float(dt))
        for e in stars where e.position.z > -s + 2 { placeStar(e, ahead: rr(120, 200)) }
        // plasma walls flow past
        if logic.mode == .tunnel {
            plasmaClock += Float(dt) * 0.35
            let mat = Realism42.plasma(tunnelHex, offset: plasmaClock)
            for o in objs where o.kind == .ring { (o.entity.findEntity(named: "plasma") as? ModelEntity)?.model?.materials = [mat] }
        }
        hudClock += dt
        if hudClock > 1.0 / 12 { hudClock = 0; publish() }
        if logic.over && !over { publish(); over = true; playing = false; firing = false }
    }

    private func readTilt(_ dt: Float) {
        guard tiltOn, let m = motion.deviceMotion else { return }
        let landRight = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.interfaceOrientation == .landscapeRight
        let sgn: Float = landRight ? -1 : 1
        let k: Float = 1.5 * tiltSens
        var nx = aim.x + sgn * Float(m.rotationRate.x) * dt * k
        var ny = aim.y + sgn * Float(m.rotationRate.y) * dt * k * (tiltInvert ? -1 : 1)
        // a slow pull back to the centre so gyro drift never leaves the aim stuck at an edge
        nx -= nx * dt * 0.12
        ny -= ny * dt * 0.12
        aim = SIMD2<Float>(max(-1, min(1, nx)), max(-1, min(1, ny)))
    }

    private func place() {
        let f = Self.frame(s)
        let eye = Self.center(s) + f.u * 0.9
        let target = Self.center(s + 12) + f.u * 0.6
        cam.look(at: target, from: eye, upVector: f.u, relativeTo: nil)
        sky?.position = eye
        for (i, t) in trails.enumerated() {
            let k = 0.8 + 0.25 * sin(Float(now) * 31 + Float(i) * 2) + (firing ? 0.2 : 0)
            t.scale = [1, 1, k]
        }
        // ship: ahead of the camera, offset by the aim, banked into turns
        ship.position = [shipOff.x * 0.9, -0.55 + shipOff.y * 0.55, -3.2]
        let bank = -(aim.x - shipOff.x / 1.5) * 1.2 - shipOff.x * 0.12
        ship.orientation = simd_quatf(angle: bank, axis: [0, 0, 1]) * simd_quatf(angle: shipOff.y * 0.15, axis: [1, 0, 0])
    }

    private var shipWorld: SIMD3<Float> { ship.position(relativeTo: nil) }

    /// The aim ray through the crosshair (screen point = centre + aim x 0.38 of the half size).
    private func aimRay() -> (o: SIMD3<Float>, d: SIMD3<Float>) {
        let tv = tan(Self.vfov / 2 * .pi / 180)
        let th = tv * aspect
        let local = simd_normalize(SIMD3<Float>(aim.x * 0.76 * th, aim.y * 0.76 * tv, -1))
        let q = cam.orientation(relativeTo: nil)
        return (cam.position(relativeTo: nil), simd_normalize(q.act(local)))
    }

    // MARK: spawning (per mode)

    private func spawn() {
        let ahead: Float = 80
        let m = logic.mode
        // tunnel rings (scenery) in the Endless Tunnel
        if m == .tunnel {
            while ringAt < s + ahead {
                var e: Entity
                if let seg = Realism42.tunnelSegment(tunnelHex) {
                    e = seg
                } else {
                    e = Models41.gate()
                    e.scale = [2.6, 2.6, 2.6]
                    tint(e, 0x8F7CFF)
                }
                addObj(e, .ring, trackS: ringAt, side: .zero, radius: 0, hp: 0)
                ringAt += 14
            }
        }
        if m == .trial {
            while gateAt < s + ahead && logic.gates + objs.filter({ $0.kind == .gate }).count < GalaxyLogic41.gateCount {
                let e = Models41.gate()
                addObj(e, .gate, trackS: gateAt, side: SIMD2<Float>(rr(-1.3, 1.3), rr(-0.7, 0.7)), radius: 1.6, hp: 0)
                gateAt += 55
            }
        }
        let gap: Float
        switch m {
        case .astro: gap = 9
        case .tunnel: gap = max(5, 11 - Float(logic.elapsed) * 0.03)
        case .trial: gap = 26
        case .station, .nebula: gap = 16
        default: gap = 10
        }
        while spawnAt < s + ahead {
            let side = SIMD2<Float>(rr(-2.2, 2.2), rr(-1.2, 1.2))
            let rock = (m == .astro && r01() < 0.6) || (m == .tunnel && r01() < 0.25) || (m == .route && r01() < 0.3)
            if rock {
                let seed = Int(r01() * 1_000)
                let made = (m == .tunnel && r01() < 0.5 ? Realism42.crystal(seed).map { ($0, Float(0.9)) } : nil) ?? Realism42.asteroid(seed: seed) ?? Models41.asteroid(seed: seed)
                addObj(made.0, .rock, trackS: spawnAt, side: side, radius: made.1 * 0.9, hp: 60)
            } else {
                var f = Foes41.pick(m, wave: 1 + Int(logic.elapsed / 30), u: Double(r01()))
                if m == .station { f = [Foe41.turret, .shield, .kamikaze][max(0, min(2, logic.phase - 1))] }
                if f == .missile { f = .drone }
                var e = Entity()
                var radius: Float = 0.5
                if f == .drone {
                    if let d = Models.entity("d_scout") { e = d.0 }
                    e.scale = [1.6, 1.6, 1.6]
                    radius = 0.55
                } else if let mk = Models41.foe(f) {
                    e = mk.0
                    e.scale = [2.2, 2.2, 2.2]
                    radius = mk.1 * 2.2
                }
                let hp = max(1, Int(100 * f.hpFactor))
                addObj(e, .foe(f), trackS: spawnAt, side: side, radius: max(0.45, radius), hp: hp)
            }
            spawnAt += gap * rr(0.7, 1.3)
        }
    }

    private func tint(_ e: Entity, _ hex: UInt32) {
        for c in e.children { (c as? ModelEntity)?.model?.materials = [Models41.glow(hex, 0.8)] }
    }

    private func addObj(_ e: Entity, _ k: Kind, trackS: Float, side: SIMD2<Float>, radius: Float, hp: Int) {
        let p = Self.point(trackS, side)
        e.position = p
        let f = Self.frame(trackS)
        e.look(at: p + f.t, from: p, upVector: f.u, relativeTo: nil)   // faces the ship (+Z toward the camera)
        world.addChild(e)
        objs.append(Obj(id: nextID, entity: e, kind: k, pos: p, radius: radius, hp: hp, side: side, trackS: trackS,
                        fireIn: Double(rr(1.5, 3.5)), phase: rr(0, 6.28)))
        nextID += 1
    }

    // MARK: movement, enemy fire, collisions

    private func move(_ dt: Float) {
        let sp = shipWorld
        let camS = s
        var gone: [Int] = []
        var newOrbs: [(SIMD3<Float>, SIMD3<Float>)] = []
        for i in objs.indices {
            var o = objs[i]
            switch o.kind {
            case .foe(let f):
                o.phase += dt
                if f == .kamikaze && o.trackS - camS < 45 {
                    o.pos += simd_normalize(sp - o.pos) * dt * 9
                } else if f == .dart {
                    o.side.x += sin(o.phase * 2.6) * dt * 1.6
                    o.pos = Self.point(o.trackS, o.side)
                } else if f != .turret {
                    o.side.y += sin(o.phase * 1.4) * dt * 0.4
                    o.pos = Self.point(o.trackS, o.side)
                }
                if f == .drone || f == .turret || f == .shield || f == .dart {
                    o.fireIn -= Double(dt)
                    let d = o.trackS - camS
                    if o.fireIn <= 0 && d > 12 && d < 60 {
                        o.fireIn = Double(f == .turret ? rr(1.0, 1.6) : rr(2.4, 3.6))
                        newOrbs.append((o.pos, simd_normalize(sp - o.pos) * 16))
                    }
                }
                o.entity.position = o.pos
            case .orb:
                o.pos += o.vel * dt
                o.entity.position = o.pos
                if simd_length(o.pos - sp) < 0.55 {
                    hurt(7)
                    gone.append(o.id)
                }
                o.fireIn -= Double(dt)
                if o.fireIn <= 0 { gone.append(o.id) }
            default:
                break
            }
            // passing the ship's plane: gates count, rocks / foes that overlap the ship hit it
            if !o.passed && o.kind != .orb {
                let local = cam.convert(position: o.pos, from: nil)
                if local.z > -3.2 {
                    o.passed = true
                    let lateral = simd_length(SIMD2<Float>(local.x, local.y) - SIMD2<Float>(ship.position.x, ship.position.y))
                    switch o.kind {
                    case .gate:
                        logic.gate(passed: lateral < 1.35)
                        if lateral < 1.35 { SFX.shared.play("spin_tick", volume: 0.8); Haptics.shared.tick() }
                        else { SFX.shared.play("empty", volume: 0.7) }
                    case .rock:
                        if lateral < o.radius + 0.35 { hurt(16); boom(o.pos, big: false); gone.append(o.id) }
                    case .foe(let f):
                        if lateral < o.radius + 0.35 { hurt(f == .kamikaze ? 24 : 10); boom(o.pos, big: false); gone.append(o.id) }
                    default: break
                    }
                }
            }
            if o.trackS < camS - 6 && o.kind != .orb { gone.append(o.id) }
            objs[i] = o
        }
        for (p, v) in newOrbs where objs.filter({ $0.kind == .orb }).count < 10 {
            let e = ModelEntity(mesh: Models41.ball(0.12), materials: [Models41.glow(0xFF7A2B)])
            e.position = p
            world.addChild(e)
            var o = Obj(id: nextID, entity: e, kind: .orb, pos: p, radius: 0.25, hp: 1, side: .zero, trackS: camS, fireIn: 5, phase: 0)
            o.vel = v
            objs.append(o)
            nextID += 1
            SFX.shared.play("drone_shot", volume: 0.35)
        }
        if !gone.isEmpty {
            for o in objs where gone.contains(o.id) { o.entity.removeFromParent() }
            objs.removeAll { gone.contains($0.id) }
        }
    }

    private func hurt(_ n: Int) {
        logic.damage(n)
        Haptics.shared.damage()
        SFX.shared.play("tagged_hit", volume: 0.8)
        hud.hitFlash += 1
        onHit?(false)
    }

    private func boom(_ p: SIMD3<Float>, big: Bool) {
        fx.explode(at: p, big: big, color: [1, 0.6, 0.2], budget: Quality.shared.sparks)
        SFX.shared.play(big ? "explosion_big" : "explosion", volume: big ? 1 : 0.7)
    }

    private func moveBoss(_ dt: Float) {
        guard let b = boss else { return }
        let dist: Float = logic.mode == .nebula ? 34 : 46
        let sway = SIMD2<Float>(sin(Float(now) * (logic.mode == .nebula ? 0.9 : 0.35)) * (logic.mode == .nebula ? 3 : 1.2), cos(Float(now) * 0.5) * 0.8)
        let p = Self.point(s + dist, sway)
        b.position = p
        let f = Self.frame(s + dist)
        b.look(at: p + f.t * (logic.mode == .nebula ? -1 : 1), from: p, upVector: f.u, relativeTo: nil)
        b.isEnabled = logic.bossHP > 0
        // the Etemen station's armoured rings turn in their own planes
        for (name, tilt, speed) in [("ring0", Float(0.35), Float(0.22)), ("ring1", Float(-0.5), Float(-0.15))] {
            if let r = b.findEntity(named: name) { r.orientation = simd_quatf(angle: Float(now) * speed, axis: simd_normalize(SIMD3<Float>(0, cos(tilt), sin(tilt)))) }
        }
        guard playing, logic.bossHP > 0 else { return }
        bossFire -= Double(dt)
        if bossFire <= 0 {
            bossFire = logic.mode == .station ? max(0.7, 1.5 - Double(logic.phase) * 0.25) : 1.6
            let sp = shipWorld
            let e = ModelEntity(mesh: Models41.ball(0.16), materials: [Models41.glow(0xFF3B2E)])
            e.position = p
            world.addChild(e)
            var o = Obj(id: nextID, entity: e, kind: .orb, pos: p, radius: 0.3, hp: 1, side: .zero, trackS: s, fireIn: 5, phase: 0)
            o.vel = simd_normalize(sp - p) * 18
            objs.append(o)
            nextID += 1
        }
    }

    // MARK: weapon (hold FIRE: full auto at the weapon's rate, heat instead of reload)

    private var interval: Double { max(0.085, min(0.5, weapon.interval)) }
    private var heatPerShot: Double { 1 / Double(max(6, weapon.magazine)) }

    private func weaponTick(_ dt: Double) {
        if overheatLeft > 0 {
            overheatLeft -= dt
            if overheatLeft <= 0 { heat = 0 }
        } else if !firing || now - lastShot > 0.3 {
            heat = max(0, heat - dt * 0.55)
        }
        guard firing, overheatLeft <= 0, now - lastShot >= interval else { return }
        lastShot = now
        fireOnce()
        heat += heatPerShot
        if heat >= 1 { heat = 1; overheatLeft = max(0.8, weapon.reload); SFX.shared.play("empty", volume: 0.7); Haptics.shared.overheat() }
    }

    private func fireOnce() {
        logic.fired()
        SFX.shared.play(weapon.sound, volume: 0.75)
        if weapon.interval < 0.12 { Haptics.shared.tick() } else { Haptics.shared.shot(heavy: weapon.kick >= 1.3) }
        let (o, d) = aimRay()
        // build 41 arsenal: scatter / charge hit harder per shot, scatter / homing / orb reach wider
        let dmg = Arsenal41.galaxyDamage(weapon)
        let wide = Arsenal41.galaxyRadius(weapon)
        var best: (i: Int, t: Float)?
        for (i, ob) in objs.enumerated() {
            guard ob.kind != .gate && ob.kind != .ring else { continue }
            if let h = Arena.rayHit(origin: o, dir: d, center: ob.pos, radius: ob.radius + 0.25 + wide, maxDist: 110), h.t < (best?.t ?? .infinity) { best = (i, h.t) }
        }
        var bossT: Float?
        if let b = boss, logic.bossHP > 0 {
            let core = b.findEntity(named: "core")?.position(relativeTo: nil) ?? b.position(relativeTo: nil)
            if let h = Arena.rayHit(origin: o, dir: d, center: core, radius: logic.mode == .nebula ? 2.0 : (logic.mode == .station ? 3.8 : 2.6), maxDist: 120) { bossT = h.t }
        }
        let from = shipWorld + (cam.orientation(relativeTo: nil).act([0, 0.05, -0.5]))
        let color = weapon.beam
        if let bt = bossT, bt < (best?.t ?? .infinity) {
            let p = o + d * bt
            fx.beam(from: from, to: p, color: color, style: weapon.style)
            fx.sparks(at: p, count: Quality.shared.sparks / 2, color: [1, 0.5, 0.3])
            if logic.hitBoss(dmg) {
                boom(p, big: true)
                onHit?(true)
            }
        } else if let b = best {
            var ob = objs[b.i]
            let p = o + d * b.t
            fx.beam(from: from, to: p, color: color, style: weapon.style)
            ob.hp -= dmg
            if ob.hp <= 0 {
                var foe: Foe41?
                if case .foe(let f) = ob.kind { foe = f }
                if ob.kind == .orb { foe = .missile }
                logic.hit(foe, killed: true)
                boom(p, big: false)
                Haptics.shared.kill()
                onHit?(true)
                ob.entity.removeFromParent()
                objs.remove(at: b.i)
            } else {
                logic.hit(nil, killed: false)
                fx.sparks(at: p, count: Quality.shared.sparks / 3, color: [1, 0.7, 0.3])
                objs[b.i] = ob
            }
        } else {
            fx.beam(from: from, to: o + d * 60, color: color, style: weapon.style)
        }
    }

    private func publish() {
        var h = hud
        h.score = logic.mode == .trial && logic.gates >= GalaxyLogic41.gateCount ? logic.trialScore : logic.score
        h.health = logic.health
        h.timeLeft = logic.timeLeft
        h.elapsed = logic.elapsed
        h.heat = heat
        h.overheated = overheatLeft > 0
        h.bossHP = logic.hasBoss ? Double(logic.bossHP) / Double(max(1, logic.bossMax)) : nil
        h.phase = logic.phase
        h.gates = logic.gates
        h.missed = logic.missed
        h.distance = Int(logic.distance)
        if h != hud { hud = h }
    }
}

struct GalaxyContainer: UIViewRepresentable {
    let scene: GalaxyScene41
    func makeUIView(context: Context) -> ARView { scene.makeView() }
    func updateUIView(_ uiView: ARView, context: Context) {}
}

/// The space behind the 3D view: deep gradient, two nebula clouds in the mode colours and stars, shifting a little
/// with the aim (parallax). Also the whole picture in snapshots and the simulator preview.
struct GalaxySky: View {
    let mode: GameMode
    var aim: SIMD2<Float> = .zero
    var preview = false
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let tint = Color(hex: Foes41.mood(mode))
            ZStack {
                if let sky = Art.ui(Realism42.skyName(mode)) {
                    // build 42: the same nebula panorama the 3D view flies through
                    Image(uiImage: sky).resizable().interpolation(.high).scaledToFill()
                        .frame(width: w * 2.2, height: h * 1.3)
                        .offset(x: -CGFloat(aim.x) * 30, y: CGFloat(aim.y) * 18)
                        .frame(width: w, height: h).clipped()
                } else {
                LinearGradient(colors: [Color(hex: 0x05030F), Color(hex: 0x0B0828), Color(hex: 0x030208)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [tint.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: w * 0.38)
                    .offset(x: w * 0.22 - CGFloat(aim.x) * 30, y: -h * 0.18 + CGFloat(aim.y) * 18)
                RadialGradient(colors: [Color(hex: 0x3F6BFF).opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: w * 0.32)
                    .offset(x: -w * 0.28 - CGFloat(aim.x) * 20, y: h * 0.2 + CGFloat(aim.y) * 12)
                }
                Canvas { ctx, size in
                    var g = StoreRotation.Seeded(s: 77)
                    for i in 0..<160 {
                        let x = CGFloat(g.next()) * size.width, y = CGFloat(g.next()) * size.height
                        let r = CGFloat(0.6 + g.next() * (i % 9 == 0 ? 2.2 : 1.1))
                        ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(0.35 + g.next() * 0.6)))
                    }
                    if preview && Art.ui(Realism42.skyName(mode)) == nil { GalaxySky.drawPreview(ctx, size, mode: mode) }
                }
                .offset(x: -CGFloat(aim.x) * 10, y: CGFloat(aim.y) * 6)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// A drawn gameplay frame (snapshots / simulator): the rail, rocks or enemies, the ship.
    static func drawPreview(_ ctx: GraphicsContext, _ size: CGSize, mode: GameMode) {
        let w = size.width, h = size.height
        let vp = CGPoint(x: w * 0.55, y: h * 0.42)
        // rail: two glowing lines curving to the vanishing point
        for side: CGFloat in [-1, 1] {
            var p = Path()
            p.move(to: CGPoint(x: w * 0.5 + side * w * 0.32, y: h))
            p.addQuadCurve(to: CGPoint(x: vp.x + side * 6, y: vp.y), control: CGPoint(x: w * 0.42 + side * w * 0.12, y: h * 0.62))
            ctx.stroke(p, with: .color(Color(hex: 0x45E6D6).opacity(0.7)), lineWidth: 2)
        }
        for i in 0..<9 {
            let t = CGFloat(i) / 9
            let y = vp.y + (h - vp.y) * t * t
            let half = 6 + w * 0.32 * t * t
            var p = Path(); p.move(to: CGPoint(x: vp.x - half, y: y)); p.addLine(to: CGPoint(x: vp.x + half, y: y))
            ctx.stroke(p, with: .color(Color(hex: 0x45E6D6).opacity(0.25)), lineWidth: 1)
        }
        // rocks / enemies
        var g = StoreRotation.Seeded(s: UInt64(mode.rawValue.count) &* 31 &+ 7)
        for i in 0..<7 {
            let x = w * (0.2 + CGFloat(g.next()) * 0.7), y = h * (0.2 + CGFloat(g.next()) * 0.45)
            let r = 10 + CGFloat(g.next()) * 26
            if mode == .astro || mode == .tunnel || i % 3 == 0 {
                ctx.fill(Path(roundedRect: CGRect(x: x - r, y: y - r * 0.8, width: r * 2, height: r * 1.6), cornerRadius: r * 0.6), with: .color(Color(hex: 0x5A5048)))
                ctx.fill(Path(roundedRect: CGRect(x: x - r * 0.6, y: y - r * 0.7, width: r * 0.8, height: r * 0.5), cornerRadius: r * 0.2), with: .color(Color(hex: 0x7A6A5A)))
            } else {
                let c = Color(hex: [Foe41.dart, .turret, .kamikaze, .shield][i % 4].tint)
                ctx.fill(Path(roundedRect: CGRect(x: x - r * 0.7, y: y - r * 0.3, width: r * 1.4, height: r * 0.6), cornerRadius: r * 0.2), with: .color(Color(hex: 0x5A646C)))
                ctx.fill(Path(ellipseIn: CGRect(x: x - 4, y: y - 4, width: 8, height: 8)), with: .color(c))
            }
        }
        if mode == .trial {
            ctx.stroke(Path(ellipseIn: CGRect(x: vp.x - 60, y: vp.y - 50, width: 120, height: 100)), with: .color(Color(hex: 0xFFC94A)), lineWidth: 5)
        }
        if mode == .station || mode == .nebula {
            let c = CGPoint(x: vp.x + 40, y: vp.y - 20)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 90, y: c.y - 90, width: 180, height: 180)), with: .color(Color(hex: 0x3A3F44)), lineWidth: 22)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 26, y: c.y - 26, width: 52, height: 52)), with: .color(Color(hex: 0xFF3B2E)))
        }
        // beam + ship
        let ship = CGPoint(x: w * 0.5, y: h * 0.8)
        var beam = Path(); beam.move(to: CGPoint(x: ship.x, y: ship.y - 14)); beam.addLine(to: CGPoint(x: vp.x + 30, y: vp.y + 10))
        ctx.stroke(beam, with: .color(Color(hex: 0x6FD3FF)), lineWidth: 3)
        var hull = Path()
        hull.move(to: CGPoint(x: ship.x, y: ship.y - 26))
        hull.addLine(to: CGPoint(x: ship.x + 60, y: ship.y + 14))
        hull.addLine(to: CGPoint(x: ship.x, y: ship.y + 4))
        hull.addLine(to: CGPoint(x: ship.x - 60, y: ship.y + 14))
        hull.closeSubpath()
        ctx.fill(hull, with: .color(Color(hex: 0xC9D2DA)))
        ctx.fill(Path(ellipseIn: CGRect(x: ship.x - 8, y: ship.y - 8, width: 16, height: 12)), with: .color(Color(hex: 0x9FE8FF)))
        for s: CGFloat in [-1, 1] { ctx.fill(Path(ellipseIn: CGRect(x: ship.x + s * 18 - 5, y: ship.y + 6, width: 10, height: 10)), with: .color(Color(hex: 0x45E6D6))) }
    }
}

// MARK: - Screen

struct GalaxyView: View {
    let mode: GameMode
    var preview = false
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @StateObject private var scene: GalaxyScene41
    enum Phase { case intro, countdown, playing, paused, over }
    @State private var phase: Phase = .intro
    @State private var count = 3
    @State private var opened = Date()
    @State private var flash = false
    @State private var lastDrag: CGSize = .zero

    init(mode: GameMode, preview: Bool = false, weapon: Weapon = Catalog.weapon("vex"), level: Int = 1, startPhase: Phase = .intro) {
        self.mode = mode
        self.preview = preview
        _scene = StateObject(wrappedValue: GalaxyScene41(mode: mode, weapon: weapon, level: level))
        _phase = State(initialValue: startPhase)
    }

    private var drawn: Bool { preview || SnapshotEnv.active || WeaponStage.simulator }

    var body: some View {
        GeometryReader { g in
            ZStack {
                GalaxySky(mode: mode, preview: drawn)
                if !drawn {
                    GalaxyContainer(scene: scene).ignoresSafeArea()
                        .onAppear { scene.setAspect(g.size) }
                }
                // drag anywhere on the left / middle to aim (the fire button is on the right)
                Color.clear.contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 2)
                        .onChanged { v in
                            let d = CGSize(width: v.translation.width - lastDrag.width, height: v.translation.height - lastDrag.height)
                            lastDrag = v.translation
                            scene.drag(d, in: g.size)
                        }
                        .onEnded { _ in lastDrag = .zero })
                    .simultaneousGesture(TapGesture(count: 2).onEnded { scene.recentre() })
                if phase == .playing || phase == .paused || preview { hud(g.size) }
                if flash { Color.red.opacity(0.22).ignoresSafeArea().allowsHitTesting(false) }
                if phase == .intro { intro }
                if phase == .countdown {
                    Text("\(count)").font(.system(size: 110, weight: .black).width(.condensed)).foregroundStyle(Color(hex: Foes41.mood(mode)))
                        .shadow(color: .black, radius: 8)
                }
                if phase == .paused { pauseSheet }
            }
        }
        .onAppear {
            opened = Date()
            scene.tiltOn = store.profile.x41.tiltAim
            scene.tiltInvert = store.profile.x41.tiltInvert
            scene.tiltSens = Float(store.profile.x41.tiltSens)
            scene.onHit = { kill in if !kill { withAnimation(.easeOut(duration: 0.1)) { flash = true }; DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { flash = false } } }
            SFX.shared.preload([scene.weapon.sound, "explosion", "explosion_big", "drone_shot", "tagged_hit", "empty", "spin_tick"])
        }
        .onDisappear { scene.stop() }
        .onChange(of: scene.over) { _, v in if v { finish() } }
        .accessibilityIdentifier("screen.galaxy")
    }

    // MARK: intro card (mode, twist, enemies, controls)

    private var intro: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            GlassPanel(tint: Color(hex: Foes41.mood(mode))) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(T("GALAXY PLAY", "لعب المجرة")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.dim)
                    Text(mode.title).font(Theme.title(30)).foregroundStyle(Color(hex: Foes41.mood(mode))).lineLimit(1).minimumScaleFactor(0.6)
                    Text(mode.rule).font(Theme.label(13)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                    Text(Foes41.twist(mode)).font(Theme.label(12, .semibold)).foregroundStyle(Theme.amberHot).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        ForEach(Foes41.roster(mode), id: \.self) { f in FoeChip(foe: f) }
                    }
                    HStack(spacing: 14) {
                        Label(T("Tilt or drag to aim", "مِل الجهاز أو اسحب حتى تصوّب"), systemImage: "iphone.radiowaves.left.and.right")
                        Label(T("Hold FIRE", "اضغط مطوّل على إطلاق"), systemImage: "hand.tap.fill")
                        Label(T("Double-tap: centre", "ضغطتين: توسيط"), systemImage: "scope")
                    }
                    .font(Theme.label(11, .semibold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
                    HStack(spacing: 10) {
                        GlassButton(title: T("Back", "رجوع"), tint: Theme.steel, height: 44) { app.go(.modes) }.frame(width: 140)
                        AmberButton(title: T("LAUNCH", "انطلق"), height: 44, minWidth: 200) { begin() }
                            .accessibilityIdentifier("galaxy.launch")
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: 560, alignment: .leading)
            }
            .padding(.horizontal, 40)
        }
    }

    private func begin() {
        Haptics.shared.ui()
        phase = .countdown
        count = 3
        for i in 1...3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.65) {
                guard phase == .countdown else { return }
                if i < 3 { count = 3 - i; Haptics.shared.tick() } else {
                    phase = .playing
                    scene.start()
                    if store.profile.settings.musicInMatch { SFX.shared.inMatch = true; SFX.shared.playMusic(Foes41.music(mode)) }
                    Haptics.shared.reward()
                }
            }
        }
    }

    // MARK: HUD

    private func hud(_ size: CGSize) -> some View {
        let h = scene.hud
        return ZStack {
            // crosshair where the shot goes (watches only the aim)
            GalaxyCrosshair(aim: scene.aimBox, size: size)
            VStack(spacing: 6) {
                HStack(alignment: .top, spacing: 10) {
                    Button { pause() } label: {
                        Image(systemName: "pause.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.text)
                            .frame(width: 40, height: 36).background(Plate(cut: 7).fill(Color.black.opacity(0.5)))
                    }
                    .accessibilityIdentifier("galaxy.pause")
                    VStack(alignment: .leading, spacing: 3) {
                        Text(mode.title).font(Theme.label(12, .heavy)).foregroundStyle(Color(hex: Foes41.mood(mode))).lineLimit(1)
                        HealthBar(health: h.health, danger: Theme.danger).frame(width: 180, height: 14)
                    }
                    Spacer()
                    VStack(spacing: 2) {
                        Text(h.score.grouped).font(Theme.number(24)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
                        Text(objective(h)).font(Theme.label(11, .heavy)).foregroundStyle(Theme.amberHot).lineLimit(1).fixedSize()
                    }
                    Spacer()
                    if let b = h.bossHP {
                        VStack(alignment: .trailing, spacing: 3) {
                            Text(mode == .station ? T("STATION · PHASE \(h.phase)/3", "المحطة · المرحلة \(h.phase)/٣") : T("RAIDER", "المغير"))
                                .font(Theme.label(10, .heavy)).foregroundStyle(Theme.danger).lineLimit(1).fixedSize()
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.15))
                                Capsule().fill(Theme.danger).frame(width: max(3, 150 * CGFloat(b)))
                            }
                            .frame(width: 150, height: 8)
                            .environment(\.layoutDirection, .leftToRight)
                        }
                    }
                }
                Spacer()
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(scene.tiltOn ? T("TILT AIM ON · drag also works", "التصويب بالميلان شغّال · السحب هم يشتغل") : T("DRAG TO AIM", "اسحب حتى تصوّب"))
                            .font(Theme.label(10, .heavy)).foregroundStyle(Theme.dim)
                        heatBar(h)
                    }
                    Spacer()
                    FireButton(title: T("FIRE", "إطلاق"), enabled: phase == .playing) { down in scene.setFire(down) }
                        .frame(width: 104, height: 104)
                        .accessibilityIdentifier("galaxy.fire")
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 12)
        }
    }

    private func heatBar(_ h: GalaxyScene41.HUD) -> some View {
        HStack(spacing: 6) {
            Image(systemName: h.overheated ? "flame.fill" : "thermometer.medium").font(.system(size: 12, weight: .bold))
                .foregroundStyle(h.overheated ? Theme.danger : Theme.amberHot)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule().fill(h.overheated ? Theme.danger : Theme.amberHot).frame(width: max(2, 140 * CGFloat(h.heat)))
            }
            .frame(width: 140, height: 6)
            .environment(\.layoutDirection, .leftToRight)
            if h.overheated { Text(T("COOLING", "يبرد")).font(Theme.label(10, .heavy)).foregroundStyle(Theme.danger) }
        }
    }

    private func objective(_ h: GalaxyScene41.HUD) -> String {
        switch mode {
        case .trial: return T("GATES \(h.gates)/\(GalaxyLogic41.gateCount) · MISSED \(h.missed)", "البوابات \(h.gates)/\(GalaxyLogic41.gateCount) · فايتة \(h.missed)")
        case .tunnel: return T("\(h.distance.grouped) m", "\(h.distance.grouped) م")
        default:
            if let t = h.timeLeft { return String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }
            return String(format: "%d:%02d", Int(h.elapsed) / 60, Int(h.elapsed) % 60)
        }
    }

    // MARK: pause

    private func pause() {
        guard phase == .playing else { return }
        scene.setPaused(true)
        phase = .paused
    }

    private var pauseSheet: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            GlassPanel(tint: Theme.teal) {
                VStack(spacing: 10) {
                    Text(T("PAUSED", "متوقف")).font(Theme.title(28)).foregroundStyle(Theme.text)
                    Toggle(T("Tilt to aim (gyro)", "التصويب بالميلان"), isOn: Binding(get: { store.profile.x41.tiltAim }, set: { v in store.update { $0.x41.tiltAim = v }; scene.tiltOn = v }))
                    Toggle(T("Invert tilt up / down", "اعكس الميلان فوق / جوه"), isOn: Binding(get: { store.profile.x41.tiltInvert }, set: { v in store.update { $0.x41.tiltInvert = v }; scene.tiltInvert = v }))
                    HStack {
                        Text(T("Tilt sensitivity", "حساسية الميلان")).font(Theme.label(13))
                        Slider(value: Binding(get: { store.profile.x41.tiltSens }, set: { v in store.update { $0.x41.tiltSens = v }; scene.tiltSens = Float(v) }), in: 0.4...2.5)
                    }
                    HStack(spacing: 10) {
                        GlassButton(title: T("Quit", "اطلع"), tint: Theme.danger, height: 44) { scene.logic.leave(); finish() }.frame(width: 150)
                        AmberButton(title: T("RESUME", "كمّل"), height: 44, minWidth: 180) { phase = .playing; scene.setPaused(false) }
                    }
                }
                .font(Theme.label(13)).foregroundStyle(Theme.text).tint(Theme.teal)
                .frame(width: 380)
            }
        }
    }

    // MARK: finish (same progress as a Camera Play match: XP, Sparks, history, missions, season, mastery)

    private func finish() {
        guard phase != .over else { return }
        phase = .over
        scene.setFire(false)
        let r = scene.logic.result()
        app.lastSparksBefore = store.profile.sparks
        let rec = store.record(r)
        store.after40(r, weapon: scene.weapon.id, wallSeconds: Date().timeIntervalSince(opened))
        app.lastResult = r
        app.lastPlace = rec.place
        app.lastNewBest = rec.newBest
        app.lastLP = store.afterMatch(r)
        DispatchQueue.main.async { scene.stop() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { app.go(r.ranked || r.score > 0 ? .results : .modes) }
    }
}

struct GalaxyCrosshair: View {
    @ObservedObject var aim: AimBox41
    let size: CGSize
    var body: some View {
        Crosshair40(kind: "plus.viewfinder", color: Color(hex: 0x6FD3FF), size: 46)
            .position(x: size.width / 2 + CGFloat(aim.v.x) * size.width * 0.38, y: size.height / 2 - CGFloat(aim.v.y) * size.height * 0.38)
            .allowsHitTesting(false)
    }
}

/// A small chip for one enemy type (intro cards).
struct FoeChip: View {
    let foe: Foe41
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: foe.symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(foe.color)
            Text(foe.title).font(Theme.label(10, .bold)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 7).padding(.vertical, 4)
        .background(Capsule().fill(Color.black.opacity(0.5)))
        .overlay(Capsule().stroke(foe.color.opacity(0.6), lineWidth: 1))
    }
}
