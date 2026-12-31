import ARKit
import Combine
import RealityKit
import UIKit

struct DroneTag: Identifiable, Equatable {
    let id: Int
    var point: CGPoint
    var meters: Int
    var boss: Bool
    var hp: Double
}

struct HUDState: Equatable {
    var score = 0
    var health = 100
    var ammo = 0
    var magazine = 0
    var reloading = false
    var timeText = "0:00"
    var wave = 1
    var bossHP: Double?
}

/// One match in the real room: ARKit world tracking (lowest config that works: no scene mesh, no people
/// occlusion), drones that fly around the player, the held weapon, beams, sparks and debris. Pure rules live in
/// MatchLogic; this class only moves things and reports what happened.
final class Arena: NSObject, ObservableObject {
    @Published private(set) var hud = HUDState()
    @Published private(set) var tags: [DroneTag] = []
    @Published private(set) var ready = false

    /// (screen point, points) when a drone goes down; the HUD floats "+100" there.
    var onKill: ((CGPoint, Int) -> Void)?
    /// Player took damage.
    var onDamage: (() -> Void)?
    /// The match ended by the rules (health 0, time up, all bosses down).
    var onOver: (() -> Void)?

    let logic: MatchLogic
    let skin: Skin
    private(set) var arView: ARView?
    private var sub: Cancellable?
    private var tierSub: AnyCancellable?
    private lazy var world = AnchorEntity(world: .zero)
    private var camAnchor: AnchorEntity?
    private lazy var gunRoot = Entity()
    private var gunModel: Entity?
    private var gunMesh: LMesh?
    private var flash: ModelEntity?
    private var playing = false
    private var now: Double = 0
    private var recoil: Float = 0
    private var flashLeft: Float = 0
    private var hudClock: Double = 0
    private var tagClock: Double = 0
    private var config: ARWorldTrackingConfiguration?
    var triggerDown = false

    private struct Drone {
        let id: Int
        let entity: Entity
        let enemy: MatchLogic.Enemy
        var hp: Int
        let maxHP: Int
        var center: SIMD3<Float>
        var target: SIMD3<Float>
        var phase: Float
        let radius: Float
        let speed: Float
        var fireIn: Double
        var born: Double
        var moveIn: Double
        var rotors: [Entity]
        var pos: SIMD3<Float> { entity.position(relativeTo: nil) }
        var isBoss: Bool { if case .boss = enemy { return true }; return false }
    }
    private struct Orb { let entity: ModelEntity; var vel: SIMD3<Float>; var life: Float }
    private struct Bit { let entity: ModelEntity; var vel: SIMD3<Float>; var life: Float; let maxLife: Float; let gravity: Bool; let grow: Float }

    private var drones: [Drone] = []
    private var orbs: [Orb] = []
    private var bits: [Bit] = []
    private var nextID = 1

