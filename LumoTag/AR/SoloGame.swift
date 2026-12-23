import ARKit
import RealityKit
import SwiftUI

/// Solo (ship-drone waves + bosses) and Practice (rings) running on the shared arena, with the first-person weapon.
final class SoloGame: ObservableObject {
    enum Kind { case solo, practice }

    struct HUD: Equatable {
        var shield = 100
        var maxShield = 100
        var wave = 0
        var score = 0
        var rounds = 0
        var mag = 0
        var reload: Double? = nil
        var weaponName = ""
        var weaponModel = ""
        var otherModel = ""
        var aiming = false
        var zoom: Double = 1
        var scope = false
        var spread: Double = 0
        var onTarget = false
        var bossName: String? = nil
        var bossFrac: Double = 0
        var banner: String? = nil
        var perkOffer: [SoloPerk] = []
        var over = false
        var paused = false
        var timeLeft = 0
        var rings = 0
        var hurtPulse = 0
        var hitPulse = 0
        var tracking: String? = nil
        var blips: [RadarBlip] = []
        var feed: [FeedLine] = []
        var dronesLeft = 0
    }

    private final class Drone {
        let parts: DroneFactory.Parts
        let kind: DroneKind?
        let boss: BossKind?
        let uid: Int
        var hp: Int
        let maxHP: Int
        var theta: Float
        var radius: Float
        var height: Float
        var omega: Float
        var bob: Float
        var waypoint: SIMD3<Float> = .zero
        var hopTimer: Float = 0
        var fireTimer: Double
        var stunUntil: Double = 0
        var hits = 0
        var flashTimer: Float = 0
        var spawnT: Float = 0
        var lastPos: SIMD3<Float> = .zero
        var bank: Float = 0
        init(parts: DroneFactory.Parts, kind: DroneKind?, boss: BossKind?, uid: Int, hp: Int, theta: Float, radius: Float, height: Float, omega: Float, fire: Double) {
            self.parts = parts; self.kind = kind; self.boss = boss; self.uid = uid; self.hp = hp; self.maxHP = hp
            self.theta = theta; self.radius = radius; self.height = height; self.omega = omega
            self.bob = Float.random(in: 0...6); self.fireTimer = fire
        }
        var position: SIMD3<Float> { parts.root.position(relativeTo: nil) }
        var hitRadius: Float { parts.radius * (boss != nil ? 1.1 : 1.25) }
        var color: UIColor { UIColor(hex: boss?.hex ?? kind?.hex ?? 0xFFFFFF) }
        var name: String { boss?.name ?? kind?.name ?? "" }
    }

    private struct Orb { let entity: Entity; var vel: SIMD3<Float>; var life: Float; let damage: Int }
    private struct Ring { let entity: Entity; var phase: Float }

    private enum State: Equatable { case warmup(Double), intro(Double), fighting, between(Double), perk, over }

    @Published private(set) var hud = HUD()
    @Published private(set) var award: ProfileStore.Award?

    let kind: Kind
    let core: ArenaCore
    private let store: ProfileStore
    private(set) var engine: SoloEngine
    private(set) var loadout: Loadout
    private let beamColor: UIColor
    private var drones: [Drone] = []
    private var orbs: [Orb] = []
    private var rings: [Ring] = []
    private var spawnQueue: [(DroneSpec?, BossKind?, Int)] = []
    private var spawnTimer: Double = 0
    private var state: State = .warmup(1.2)
    private var origin = SIMD3<Float>(0, 0, 0)
    private var buddy: Entity?
    private var buddyTimer: Double = 0
    private var practiceEnd: Double = 0
    private let seed: UInt64
    private var paused = false
    private var nextUID = 1
    private var feedID = 0
    private var lastRadar: Double = 0
    private var spreadHeat: Double = 0
    private var wasReloading = false

    var trigger = false { didSet { if !trigger { pressConsumed = false } } }
    private var pressConsumed = false
    var aiming: Bool { hud.aiming }

