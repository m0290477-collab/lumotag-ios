import Combine
import CoreMotion
import RealityKit
import SwiftUI
import UIKit

// MARK: - Galaxy Play scene (build 43)
//
// The ship rides a curving lane through the galaxy by itself; the player aims by dragging (optional motion aim), holds
// FIRE, switches weapons, raises the energy shield and fires the Gravity Pulse (pulls enemies together, then
// destroys them). First-person cockpit by default (the owner chose the cockpit view), third-person chase view as an
// option. RealityKit non-AR view, no camera permission. Rules in GalaxyLogic43.

final class AimBox43: ObservableObject {
    @Published var v = SIMD2<Float>(0, 0)
}

final class GalaxyScene43: NSObject, ObservableObject {
    struct HUD: Equatable {
        var score = 0
        var hull: Double = 1
        var shield: Double = 1
        var shieldOn = false
        var shieldCool: Double = 0
        var pulse: Double = 0
        var heat: Double = 0
        var overheated = false
        var wave = 1
        var timeLeft: Double?
        var elapsed: Double = 0
        var progress: Double = 0
        var bossHP: Double?
        var phase = 1
        var relay: Int?
        var weapon: ShipWeapon43 = .plasma
        var kills = 0
        var hitFlash = 0
        var pulseFlash = 0
        var indicators: [Double] = []
        var lancerLock = false
        var caption: String?
    }
    @Published private(set) var hud = HUD()
    let aimBox = AimBox43()
    var aim = SIMD2<Float>(0, 0) { didSet { if simd_length(aim - aimBox.v) > 0.002 { aimBox.v = aim } } }
    @Published private(set) var over = false
    @Published var cockpit = true { didSet { applyView() } }

    let logic: GalaxyLogic43
    var cfg: GalaxyConfig43 { logic.cfg }
    var motionOn = false
    var invertY = false
    var sens: Float = 1
    var aimAssist = true
    var onHit: ((Bool) -> Void)?

    private var view: ARView?
    private var sub: Cancellable?
    private let world = AnchorEntity(world: .zero)
    private lazy var fx = FX37(world: world)
    private let cam = PerspectiveCamera()
    private var ship = Entity()
    private var cockpitEntity: Entity?
    private var shieldBubble: ModelEntity?
    private var boss: Entity?
    private var relay: Entity?
    private var pulseOrb: ModelEntity?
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
    private var rockAt: Float = 20
    private var bossFire: Double = 3
    private var escortClock: Double = 6
    private var rng = StoreRotation.Seeded(s: 1)
    private var aspect: Float = 2.16
    private var weaponIndex = 0
    private(set) var weapons: [ShipWeapon43] = [.plasma]
    private var pulseLeft: Double = 0
    private var pulseAt = SIMD3<Float>(0, 0, 0)
    private var pulseDamage = 0
    private var lancerLock: (from: Int, at: SIMD3<Float>, left: Double)?
    private var formationCount = 0
    private var formationAlive: [Int: Int] = [:]
    private var protos: [Foe43: Entity] = [:]
    static let vfov: Float = 62