    static var arAvailable: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        if GameCenter.disabled { return false }
        return ARWorldTrackingConfiguration.isSupported
        #endif
    }

    init(mode: GameMode, weapon: Weapon, skin: Skin) {
        logic = MatchLogic(mode: mode, weapon: weapon)
        self.skin = skin
        super.init()
        hud = state()
    }

    // MARK: - Session

    func makeView() -> UIView {
        if let v = arView { return v }
        guard Self.arAvailable else {
            let v = UIView(); v.backgroundColor = .black; return v
        }
        let v = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        v.renderOptions.insert(.disableMotionBlur)
        v.renderOptions.insert(.disableDepthOfField)
        v.renderOptions.insert(.disableCameraGrain)
        v.renderOptions.insert(.disableGroundingShadows)
        v.renderOptions.insert(.disablePersonOcclusion)
        v.renderOptions.insert(.disableFaceMesh)
        v.environment.background = .cameraFeed()
        v.scene.addAnchor(world)
        let cam = AnchorEntity(.camera)
        v.scene.addAnchor(cam)
        camAnchor = cam
        let key = DirectionalLight()
        key.light.intensity = 1_400
        key.light.color = UIColor(red: 1, green: 0.95, blue: 0.88, alpha: 1)
        key.look(at: [0, 0, -1], from: [0.4, 0.8, 0.3], relativeTo: nil)
        cam.addChild(key)
        buildGun(in: cam)
        sub = v.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in self?.update(e.deltaTime) }
        arView = v
        return v
    }

    private func buildGun(in cam: Entity) {
        guard let built = Models.entity("w_" + logic.weapon.id, skin: skin) else { return }
        let e = built.0, m = built.1
        gunMesh = m
        let holder = Entity()
        holder.addChild(e)
        e.position = -m.grip
        gunRoot = Entity()
        gunRoot.addChild(holder)
        gunRoot.position = Self.restPosition(for: logic.weapon.id)
        gunRoot.orientation = simd_quatf(angle: 0.06, axis: [0, 1, 0])
        cam.addChild(gunRoot)
        gunModel = e
        var fm = UnlitMaterial(color: UIColor(red: CGFloat(skin.core.x), green: CGFloat(skin.core.y), blue: CGFloat(skin.core.z), alpha: 1))
        fm.blending = .transparent(opacity: .init(floatLiteral: 0.9))
        let f = ModelEntity(mesh: .generateSphere(radius: 0.035), materials: [fm])
        f.position = m.muzzle
        f.isEnabled = false
        e.addChild(f)
        flash = f
    }

    static func restPosition(for weapon: String) -> SIMD3<Float> {
        weapon == "vex" ? [0.13, -0.13, -0.32] : [0.14, -0.16, -0.24]
    }

    private static func videoFormat(fps: Int, tier: QualityTier) -> ARConfiguration.VideoFormat? {
        let all = ARWorldTrackingConfiguration.supportedVideoFormats.filter { $0.framesPerSecond == fps }
        let wide = all.filter { $0.captureDeviceType == .builtInWideAngleCamera }
        let list = (wide.isEmpty ? all : wide).sorted { $0.imageResolution.width < $1.imageResolution.width }
        let want: CGFloat = tier == .high ? 1920 : 1280
        return list.first { $0.imageResolution.width >= want } ?? list.last
    }

    private func makeConfig(_ tier: QualityTier) -> ARWorldTrackingConfiguration {
        let c = ARWorldTrackingConfiguration()
        c.planeDetection = []
        c.environmentTexturing = tier.reflections ? .automatic : .none
        c.isLightEstimationEnabled = true
        c.isAutoFocusEnabled = true
        if let f = Self.videoFormat(fps: tier.matchFPS, tier: tier) { c.videoFormat = f }
        return c
    }

    /// Starts the camera while the gate plays (assets warm up meanwhile).
    func start() {
        _ = makeView()
        SFX.shared.preload([logic.weapon.sound, "explosion", "explosion_big", "impact", "drone_shot", "tagged_hit", "empty", "foley_mag_in"])
        guard let v = arView else { ready = true; return }
        let c = makeConfig(Quality.shared.tier)
        config = c
        v.session.run(c, options: [.resetTracking, .removeExistingAnchors])
        _ = Models.mesh("d_scout")
        _ = Models.mesh("d_boss")
        tierSub = Quality.shared.$tier.dropFirst().removeDuplicates().sink { [weak self] t in self?.applyTier(t) }
    }

    /// Thermal governor changed the tier mid-match: lighter camera / no reflections, same tracking.
    private func applyTier(_ t: QualityTier) {
        guard let v = arView else { return }
        let c = makeConfig(t)
        config = c
        v.session.run(c, options: [])
    }

    func begin() {
        playing = true
        hud = state()
    }

    func setPaused(_ p: Bool) {
        playing = !p && !logic.over
        triggerDown = false
    }

    /// Leaves the match: the AR session is paused and everything is released.
    func stop() {
        playing = false
        triggerDown = false
        sub?.cancel(); sub = nil
        tierSub?.cancel(); tierSub = nil
        if let v = arView {
            v.session.pause()
            for a in Array(v.scene.anchors) { v.scene.removeAnchor(a) }
        }
        drones.removeAll(); orbs.removeAll(); bits.removeAll()
        arView = nil
    }

    // MARK: - Frame

    private var cameraPos: SIMD3<Float> = .zero
    private var cameraFwd: SIMD3<Float> = [0, 0, -1]

    private func update(_ dtRaw: TimeInterval) {
        let dt = min(dtRaw, 1.0 / 20)
        now += dt
        guard let v = arView else { return }
        let m = v.cameraTransform.matrix
        cameraPos = SIMD3<Float>(m.columns.3.x, m.columns.3.y, m.columns.3.z)
        cameraFwd = simd_normalize(-SIMD3<Float>(m.columns.2.x, m.columns.2.y, m.columns.2.z))
        if !ready, let f = v.session.currentFrame, case .normal = f.camera.trackingState { ready = true }
        animateGun(Float(dt))
        updateBits(Float(dt))
        guard playing else { return }
        logic.tick(dt)
        if triggerDown && logic.canFire(now: now) { fire() }
        spawnIfNeeded()
        moveDrones(Float(dt))
        moveOrbs(Float(dt))
        hudClock += dt
        if hudClock > 1.0 / 12 { hudClock = 0; hud = state() }
        tagClock += dt
        if tagClock > 1.0 / 12 { tagClock = 0; publishTags(v) }
        if logic.over { finish() }
    }

    private func finish() {
        guard playing else { return }
        playing = false
        triggerDown = false
        hud = state()
        onOver?()
    }

    func state() -> HUDState {
        var s = HUDState()
        s.score = logic.score
        s.health = logic.health
        s.ammo = logic.ammo
        s.magazine = logic.weapon.magazine
        s.reloading = logic.reloading
        s.wave = logic.wave
        let t = logic.timeLeft ?? logic.elapsed
        let secs = Int(t.rounded(.up))
        s.timeText = String(format: "%d:%02d", secs / 60, secs % 60)
        if let b = drones.first(where: { $0.isBoss }) { s.bossHP = Double(b.hp) / Double(b.maxHP) }
        return s
    }

    private func publishTags(_ v: ARView) {
        var out: [DroneTag] = []
        for d in drones {
            let p = d.pos
            let to = p - cameraPos
            guard simd_dot(simd_normalize(to), cameraFwd) > 0.2 else { continue }
            let top = p + SIMD3<Float>(0, d.isBoss ? 0.45 : 0.28, 0)
            guard let pt = v.project(top) else { continue }
            out.append(DroneTag(id: d.id, point: pt, meters: max(1, Int(simd_length(to).rounded())), boss: d.isBoss,
                                hp: Double(d.hp) / Double(d.maxHP)))
        }
        if out != tags { tags = out }
    }

    // MARK: - Weapon

    private func animateGun(_ dt: Float) {
        recoil = max(0, recoil - dt * 6)
        let sway = SIMD3<Float>(sin(Float(now) * 1.3) * 0.004, sin(Float(now) * 2.1) * 0.003, 0)
        gunRoot.position = Self.restPosition(for: logic.weapon.id) + sway + SIMD3<Float>(0, recoil * 0.01, recoil * 0.035)
        let reloadTilt: Float = logic.reloading ? 0.5 : 0
        gunRoot.orientation = simd_quatf(angle: 0.06, axis: [0, 1, 0]) * simd_quatf(angle: recoil * 0.12, axis: [1, 0, 0])
            * simd_quatf(angle: reloadTilt, axis: [0, 0, 1])
        if flashLeft > 0 {
            flashLeft -= dt
            flash?.isEnabled = flashLeft > 0
            flash?.scale = SIMD3<Float>(repeating: 0.6 + flashLeft * 12)
        }
    }

    func tapReload() {
        logic.reload()
        if logic.reloading { SFX.shared.play("foley_mag_in", volume: 0.8) }
    }

    private func muzzleWorld() -> SIMD3<Float> {
        if let g = gunModel, let m = gunMesh { return g.convert(position: m.muzzle, to: nil) }
        return cameraPos + cameraFwd * 0.4 + SIMD3<Float>(0, -0.1, 0)
    }

    private func fire() {
        let wasEmpty = logic.ammo <= 1
        logic.fired(now: now)
        SFX.shared.play(logic.weapon.sound, volume: 0.9)
        Haptics.shared.shot()
        recoil = 1
        flashLeft = 0.06
        if wasEmpty { SFX.shared.play("foley_mag_in", volume: 0.7) }
        let w = logic.weapon
        // aim assist: the drone (or orb) closest to the crosshair inside the weapon's cone
        var best: (i: Int, angle: Float)?
        for (i, d) in drones.enumerated() where now - d.born > 0.3 {
            let to = d.pos - cameraPos
            let dist = simd_length(to)
            guard dist < w.maxDistance, dist > 0.2 else { continue }
            let ang = acos(max(-1, min(1, simd_dot(to / dist, cameraFwd))))
            let r: Float = d.isBoss ? 0.4 : 0.24
            let allow = atan(r / dist) + w.assist * .pi / 180
            if ang < allow, ang < (best?.angle ?? .infinity) { best = (i, ang) }
        }
        var orbHit: Int?
        if best == nil {
            for (i, o) in orbs.enumerated() {
                let to = o.entity.position(relativeTo: nil) - cameraPos
                let dist = simd_length(to)
                guard dist > 0.2 else { continue }
                let ang = acos(max(-1, min(1, simd_dot(to / dist, cameraFwd))))
                if ang < atan(0.12 / dist) + 0.05 { orbHit = i; break }
            }
        }
        let from = muzzleWorld()
        if let b = best {
            let target = drones[b.i].pos
            beam(from: from, to: target)
            hitDrone(b.i, at: target)
        } else if let oi = orbHit {
            let p = orbs[oi].entity.position(relativeTo: nil)
            beam(from: from, to: p)
            orbs[oi].entity.removeFromParent()
            orbs.remove(at: oi)
            sparks(at: p, count: Quality.shared.tier.sparkBudget / 2, color: skin.core)
        } else {
            beam(from: from, to: cameraPos + cameraFwd * 8)
        }
        hud = state()
    }

    private func hitDrone(_ i: Int, at p: SIMD3<Float>) {
        drones[i].hp -= logic.weapon.damage
        let d = drones[i]
        let toward = simd_normalize(cameraPos - p)
        sparks(at: p + toward * (d.isBoss ? 0.3 : 0.18), count: Quality.shared.tier.sparkBudget, color: [1, 0.62, 0.2])
        if d.hp <= 0 {
            let pts = logic.hit(d.enemy, killed: true)
            explode(at: p, big: d.isBoss)
            SFX.shared.play(d.isBoss ? "explosion_big" : "explosion", volume: d.isBoss ? 1 : 0.8)
            Haptics.shared.kill()
            if let v = arView, let pt = v.project(p) { onKill?(pt, pts) }
            d.entity.removeFromParent()
            drones.remove(at: i)
        } else {
            logic.hit(d.enemy, killed: false)
            SFX.shared.play("impact", volume: 0.7)
            Haptics.shared.hit()
        }
    }

    // MARK: - Drones

    private func spawnIfNeeded() {
        guard drones.count < Quality.shared.tier.droneCap || logic.mode == .bossRush else { return }
        guard let e = logic.nextSpawn() else { return }
        let boss: Bool
        if case .boss = e { boss = true } else { boss = false }
        guard let built = Models.entity(boss ? "d_boss" : "d_scout") else { return }
        let ent = built.0
        var flat = SIMD3<Float>(cameraFwd.x, 0, cameraFwd.z)
        if simd_length(flat) < 0.1 { flat = [0, 0, -1] }
        flat = simd_normalize(flat)
        let yaw = Float.random(in: -1.2...1.2)
        let dir = simd_quatf(angle: yaw, axis: [0, 1, 0]).act(flat)
        let dist = boss ? Float.random(in: 3.4...4.4) : Float.random(in: 2.6...4.2)
        var c = cameraPos + dir * dist
        c.y = cameraPos.y + Float.random(in: -0.15...0.5)
        ent.position = c
        ent.scale = SIMD3<Float>(repeating: 0.01)
        world.addChild(ent)
        let rotors = (0..<4).compactMap { ent.findEntity(named: "rotor\($0)") }
        let hp = MatchLogic.health(of: e)
        drones.append(Drone(id: nextID, entity: ent, enemy: e, hp: hp, maxHP: hp, center: c, target: c, phase: Float.random(in: 0...6.28),
                            radius: boss ? 0.5 : Float.random(in: 0.25...0.6), speed: boss ? 0.5 : Float.random(in: 0.7...1.3),
                            fireIn: boss ? 2.0 : Double.random(in: 2.2...3.8), born: now, moveIn: Double.random(in: 3...6), rotors: rotors))
        nextID += 1
        sparks(at: c, count: Quality.shared.tier.sparkBudget, color: [0.3, 0.95, 0.9])
    }

    private func moveDrones(_ dt: Float) {
        for i in drones.indices {
            var d = drones[i]
            let age = Float(now - d.born)
            let s = min(1, age / 0.35)
            d.entity.scale = SIMD3<Float>(repeating: s * s * (3 - 2 * s))
            d.phase += dt * d.speed
            d.moveIn -= Double(dt)
            if d.moveIn <= 0 {
                d.moveIn = Double.random(in: 3...6)
                var flat = SIMD3<Float>(d.center.x - cameraPos.x, 0, d.center.z - cameraPos.z)
                if simd_length(flat) < 0.1 { flat = [0, 0, -1] }
                let dir = simd_quatf(angle: Float.random(in: -0.7...0.7), axis: [0, 1, 0]).act(simd_normalize(flat))
                var t = cameraPos + dir * Float.random(in: d.isBoss ? 3.2...4.4 : 2.2...4.2)
                t.y = cameraPos.y + Float.random(in: -0.2...0.55)
                d.target = t
            }
            d.center += (d.target - d.center) * min(1, dt * 0.6)
            let off = SIMD3<Float>(cos(d.phase) * d.radius, sin(d.phase * 2) * 0.12, sin(d.phase) * d.radius * 0.6)
            let p = d.center + off
            d.entity.position = p
            // eye (+Z) toward the player
            let to = simd_normalize(cameraPos - p)
            let yaw = atan2(to.x, to.z)
            let pitch = max(-0.5, min(0.5, -asin(max(-1, min(1, to.y)))))
            d.entity.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: pitch, axis: [1, 0, 0])
                * simd_quatf(angle: sin(d.phase) * 0.12, axis: [0, 0, 1])
            for (k, r) in d.rotors.enumerated() { r.orientation = simd_quatf(angle: Float(now) * (k % 2 == 0 ? 38 : -38), axis: [0, 1, 0]) }
            d.fireIn -= Double(dt)
            if d.fireIn <= 0 && age > 1.2 {
                d.fireIn = d.isBoss ? Double.random(in: 1.6...2.4) : max(1.6, Double.random(in: 2.6...4.2) - Double(logic.wave) * 0.08)
                shoot(from: p + to * 0.25, boss: d.isBoss)
            }
            drones[i] = d
        }
    }

    private lazy var orbMat: UnlitMaterial = UnlitMaterial(color: UIColor(red: 1, green: 0.35, blue: 0.1, alpha: 1))
    private lazy var orbMesh: MeshResource = .generateSphere(radius: 0.045)

    private func shoot(from p: SIMD3<Float>, boss: Bool) {
        let n = boss ? 3 : 1
        for k in 0..<n {
            var aim = cameraPos + SIMD3<Float>(0, -0.05, 0)
            if boss { aim += SIMD3<Float>(Float(k - 1) * 0.35, 0, 0) }
            let o = ModelEntity(mesh: orbMesh, materials: [orbMat])
            o.position = p
            world.addChild(o)
            orbs.append(Orb(entity: o, vel: simd_normalize(aim - p) * (boss ? 2.6 : 2.2), life: 4))
        }
        SFX.shared.play("drone_shot", volume: 0.55)
    }

    private func moveOrbs(_ dt: Float) {
        var i = 0
        while i < orbs.count {
            orbs[i].life -= dt
            let p = orbs[i].entity.position(relativeTo: nil) + orbs[i].vel * dt
            orbs[i].entity.position = p
            if simd_length(p - cameraPos) < 0.4 {
                logic.damage(8)
                SFX.shared.play("tagged_hit", volume: 0.9)
                Haptics.shared.damage()
                onDamage?()
                orbs[i].entity.removeFromParent(); orbs.remove(at: i)
                hud = state()
                continue
            }
            if orbs[i].life <= 0 { orbs[i].entity.removeFromParent(); orbs.remove(at: i); continue }
            i += 1
        }
    }

    // MARK: - Effects (pooled budgets from the quality tier)

    private var matCache: [String: UnlitMaterial] = [:]
    private func unlit(_ c: SIMD3<Float>) -> UnlitMaterial {
        let k = "\(c.x),\(c.y),\(c.z)"
        if let m = matCache[k] { return m }
        let m = UnlitMaterial(color: UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1))
        matCache[k] = m
        return m
    }
    private lazy var bitMesh: MeshResource = .generateBox(size: 0.014)
    private lazy var chunkMesh: MeshResource = .generateBox(size: 0.035, cornerRadius: 0.004)
    private lazy var beamMesh: MeshResource = .generateBox(size: [0.01, 0.01, 1])
    private lazy var flashMesh: MeshResource = .generateSphere(radius: 0.12)
    private lazy var darkMat: SimpleMaterial = SimpleMaterial(color: UIColor(white: 0.12, alpha: 1), roughness: 0.5, isMetallic: true)

    private func room(_ n: Int) -> Int { max(0, min(n, Quality.shared.tier.effectsCap - bits.count)) }

    private func addBit(_ e: ModelEntity, at p: SIMD3<Float>, vel: SIMD3<Float>, life: Float, gravity: Bool, grow: Float = 0) {
        e.position = p
        world.addChild(e)
        bits.append(Bit(entity: e, vel: vel, life: life, maxLife: life, gravity: gravity, grow: grow))
    }

    private func sparks(at p: SIMD3<Float>, count: Int, color: SIMD3<Float>) {
        let mat = unlit(color)
        for _ in 0..<room(count) {
            let v = simd_normalize(SIMD3<Float>(Float.random(in: -1...1), Float.random(in: -0.3...1), Float.random(in: -1...1))) * Float.random(in: 0.8...2.2)
            addBit(ModelEntity(mesh: bitMesh, materials: [mat]), at: p, vel: v, life: Float.random(in: 0.25...0.45), gravity: true)
        }
    }

    private func explode(at p: SIMD3<Float>, big: Bool) {
        let f = ModelEntity(mesh: flashMesh, materials: [unlit([1, 0.7, 0.3])])
        addBit(f, at: p, vel: .zero, life: 0.18, gravity: false, grow: big ? 9 : 5)
        sparks(at: p, count: Quality.shared.tier.sparkBudget * (big ? 2 : 1), color: [1, 0.55, 0.15])
        for _ in 0..<room(big ? 10 : 6) {
            let v = simd_normalize(SIMD3<Float>(Float.random(in: -1...1), Float.random(in: 0...1), Float.random(in: -1...1))) * Float.random(in: 0.6...1.6)
            addBit(ModelEntity(mesh: chunkMesh, materials: [darkMat]), at: p, vel: v, life: Float.random(in: 0.6...0.9), gravity: true)
        }
    }

    private func beam(from a: SIMD3<Float>, to b: SIMD3<Float>) {
        let d = b - a
        let len = simd_length(d)
        guard len > 0.01 else { return }
        let e = ModelEntity(mesh: beamMesh, materials: [unlit(skin.core)])
        e.orientation = simd_quatf(from: [0, 0, 1], to: d / len)
        e.scale = [1, 1, len]
        addBit(e, at: (a + b) / 2, vel: .zero, life: 0.08, gravity: false)
    }

    private func updateBits(_ dt: Float) {
        var i = 0
        while i < bits.count {
            bits[i].life -= dt
            if bits[i].life <= 0 { bits[i].entity.removeFromParent(); bits.remove(at: i); continue }
            var b = bits[i]
            if b.gravity { b.vel.y -= 4.5 * dt }
            if b.vel != .zero { b.entity.position += b.vel * dt }
            let k = b.life / b.maxLife
            if b.grow > 0 { b.entity.scale = SIMD3<Float>(repeating: 0.3 + (1 - k) * b.grow * 0.2) }
            else if b.gravity { b.entity.scale = SIMD3<Float>(repeating: max(0.2, k)) }
            else { b.entity.scale.x = k; b.entity.scale.y = k }
            bits[i] = b
            i += 1
        }
    }
}