    init(kind: Kind, store: ProfileStore) {
        self.kind = kind
        self.store = store
        ModelLibrary.preload(["ship_bob", "ship_striker", "ship_pancake", "ship_dispatcher", "ship_zenith", store.blaster.model, store.secondary.model])
        self.core = ArenaCore()
        let sd = UInt64.random(in: 1...999_999)
        self.seed = sd
        self.engine = SoloEngine(seed: sd)
        self.loadout = Loadout(primary: store.blaster, secondary: store.secondary,
                               tunes: [store.tune(store.blaster.id), store.tune(store.secondary.id)])
        self.beamColor = BeamColor.by(store.profile.colorID).ui
        core.tagEffect = TagEffect(rawValue: store.profile.tagEffect) ?? .spark
        core.weapon.beamColor = beamColor
        core.weapon.set(loadout.current, skin: store.skin(for: loadout.current), animated: false)
        core.onFrame = { [weak self] dt in self?.frame(dt) }
        core.onTracking = { [weak self] s in
            guard let self else { return }
            switch s {
            case .normal: self.hud.tracking = nil
            default: self.hud.tracking = L.t("ar.limited")
            }
        }
        syncWeaponHUD()
    }

    func start() {
        core.runAR(collaboration: false)
        Music.shared.play(kind == .practice ? .match2 : .match)
    }

    func stop() {
        core.pause()
        core.onFrame = nil
        trigger = false
    }

    func setPaused(_ p: Bool) {
        guard state != .over else { return }
        paused = p
        hud.paused = p
        if p { trigger = false }
    }

    func look(dx: Float, dy: Float) { core.look(dx: dx, dy: dy) }

    // MARK: - Controls

    func toggleAim() {
        hud.aiming.toggle()
        core.weapon.aiming = hud.aiming
        applyZoom()
        Haptics.shared.tap()
    }

    private func applyZoom() {
        let b = loadout.current
        hud.zoom = hud.aiming ? b.zoom : 1
        hud.scope = hud.aiming && b.cls == .sniper
        core.weapon.hidden = hud.scope
    }

    func reload() {
        if loadout.startReload(now: now) {
            core.weapon.startReload(duration: loadout.current.reload(tune: loadout.currentTune))
            SFX.shared.play(named: loadout.current.reloadSound, volume: 0.9)
        }
        syncWeaponHUD()
    }

    func switchWeapon() {
        guard loadout.switchWeapon(now: now) else { return }
        core.weapon.cancelReload()
        core.weapon.set(loadout.current, skin: store.skin(for: loadout.current), animated: true)
        SFX.shared.play(.tap)
        Haptics.shared.tap()
        applyZoom()
        syncWeaponHUD()
    }

    private func syncWeaponHUD() {
        hud.rounds = loadout.rounds
        hud.mag = loadout.current.mag
        hud.weaponName = loadout.current.name
        hud.weaponModel = loadout.current.model
        hud.otherModel = loadout.other.model
        hud.reload = loadout.reloadProgress(now: now)
    }

    // MARK: - Loop

    private var now: Double { core.time }

    private func frame(_ dt: Float) {
        if paused { return }
        let pose = core.pose()

        switch state {
        case .warmup(let t):
            let left = t - Double(dt)
            if left <= 0 {
                origin = pose.pos
                core.placeFloorMarker(near: pose.pos + simd_normalize(SIMD3<Float>(pose.fwd.x, 0, pose.fwd.z) + 0.0001) * 2.2)
                if kind == .practice { beginPractice(pose) } else { startNextWave() }
            } else { state = .warmup(left) }
        case .intro(let t):
            let left = t - Double(dt)
            if left <= 0 { state = .fighting; hud.banner = nil } else { state = .intro(left) }
        case .between(let t):
            let left = t - Double(dt)
            if left <= 0 { startNextWave() } else { state = .between(left) }
        case .fighting, .perk, .over:
            break
        }

        if kind == .practice { practiceFrame(dt, pose) } else { soloFrame(dt, pose) }
        loadout.update(now: now)
        if trigger { tryFire(pose) }
        spreadHeat = max(0, spreadHeat - Double(dt) * 3)
        updateTargetLock(pose)
        if now - lastRadar > 0.1 { lastRadar = now; updateRadar(pose) }
        publish()
    }