    private enum Kind: Equatable { case rock, foe(Foe43), orb, missile }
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
        var shieldLeft = 0
        var formation = -1
        var life: Double = 6
        var toRelay = false
    }
    private var objs: [Obj] = []
    private var stars: [ModelEntity] = []
    private var sky: ModelEntity?
    private var trails: [ModelEntity] = []
    private let post = Realism42.PostFX()
    private var nextID = 1

    init(config: GalaxyConfig43) {
        logic = GalaxyLogic43(config)
        super.init()
        weapons = ShipWeapon43.allCases.filter { (config.weapons[$0] ?? 0) > 0 }
        if weapons.isEmpty { weapons = [.plasma] }
        rng = StoreRotation.Seeded(s: UInt64(Date().timeIntervalSince1970 * 1000))
    }

    var weapon: ShipWeapon43 { weapons[max(0, min(weapons.count - 1, weaponIndex))] }
    private func r01() -> Float { Float(rng.next()) }
    private func rr(_ a: Float, _ b: Float) -> Float { a + (b - a) * r01() }

    // MARK: lane

    static func center(_ s: Float) -> SIMD3<Float> { GalaxyLane43.center(s) }
    static func frame(_ s: Float) -> (t: SIMD3<Float>, r: SIMD3<Float>, u: SIMD3<Float>) { GalaxyLane43.frame(s) }
    static func point(_ s: Float, _ side: SIMD2<Float>) -> SIMD3<Float> { GalaxyLane43.point(s, side) }

    // MARK: view

    func makeView() -> ARView {
        if let v = view { return v }
        let v = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        let skyName = cfg.world.sky
        if let sk = Realism42.skySphere(skyName) {
            sky = sk
            world.addChild(sk)
        }
        v.environment.background = .color(.black)
        v.backgroundColor = .black
        Realism42.applyEnvironment(skyName, to: v, exponent: 0.85)
        if Quality.shared.tier != .saver && !SnapshotEnv.active { post.strength = Quality.shared.tier == .high ? 0.8 : 0.55; post.install(on: v) }
        v.renderOptions.insert(.disableMotionBlur)
        v.renderOptions.insert(.disableDepthOfField)
        v.renderOptions.insert(.disableGroundingShadows)
        cam.camera.fieldOfViewInDegrees = Self.vfov
        cam.camera.near = 0.03
        cam.camera.far = 230
        world.addChild(cam)
        let key = DirectionalLight()
        key.light.intensity = 3_200
        key.look(at: .zero, from: [0.6, 1, 0.8], relativeTo: nil)
        cam.addChild(key)
        let rim = DirectionalLight()
        rim.light.intensity = 1_100
        rim.light.color = Realism42.ui(cfg.world.tint)
        rim.look(at: .zero, from: [-1, 0.3, -1], relativeTo: nil)
        cam.addChild(rim)
        let glow = cfg.glowColor ?? cfg.ship.glowHex
        if let real = Realism43.ship(cfg.ship, hull: cfg.hullColor, glow: glow) {
            ship = real
            ship.scale = [0.7, 0.7, 0.7]
            for x: Float in [-0.15, 0.15] {
                let t = ModelEntity(mesh: .generateBox(size: [0.08, 0.08, 0.9], cornerRadius: 0.04), materials: [Realism42.emissive(glow, 6.0)])
                t.position = [x, 0, 1.12]
                ship.addChild(t)
                trails.append(t)
            }
        } else {
            ship = Models41.ship(beam: [0.4, 0.8, 1])
            ship.scale = [0.55, 0.55, 0.55]
        }
        cam.addChild(ship)
        if let c = Realism43.cockpit(glow: glow) {
            // b43 owner fix ("Galaxy is a jumble"): the dashboard's top edge sat exactly at eye height and filled the lower
            // half of the screen. Lower it so the dash is a slim band at the bottom (~15 deg below the view centre) and
            // widen the frame so the canopy rails sit at the screen edges; the view ahead stays open.
            let b = c.visualBounds(relativeTo: c)
            let unit = max(0.2, (b.max.y - b.min.y) / 1.47)
            let holder = Entity()
            holder.addChild(c)
            c.scale = [1.3, 1, 1]
            c.position = [0, -0.11 * unit, 0]
            cockpitEntity = holder
            cam.addChild(holder)
        }
        let bubble = ModelEntity(mesh: .generateSphere(radius: 1.0), materials: [Self.bubbleMaterial(0x6FB8FF, 0.22)])
        bubble.isEnabled = false
        shieldBubble = bubble
        cam.addChild(bubble)
        v.scene.addAnchor(world)
        fx.beamScale = 1.6
        fx.prewarm()
        let starMesh = MeshResource.generateBox(size: [0.035, 0.035, Quality.shared.tier == .saver ? 0.4 : 1.4])
        let count = Quality.shared.tier == .saver ? 40 : 80
        for i in 0..<count {
            let e = ModelEntity(mesh: starMesh, materials: [Models41.glow(i % 5 == 0 ? 0x9FE8FF : 0xFFFFFF)])
            world.addChild(e)
            stars.append(e)
            placeStar(e, ahead: Float(i) * 2.5)
        }
        for f in Foe43.allCases { if let p = Realism43.foe(f) { protos[f] = p.0 } }
        if let b = cfg.boss, let e = Realism43.boss(b) {
            e.scale = SIMD3<Float>(repeating: b.scale)
            world.addChild(e)
            boss = e
        }
        if case .protect(_)? = cfg.mission?.goal, let st = Realism42.station() {
            st.scale = [0.22, 0.22, 0.22]
            world.addChild(st)
            relay = st
        }
        sub = v.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in self?.update(e.deltaTime) }
        view = v
        applyView()
        place()
        return v
    }

    static func bubbleMaterial(_ hex: UInt32, _ a: Float) -> RealityKit.Material {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: Realism42.ui(hex))
        m.emissiveColor = .init(color: Realism42.ui(hex))
        m.emissiveIntensity = 1.2
        m.blending = .transparent(opacity: .init(floatLiteral: a))
        return m
    }

    private func applyView() {
        cockpitEntity?.isEnabled = cockpit
        ship.isEnabled = !cockpit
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
        if motion.isDeviceMotionAvailable && motionOn {
            motion.deviceMotionUpdateInterval = 1.0 / 60
            motion.startDeviceMotionUpdates()
        }
    }
    func setPaused(_ p: Bool) { playing = !p && !logic.over; if p { firing = false } }
    func stop() {
        playing = false
        motion.stopDeviceMotionUpdates()
        sub?.cancel(); sub = nil
        fx.clear()
        if let v = view { for a in Array(v.scene.anchors) { v.scene.removeAnchor(a) } }
        objs.removeAll()
        stars.removeAll()
        protos.removeAll()
        view = nil
    }

    // MARK: controls

    func setFire(_ down: Bool) { firing = down && playing }
    func recentre() { aim = .zero }
    func drag(_ d: CGSize, in size: CGSize) {
        guard size.width > 10 else { return }
        let k = Float(cfg.ship.agility) * sens * (0.9 + 0.08 * Float((cfg.upgrades[.engine] ?? 1) - 1))
        aim.x = max(-1, min(1, aim.x + Float(d.width / (size.width * 0.32)) * k))
        aim.y = max(-1, min(1, aim.y - Float(d.height / (size.height * 0.36)) * k * (invertY ? -1 : 1)))
    }
    func setAspect(_ size: CGSize) { if size.height > 10 { aspect = Float(size.width / size.height) } }
    func switchWeapon() {
        guard weapons.count > 1 else { return }
        weaponIndex = (weaponIndex + 1) % weapons.count
        heat = 0; overheatLeft = 0
        SFX.shared.play("foley_mag_in", volume: 0.7)
        Haptics.shared.ui()
        publish()
    }
    func raiseShield() {
        guard playing, logic.raiseShield() else { return }
        SFX.shared.play("ability_on", volume: 0.9)
        Haptics.shared.reward()
        publish()
    }
    func gravityPulse() {
        guard playing, let dmg = logic.usePulse() else { return }
        let (o, d) = aimRay()
        pulseAt = o + d * 22
        pulseLeft = 1.1
        pulseDamage = dmg
        let orb = ModelEntity(mesh: .generateSphere(radius: 1), materials: [Self.bubbleMaterial(0xB77CFF, 0.35)])
        orb.position = pulseAt
        orb.scale = [0.2, 0.2, 0.2]
        world.addChild(orb)
        pulseOrb = orb
        SFX.shared.play("foley_charge", volume: 1)
        Haptics.shared.shot(heavy: true)
        hud.pulseFlash += 1
    }

    // MARK: loop

    private func update(_ dtRaw: TimeInterval) {
        let dt = min(dtRaw, 1.0 / 20)
        now += dt
        fx.update(Float(dt))
        guard playing else { place(); return }
        readMotion(Float(dt))
        logic.tick(dt)
        s += Float(logic.speed * dt)
        let want = SIMD2<Float>(aim.x * 1.5, aim.y * 0.85)
        shipOff += (want - shipOff) * min(1, Float(dt) * 6)
        place()
        spawn()
        move(Float(dt))
        weaponTick(dt)
        moveBoss(Float(dt))
        pulseTick(dt)
        lancerTick(dt)
        for e in stars where e.position.z > -s + 2 { placeStar(e, ahead: rr(120, 200)) }
        hudClock += dt
        if hudClock > 1.0 / 12 { hudClock = 0; publish() }
        if logic.over && !over { publish(); over = true; playing = false; firing = false }
    }

    private func readMotion(_ dt: Float) {
        guard motionOn, let m = motion.deviceMotion else { return }
        let landRight = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.interfaceOrientation == .landscapeRight
        let sgn: Float = landRight ? -1 : 1
        let k: Float = 1.5 * sens
        var nx = aim.x + sgn * Float(m.rotationRate.x) * dt * k
        var ny = aim.y + sgn * Float(m.rotationRate.y) * dt * k * (invertY ? -1 : 1)
        nx -= nx * dt * 0.12
        ny -= ny * dt * 0.12
        aim = SIMD2<Float>(max(-1, min(1, nx)), max(-1, min(1, ny)))
    }

    private func place() {
        let f = Self.frame(s)
        if cockpit {
            // first person: the pilot's eye moves with the ship and leans a little into the aim
            let eye = Self.center(s) + f.r * (shipOff.x * 0.55) + f.u * (0.55 + shipOff.y * 0.35)
            let target = Self.center(s + 14) + f.r * (shipOff.x * 1.6 + aim.x * 1.2) + f.u * (0.5 + shipOff.y * 0.8 + aim.y * 0.7)
            cam.look(at: target, from: eye, upVector: simd_normalize(f.u + f.r * (-aim.x * 0.12)), relativeTo: nil)
            cockpitEntity?.position = .zero
            sky?.position = eye
        } else {
            let eye = Self.center(s) + f.u * 0.9
            let target = Self.center(s + 12) + f.u * 0.6
            cam.look(at: target, from: eye, upVector: f.u, relativeTo: nil)
            sky?.position = eye
            ship.position = [shipOff.x * 0.9, -0.55 + shipOff.y * 0.55, -3.2]
            let bank = -(aim.x - shipOff.x / 1.5) * 1.2 - shipOff.x * 0.12
            ship.orientation = simd_quatf(angle: bank, axis: [0, 0, 1]) * simd_quatf(angle: shipOff.y * 0.15, axis: [1, 0, 0])
        }
        for (i, t) in trails.enumerated() {
            let k = 0.8 + 0.25 * sin(Float(now) * 31 + Float(i) * 2) + (firing ? 0.2 : 0)
            t.scale = [1, 1, k]
        }
        if let b = shieldBubble {
            b.isEnabled = logic.shieldActive
            b.position = cockpit ? [0, 0, -0.2] : ship.position
            let r: Float = cockpit ? 1.4 : 1.1
            b.scale = SIMD3<Float>(repeating: r * (1 + 0.03 * sin(Float(now) * 20)))
        }
        if let rl = relay {
            let p = Self.point(s + 20, SIMD2<Float>(0, -1.6))
            rl.position = p
            rl.orientation = simd_quatf(angle: Float(now) * 0.3, axis: [0, 1, 0])
        }
    }

    /// Where the player is (the ship in third person, the cockpit in first person).
    private var shipWorld: SIMD3<Float> { cockpit ? cam.position(relativeTo: nil) : ship.position(relativeTo: nil) }

    private func aimRay() -> (o: SIMD3<Float>, d: SIMD3<Float>) {
        let tv = tan(Self.vfov / 2 * .pi / 180)
        let th = tv * aspect
        let local = simd_normalize(SIMD3<Float>(aim.x * 0.76 * th, aim.y * 0.76 * tv, -1))
        let q = cam.orientation(relativeTo: nil)
        return (cam.position(relativeTo: nil), simd_normalize(q.act(local)))
    }

    // MARK: spawning

    private var foesAlive: Int { objs.filter { if case .foe = $0.kind { return true }; return false }.count }

    private func pickFoe() -> Foe43 {
        var list: [(Foe43, Double)]
        let w = cfg.world.rawValue
        switch cfg.mode {
        case .survival:
            let wv = logic.wave
            list = [(.raider, 4), (.swift, wv >= 2 ? 2.5 : 0.5), (.swarm, wv >= 2 ? 1.5 : 0), (.diver, wv >= 3 ? 1.5 : 0),
                    (.aegis, wv >= 4 ? 1.2 : 0), (.lancer, wv >= 5 ? 1 : 0), (.bulwark, logic.eliteWave ? 2.5 : (wv >= 6 ? 0.8 : 0))]
        case .endless:
            let t = logic.elapsed
            list = [(.raider, 3), (.swift, 2.5), (.swarm, 2), (.diver, t > 30 ? 2 : 0.5), (.aegis, t > 60 ? 1.5 : 0), (.lancer, t > 45 ? 1.2 : 0), (.bulwark, t > 90 ? 1 : 0)]
        case .boss:
            list = [(.swift, 3), (.diver, 2), (.raider, 1)]
        case .mission:
            list = [(.raider, 3), (.swift, 2), (.diver, w >= 1 ? 1.5 : 0.5), (.aegis, w >= 2 ? 1.2 : 0), (.lancer, w >= 1 ? 1 : 0), (.bulwark, w >= 3 ? 1 : 0.3)]
            if case .destroyKind(let f, _)? = cfg.mission?.goal { list.append((f, 5)) }
        }
        list = list.filter { $0.1 > 0 }
        let total = list.reduce(0) { $0 + $1.1 }
        var x = Double(r01()) * total
        for (f, wgt) in list { if x < wgt { return f }; x -= wgt }
        return list.last?.0 ?? .raider
    }

    private var spawnGap: Float {
        switch cfg.mode {
        case .endless: return max(4.5, 11 - Float(logic.elapsed) * 0.04)
        case .boss: return 26
        case .survival: return max(6, 10 - Float(logic.wave) * 0.35)
        case .mission: return 9
        }
    }

    private func spawn() {
        let ahead: Float = 85
        // rocks / crystals
        var rockShare = cfg.world.rockShare
        if case .asteroids(_)? = cfg.mission?.goal { rockShare = 0.85 }
        if cfg.mode == .boss { rockShare = 0.1 }
        while rockAt < s + ahead {
            if r01() < Float(rockShare) {
                let seed = Int(r01() * 1_000)
                let made = (cfg.world.crystals && r01() < 0.4 ? Realism42.crystal(seed).map { ($0, Float(0.9)) } : nil) ?? Realism42.asteroid(seed: seed) ?? Models41.asteroid(seed: seed)
                addObj(made.0, .rock, trackS: rockAt, side: SIMD2<Float>(rr(-2.6, 2.6), rr(-1.4, 1.4)), radius: made.1 * 0.9, hp: 60)
            }
            rockAt += 7 * rr(0.7, 1.3)
        }
        let cap = cfg.mode == .endless ? 16 : 12
        var survivalRoom = Int.max
        if cfg.mode == .survival { survivalRoom = max(0, logic.waveLeft - foesAlive) }
        while spawnAt < s + ahead {
            defer { spawnAt += spawnGap * rr(0.7, 1.3) }
            guard foesAlive < cap, survivalRoom > 0 else { continue }
            var f = pickFoe()
            if case .formations(_)? = cfg.mission?.goal, r01() < 0.45 { f = .swarm }
            if f == .swarm {
                formationCount += 1
                let id = formationCount
                let base = SIMD2<Float>(rr(-1.6, 1.6), rr(-0.8, 0.8))
                let slots: [SIMD2<Float>] = [[0, 0], [-0.9, 0.35], [0.9, 0.35], [-1.8, 0.7], [1.8, 0.7]]
                for (k, sl) in slots.enumerated() {
                    spawnFoe(.swarm, at: spawnAt + Float(k) * 1.2, side: base + sl * 0.7, formation: id)
                }
                formationAlive[id] = slots.count
                survivalRoom -= slots.count
            } else {
                spawnFoe(f, at: spawnAt, side: SIMD2<Float>(rr(-2.2, 2.2), rr(-1.2, 1.2)), formation: -1)
                survivalRoom -= 1
            }
        }
    }

    private func spawnFoe(_ f: Foe43, at trackS: Float, side: SIMD2<Float>, formation: Int) {
        guard let proto = protos[f] else { return }
        let e = proto.clone(recursive: true)
        e.scale = SIMD3<Float>(repeating: f.scale)
        let hp = logic.hp(f)
        addObj(e, .foe(f), trackS: trackS, side: side, radius: max(0.5, 0.32 * f.scale), hp: hp, formation: formation)
        if f == .aegis, let i = objs.indices.last { objs[i].shieldLeft = Foe43.aegisShield }
        if f == .diver, let i = objs.indices.last, relay != nil, r01() < 0.5 { objs[i].toRelay = true }
    }

    private func addObj(_ e: Entity, _ k: Kind, trackS: Float, side: SIMD2<Float>, radius: Float, hp: Int, formation: Int = -1) {
        let p = Self.point(trackS, side)
        e.position = p
        let f = Self.frame(trackS)
        e.look(at: p + f.t, from: p, upVector: f.u, relativeTo: nil)
        world.addChild(e)
        var o = Obj(id: nextID, entity: e, kind: k, pos: p, radius: radius, hp: hp, side: side, trackS: trackS,
                    fireIn: Double(rr(1.5, 3.5)), phase: rr(0, 6.28))
        o.formation = formation
        objs.append(o)
        nextID += 1
    }

    // MARK: movement, enemy fire, collisions

    private func move(_ dt: Float) {
        let sp = shipWorld
        let camS = s
        let diff = cfg.world.difficulty
        var gone: [Int] = []
        var newOrbs: [(SIMD3<Float>, SIMD3<Float>, Bool)] = []
        var splashes: [(SIMD3<Float>, Int)] = []
        let relayPos = relay?.position(relativeTo: nil)
        for i in objs.indices {
            var o = objs[i]
            switch o.kind {
            case .foe(let f):
                o.phase += dt
                switch f {
                case .diver:
                    if o.trackS - camS < 50 {
                        let target = (o.toRelay ? relayPos : nil) ?? sp
                        o.pos += simd_normalize(target - o.pos) * dt * 10
                    } else { o.pos = Self.point(o.trackS, o.side) }
                case .swift:
                    o.side.x += sin(o.phase * 3.0) * dt * 2.4
                    o.side.y += cos(o.phase * 2.2) * dt * 0.8
                    o.pos = Self.point(o.trackS, o.side)
                case .lancer, .bulwark:
                    o.trackS = max(o.trackS, camS + (f == .lancer ? 38 : 24))   // keep their distance
                    o.side.y += sin(o.phase * 0.8) * dt * 0.2
                    o.pos = Self.point(o.trackS, o.side)
                default:
                    o.side.y += sin(o.phase * 1.4) * dt * 0.4
                    o.side.x += cos(o.phase * 0.9) * dt * 0.25
                    o.pos = Self.point(o.trackS, o.side)
                }
                if let every = f.fireEvery {
                    o.fireIn -= Double(dt)
                    let d = o.trackS - camS
                    if o.fireIn <= 0 && d > 10 && d < 70 {
                        o.fireIn = every / diff * Double(rr(0.8, 1.2))
                        if f == .lancer {
                            if lancerLock == nil { lancerLock = (o.id, sp, 0.9); SFX.shared.play("foley_charge", volume: 0.6) }
                        } else {
                            let toRelay = relayPos != nil && r01() < 0.35
                            let tgt = toRelay ? relayPos! : sp
                            let n = f == .raider ? 3 : 1
                            for k in 0..<n {
                                let spread = SIMD3<Float>(Float(k - n / 2) * 0.6, 0, 0)
                                newOrbs.append((o.pos, simd_normalize(tgt + spread - o.pos) * (f == .bulwark ? 13 : 17), toRelay))
                            }
                        }
                    }
                }
                o.entity.position = o.pos
                if f == .aegis, let sh = o.entity.findEntity(named: "shield") { sh.isEnabled = o.shieldLeft > 0 }
            case .orb, .missile:
                o.pos += o.vel * dt
                o.entity.position = o.pos
                o.life -= Double(dt)
                if o.kind == .orb {
                    if o.toRelay, let rp = relayPos, simd_length(o.pos - rp) < 1.2 {
                        logic.relayDamage(6); gone.append(o.id)
                    } else if simd_length(o.pos - sp) < (cockpit ? 0.9 : 0.55) {
                        hurt(Int(7 * diff)); gone.append(o.id)
                    }
                } else {
                    // player missile: explode on contact
                    let mp = o.pos
                    if objs.contains(where: { ob in Self.isTarget(ob.kind) && simd_length(ob.pos - mp) < ob.radius + 0.4 }) { o.life = 0 }
                    if o.life <= 0 { splashes.append((o.pos, o.hp)); gone.append(o.id); objs[i] = o; continue }
                }
                if o.life <= 0 { gone.append(o.id) }
            case .rock:
                o.entity.orientation = simd_quatf(angle: o.phase * 0.2 + Float(now) * 0.15, axis: [0.3, 1, 0.2]) * simd_quatf(angle: 0, axis: [0, 1, 0])
            }
            if !o.passed && o.kind != .orb && o.kind != .missile {
                let local = cam.convert(position: o.pos, from: nil)
                let planeZ: Float = cockpit ? -0.6 : -3.2
                if local.z > planeZ {
                    o.passed = true
                    let me = cockpit ? SIMD2<Float>(0, 0) : SIMD2<Float>(ship.position.x, ship.position.y)
                    let lateral = simd_length(SIMD2<Float>(local.x, local.y) - me)
                    switch o.kind {
                    case .rock:
                        if lateral < o.radius + 0.35 { hurt(Int(14 * diff)); boom(o.pos, big: false); gone.append(o.id) }
                    case .foe(let f):
                        if lateral < o.radius + 0.35 { hurt(f == .diver ? Int(22 * diff) : Int(10 * diff)); boom(o.pos, big: false); gone.append(o.id) }
                    default: break
                    }
                }
            }
            if o.trackS < camS - 6 && o.kind != .orb && o.kind != .missile { gone.append(o.id) }
            objs[i] = o
        }
        for (p, v, toRelay) in newOrbs where objs.filter({ $0.kind == .orb }).count < 14 {
            let e = ModelEntity(mesh: Models41.ball(0.12), materials: [Models41.glow(0xFF7A2B)])
            e.position = p
            world.addChild(e)
            var o = Obj(id: nextID, entity: e, kind: .orb, pos: p, radius: 0.25, hp: 1, side: .zero, trackS: camS, fireIn: 5, phase: 0)
            o.vel = v
            o.toRelay = toRelay
            objs.append(o)
            nextID += 1
            SFX.shared.play("drone_shot", volume: 0.35)
        }
        remove(gone)
        for (p, dmg) in splashes { splash(at: p, damage: dmg, radius: max(2, weaponSplash)) }
    }

    private static func isTarget(_ k: Kind) -> Bool {
        switch k {
        case .rock, .foe: return true
        default: return false
        }
    }

    private func remove(_ ids: [Int]) {
        guard !ids.isEmpty else { return }
        for o in objs where ids.contains(o.id) { o.entity.removeFromParent() }
        objs.removeAll { ids.contains($0.id) }
    }

    private func hurt(_ n: Int) {
        let shielded = logic.shieldActive
        logic.damage(n)
        if shielded {
            SFX.shared.play("impact", volume: 0.6)
            fx.shield(at: shipWorld + cam.orientation(relativeTo: nil).act([0, 0, -1.2]), radius: 0.8, color: [0.45, 0.75, 1])
            return
        }
        Haptics.shared.damage()
        SFX.shared.play("tagged_hit", volume: 0.8)
        hud.hitFlash += 1
        onHit?(false)
    }

    private func boom(_ p: SIMD3<Float>, big: Bool) {
        fx.explode(at: p, big: big, color: [1, 0.6, 0.2], budget: Quality.shared.sparks)
        SFX.shared.play(big ? "explosion_big" : "explosion", volume: big ? 1 : 0.7)
    }

    // MARK: lancer beams (telegraphed)

    private func lancerTick(_ dt: Double) {
        guard var l = lancerLock else { return }
        l.left -= dt
        guard let o = objs.first(where: { $0.id == l.from }) else { lancerLock = nil; return }
        if Int(now * 14) % 2 == 0 { fx.beam(from: o.pos, to: l.at, color: [1, 0.15, 0.1], style: .rail) }
        if l.left <= 0 {
            // a locked lancer beam misses when the ship moved away from where it was aimed
            let moved = simd_length(shipWorld - l.at)
            fx.beam(from: o.pos, to: shipWorld, color: [1, 0.3, 0.9], style: .heavy)
            if moved < 0.9 { hurt(Int(16 * cfg.world.difficulty)) }
            lancerLock = nil
        } else {
            lancerLock = l
        }
    }

    // MARK: boss

    private func weakPos(_ name: String) -> SIMD3<Float>? {
        guard let b = boss else { return nil }
        if cfg.boss == .etemen {
            let map = ["wp0": "ring0", "wp1": "ring1", "wp2": "core"]
            guard let e = b.findEntity(named: map[name] ?? "core") else { return nil }
            if name == "wp2" { return e.position(relativeTo: nil) }
            // a ring's weak point: its turret cluster on the near side
            let c = b.position(relativeTo: nil)
            let side: Float = name == "wp0" ? 1 : -1
            return c + cam.orientation(relativeTo: nil).act([side * 6 * (cfg.boss?.scale ?? 1), 1.5, 2])
        }
        return b.findEntity(named: name)?.position(relativeTo: nil)
    }
    private var weakRadius: Float { cfg.boss == .etemen ? 2.6 : 1.4 }

    private func moveBoss(_ dt: Float) {
        guard let b = boss, let kind = cfg.boss else { return }
        let sway = SIMD2<Float>(sin(Float(now) * 0.35) * 1.4, cos(Float(now) * 0.5) * 0.8)
        let p = Self.point(s + kind.distance, sway)
        b.position = p
        let f = Self.frame(s + kind.distance)
        b.look(at: p + f.t, from: p, upVector: f.u, relativeTo: nil)
        b.isEnabled = !(logic.over && logic.victory)
        for (name, tilt, speed) in [("ring0", Float(0.35), Float(0.22)), ("ring1", Float(-0.5), Float(-0.15))] {
            if let r = b.findEntity(named: name) { r.orientation = simd_quatf(angle: Float(now) * speed, axis: simd_normalize(SIMD3<Float>(0, cos(tilt), sin(tilt)))) }
        }
        // closed weak points go dark
        if kind != .etemen {
            for w in ["wp0", "wp1", "wp2"] { b.findEntity(named: w)?.isEnabled = logic.weakOpen(w) || (w == "wp2" && logic.phase < 3) }
        }
        guard playing, !logic.over else { return }
        bossFire -= Double(dt)
        if bossFire <= 0 {
            bossFire = kind.volleyEvery(logic.phase) / cfg.world.difficulty
            let sp = shipWorld
            let n = 2 + logic.phase
            for k in 0..<n {
                let e = ModelEntity(mesh: Models41.ball(0.18), materials: [Models41.glow(0xFF3B2E)])
                e.position = p
                world.addChild(e)
                var o = Obj(id: nextID, entity: e, kind: .orb, pos: p, radius: 0.3, hp: 1, side: .zero, trackS: s, fireIn: 5, phase: 0)
                let spread = SIMD3<Float>(Float(k) - Float(n - 1) / 2, Float(k % 2) * 0.5, 0) * 1.1
                o.vel = simd_normalize(sp + spread - p) * (16 + Float(logic.phase) * 2)
                objs.append(o)
                nextID += 1
            }
            SFX.shared.play("drone_shot", volume: 0.6)
            if logic.phase == 3, lancerLock == nil, let any = objs.first(where: { $0.kind == .orb }) {
                lancerLock = (any.id, sp, 1.0)
            }
        }
        escortClock -= Double(dt)
        if escortClock <= 0 {
            escortClock = max(4, 9 - Double(logic.phase) * 1.5)
            spawnFoe(logic.phase >= 2 ? .diver : .swift, at: s + 40, side: SIMD2<Float>(rr(-2, 2), rr(-1, 1)), formation: -1)
        }
    }

    // MARK: weapons

    private var weaponLevel: Int { cfg.weapons[weapon] ?? 1 }
    private var weaponSplash: Float { weapon.splash }

    private func weaponTick(_ dt: Double) {
        if overheatLeft > 0 {
            overheatLeft -= dt
            if overheatLeft <= 0 { heat = 0 }
        } else if !firing || now - lastShot > 0.3 {
            heat = max(0, heat - dt * 0.6)
        }
        let interval = weapon.interval * cfg.ship.rate
        guard firing, overheatLeft <= 0, now - lastShot >= interval else { return }
        lastShot = now
        fireOnce()
        heat += weapon.heat
        if heat >= 1 { heat = 1; overheatLeft = 1.2; SFX.shared.play("empty", volume: 0.7); Haptics.shared.overheat() }
    }

    private var damageNow: Int { Int((Double(weapon.damage(level: weaponLevel)) * cfg.ship.power).rounded()) }

    private func fireOnce() {
        logic.fired()
        if weapon != .beam || Int(now / 0.24) != Int((now - weapon.interval) / 0.24) { SFX.shared.play(weapon.sound, volume: weapon == .beam ? 0.45 : 0.7) }
        if weapon == .missiles { Haptics.shared.shot(heavy: true) } else if Int(now * 10) % 2 == 0 { Haptics.shared.tick() }
        let (o, d) = aimRay()
        let side: Float = Int(now * 20) % 2 == 0 ? 0.35 : -0.35
        let muzzle: SIMD3<Float> = cockpit ? SIMD3<Float>(side, -0.35, -0.6) : SIMD3<Float>(0, 0.05, -0.5)
        let from = shipWorld + cam.orientation(relativeTo: nil).act(muzzle)
        let hex = weapon.beamHex
        let color = SIMD3<Float>(Float((hex >> 16) & 255) / 255, Float((hex >> 8) & 255) / 255, Float(hex & 255) / 255)
        if weapon == .missiles {
            let e = ModelEntity(mesh: Models41.ball(0.14), materials: [Models41.glow(0xFFB43C)])
            e.position = from
            world.addChild(e)
            var ob = Obj(id: nextID, entity: e, kind: .missile, pos: from, radius: 0.2, hp: damageNow, side: .zero, trackS: s, fireIn: 0, phase: 0)
            ob.vel = d * 46 + Self.frame(s).t * Float(logic.speed)
            ob.life = 1.6
            objs.append(ob)
            nextID += 1
            return
        }
        let extra: Float = aimAssist ? 0.45 : 0.2
        var best: (i: Int, t: Float)?
        for (i, ob) in objs.enumerated() {
            guard Self.isTarget(ob.kind) else { continue }
            if let h = Arena.rayHit(origin: o, dir: d, center: ob.pos, radius: ob.radius + extra, maxDist: 120), h.t < (best?.t ?? .infinity) { best = (i, h.t) }
        }
        var weakHit: (String, Float)?
        if cfg.boss != nil {
            for w in ["wp0", "wp1", "wp2"] where logic.weakOpen(w) {
                if let c = weakPos(w), let h = Arena.rayHit(origin: o, dir: d, center: c, radius: weakRadius + extra, maxDist: 140), h.t < (weakHit?.1 ?? .infinity) { weakHit = (w, h.t) }
            }
        }
        let style: BeamStyle = weapon == .beam ? .heavy : .pulse
        if let wh = weakHit, wh.1 < (best?.t ?? .infinity) {
            let w = wh.0
            let p = o + d * wh.1
            fx.beam(from: from, to: p, color: color, style: style)
            fx.sparks(at: p, count: Quality.shared.sparks / 3, color: [1, 0.5, 0.3])
            bossEvent(logic.hitWeak(w, damageNow), at: p)
        } else if let b = best {
            let p = o + d * b.t
            fx.beam(from: from, to: p, color: color, style: style)
            damageObj(b.i, damageNow, at: p, pulse: false)
        } else {
            fx.beam(from: from, to: o + d * 70, color: color, style: style)
        }
    }

    private func bossEvent(_ e: GalaxyLogic43.BossEvent?, at p: SIMD3<Float>) {
        switch e {
        case .broken?:
            boom(p, big: true); Haptics.shared.kill(); onHit?(true)
            hud.caption = T("Weak point destroyed!", "انكسرت نقطة ضعف!")
        case .phase(let n)?:
            boom(p, big: true); Haptics.shared.reward(); onHit?(true)
            hud.caption = T("PHASE \(n)", "المرحلة \(n)")
            SFX.shared.play("explosion_big", volume: 1)
        case .defeated?:
            for _ in 0..<3 { boom(p + SIMD3<Float>(rr(-3, 3), rr(-2, 2), rr(-2, 2)), big: true) }
            Haptics.shared.reward()
            hud.caption = T("BOSS DOWN", "طاح الزعيم")
        default: break
        }
    }

    /// Damage to one enemy / rock (index into objs). Returns true when it died.
    @discardableResult
    private func damageObj(_ i: Int, _ dmg: Int, at p: SIMD3<Float>, pulse: Bool) -> Bool {
        guard objs.indices.contains(i) else { return false }
        var ob = objs[i]
        if ob.shieldLeft > 0 {
            if pulse { ob.shieldLeft = 0 } else {
                ob.shieldLeft -= 1
                fx.shield(at: ob.pos, radius: ob.radius * 1.2, color: [0.45, 0.75, 1])
                SFX.shared.play("impact", volume: 0.5)
                logic.hit(nil, killed: false)
                objs[i] = ob
                return false
            }
        }
        ob.hp -= dmg
        if ob.hp <= 0 {
            var foe: Foe43?
            if case .foe(let f) = ob.kind { foe = f }
            logic.hit(foe, killed: true, rock: ob.kind == .rock)
            if ob.formation >= 0, var left = formationAlive[ob.formation] {
                left -= 1
                formationAlive[ob.formation] = left
                if left == 0 { logic.formationCleared(); hud.caption = T("Formation down +500", "انكسر التشكيل +٥٠٠") }
            }
            boom(p, big: foe == .bulwark)
            Haptics.shared.kill()
            onHit?(true)
            ob.entity.removeFromParent()
            objs.remove(at: i)
            return true
        }
        logic.hit(nil, killed: false)
        fx.sparks(at: p, count: Quality.shared.sparks / 4, color: [1, 0.7, 0.3])
        objs[i] = ob
        return false
    }

    private func splash(at p: SIMD3<Float>, damage: Int, radius: Float) {
        boom(p, big: false)
        var killedIDs: [Int] = []
        for ob in objs where simd_length(ob.pos - p) < radius + ob.radius {
            switch ob.kind {
            case .rock, .foe: killedIDs.append(ob.id)
            default: break
            }
        }
        for id in killedIDs {
            if let i = objs.firstIndex(where: { $0.id == id }) {
                let d = simd_length(objs[i].pos - p)
                damageObj(i, d < 0.8 ? damage : damage * 6 / 10, at: objs[i].pos, pulse: false)
            }
        }
        if cfg.boss != nil {
            for w in ["wp0", "wp1", "wp2"] where logic.weakOpen(w) {
                if let c = weakPos(w), simd_length(c - p) < radius + weakRadius { bossEvent(logic.hitWeak(w, damage), at: c) }
            }
        }
    }

    // MARK: Gravity Pulse

    private func pulseTick(_ dt: Double) {
        guard pulseLeft > 0 else { return }
        pulseLeft -= dt
        let r = logic.pulseRadius
        // pull everything in range toward the centre
        for i in objs.indices {
            if case .foe = objs[i].kind, simd_length(objs[i].pos - pulseAt) < r {
                objs[i].pos += (pulseAt - objs[i].pos) * min(1, Float(dt) * 3.2)
                objs[i].entity.position = objs[i].pos
                objs[i].trackS = max(objs[i].trackS, s + 8)
            }
        }
        if let orb = pulseOrb {
            let k = Float(1.1 - max(0, pulseLeft)) / 1.1
            orb.scale = SIMD3<Float>(repeating: 0.4 + k * 3.2)
        }
        if pulseLeft <= 0 {
            var n = 0
            let ids = objs.filter { ob in
                if case .foe = ob.kind { return simd_length(ob.pos - pulseAt) < r + 1 }
                return false
            }.map { $0.id }
            for id in ids {
                if let i = objs.firstIndex(where: { $0.id == id }), damageObj(i, pulseDamage, at: objs[i].pos, pulse: true) { n += 1 }
            }
            if cfg.boss != nil {
                for w in ["wp0", "wp1", "wp2"] where logic.weakOpen(w) {
                    if let c = weakPos(w), simd_length(c - pulseAt) < r + 8 { bossEvent(logic.hitWeak(w, pulseDamage * 4 / 10), at: c) }
                }
            }
            logic.pulseKills(n)
            fx.explode(at: pulseAt, big: true, color: [0.7, 0.45, 1], budget: Quality.shared.sparks * 2)
            SFX.shared.play("explosion_big", volume: 1)
            Haptics.shared.kill()
            pulseOrb?.removeFromParent()
            pulseOrb = nil
            if n >= 2 { hud.caption = T("GRAVITY PULSE x\(n)", "نبضة الجاذبية x\(n)") }
        }
    }

    // MARK: HUD

    private func publish() {
        var h = hud
        h.score = logic.score
        h.hull = logic.healthFraction
        h.shield = logic.shieldMax > 0 ? logic.shield / logic.shieldMax : 0
        h.shieldOn = logic.shieldActive
        h.shieldCool = logic.shieldCooldown / GalaxyLogic43.shieldCooldownTime
        h.pulse = logic.pulse / GalaxyLogic43.pulseCost
        h.heat = heat
        h.overheated = overheatLeft > 0
        h.wave = logic.wave
        h.timeLeft = logic.timeLeft
        h.elapsed = logic.elapsed
        h.progress = logic.progress
        h.bossHP = cfg.boss != nil ? logic.bossFraction : nil
        h.phase = logic.phase
        h.relay = relay != nil ? logic.relayHP : nil
        h.weapon = weapon
        h.kills = logic.kills
        h.lancerLock = lancerLock != nil
        // off-screen enemy indicators (angle on the screen edge, radians)
        var ind: [Double] = []
        let tv = tan(Self.vfov / 2 * .pi / 180)
        for o in objs {
            guard case .foe = o.kind else { continue }
            let l = cam.convert(position: o.pos, from: nil)
            let inFront = l.z < -0.5
            let onScreen = inFront && abs(l.x / -l.z) < tv * aspect && abs(l.y / -l.z) < tv
            if !onScreen && simd_length(l) < 60 { ind.append(Double(atan2(l.y, l.x))) }
            if ind.count >= 6 { break }
        }
        h.indicators = ind
        if h != hud { hud = h }
    }
    func clearCaption() { hud.caption = nil }
}

struct Galaxy43Container: UIViewRepresentable {
    let scene: GalaxyScene43
    func makeUIView(context: Context) -> ARView { scene.makeView() }
    func updateUIView(_ uiView: ARView, context: Context) {}
}
