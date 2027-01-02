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
        /// b44: screen angle (radians, 0 = right, pi/2 = up) the last hit came from, and a counter that changes per hit
        var hitDir: Double = 0
        var hitSerial = 0
        var shieldBlocks = 0
        var bossWarn = false
        var incoming: [Double] = []
        var shieldLeft: Double = 0
        var powerUp: String?
        var powerLeft: Double = 0
        var powerSymbol = ""
        var dashCool: Double = 0
    }
    @Published private(set) var hud = HUD()
    let aimBox = AimBox43()
    var aim = SIMD2<Float>(0, 0)
    @Published private(set) var over = false
    @Published var cockpit = false { didSet { applyView() } }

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

    private enum Kind: Equatable { case rock, foe(Foe43), orb, missile, pickup(Int) }   // b44 pickup: 0 repair, 1 shield energy, 2 spread, 3 rapid, 4 charged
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
        var maxHP = 1
        /// b44: the hostile marker (red corner brackets + small health bar) that follows an enemy
        var marker: Entity?
        var bar: ModelEntity?
        /// b44: seconds left of the warning glow before this enemy fires (0 = not charging)
        var charge: Double = 0
        var warn: ModelEntity?
    }
    private var objs: [Obj] = []
    private var sky: ModelEntity?
    private var starShell: ModelEntity?
    private var bossMarker: Entity?
    private var weakMarkers: [String: Entity] = [:]
    private var relayMarker: Entity?
    private var bossRadius: Float = 6
    private var trails: [ModelEntity] = []
    private let post = Realism42.PostFX()
    private var nextID = 1
    private var invulnUntil: Double = -10
    private var stick = SIMD2<Float>(0, 0)
    private var shipVel = SIMD2<Float>(0, 0)
    private var dashLeft: Double = 0
    private var dashDir = SIMD2<Float>(1, 0)
    private var dashReadyAt: Double = 0
    private var defeatClock: Double = 0
    /// b44 playtest counters
    private(set) var intercepted = 0
    private var killsSinceDrop = 0
    private var seenCheckpoints = 0
    /// b44 playtest counters
    private(set) var hitsTaken = 0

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

    /// b45: the near-star parallax shell (transparent RGBA panorama on a sphere inside the sky).
    static func starShell(_ name: String, radius: Float = 150) -> ModelEntity? {
        guard let u = Bundle.main.url(forResource: name, withExtension: "png"),
              let tex = try? TextureResource.load(contentsOf: u, withName: name, options: TextureResource.CreateOptions(semantic: .color, mipmapsMode: .allocateAndGenerateAll)) else { return nil }
        let seg = 48, rings = 24
        var pos: [SIMD3<Float>] = [], uv: [SIMD2<Float>] = [], idx: [UInt32] = []
        for j in 0...rings {
            let v = Float(j) / Float(rings), th = v * .pi
            for i in 0...seg {
                let uu = Float(i) / Float(seg), ph = uu * 2 * .pi
                pos.append(SIMD3<Float>(-sin(th) * sin(ph), cos(th), -sin(th) * cos(ph)) * radius)
                uv.append(SIMD2<Float>(uu, 1 - v))
            }
        }
        let w = UInt32(seg + 1)
        for j in 0..<UInt32(rings) {
            for i in 0..<UInt32(seg) {
                let a = j * w + i, b = a + w
                idx += [a, a + 1, b, a + 1, b + 1, b, a, b, a + 1, a + 1, b, b + 1]
            }
        }
        var d = MeshDescriptor(name: "stars")
        d.positions = MeshBuffers.Positions(pos)
        d.textureCoordinates = MeshBuffers.TextureCoordinates(uv)
        d.primitives = .triangles(idx)
        guard let mesh = try? MeshResource.generate(from: [d]) else { return nil }
        var m = UnlitMaterial()
        m.color = .init(tint: .white, texture: MaterialParameters.Texture(tex))
        m.blending = .transparent(opacity: .init(scale: 1, texture: MaterialParameters.Texture(tex)))
        let e = ModelEntity(mesh: mesh, materials: [m])
        e.name = "stars"
        return e
    }

    func makeView() -> ARView {
        if let v = view { return v }
        let v = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        // b44 (owner: "empty with only planets"): the visible sky is the clean planets panorama; the old nebula only
        // lights the craft (image-based light, never drawn) so enemies keep a readable shape against the dark sky.
        if let sk = Realism42.skySphere(cfg.world.sky) ?? Realism42.skySphere(cfg.world.light) {
            sky = sk
            world.addChild(sk)
        }
        // b45: a sparse near-star shell inside the sky that turns slowly with the distance flown (subtle parallax)
        if let st = Self.starShell(cfg.world.stars) {
            starShell = st
            world.addChild(st)
        }
        v.environment.background = .color(.black)
        v.backgroundColor = .black
        Realism42.applyEnvironment(cfg.world.light, to: v, exponent: 1.0)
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
            // b45 (owner: ship too small, flat): a bigger ship with its own rim light and engine glow
            ship.scale = [0.92, 0.92, 0.92]
            for x: Float in [-0.15, 0.15] {
                let t = ModelEntity(mesh: .generateBox(size: [0.08, 0.08, 0.9], cornerRadius: 0.04), materials: [Realism42.emissive(glow, 9.0)])
                t.position = [x, 0, 1.12]
                ship.addChild(t)
                trails.append(t)
            }
            let engine = PointLight()
            engine.light.intensity = 9_000
            engine.light.attenuationRadius = 2.2
            engine.light.color = Realism42.ui(glow)
            engine.position = [0, 0.1, 1.0]
            ship.addChild(engine)
            let shipRim = SpotLight()
            shipRim.light.intensity = 26_000
            shipRim.light.attenuationRadius = 6
            shipRim.light.innerAngleInDegrees = 18
            shipRim.light.outerAngleInDegrees = 34
            shipRim.light.color = Realism42.ui(cfg.world.tint)
            shipRim.look(at: [0, -0.55, -3.3], from: [0.2, 1.4, -6.2], relativeTo: nil)
            cam.addChild(shipRim)
        } else {
            ship = Models41.ship(beam: [0.4, 0.8, 1])
            ship.scale = [0.55, 0.55, 0.55]
        }
        cam.addChild(ship)
        // b44 (owner spec 1): the black cockpit struts / dashboard blocked the battlefield; they are gone. First person is
        // now a clean view, and the default is the chase view with the player ship visible.
        if false, let c = Realism43.cockpit(glow: glow) {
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
        // b44: no speed-star streaks any more (they read as tiny targets); the sky stays empty except the planets.
        for f in Foe43.allCases { if let p = Realism43.foe(f) { protos[f] = p.0 } }
        if let b = cfg.boss, let e = Realism43.boss(b) {
            e.scale = SIMD3<Float>(repeating: b.scale)
            world.addChild(e)
            boss = e
            let bb = e.visualBounds(relativeTo: e)
            bossRadius = max(3, simd_length(bb.extents) * 0.38 * b.scale)
            let m = Self.marker(0xFF2A2A, bar: false, thick: 0.05)
            world.addChild(m.0)
            bossMarker = m.0
            for w in ["wp0", "wp1", "wp2"] {
                let wm = Self.marker(0xFFC83A, bar: false, thick: 0.09)
                world.addChild(wm.0)
                weakMarkers[w] = wm.0
            }
        }
        if case .protect(_)? = cfg.mission?.goal, let st = Realism42.station() {
            st.scale = [0.22, 0.22, 0.22]
            world.addChild(st)
            relay = st
            let m = Self.marker(0x5AF0FF, bar: false, thick: 0.05)   // friendly: cyan, never red
            world.addChild(m.0)
            relayMarker = m.0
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

    // MARK: b44 target markers

    private static var markerMats: [UInt32: UnlitMaterial] = [:]
    private static func flat(_ hex: UInt32) -> UnlitMaterial {
        if let m = markerMats[hex] { return m }
        var m = UnlitMaterial(color: Models41.ui(hex))
        m.blending = .transparent(opacity: .init(floatLiteral: 0.95))
        markerMats[hex] = m
        return m
    }

    /// Corner brackets on a unit square (faces +Z, turned to the camera every frame) and, for enemies, a small health
    /// bar above it. Unlit, so it reads the same in every light.
    static func marker(_ hex: UInt32, bar: Bool, thick: Float) -> (Entity, ModelEntity?) {
        let root = Entity()
        root.name = "marker"
        let mat = flat(hex)
        let len: Float = 0.26
        let h = MeshResource.generateBox(size: [len, thick, 0.001])
        let v = MeshResource.generateBox(size: [thick, len, 0.001])
        for sx: Float in [-1, 1] {
            for sy: Float in [-1, 1] {
                let a = ModelEntity(mesh: h, materials: [mat])
                a.position = [sx * (0.5 - len / 2), sy * 0.5, 0]
                let b = ModelEntity(mesh: v, materials: [mat])
                b.position = [sx * 0.5, sy * (0.5 - len / 2), 0]
                root.addChild(a); root.addChild(b)
            }
        }
        guard bar else { return (root, nil) }
        let back = ModelEntity(mesh: .generateBox(size: [0.84, 0.085, 0.001]), materials: [flat(0x2A0C0C)])
        back.position = [0, 0.66, -0.001]
        root.addChild(back)
        let fill = ModelEntity(mesh: .generateBox(size: [0.8, 0.06, 0.001]), materials: [flat(0xFF5040)])
        fill.position = [0, 0.66, 0]
        root.addChild(fill)
        return (root, fill)
    }

    /// Keeps every marker on its target, facing the camera, never smaller than ~4 degrees of the view.
    private func updateMarkers() {
        let cp = cam.position(relativeTo: nil)
        let cq = cam.orientation(relativeTo: nil)
        let fwd = cq.act([0, 0, -1])
        func put(_ m: Entity, at p: SIMD3<Float>, radius: Float, minDeg: Float = 0.075) {
            let d = p - cp
            let dist = simd_length(d)
            let ahead = simd_dot(d, fwd)
            m.isEnabled = ahead > 1.5 && dist < 110
            guard m.isEnabled else { return }
            m.position = p - d / dist * min(radius, dist * 0.3)
            m.orientation = cq
            m.scale = SIMD3<Float>(repeating: max(radius * 2.5, dist * minDeg))
        }
        for o in objs {
            guard let m = o.marker else { continue }
            put(m, at: o.pos, radius: o.radius)
            if let b = o.bar {
                let f = Float(max(0, o.hp)) / Float(max(1, o.maxHP))
                b.scale = [max(0.02, f), 1, 1]
                b.position = [-0.4 + 0.4 * max(0.02, f), 0.66, 0]
            }
        }
        if let bm = bossMarker, let b = boss {
            if b.isEnabled { put(bm, at: b.position(relativeTo: nil), radius: bossRadius, minDeg: 0.16) } else { bm.isEnabled = false }
            for (w, m) in weakMarkers {
                if b.isEnabled, logic.weakOpen(w), let p = weakPos(w) { put(m, at: p, radius: weakRadius * 0.8, minDeg: 0.05) } else { m.isEnabled = false }
            }
        }
        if let rm = relayMarker, let r = relay { put(rm, at: r.position(relativeTo: nil), radius: 1.4, minDeg: 0.06) }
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
        weakMarkers.removeAll()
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
        Haptics.shared.shot(heavy: true)
        publish()
    }
    func gravityPulse() {
        guard playing, let dmg = logic.usePulse() else { return }
        let (o, d) = aimRay()
        pulseAt = o + d * 22
        pulseLeft = 1.1
        pulseDamage = dmg
        // b44: the pulse also wipes every enemy shot near you right away
        let me = shipWorld
        let cleared = objs.filter { $0.kind == .orb && simd_length($0.pos - me) < 30 }.map { $0.id }
        for id in cleared { if let o = objs.first(where: { $0.id == id }) { fx.sparks(at: o.pos, count: 3, color: [0.75, 0.5, 1]) } }
        remove(cleared)
        lancerLock = nil
        Haptics.shared.kill()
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
        guard playing else { place(); pushCrosshair(); updateMarkers(); return }
        readMotion(Float(dt))
        logic.tick(dt)
        s += Float(logic.speed * dt)
        moveShip(Float(dt))
        place()
        pushCrosshair()
        spawn()
        move(Float(dt))
        weaponTick(dt)
        moveBoss(Float(dt))
        pulseTick(dt)
        lancerTick(dt)
        updateMarkers()
        hudClock += dt
        if hudClock > 1.0 / 20 { hudClock = 0; publish() }
        if logic.over && !over {
            // b44: a beaten boss goes down in a chain of blasts before the victory screen
            if logic.victory, cfg.boss != nil, let b = boss {
                defeatClock += dt
                if defeatClock < 1.8 {
                    if Int(defeatClock * 10) != Int((defeatClock - dt) * 10) {
                        boom(b.position(relativeTo: nil) + SIMD3<Float>(rr(-1, 1), rr(-1, 1), rr(-1, 1)) * bossRadius * 0.6, big: true)
                    }
                    b.isEnabled = true
                    b.scale = SIMD3<Float>(repeating: (cfg.boss?.scale ?? 1) * Float(max(0.05, 1 - defeatClock / 1.8)))
                    return
                }
                b.isEnabled = false
            }
            publish(); over = true; playing = false; firing = false
        }
    }

    // MARK: b44 movement (left joystick, 360 degrees, dash)

    /// Joystick input, each axis -1...1 (x right, y up).
    func setStick(_ v: SIMD2<Float>) {
        let l = simd_length(v)
        stick = l > 1 ? v / l : v
    }
    /// A short burst in the stick direction (or sideways when the stick rests), with a moment of invulnerability.
    func dash() {
        guard playing, now >= dashReadyAt else { return }
        let d = simd_length(stick) > 0.2 ? simd_normalize(stick) : SIMD2<Float>(shipVel.x >= 0 ? 1 : -1, 0)
        dashDir = d
        dashLeft = 0.22
        dashReadyAt = now + Self.dashCooldown
        invulnUntil = max(invulnUntil, now + 0.35)
        SFX.shared.play("foley_charge", volume: 0.4)
        Haptics.shared.shot(heavy: false)
    }
    static let laneHalf = SIMD2<Float>(2.6, 1.5)
    static let shipSpeed: Float = 5.5
    static let dashCooldown: Double = 1.2
    var dashReady: Double { max(0, dashReadyAt - now) }
    /// Where the ship sits in the lane (x right, y up, metres).
    var shipOffset: SIMD2<Float> { shipOff }

    private func moveShip(_ dt: Float) {
        let want = stick * Self.shipSpeed
        shipVel += (want - shipVel) * min(1, dt * 10)
        if dashLeft > 0 { dashLeft -= Double(dt); shipVel = dashDir * 15 }
        shipOff += shipVel * dt
        // soft edges: the ship stops at the lane border and moves away at once (never stuck)
        for k in 0..<2 {
            let h = Self.laneHalf[k]
            if shipOff[k] > h { shipOff[k] = h; if shipVel[k] > 0 { shipVel[k] = 0 } }
            if shipOff[k] < -h { shipOff[k] = -h; if shipVel[k] < 0 { shipVel[k] = 0 } }
        }
    }

    private func pushCrosshair() {
        let n = crosshairNDC
        if simd_length(n - aimBox.v) > 0.003 { aimBox.v = n }
    }

    /// Test hook: runs the game loop for dt seconds (the renderer normally drives it).
    func simulate(_ dt: Double) { update(dt) }
    /// Test hook: an enemy shot `ahead` metres along the crosshair line (or right in front of the ship), flying at you.
    func testSpawnShot(ahead: Float, atShip: Bool = false) {
        let (o, d) = aimRay()
        let me = shipWorld
        let p = atShip ? me + cam.orientation(relativeTo: nil).act([0, 0, -2.5]) : o + d * ahead
        let e = Self.enemyShot(0.15)
        e.position = p
        world.addChild(e)
        var ob = Obj(id: nextID, entity: e, kind: .orb, pos: p, radius: 0.25, hp: 1, side: .zero, trackS: s, fireIn: 5, phase: 0)
        ob.vel = simd_normalize(me - p) * Self.shotSpeed
        objs.append(ob)
        nextID += 1
    }
    /// Test hook: fills the Gravity Pulse.
    func testChargePulse() { logic.addPulse(GalaxyLogic43.pulseCost) }
    /// Test hook: stops new enemies appearing (isolated checks).
    var testNoSpawns = false
    var overheated: Bool { overheatLeft > 0 }
    var objectCount: (foes: Int, shots: Int, pickups: Int) {
        var f = 0, o = 0, p = 0
        for ob in objs {
            if case .foe = ob.kind { f += 1 }
            if ob.kind == .orb { o += 1 }
            if case .pickup = ob.kind { p += 1 }
        }
        return (f, o, p)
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
            starShell?.position = eye
            starShell?.orientation = simd_quatf(angle: s * 0.0016, axis: [1, 0, 0])
        } else {
            // chase view: the camera follows the ship a little so moving feels like flying
            let eye = Self.center(s) + f.u * 0.9 + f.r * (shipOff.x * 0.25) + f.u * (shipOff.y * 0.15)
            let target = Self.center(s + 12) + f.u * 0.6 + f.r * (shipOff.x * 0.3)
            cam.look(at: target, from: eye, upVector: f.u, relativeTo: nil)
            sky?.position = eye
            starShell?.position = eye
            starShell?.orientation = simd_quatf(angle: s * 0.0016, axis: [1, 0, 0])
            ship.position = [shipOff.x * 0.75, -0.62 + shipOff.y * 0.5, -3.45]
            // bank into the turn, pitch with climbs (movement feedback)
            let bank = -shipVel.x * 0.09 - (dashLeft > 0 ? dashDir.x * 0.6 : 0)
            ship.orientation = simd_quatf(angle: bank, axis: [0, 0, 1]) * simd_quatf(angle: shipVel.y * 0.04, axis: [1, 0, 0])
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

    /// b44: the crosshair sits ahead of the ship and the drag aim moves it from there (normalised screen units -1...1).
    var crosshairNDC: SIMD2<Float> {
        let tv = tan(Self.vfov / 2 * .pi / 180)
        let th = tv * aspect
        var base = SIMD2<Float>(0, 0)
        if !cockpit {
            let L = ship.position + SIMD3<Float>(0, 0.35, -26)
            base = SIMD2<Float>(L.x / -L.z / th, L.y / -L.z / tv)
        }
        let v = base + aim * 0.7
        return SIMD2<Float>(max(-0.95, min(0.95, v.x)), max(-0.9, min(0.9, v.y)))
    }
    private func aimRay() -> (o: SIMD3<Float>, d: SIMD3<Float>) {
        let tv = tan(Self.vfov / 2 * .pi / 180)
        let th = tv * aspect
        let n = crosshairNDC
        let local = simd_normalize(SIMD3<Float>(n.x * th, n.y * tv, -1))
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
        if testNoSpawns { return }
        // b44: enemies appear closer (70 m ahead instead of 85) and there are no rocks / crystals in the lane: the only
        // things in front of you are enemies (marked) and the planets far behind them.
        let ahead: Float = 70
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
                let base = SIMD2<Float>(rr(-1.2, 1.2), rr(-0.6, 0.6))
                let slots: [SIMD2<Float>] = [[0, 0], [-0.9, 0.35], [0.9, 0.35], [-1.8, 0.7], [1.8, 0.7]]
                for (k, sl) in slots.enumerated() {
                    spawnFoe(.swarm, at: spawnAt + Float(k) * 1.2, side: base + sl * 0.7, formation: id)
                }
                formationAlive[id] = slots.count
                survivalRoom -= slots.count
            } else {
                spawnFoe(f, at: spawnAt, side: SIMD2<Float>(rr(-1.7, 1.7), rr(-0.9, 0.9)), formation: -1)
                survivalRoom -= 1
            }
        }
    }

    private func spawnFoe(_ f: Foe43, at trackS: Float, side: SIMD2<Float>, formation: Int) {
        guard let proto = protos[f] else { return }
        let e = proto.clone(recursive: true)
        // b44: enemies drawn 35 % bigger (readable at a glance); the hit sphere grows with them, the ram-damage check
        // below keeps the old size so flying past is no more dangerous than before
        e.scale = SIMD3<Float>(repeating: f.scale * Self.foeBoost)
        let hp = logic.hp(f)
        addObj(e, .foe(f), trackS: trackS, side: side, radius: max(0.6, 0.32 * f.scale * Self.foeBoost), hp: hp, formation: formation)
        if let i = objs.indices.last {
            let m = Self.marker(f == .bulwark ? 0xFF2A2A : 0xFF3B30, bar: true, thick: f == .bulwark ? 0.085 : 0.065)
            world.addChild(m.0)
            objs[i].marker = m.0
            objs[i].bar = m.1
        }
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
        o.maxHP = max(1, hp)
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
                    o.trackS = max(o.trackS, camS + (f == .lancer ? 28 : 18))   // keep their distance (b44: closer, easier to see)
                    o.side.y += sin(o.phase * 0.8) * dt * 0.2
                    o.pos = Self.point(o.trackS, o.side)
                default:
                    o.side.y += sin(o.phase * 1.4) * dt * 0.4
                    o.side.x += cos(o.phase * 0.9) * dt * 0.25
                    o.pos = Self.point(o.trackS, o.side)
                }
                if let every = f.fireEvery {
                    let d = o.trackS - camS
                    if o.charge > 0 {
                        // b44: the warning glow grows for ~0.7 s, then the shot leaves (aimed where you are NOW, with a
                        // deliberate miss radius, slow enough to steer out of the way)
                        o.charge -= Double(dt)
                        let k = Float(1 - max(0, o.charge) / Self.telegraph)
                        o.warn?.scale = SIMD3<Float>(repeating: 0.4 + 1.4 * k)
                        if o.charge <= 0 {
                            o.warn?.removeFromParent(); o.warn = nil
                            let toRelay = relayPos != nil && r01() < 0.35
                            let tgt = toRelay ? relayPos! : sp
                            let n = f == .raider ? 3 : 1
                            let err = logic.aimError
                            let miss = SIMD3<Float>(rr(-err, err), rr(-err, err) * 0.7, 0)
                            for kk in 0..<n {
                                let spread = SIMD3<Float>(Float(kk - n / 2) * 0.9, 0, 0)
                                newOrbs.append((o.pos, simd_normalize(tgt + miss + spread - o.pos) * (f == .bulwark ? Self.shotSpeedSlow : Self.shotSpeed), toRelay))
                            }
                        }
                    } else {
                        o.fireIn -= Double(dt)
                        if o.fireIn <= 0 && d > 12 && d < 50 {
                            o.fireIn = every / diff * logic.fireGapScale * Double(rr(0.85, 1.25))
                            if f == .lancer {
                                if lancerLock == nil { lancerLock = (o.id, sp, 1.1); SFX.shared.play("foley_charge", volume: 0.6) }
                            } else {
                                o.charge = Self.telegraph
                                let w = ModelEntity(mesh: Models41.ball(0.5), materials: [Models41.glow(0xFF3A3A, 0.55)])
                                w.scale = [0.4, 0.4, 0.4]
                                world.addChild(w)
                                o.warn = w
                            }
                        }
                    }
                    o.warn?.position = o.pos
                }
                o.entity.position = o.pos
                if f == .aegis, let sh = o.entity.findEntity(named: "shield") { sh.isEnabled = o.shieldLeft > 0 }
            case .orb, .missile:
                o.pos += o.vel * dt
                o.entity.position = o.pos
                o.life -= Double(dt)
                if o.kind == .orb {
                    if o.toRelay, let rp = relayPos, simd_length(o.pos - rp) < 1.2 {
                        logic.relayDamage(logic.incoming(6)); gone.append(o.id)
                    } else if simd_length(o.pos - sp) < (cockpit ? Self.hitRadiusCockpit : Self.hitRadiusChase) {
                        hurt(Int(7 * diff), from: o.pos - o.vel); gone.append(o.id)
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
            case .pickup(let kind):
                // b44: pickups drift to you by themselves (no chasing needed) and spin so they read as a gift
                o.phase += dt
                let to = sp - o.pos
                let dist = simd_length(to)
                o.pos += to / max(0.01, dist) * min(dist, dt * (6 + o.phase * 10))
                o.entity.position = o.pos
                o.entity.orientation = simd_quatf(angle: o.phase * 3, axis: [0, 1, 0])
                if dist < 1.3 {
                    switch kind {
                    case 0: logic.repair(0.25); hud.caption = T("+ REPAIR", "+ تصليح")
                    case 1: logic.energy(); hud.caption = T("+ SHIELD ENERGY", "+ طاقة الدرع")
                    default:
                        if let pu = PowerUp(rawValue: kind) { givePowerUp(pu); hud.caption = pu.title }
                    }
                    SFX.shared.play("ability_on", volume: 0.6)
                    Haptics.shared.reward()
                    gone.append(o.id)
                }
                o.life -= Double(dt)
                if o.life <= 0 { gone.append(o.id) }
                objs[i] = o
                continue
            }
            if !o.passed && o.kind != .orb && o.kind != .missile {
                let local = cam.convert(position: o.pos, from: nil)
                let planeZ: Float = cockpit ? -0.6 : -3.2
                if local.z > planeZ {
                    o.passed = true
                    let me = cockpit ? SIMD2<Float>(0, 0) : SIMD2<Float>(ship.position.x, ship.position.y)
                    let lateral = simd_length(SIMD2<Float>(local.x, local.y) - me)
                    let ram = o.radius / Self.foeBoost
                    switch o.kind {
                    case .rock:
                        if lateral < o.radius + 0.35 { hurt(Int(14 * diff), from: o.pos); boom(o.pos, big: false); gone.append(o.id) }
                    case .foe(let f):
                        if lateral < ram + 0.35 { hurt(f == .diver ? Int(22 * diff) : Int(10 * diff), from: o.pos); boom(o.pos, big: false); gone.append(o.id) }
                    default: break
                    }
                }
            }
            if o.trackS < camS - 6 && o.kind != .orb && o.kind != .missile { gone.append(o.id) }
            objs[i] = o
        }
        for (p, v, toRelay) in newOrbs where objs.filter({ $0.kind == .orb }).count < 14 {
            let e = Self.enemyShot(0.15)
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

    static let foeBoost: Float = 1.35
    static let enemyShotHex: UInt32 = 0xFF2A48

    /// b44: every enemy shot is a hot red ball with a soft red halo (player shots are cyan / green / white-cyan).
    static func enemyShot(_ r: Float) -> ModelEntity {
        let e = ModelEntity(mesh: Models41.ball(r), materials: [Models41.glow(enemyShotHex)])
        let halo = ModelEntity(mesh: Models41.ball(r * 2.1), materials: [Models41.glow(0xFF4A5A, 0.3)])
        e.addChild(halo)
        return e
    }

    private static func isTarget(_ k: Kind) -> Bool {
        switch k {
        case .pickup: return false
        case .rock, .foe: return true
        default: return false
        }
    }

    private func remove(_ ids: [Int]) {
        guard !ids.isEmpty else { return }
        for o in objs where ids.contains(o.id) { o.entity.removeFromParent(); o.marker?.removeFromParent(); o.warn?.removeFromParent() }
        objs.removeAll { ids.contains($0.id) }
    }

    static let telegraph: Double = 0.7
    static let shotSpeed: Float = 9.5          // b43: 17 m/s
    static let shotSpeedSlow: Float = 8        // b43: 13 m/s
    static let hitRadiusCockpit: Float = 0.62  // b43: 0.9 m
    static let hitRadiusChase: Float = 0.45    // b43: 0.55 m

    private func hurt(_ n: Int, from src: SIMD3<Float>? = nil) {
        let shielded = logic.shieldActive
        if shielded {
            logic.damage(n)   // counted as blocked
            SFX.shared.play("impact", volume: 0.7)
            let at = src.map { shipWorld + simd_normalize($0 - shipWorld) * 1.3 } ?? (shipWorld + cam.orientation(relativeTo: nil).act([0, 0, -1.3]))
            fx.shield(at: at, radius: 1.0, color: [0.45, 0.8, 1])
            Haptics.shared.tick()
            hud.shieldBlocks += 1
            return
        }
        // b44: a short invulnerability after each hit, so one volley can't chain-kill you
        guard now >= invulnUntil else { return }
        invulnUntil = now + logic.difficulty.invuln
        logic.damage(logic.incoming(n))
        hitsTaken += 1
        Haptics.shared.damage()
        SFX.shared.play("tagged_hit", volume: 0.8)
        if let p = src {
            let l = cam.convert(position: p, from: nil)
            hud.hitDir = Double(atan2(l.y, l.x))
        } else { hud.hitDir = -.pi / 2 }
        hud.hitSerial += 1
        hud.hitFlash += 1
        onHit?(false)
        if logic.checkpoints != seenCheckpoints {
            seenCheckpoints = logic.checkpoints
            invulnUntil = now + 2.5
            hud.caption = T("CHECKPOINT: back in the fight", "نقطة حفظ: رجعت للمعركة")
            Haptics.shared.reward()
        }
        publish()
    }

    /// b44: destroyed enemies sometimes leave a repair (green) or shield energy (cyan) pickup; a low hull makes a repair
    /// more likely and one is guaranteed after 8 kills without a drop while under 60 %.
    private func maybeDrop(at p: SIMD3<Float>) {
        killsSinceDrop += 1
        let low = logic.healthFraction < 0.6
        guard r01() < Float(logic.difficulty.dropChance * (low ? 1.6 : 1)) || (low && killsSinceDrop >= 8) else { return }
        killsSinceDrop = 0
        let roll = r01()
        let kind = low ? 0 : (roll < 0.35 ? 0 : (roll < 0.55 ? 1 : (roll < 0.7 ? 2 : (roll < 0.85 ? 3 : 4))))
        let e = Self.pickupEntity(kind)
        e.position = p
        world.addChild(e)
        var o = Obj(id: nextID, entity: e, kind: .pickup(kind), pos: p, radius: 0.5, hp: 1, side: .zero, trackS: s, fireIn: 0, phase: 0)
        o.life = 6
        objs.append(o)
        nextID += 1
    }

    /// Green cross = repair, cyan cell = shield energy, gold = weapon power-up. Never red.
    static func pickupEntity(_ kind: Int) -> Entity {
        let hex: UInt32 = kind == 0 ? 0x5CFF9A : (kind == 1 ? 0x6FD3FF : 0xFFD24A)
        let root = Entity()
        root.name = "pickup\(kind)"
        let a = ModelEntity(mesh: .generateBox(size: [0.5, 0.16, 0.16], cornerRadius: 0.04), materials: [Models41.glow(hex)])
        let b = ModelEntity(mesh: .generateBox(size: [0.16, 0.5, 0.16], cornerRadius: 0.04), materials: [Models41.glow(hex)])
        let halo = ModelEntity(mesh: Models41.ball(0.55), materials: [Models41.glow(hex, 0.22)])
        if kind == 1 { b.isEnabled = false; a.scale = [0.7, 1.6, 0.7] }        // energy: a tall cell
        if kind >= 2 { a.orientation = simd_quatf(angle: .pi / 4, axis: [0, 0, 1]); b.orientation = a.orientation }   // power-up: an X
        root.addChild(a); root.addChild(b); root.addChild(halo)
        return root
    }

    private func boom(_ p: SIMD3<Float>, big: Bool) {
        // robots vanish in light (white-gold flash, few sparks)
        fx.explode(at: p, big: big, color: [1, 0.88, 0.62], budget: max(2, Quality.shared.sparks / 2))
        SFX.shared.play(big ? "explosion_big" : "explosion", volume: big ? 1 : 0.7)
    }

    // MARK: lancer beams (telegraphed)

    private func lancerTick(_ dt: Double) {
        guard var l = lancerLock else { return }
        l.left -= dt
        let src: SIMD3<Float>
        if l.from == -1, let b = boss { src = b.position(relativeTo: nil) }
        else if let o = objs.first(where: { $0.id == l.from }) { src = o.pos }
        else { lancerLock = nil; return }
        // telegraph: a flickering thin red line to where you WERE; move off it before it fires
        if Int(now * 14) % 2 == 0 { fx.beam(from: src, to: l.at, color: [1, 0.16, 0.24], style: .rail) }
        if l.left <= 0 {
            let moved = simd_length(shipWorld - l.at)
            fx.beam(from: src, to: moved < 0.75 ? shipWorld : l.at, color: [1, 0.2, 0.28], style: .heavy)
            if moved < 0.75 { hurt(Int(16 * cfg.world.difficulty), from: src) }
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
    private var weakRadius: Float { cfg.boss == .etemen ? 3.0 : 2.2 }   // b44: bigger weak points (were 2.6 / 1.4)
    private var bossCharge: Double = 0
    private var bossWarn: ModelEntity?

    private func fireBossPattern(from p: SIMD3<Float>) {
        let sp = shipWorld
        let f = Self.frame(s)
        var dirs: [SIMD3<Float>] = []
        let aimAt = simd_normalize(sp - p)
        switch logic.phase {
        case 1:
            for k in [-1, 1] { dirs.append(simd_normalize(sp + f.r * Float(k) * 0.9 - p)) }
        case 2:
            // a fan of 6 with a gap in the middle-ish: stay still or slip through the gap
            let gap = Int(r01() * 5)
            for k in 0..<6 where k != gap { dirs.append(simd_normalize(sp + f.r * (Float(k) - 2.5) * 1.1 - p)) }
        default:
            for k in 0..<7 {
                let a = Float(k) / 7 * 2 * .pi
                dirs.append(simd_normalize(aimAt * 6 + f.r * cos(a) * 1.6 + f.u * sin(a) * 1.1))
            }
            if lancerLock == nil { lancerLock = (-1, sp, 1.1) }
        }
        let speed: Float = 8.5 + Float(logic.phase) * 1.0
        for d in dirs where objs.filter({ $0.kind == .orb }).count < 18 {
            let e = Self.enemyShot(0.22)
            e.position = p
            world.addChild(e)
            var o = Obj(id: nextID, entity: e, kind: .orb, pos: p, radius: 0.32, hp: 1, side: .zero, trackS: s, fireIn: 5, phase: 0)
            o.vel = d * speed
            o.life = 7
            objs.append(o)
            nextID += 1
        }
        SFX.shared.play("drone_shot", volume: 0.6)
    }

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
        // b44: every boss volley is telegraphed: the boss glows red and a warning shows for ~0.9 s, then it fires
        // one of three patterns (phase 1 aimed pair, phase 2 wide fan with a gap, phase 3 ring burst), slower shots.
        if bossCharge > 0 {
            bossCharge -= Double(dt)
            let k = Float(1 - max(0, bossCharge) / 0.9)
            bossWarn?.position = p
            bossWarn?.scale = SIMD3<Float>(repeating: bossRadius * (0.5 + 0.9 * k))
            if bossCharge <= 0 {
                bossWarn?.isEnabled = false
                hud.bossWarn = false
                fireBossPattern(from: p)
            }
        } else {
            bossFire -= Double(dt)
            if bossFire <= 0 {
                bossFire = kind.volleyEvery(logic.phase) / cfg.world.difficulty * logic.difficulty.bossGap * (1.4 - 0.4 * logic.ramp)
                bossCharge = 0.9
                if bossWarn == nil {
                    let w = ModelEntity(mesh: Models41.ball(1), materials: [Models41.glow(0xFF2A2A, 0.28)])
                    world.addChild(w)
                    bossWarn = w
                }
                bossWarn?.isEnabled = true
                hud.bossWarn = true
                SFX.shared.play("foley_charge", volume: 0.8)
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

    // b44 weapon power-ups (from pickups): spread (3 beams), rapid (double rate), charged (big piercing bolts)
    enum PowerUp: Int, Equatable { case spread = 2, rapid = 3, charged = 4
        var title: String {
            switch self {
            case .spread: return T("SPREAD SHOT", "رمي متفرّق")
            case .rapid: return T("RAPID FIRE", "رمي سريع")
            case .charged: return T("CHARGED SHOT", "طلقة مشحونة")
            }
        }
        var symbol: String {
            switch self {
            case .spread: return "arrow.up.left.and.arrow.up.right"
            case .rapid: return "bolt.fill"
            case .charged: return "burst.fill"
            }
        }
    }
    private(set) var powerUp: PowerUp?
    private(set) var powerLeft: Double = 0
    static let powerTime: Double = 12
    static let overheatLock: Double = 0.9      // b43: 1.2 s
    func givePowerUp(_ p: PowerUp) { powerUp = p; powerLeft = Self.powerTime; publish() }

    private func weaponTick(_ dt: Double) {
        if powerLeft > 0 { powerLeft -= dt; if powerLeft <= 0 { powerUp = nil } }
        if overheatLeft > 0 {
            overheatLeft -= dt
            if overheatLeft <= 0 { heat = 0.35 }
        } else if !firing || now - lastShot > 0.25 {
            heat = max(0, heat - dt * 0.9)
        }
        var interval = weapon.interval * cfg.ship.rate
        if powerUp == .rapid { interval *= 0.5 }
        guard firing else { return }
        if overheatLeft > 0 {
            // never defenceless: a slow, weaker reserve shot keeps going while the gun cools
            guard now - lastShot >= 0.32 else { return }
            lastShot = now
            fireOnce(reserve: true)
            return
        }
        guard now - lastShot >= interval else { return }
        lastShot = now
        fireOnce(reserve: false)
        heat += weapon.heat * (powerUp == .rapid ? 0.5 : 0.7)
        if heat >= 1 { heat = 1; overheatLeft = Self.overheatLock; SFX.shared.play("empty", volume: 0.7); Haptics.shared.overheat() }
    }

    private var damageNow: Int { Int((Double(weapon.damage(level: weaponLevel)) * cfg.ship.power * logic.playerPower).rounded()) }

    private func fireOnce(reserve: Bool) {
        logic.fired()
        if weapon != .beam || Int(now / 0.24) != Int((now - weapon.interval) / 0.24) { SFX.shared.play(weapon.sound, volume: weapon == .beam ? 0.45 : 0.7) }
        if weapon == .missiles { Haptics.shared.shot(heavy: true) } else if Int(now * 10) % 2 == 0 { Haptics.shared.tick() }
        let (o, d0) = aimRay()
        let side: Float = Int(now * 20) % 2 == 0 ? 0.35 : -0.35
        let muzzle: SIMD3<Float> = cockpit ? SIMD3<Float>(side, -0.35, -0.6) : SIMD3<Float>(0, 0.05, -0.5)
        let from = shipWorld + cam.orientation(relativeTo: nil).act(muzzle)
        var dmg = damageNow
        if reserve { dmg = max(1, dmg / 2) }
        if powerUp == .charged { dmg = dmg * 5 / 2 }
        if weapon == .missiles && !reserve {
            let e = ModelEntity(mesh: Models41.ball(0.14), materials: [Models41.glow(ShipWeapon43.missiles.beamHex)])
            e.position = from
            world.addChild(e)
            var ob = Obj(id: nextID, entity: e, kind: .missile, pos: from, radius: 0.2, hp: dmg, side: .zero, trackS: s, fireIn: 0, phase: 0)
            ob.vel = d0 * 46 + Self.frame(s).t * Float(logic.speed)
            ob.life = 1.6
            objs.append(ob)
            nextID += 1
            return
        }
        let d = assisted(o, d0)
        var dirs = [d]
        if powerUp == .spread {
            let r = cam.orientation(relativeTo: nil).act([1, 0, 0])
            dirs = [d, simd_normalize(d + r * 0.07), simd_normalize(d - r * 0.07)]
        }
        for dd in dirs { shootRay(o, dd, from: from, dmg: dmg, reserve: reserve) }
    }

    /// Aim help: bends the shot onto the nearest enemy / enemy shot within a small cone of the crosshair.
    private func assisted(_ o: SIMD3<Float>, _ d: SIMD3<Float>) -> SIMD3<Float> {
        guard aimAssist else { return d }
        var best: (SIMD3<Float>, Float)?
        for ob in objs where Self.isTarget(ob.kind) || ob.kind == .orb {
            let v = ob.pos - o
            let dist = simd_length(v)
            guard dist > 1, dist < 90 else { continue }
            let c = simd_dot(v / dist, d)
            if c > 0.9945, c > (best?.1 ?? 0) { best = (v / dist, c) }   // ~6 degrees
        }
        return best?.0 ?? d
    }

    /// One beam: the first thing along it takes the hit. Enemy shots on the way are shot down (interception).
    private func shootRay(_ o: SIMD3<Float>, _ d: SIMD3<Float>, from: SIMD3<Float>, dmg: Int, reserve: Bool) {
        let hex = reserve ? 0x9FB8C8 : (powerUp == .charged ? 0xFFFFFF : weapon.beamHex)
        let color = SIMD3<Float>(Float((hex >> 16) & 255) / 255, Float((hex >> 8) & 255) / 255, Float(hex & 255) / 255)
        let extra: Float = aimAssist ? 0.45 : 0.2
        var best: (i: Int, t: Float)?
        for (i, ob) in objs.enumerated() {
            guard Self.isTarget(ob.kind) else { continue }
            if let h = Arena.rayHit(origin: o, dir: d, center: ob.pos, radius: ob.radius + extra, maxDist: 120), h.t < (best?.t ?? .infinity) { best = (i, h.t) }
        }
        var weakHit: (String, Float)?
        var bodyHit: Float?
        if cfg.boss != nil, let b = boss, b.isEnabled {
            for w in ["wp0", "wp1", "wp2"] where logic.weakOpen(w) {
                if let c = weakPos(w), let h = Arena.rayHit(origin: o, dir: d, center: c, radius: weakRadius + extra, maxDist: 140), h.t < (weakHit?.1 ?? .infinity) { weakHit = (w, h.t) }
            }
            // b44 boss-bar fix: shots on the boss body count too (they used to pass through and do nothing)
            if let h = Arena.rayHit(origin: o, dir: d, center: b.position(relativeTo: nil), radius: bossRadius, maxDist: 140) { bodyHit = h.t }
        }
        var endT: Float = 70
        if let b = best { endT = min(endT, b.t) }
        if let w = weakHit { endT = min(endT, w.1) }
        if let bh = bodyHit { endT = min(endT, bh) }
        // interception: the beam travels muzzle -> end point; the first enemy shot on that segment is destroyed
        let end = o + d * endT
        let seg = end - from
        let segLen = simd_length(seg)
        if segLen > 0.1 {
            let sd = seg / segLen
            var shot: (i: Int, t: Float)?
            for (i, ob) in objs.enumerated() where ob.kind == .orb {
                if let h = Arena.rayHit(origin: from, dir: sd, center: ob.pos, radius: ob.radius + 0.45, maxDist: segLen), h.t < (shot?.t ?? .infinity) { shot = (i, h.t) }
            }
            if let sh = shot, powerUp != .charged {
                let p = objs[sh.i].pos
                fx.beam(from: from, to: p, color: color, style: .pulse)
                interceptAt(sh.i)
                return
            } else if let sh = shot {
                interceptAt(sh.i)   // charged bolts pierce enemy shots
            }
        }
        let style: BeamStyle = (weapon == .beam || powerUp == .charged) ? .heavy : .pulse
        if let wh = weakHit, wh.1 <= endT + 0.001 {
            let p = o + d * wh.1
            fx.beam(from: from, to: p, color: color, style: style)
            fx.sparks(at: p, count: Quality.shared.sparks / 3, color: [1, 0.85, 0.4])
            bossEvent(logic.hitWeak(wh.0, dmg * 3 / 2), at: p)
        } else if let b = best, b.t <= endT + 0.001 {
            let p = o + d * b.t
            fx.beam(from: from, to: p, color: color, style: style)
            damageObj(b.i, dmg, at: p, pulse: false)
        } else if let bh = bodyHit {
            let p = o + d * bh
            fx.beam(from: from, to: p, color: color, style: style)
            fx.sparks(at: p, count: Quality.shared.sparks / 5, color: [1, 0.7, 0.4])
            bossEvent(logic.hitBody(dmg), at: p)
        } else {
            fx.beam(from: from, to: end, color: color, style: style)
        }
    }

    private func interceptAt(_ i: Int) {
        guard objs.indices.contains(i) else { return }
        let p = objs[i].pos
        fx.explode(at: p, big: false, color: [0.55, 0.9, 1], budget: 3)
        SFX.shared.play("impact", volume: 0.45)
        intercepted += 1
        logic.intercepted()
        remove([objs[i].id])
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
            ob.marker?.removeFromParent()
            ob.warn?.removeFromParent()
            let at = ob.pos
            objs.remove(at: i)
            if foe != nil { maybeDrop(at: at) }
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
        h.shieldLeft = logic.shieldOn
        h.powerUp = powerUp?.title
        h.powerSymbol = powerUp?.symbol ?? ""
        h.powerLeft = max(0, powerLeft)
        h.dashCool = dashReady / Self.dashCooldown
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
        // b44: enemy shots closing in from outside the view (or very close) get their own warning chevrons
        var inc: [Double] = []
        let me = shipWorld
        for o in objs where o.kind == .orb {
            let toMe = me - o.pos
            let dist = simd_length(toMe)
            guard dist < 22, simd_dot(o.vel, toMe) > 0 else { continue }
            let l = cam.convert(position: o.pos, from: nil)
            let onScreen = l.z < -0.5 && abs(l.x / -l.z) < tv * aspect * 0.85 && abs(l.y / -l.z) < tv * 0.85
            if !onScreen { inc.append(Double(atan2(l.y, l.x))) }
            if inc.count >= 6 { break }
        }
        h.incoming = inc
        if h != hud { hud = h }
    }
    func clearCaption() { hud.caption = nil }
}

struct Galaxy43Container: UIViewRepresentable {
    let scene: GalaxyScene43
    func makeUIView(context: Context) -> ARView { scene.makeView() }
    func updateUIView(_ uiView: ARView, context: Context) {}
}