    private func publish() {
        var h = hud
        h.shield = engine.shield
        h.maxShield = engine.maxShield
        h.wave = engine.wave
        h.score = kind == .practice ? hud.rings : engine.score
        h.rounds = loadout.rounds
        h.mag = loadout.current.mag
        let r = loadout.reloadProgress(now: now)
        h.reload = r.map { (($0 * 20).rounded()) / 20 }
        h.spread = (spreadHeat * 4).rounded() / 4
        h.dronesLeft = drones.count + spawnQueue.count
        if let b = drones.first(where: { $0.boss != nil }) {
            h.bossName = b.boss?.name
            h.bossFrac = (Double(max(0, b.hp)) / Double(b.maxHP) * 50).rounded() / 50
        } else { h.bossName = nil }
        if kind == .practice { h.timeLeft = max(0, Int(ceil(practiceEnd - now))) }
        if wasReloading && r == nil { SFX.shared.play(.pump, volume: 0.5) }
        wasReloading = r != nil
        if h != hud { hud = h }
    }

    private func updateRadar(_ pose: ArenaCore.Pose) {
        var b: [RadarBlip] = []
        for d in drones {
            let (x, y) = RadarView.project(d.position, from: pose)
            b.append(RadarBlip(id: "d\(d.uid)", x: x, y: y, kind: d.boss != nil ? .boss : .drone))
        }
        for (i, o) in orbs.enumerated() where i < 8 {
            let (x, y) = RadarView.project(o.entity.position, from: pose)
            b.append(RadarBlip(id: "o\(i)", x: x, y: y, kind: .orb))
        }
        for (i, r) in rings.enumerated() {
            let (x, y) = RadarView.project(r.entity.position, from: pose)
            b.append(RadarBlip(id: "r\(i)", x: x, y: y, kind: .mate))
        }
        let rounded = b.map { RadarBlip(id: $0.id, x: ($0.x * 30).rounded() / 30, y: ($0.y * 30).rounded() / 30, kind: $0.kind) }
        if rounded != hud.blips { hud.blips = rounded }
    }

    private func addFeed(_ left: String, _ right: String, color: UInt32, mine: Bool = true) {
        feedID += 1
        var f = hud.feed
        f.append(FeedLine(id: feedID, left: left, right: right, weapon: loadout.current.model, color: color, mine: mine))
        if f.count > 4 { f.removeFirst(f.count - 4) }
        hud.feed = f
    }

    // MARK: - Waves

    private func startNextWave() {
        let plan = engine.nextWave()
        origin = core.pose().pos
        spawnQueue = plan.drones.map { spec -> (DroneSpec?, BossKind?, Int) in (spec, nil, spec.hp) }
        if let b = plan.boss { spawnQueue.insert((nil, b, plan.bossHP), at: 0) }
        spawnTimer = 0.6
        if let b = plan.boss {
            hud.banner = L.f("solo.boss", b.name)
            SFX.shared.play(.boss)
            Haptics.shared.heavy()
            Music.shared.play(.boss)
        } else {
            hud.banner = plan.isSurge && plan.number == 26 ? L.t("solo.surge") : L.f("solo.wave", plan.number)
            SFX.shared.play(.wave)
            Music.shared.play(.match)
        }
        state = .intro(1.6)
    }

    private func spawn(_ spec: DroneSpec?, _ boss: BossKind?, hp: Int, pose: ArenaCore.Pose) {
        let facing = atan2(pose.fwd.z, pose.fwd.x)
        let theta = facing + Float.random(in: -1.5...1.5)
        let d: Drone
        if let boss {
            let parts = DroneFactory.boss(boss)
            d = Drone(parts: parts, kind: nil, boss: boss, uid: nextUID, hp: hp, theta: facing, radius: 3.0, height: 0.45, omega: 0.12, fire: 2.0)
        } else if let spec {
            let parts = DroneFactory.drone(spec.kind)
            let radius = Float.random(in: 2.0...3.4)
            let w = spec.kind.speed / radius * (Bool.random() ? 1 : -1)
            d = Drone(parts: parts, kind: spec.kind, boss: nil, uid: nextUID, hp: spec.hp, theta: theta, radius: radius,
                      height: Float.random(in: -0.35...0.6), omega: w, fire: spec.kind.fireEvery * Double.random(in: 0.8...1.6))
        } else { return }
        nextUID += 1
        d.parts.root.scale = SIMD3<Float>(repeating: 0.01)
        d.parts.root.position = orbitPos(d)
        d.lastPos = d.parts.root.position
        d.waypoint = d.parts.root.position
        core.root.addChild(d.parts.root)
        drones.append(d)
        core.sprite("fx_ring", at: d.parts.root.position, size: d.boss != nil ? 1.6 : 0.6, color: d.color, alpha: 0.9, life: 0.5, grow: 2)
        core.burst(at: d.parts.root.position, color: d.color, count: 10, speed: 0.8, size: 0.012)
    }

    private var waveActive: Bool {
        switch state {
        case .fighting, .intro: return true
        default: return false
        }
    }

    private func orbitPos(_ d: Drone) -> SIMD3<Float> {
        SIMD3<Float>(origin.x + cos(d.theta) * d.radius,
                     origin.y + d.height + sin(Float(now) * 1.4 + d.bob) * 0.1,
                     origin.z + sin(d.theta) * d.radius)
    }

    private func soloFrame(_ dt: Float, _ pose: ArenaCore.Pose) {
        if waveActive {
            spawnTimer -= Double(dt)
            if spawnTimer <= 0, !spawnQueue.isEmpty {
                let s = spawnQueue.removeFirst()
                spawn(s.0, s.1, hp: s.2, pose: pose)
                spawnTimer = s.1 != nil ? 1.2 : 0.42
            }
        }

        let speedScale = Float(1 + 0.025 * Double(engine.wave))
        for d in drones {
            if d.spawnT < 1 {
                d.spawnT = min(1, d.spawnT + dt * 2.6)
                d.parts.root.scale = SIMD3<Float>(repeating: max(0.01, d.spawnT))
            }
            let stunned = now < d.stunUntil
            if !stunned && state != .over {
                if d.kind == .dart {
                    d.hopTimer -= dt
                    if d.hopTimer <= 0 {
                        d.hopTimer = Float.random(in: 0.9...1.5)
                        d.theta += Float.random(in: -0.9...0.9)
                        d.radius = Float.random(in: 1.8...3.2)
                        d.height = Float.random(in: -0.4...0.7)
                        d.waypoint = orbitPos(d)
                    }
                    let p = d.parts.root.position
                    d.parts.root.position = p + (d.waypoint - p) * min(1, dt * 3.2 * speedScale)
                } else if d.kind == .seeker {
                    d.radius -= dt * (d.kind?.speed ?? 0.5) * 0.55 * speedScale
                    d.theta += dt * 0.25
                    d.parts.root.position = orbitPos(d)
                    if d.radius < 0.6 {
                        engineHurt(12)
                        core.explosion(at: d.position, color: d.color)
                        SFX.shared.play(.explosion)
                        d.hp = 0
                        remove(d)
                        continue
                    }
                } else {
                    d.theta += d.omega * dt * speedScale
                    d.parts.root.position = orbitPos(d)
                }
                let fireEvery = d.boss?.fireEvery ?? d.kind?.fireEvery ?? 0
                if fireEvery > 0 && state == .fighting {
                    d.fireTimer -= Double(dt)
                    if d.fireTimer <= 0 {
                        d.fireTimer = fireEvery * Double.random(in: 0.8...1.3)
                        fireOrb(from: d, pose: pose)
                    }
                }
            }
            // face the player and bank into turns
            let p = d.parts.root.position
            let vel = (p - d.lastPos) / max(dt, 0.001)
            d.lastPos = p
            let toCam = simd_normalize(pose.pos - p + 0.0001)
            let side = simd_dot(vel, simd_normalize(simd_cross(toCam, SIMD3<Float>(0, 1, 0)) + 0.0001))
            d.bank += (max(-0.6, min(0.6, side * 0.8)) - d.bank) * min(1, dt * 4)
            d.parts.root.look(at: pose.pos, from: p, relativeTo: nil)
            d.parts.body?.orientation = simd_quatf(angle: d.bank, axis: [0, 0, 1]) * simd_quatf(angle: sin(Float(now) * 2 + d.bob) * 0.06, axis: [1, 0, 0])
            if let sp = d.parts.spinner {
                sp.orientation = sp.orientation * simd_quatf(angle: dt * (stunned ? 0.3 : 1.6), axis: SIMD3<Float>(0, 0, 1))
            }
            if let e = d.parts.engines {
                let k = 0.85 + 0.25 * sin(Float(now) * 22 + d.bob)
                e.scale = SIMD3<Float>(repeating: k)
            }
            if d.flashTimer > 0 {
                d.flashTimer -= dt
                d.parts.hitGlow?.isEnabled = true
            } else {
                d.parts.hitGlow?.isEnabled = false
            }
        }

        // orbs
        var keep: [Orb] = []
        for var o in orbs {
            o.life -= dt
            let p = o.entity.position
            let to = pose.pos - p
            let dist = simd_length(to)
            if dist < 0.22 {
                engineHurt(o.damage)
                o.entity.removeFromParent()
                continue
            }
            if o.life <= 0 { o.entity.removeFromParent(); continue }
            let speed = simd_length(o.vel)
            let steer = simd_normalize(simd_normalize(o.vel) + simd_normalize(to) * (0.5 * dt))
            o.vel = steer * speed
            o.entity.position = p + o.vel * dt
            keep.append(o)
        }
        orbs = keep

        // buddy
        if let b = buddy {
            let a = Float(now) * 1.6
            b.position = pose.pos + pose.right * (cos(a) * 0.5) + pose.up * (0.25 + sin(a * 1.3) * 0.06) + pose.fwd * 0.35
            b.look(at: b.position + pose.fwd, from: b.position, relativeTo: nil)
            buddyTimer -= Double(dt)
            if buddyTimer <= 0, state == .fighting,
               let target = drones.filter({ $0.spawnT >= 1 }).min(by: { simd_distance($0.position, pose.pos) < simd_distance($1.position, pose.pos) }) {
                buddyTimer = max(0.8, 1.9 - 0.3 * Double(engine.level(.buddy)))
                core.beam(from: b.position, to: target.position, color: UIColor(hex: 0x4DFFB0), width: 0.006)
                damage(target, 10 * engine.level(.buddy), pose: pose, sound: false)
            }
        }

        if state == .fighting && spawnQueue.isEmpty && drones.isEmpty {
            engine.waveClearedBonus()
            orbs.forEach { $0.entity.removeFromParent() }
            orbs.removeAll()
            if SoloEngine.isBossWave(engine.wave) {
                state = .perk
                trigger = false
                hud.perkOffer = engine.offer(seed: seed)
                SFX.shared.play(.cache)
                Haptics.shared.success()
                Music.shared.play(.match)
            } else {
                state = .between(1.8)
            }
        }
    }

    private func fireOrb(from d: Drone, pose: ArenaCore.Pose) {
        let shots = d.boss == .twinComets || d.boss == .glacierEye ? 2 : (d.boss != nil ? 3 : 1)
        let start = d.parts.eye.position(relativeTo: nil)
        let speed = Float(min(2.3, 1.05 + 0.03 * Double(engine.wave)))
        for i in 0..<shots {
            let spread = Float(i - shots / 2) * 0.35
            var target = pose.pos + pose.right * spread
            target.y += Float.random(in: -0.08...0.08)
            let dir = simd_normalize(target - start)
            let e = DroneFactory.orb(color: d.color)
            e.position = start
            core.root.addChild(e)
            orbs.append(Orb(entity: e, vel: dir * speed, life: 7, damage: d.boss != nil ? 12 : 8))
        }
        core.sprite("fx_flash", at: start, size: d.boss != nil ? 0.3 : 0.14, color: d.color, alpha: 1, life: 0.1, grow: 1.4)
        SFX.shared.play(.droneShot, volume: 0.55)
    }

    private func engineHurt(_ amount: Int) {
        guard state != .over else { return }
        hud.hurtPulse += 1
        SFX.shared.play(.taggedHit, volume: 0.9)
        Haptics.shared.tagged()
        if engine.takeHit(amount) { endRun() }
    }

    private func endRun() {
        state = .over
        trigger = false
        hud.over = true
        hud.banner = nil
        hud.aiming = false
        applyZoom()
        orbs.forEach { $0.entity.removeFromParent() }
        orbs.removeAll()
        award = store.recordSolo(wave: engine.wave, score: engine.score, drones: engine.dronesCleared, bosses: engine.bossesBeaten,
                                 fired: engine.beamsFired, landed: engine.hitsLanded)
        SFX.shared.play(.lose)
        Music.shared.play(.menu)
    }

    func pick(_ perk: SoloPerk) {
        guard state == .perk else { return }
        engine.pick(perk)
        hud.perkOffer = []
        SFX.shared.play(.perk)
        Haptics.shared.success()
        if perk == .buddy && buddy == nil {
            let b = DroneFactory.buddy()
            core.root.addChild(b)
            buddy = b
        }
        state = .between(1.2)
    }

    // MARK: - Practice

    private func beginPractice(_ pose: ArenaCore.Pose) {
        practiceEnd = now + 60
        hud.banner = L.t("home.practice")
        state = .intro(1.2)
        for i in 0..<5 { addRing(pose, index: i) }
        SFX.shared.play(.go)
    }

    private func addRing(_ pose: ArenaCore.Pose, index: Int) {
        let facing = atan2(pose.fwd.z, pose.fwd.x)
        let th = facing + Float.random(in: -1.3...1.3)
        let r = Float.random(in: 1.8...3.6)
        let colors = BeamColor.all
        let e = DroneFactory.ring(color: colors[(index + rings.count) % colors.count].ui)
        e.position = SIMD3<Float>(origin.x + cos(th) * r, origin.y + Float.random(in: -0.4...0.6), origin.z + sin(th) * r)
        e.scale = SIMD3<Float>(repeating: 0.01)
        core.root.addChild(e)
        rings.append(Ring(entity: e, phase: 0))
    }

    private func practiceFrame(_ dt: Float, _ pose: ArenaCore.Pose) {
        if case .warmup = state { return }
        for i in rings.indices {
            rings[i].phase = min(1, rings[i].phase + dt * 3)
            let e = rings[i].entity
            e.scale = SIMD3<Float>(repeating: max(0.01, rings[i].phase))
            e.look(at: pose.pos, from: e.position, relativeTo: nil)
            e.position.y += sin(Float(now) * 1.5 + Float(i)) * 0.0015
        }
        if state != .over && practiceEnd > 0 && now >= practiceEnd { endPractice() }
    }

    private func endPractice() {
        state = .over
        trigger = false
        hud.over = true
        hud.aiming = false
        applyZoom()
        award = store.recordPractice(rings: hud.rings)
        SFX.shared.play(.win)
        Music.shared.play(.menu)
    }

    // MARK: - Firing

    private func tryFire(_ pose: ArenaCore.Pose) {
        guard state != .over, state != .perk, !paused else { return }
        if case .warmup = state { return }
        let b = loadout.current
        if !b.isAuto && pressConsumed { return }
        let wasReloading = loadout.isReloading
        switch loadout.fire(now: now, rateMultiplier: engine.fireRateMultiplier) {
        case .busy:
            return
        case .empty:
            pressConsumed = true
            SFX.shared.play(.empty, volume: 0.8)
            if !wasReloading && loadout.isReloading {
                core.weapon.startReload(duration: b.reload(tune: loadout.currentTune))
                SFX.shared.play(named: b.reloadSound, volume: 0.9)
            }
            return
        case .fired:
            break
        }
        pressConsumed = true
        engine.fired()
        let base = Double(b.damage(tune: loadout.currentTune))
        let muzzle = core.muzzle(pose)
        let cone = hud.aiming ? b.spread * 0.4 : b.spread + Float(spreadHeat) * 0.004
        let width: Float = b.cls == .sniper || b.cls == .launcher ? 0.016 : (b.cls == .shotgun ? 0.006 : 0.009)
        for _ in 0..<max(1, b.pellets) {
            let dir = ArenaCore.jitter(pose.fwd, up: pose.up, right: pose.right, cone: b.pellets > 1 ? b.spread : cone)
            castBeam(origin: pose.pos, dir: dir, muzzle: muzzle, power: base, pose: pose, width: width, splash: b.splash)
        }
        core.weapon.fire()
        spreadHeat = min(4, spreadHeat + Double(b.recoil))
        SFX.shared.play(named: b.sound, volume: b.isAuto ? 0.75 : 1)
        if b.cls == .shotgun { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { SFX.shared.play(.pump, volume: 0.7) } }
        Haptics.shared.recoil(b.recoil)
        if loadout.rounds == 0 {
            // auto reload on the last round
            if loadout.startReload(now: now) {
                core.weapon.startReload(duration: b.reload(tune: loadout.currentTune))
                SFX.shared.play(named: b.reloadSound, volume: 0.9)
            }
        }
    }

    private var assist: Float { loadout.current.assist * (hud.aiming ? 0.85 : 1) }

    private func castBeam(origin o: SIMD3<Float>, dir d: SIMD3<Float>, muzzle: SIMD3<Float>, power: Double, pose: ArenaCore.Pose, width: Float, splash: Float) {
        var endDist: Float = 10
        if kind == .practice {
            var best: (Int, Float)? = nil
            for (i, r) in rings.enumerated() where r.phase >= 1 {
                if let t = ArenaCore.rayHit(origin: o, dir: d, center: r.entity.position, radius: 0.27 * assist), t < (best?.1 ?? .infinity) { best = (i, t) }
            }
            if let b = best {
                let i = b.0
                endDist = b.1
                let r = rings.remove(at: i)
                core.burst(at: r.entity.position, color: beamColor, count: 16)
                r.entity.removeFromParent()
                hud.rings += 1
                hud.hitPulse += 1
                engine.droneHit()
                SFX.shared.play(.ring)
                Haptics.shared.hit()
                addRing(pose, index: hud.rings)
            }
            core.beam(from: muzzle, to: o + d * endDist, color: beamColor, width: width)
            return
        }

        var hits: [(Float, Drone)] = []
        for dr in drones where dr.spawnT >= 0.6 {
            if let t = ArenaCore.rayHit(origin: o, dir: d, center: dr.position, radius: dr.hitRadius * assist) { hits.append((t, dr)) }
        }
        hits.sort { $0.0 < $1.0 }
        var orbHit: (Int, Float)? = nil
        for (i, ob) in orbs.enumerated() {
            if let t = ArenaCore.rayHit(origin: o, dir: d, center: ob.entity.position, radius: 0.12 * assist), t < (orbHit?.1 ?? .infinity) { orbHit = (i, t) }
        }
        if let oh = orbHit, oh.1 < (hits.first?.0 ?? .infinity) {
            let i = oh.0, t = oh.1
            let ob = orbs.remove(at: i)
            core.impact(at: ob.entity.position, color: .white)
            ob.entity.removeFromParent()
            engine.orbPopped()
            core.beam(from: muzzle, to: o + d * t, color: beamColor, width: width)
            SFX.shared.play(.impact, volume: 0.5)
            return
        }
        if splash > 0 {
            // launcher: light charge bursts at the first thing it touches (or 6 m out)
            let t = hits.first?.0 ?? 6
            let at = o + d * t
            core.beam(from: muzzle, to: at, color: beamColor, width: width)
            core.explosion(at: at, color: beamColor, big: true)
            SFX.shared.play(.explosionBig)
            Haptics.shared.heavy()
            var any = false
            for dr in drones where simd_distance(dr.position, at) < splash + dr.hitRadius {
                any = true
                damage(dr, Int(power.rounded()), pose: pose, sound: false)
            }
            if any { engine.droneHit(); hud.hitPulse += 1 }
            return
        }
        let pierce = engine.level(.pierce)
        var dmg = power
        for (n, h) in hits.prefix(1 + pierce).enumerated() {
            let t = h.0, dr = h.1
            if n == 0 { endDist = t }
            var amount = dmg
            let eye = dr.parts.eye.position(relativeTo: nil)
            if ArenaCore.rayHit(origin: o, dir: d, center: eye, radius: (dr.boss != nil ? 0.15 : 0.07) * assist) != nil {
                amount *= engine.coreMultiplier
            }
            engine.droneHit()
            core.impact(at: o + d * t, color: beamColor)
            damage(dr, Int(amount.rounded()), pose: pose, sound: n == 0)
            dmg *= 0.6
            endDist = max(endDist, t)
        }
        core.beam(from: muzzle, to: o + d * endDist, color: beamColor, width: width)
    }

    private func damage(_ d: Drone, _ amount: Int, pose: ArenaCore.Pose, sound: Bool) {
        guard d.hp > 0 else { return }
        d.hp -= amount
        d.hits += 1
        d.flashTimer = 0.07
        hud.hitPulse += 1
        if sound { SFX.shared.play(.impact, volume: 0.6); Haptics.shared.hit() }
        let every = engine.stunEvery
        if every > 0 && d.hits % every == 0 { d.stunUntil = now + (d.boss != nil ? 0.8 : 1.6) }
        guard d.hp <= 0 else { return }
        let pos = d.position
        core.explosion(at: pos, color: d.color, big: d.boss != nil)
        SFX.shared.play(d.boss != nil ? .explosionBig : .explosion, volume: 0.9)
        if d.boss != nil {
            engine.bossCleared()
            Haptics.shared.success()
        } else if let k = d.kind {
            engine.droneCleared(k)
        }
        addFeed(store.profile.name, d.name, color: d.boss?.hex ?? d.kind?.hex ?? 0xFFFFFF)
        remove(d)
        let burst = engine.level(.burst)
        if burst > 0 {
            for other in drones where simd_distance(other.position, pos) < 0.9 {
                damage(other, Int(Double(loadout.current.damage(tune: loadout.currentTune)) * 0.5 * Double(burst)), pose: pose, sound: false)
            }
        }
    }

    private func remove(_ d: Drone) {
        d.parts.root.removeFromParent()
        drones.removeAll { $0 === d }
    }

    private func updateTargetLock(_ pose: ArenaCore.Pose) {
        var lock = false
        if kind == .practice {
            lock = rings.contains { ArenaCore.rayHit(origin: pose.pos, dir: pose.fwd, center: $0.entity.position, radius: 0.27 * assist) != nil }
        } else {
            lock = drones.contains { ArenaCore.rayHit(origin: pose.pos, dir: pose.fwd, center: $0.position, radius: $0.hitRadius * assist) != nil }
        }
        if lock != hud.onTarget { hud.onTarget = lock }
    }
}
