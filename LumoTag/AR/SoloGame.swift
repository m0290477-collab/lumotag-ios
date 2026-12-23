import ARKit
import QuartzCore
import RealityKit
import SwiftUI

/// Solo (ship-drone waves + bosses) and Practice (rings) running on the shared arena, with the first-person weapon.
final class SoloGame: ObservableObject {
    enum Kind { case solo, practice, defend, timeAttack, bossRush }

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
        // game feel
        var popups: [ScorePopup] = []
        var damage: [DamageMark] = []
        var streak: StreakCall? = nil
        var combo = 0
        var mult = 1
        var comboFrac: Double = 0
        var powers: [ActivePower] = []
        var toast: ToastNote? = nil
        var missions: [SoloMission] = []
        var shake = 0
        var countdown: Int? = nil
        var letterbox = false
        var slowmo = false
        // round-4 modes
        var coreFrac: Double? = nil
        var modeWave = 0
        var rushIndex = 0
        var elapsed = 0
        var tags = 0
    }

    /// Which solo mode this run plays (Practice has none).
    var mode: SoloModeKind? {
        switch kind {
        case .solo: return .waves
        case .defend: return .defend
        case .timeAttack: return .timeAttack
        case .bossRush: return .bossRush
        case .practice: return nil
        }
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
        var rotorPhase = Float.random(in: 0...6)
        /// Build 8: where it came out of the portal (blends to its flight path while it materialises).
        var emerge: SIMD3<Float>?
        init(parts: DroneFactory.Parts, kind: DroneKind?, boss: BossKind?, uid: Int, hp: Int, theta: Float, radius: Float, height: Float, omega: Float, fire: Double) {
            self.parts = parts; self.kind = kind; self.boss = boss; self.uid = uid; self.hp = hp; self.maxHP = hp
            self.theta = theta; self.radius = radius; self.height = height; self.omega = omega
            self.bob = Float.random(in: 0...6); self.fireTimer = fire
        }
        /// Position in the content root (true room space even while the scope magnifies the view).
        var position: SIMD3<Float> { parts.root.position }
        var hitRadius: Float { parts.radius * (boss != nil ? 1.1 : 1.25) }
        var color: UIColor { UIColor(hex: boss?.hex ?? kind?.hex ?? 0xFFFFFF) }
        var name: String { boss?.name ?? kind?.name ?? "" }
    }

    private struct Orb { let entity: Entity; var vel: SIMD3<Float>; var life: Float; let damage: Int }
    private struct Pickup { let entity: Entity; let kind: PowerUp; var life: Float; var t: Float }
    private struct Ring { let entity: Entity; var phase: Float }

    private enum State: Equatable { case warmup(Double), intro(Double), fighting, between(Double), perk, over }

    /// Not @Published: changes reach SwiftUI through `flushHUD()` (throttled).
    private(set) var hud = HUD()
    @Published private(set) var award: ProfileStore.Award?
    /// Round-4 modes: how the run ended (results card).
    private(set) var outcome: ModeOutcome?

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
    private var state: State = .warmup(3.6)
    private var origin = SIMD3<Float>(0, 0, 0)
    private var buddy: Entity?
    private var buddyTimer: Double = 0
    private var practiceEnd: Double = 0
    // round-4 mode state
    private var modeEnd: Double = 0          // time attack
    private var modeStart: Double = 0        // boss rush clock
    private var defendWave = 0
    private var coreHP = DefendRules.coreHP
    private var corePos = SIMD3<Float>(0, 0, 0)
    private var coreEntity: Entity?
    private var rushIndex = 0
    private var modeTags = 0
    private var modeBosses = 0
    private let seed: UInt64
    private var paused = false
    private var nextUID = 1
    private var feedID = 0
    private var lastRadar: Double = 0
    private var spreadHeat: Double = 0
    private var wasReloading = false
    // game feel state
    private var combo = ComboTracker()
    private(set) var missions: SoloMissions
    private var pickups: [Pickup] = []
    private var powerEnd: [PowerUp: Double] = [:]
    private var popupID = 0
    private var fxID = 0
    private var hurtThisWave = false
    private var slowmoLeft: Float = 0          // real seconds of slow-motion left
    private var lastCountdown: Int? = nil
    private var musicLevel = -1
    private var heartbeatAt: Double = 0
    /// XP before this run (for the results XP bar and unlock reveal).
    let xpBefore: Int
    var bestCombo: Int { combo.best }

    var trigger = false { didSet { if !trigger { pressConsumed = false } } }
    private var pressConsumed = false
    /// Burst weapons: rounds still to fire from the current trigger pull.
    private var burstLeft = 0
    private var portalOpened = false
    var aiming: Bool { hud.aiming }

    init(kind: Kind, store: ProfileStore) {
        self.kind = kind
        self.store = store
        ModelLibrary.preload(ModelLibrary.droneIDs + [store.blaster.model, store.secondary.model])
        self.core = ArenaCore()
        let sd = (kind == .solo ? OnlineSession.current?.seed : nil) ?? UInt64.random(in: 1...999_999)
        self.seed = sd
        self.engine = SoloEngine(seed: sd)
        switch kind {
        case .defend: self.missions = SoloMissions(mode: .defend, seed: sd)
        case .timeAttack: self.missions = SoloMissions(mode: .timeAttack, seed: sd)
        case .bossRush: self.missions = SoloMissions(mode: .bossRush, seed: sd)
        default: self.missions = SoloMissions(seed: sd)
        }
        self.xpBefore = store.profile.xp
        self.loadout = Loadout(primary: store.moddedPrimary, secondary: store.moddedSecondary,
                               tunes: [store.tune(store.blaster.id), store.tune(store.secondary.id)])
        self.beamColor = BeamColor.by(store.profile.colorID).ui
        core.tagEffect = TagEffect(rawValue: store.profile.tagEffect) ?? .spark
        core.weapon.beamColor = beamColor
        core.prewarmFX(colors: [beamColor])
        for w in loadout.weapons { core.weapon.prebuild(w) }
        core.weapon.set(loadout.current, skin: store.skin(for: loadout.current), animated: false)
        core.virtualZoomEnabled = true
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

    /// The screen came back after `stop()` (it was covered): pick the same match up again.
    func resume() {
        guard core.onFrame == nil, state != .over else { return }
        core.onFrame = { [weak self] dt in self?.frame(dt) }
        core.resume()
    }

    func setPaused(_ p: Bool) {
        guard state != .over else { return }
        paused = p
        hud.paused = p
        if p { trigger = false }
        flushHUD(force: true)
    }

    func look(dx: Float, dy: Float) { core.look(dx: dx, dy: dy) }

    // MARK: - Controls

    func toggleAim() {
        hud.aiming.toggle()
        core.weapon.aiming = hud.aiming
        core.aimingDownSights = hud.aiming
        applyZoom()
        Haptics.shared.tap()
    }

    private func applyZoom() {
        let b = loadout.current
        hud.zoom = hud.aiming ? b.zoom : 1
        hud.scope = hud.aiming && b.usesScopeLens
        core.weapon.hidden = hud.scope
        // sniper: magnified lens (camera crop inside the lens only + virtual content); other weapons never zoom
        core.setScope(hud.scope, zoom: b.zoom)
    }

    /// Tilt the weapon to look it over (Inspect button); ignored while reloading / switching.
    func inspect() {
        guard !loadout.isReloading, !hud.aiming else { return }
        core.weapon.inspect()
    }

    func reload() {
        if loadout.startReload(now: now) {
            core.weapon.startReload(duration: loadout.current.reload(tune: loadout.currentTune))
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
        if paused { flushHUD(); return }
        let pose = core.pose()
        // build 9 Online Arena: send the real score, end the run when the 5 minutes are up
        if kind == .solo, let o = OnlineSession.current, state != .over {
            o.tick(score: engine.score, wave: engine.wave, alive: true)
            if o.timeUp { endRun(); return }
        }

        updateFeel(dt, pose)
        switch state {
        case .warmup(let t):
            let left = t - Double(dt)
            // the gate opens on a real wall while the countdown runs (gives tracking time to settle too)
            if !portalOpened && left <= 3.3 {
                portalOpened = true
                core.openPortal(pose)
                hud.banner = L.lang == .ar ? "البوابة تنفتح…" : "PORTAL OPENING…"
            }
            // cinematic 3 · 2 · 1 · GO over the last seconds of warm-up (gives tracking time to settle too)
            let n: Int? = left > 3 ? nil : Int(ceil(left))
            if n != lastCountdown {
                lastCountdown = n
                hud.countdown = n
                hud.letterbox = n != nil && n! > 0
                if let n, n > 0 { SFX.shared.play(.countdownTick); Haptics.shared.tap() }
            }
            if left <= 0 {
                hud.countdown = 0
                hud.letterbox = false
                SFX.shared.play(.go)
                Haptics.shared.heavy()
                if hud.banner == (L.lang == .ar ? "البوابة تنفتح…" : "PORTAL OPENING…") { hud.banner = nil }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.hud.countdown = nil }
                origin = pose.pos
                core.placeFloorMarker(near: pose.pos + simd_normalize(SIMD3<Float>(pose.fwd.x, 0, pose.fwd.z) + 0.0001) * 2.2)
                switch kind {
                case .practice: beginPractice(pose)
                case .solo: startNextWave()
                case .defend: beginDefend(pose)
                case .timeAttack: beginTimeAttack(pose)
                case .bossRush: modeStart = now; startNextRush()
                }
            } else { state = .warmup(left) }
        case .intro(let t):
            let left = t - Double(dt)
            if left <= 0 { state = .fighting; hud.banner = nil } else { state = .intro(left) }
        case .between(let t):
            let left = t - Double(dt)
            if left <= 0 {
                switch kind {
                case .defend: startDefendWave()
                case .bossRush: startNextRush()
                default: startNextWave()
                }
            } else { state = .between(left) }
        case .fighting, .perk, .over:
            break
        }

        if kind == .practice { practiceFrame(dt, pose) } else { soloFrame(dt, pose) }
        loadout.update(now: now)
        // auto-fire (Settings › Controls): fires while the crosshair is on a target
        let auto = GameConfig.settings.autoFire && hud.onTarget && state == .fighting
        if trigger || burstLeft > 0 || auto { tryFire(core.aimPose(), auto: auto && !trigger) }
        core.weapon.setLoaded(loadout.rounds > 0 || loadout.isReloading)
        spreadHeat = max(0, spreadHeat - Double(dt) * 3)
        updateTargetLock(pose)
        if now - lastRadar > 0.1 { lastRadar = now; updateRadar(pose) }
        publish()
    }


    // HUD publishing (build 7): `hud` is mutated freely by game code, but SwiftUI hears about it at most 30 times a
    // second (20 when the phone is hot), never once per bullet / hit / popup.
    private var sentHUD = HUD()
    private var hudThrottle = PublishThrottle(hz: 30)
    private func flushHUD(force: Bool = false) {
        guard hud != sentHUD else { return }
        hudThrottle.interval = core.perf.level == 0 ? 1.0 / 20 : 1.0 / 30
        guard hudThrottle.ready(CACurrentMediaTime(), force: force) else { return }
        sentHUD = hud
        objectWillChange.send()
    }

    private func publish() {
        // the HUD refreshes at most 30 Hz; skip building it on frames that could not publish anyway
        if hudThrottle.last >= 0 && CACurrentMediaTime() - hudThrottle.last < hudThrottle.interval - 0.0005 { return }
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
        combo.update(now: now)
        h.combo = combo.combo
        h.mult = combo.multiplier
        h.comboFrac = (combo.comboLeft(now: now) * 20).rounded() / 20
        h.powers = PowerUp.allCases.compactMap { k in
            guard let e = powerEnd[k], e > now else { return nil }
            return ActivePower(kind: k, frac: ((e - now) / max(0.1, k.duration) * 20).rounded() / 20)
        }
        h.missions = missions.list
        if let b = drones.first(where: { $0.boss != nil }) {
            h.bossName = b.boss?.name
            h.bossFrac = (Double(max(0, b.hp)) / Double(b.maxHP) * 50).rounded() / 50
        } else { h.bossName = nil }
        if kind == .practice { h.timeLeft = max(0, Int(ceil(practiceEnd - now))) }
        switch kind {
        case .timeAttack:
            h.timeLeft = modeEnd > 0 ? max(0, Int(ceil(modeEnd - now))) : Int(TimeAttackRules.duration)
            h.tags = modeTags
        case .defend:
            h.coreFrac = (Double(max(0, coreHP)) / Double(DefendRules.coreHP) * 50).rounded() / 50
            h.modeWave = defendWave
        case .bossRush:
            h.rushIndex = rushIndex
            h.elapsed = modeStart > 0 && state != .over ? Int(now - modeStart) : h.elapsed
        default: break
        }
        wasReloading = r != nil
        hud = h
        flushHUD()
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
        if engine.wave > 0 && !hurtThisWave { missionEvent(.cleanWave) }
        hurtThisWave = false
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
            musicLevel = 2
        } else {
            hud.banner = plan.isSurge && plan.number == 26 ? L.t("solo.surge") : L.f("solo.wave", plan.number)
            SFX.shared.play(.wave)
            Music.shared.play(.match)
            musicLevel = 0
        }
        state = .intro(1.6)
    }

    private func spawn(_ spec: DroneSpec?, _ boss: BossKind?, hp: Int, pose: ArenaCore.Pose) {
        let facing = atan2(pose.fwd.z, pose.fwd.x)
        let theta = facing + Float.random(in: -1.5...1.5)
        let d: Drone
        if let boss {
            let parts = DroneFactory.boss(boss)
            d = Drone(parts: parts, kind: nil, boss: boss, uid: nextUID, hp: hp, theta: facing, radius: parts.grounded ? 3.2 : 3.0, height: 0.45, omega: 0.12, fire: 2.0)
        } else if let spec {
            let parts = DroneFactory.drone(spec.kind)
            if kind == .defend {
                // drones come in from around the core, high, then dive at it
                let th = Float.random(in: 0...(2 * .pi))
                d = Drone(parts: parts, kind: spec.kind, boss: nil, uid: nextUID, hp: spec.hp, theta: th, radius: Float.random(in: 2.4...3.4),
                          height: Float.random(in: 0.9...1.6), omega: Float.random(in: 0.25...0.5) * (Bool.random() ? 1 : -1),
                          fire: spec.kind == .stinger ? spec.kind.fireEvery * Double.random(in: 0.8...1.6) : 999)
            } else {
                let radius = Float.random(in: 2.0...3.4)
                let w = spec.kind.speed / radius * (Bool.random() ? 1 : -1)
                d = Drone(parts: parts, kind: spec.kind, boss: nil, uid: nextUID, hp: spec.hp, theta: theta, radius: radius,
                          height: Float.random(in: -0.35...0.6), omega: w, fire: spec.kind.fireEvery * Double.random(in: 0.8...1.6))
            }
        } else { return }
        nextUID += 1
        d.parts.root.scale = SIMD3<Float>(repeating: 0.01)
        d.parts.root.position = orbitPos(d)
        if core.portal.canSpawn {
            d.emerge = core.portal.center + core.portal.normal * 0.05
            d.parts.root.position = d.emerge!
            core.portal.pulse()
        }
        d.lastPos = d.parts.root.position
        d.waypoint = d.parts.root.position
        core.root.addChild(d.parts.root)
        core.addBlobShadow(under: d.parts.root, size: d.parts.radius * 2.2)
        drones.append(d)
        core.sprite("fx_ring", at: d.parts.root.position, size: d.boss != nil ? 1.6 : 0.6, color: d.color, alpha: 0.9, life: 0.5, grow: 2)
        if d.emerge != nil { SFX.shared.play(.whoosh, volume: 0.45) }
        core.burst(at: d.parts.root.position, color: d.color, count: 10, speed: 0.8, size: 0.012)
    }

    private var waveActive: Bool {
        switch state {
        case .fighting, .intro: return true
        default: return false
        }
    }

    private func orbitPos(_ d: Drone) -> SIMD3<Float> {
        if kind == .defend && d.boss == nil {
            return SIMD3<Float>(corePos.x + cos(d.theta) * d.radius,
                                corePos.y + d.height + sin(Float(now) * 1.4 + d.bob) * 0.05,
                                corePos.z + sin(d.theta) * d.radius)
        }
        if d.parts.grounded {
            // walkers stay on the floor; a slow stomp bob
            let fy = core.floorY ?? (origin.y - 1.35)
            return SIMD3<Float>(origin.x + cos(d.theta) * d.radius,
                                fy + d.parts.halfHeight * max(0.01, d.spawnT) + abs(sin(Float(now) * 2.2 + d.bob)) * 0.012,
                                origin.z + sin(d.theta) * d.radius)
        }
        return SIMD3<Float>(origin.x + cos(d.theta) * d.radius,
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

        let speedScale = Float(1 + 0.025 * Double(engine.wave)) * worldSlow
        for d in drones {
            if d.spawnT < 1 {
                d.spawnT = min(1, d.spawnT + dt * (d.emerge != nil ? 1.2 : 2.6))
                d.parts.root.scale = SIMD3<Float>(repeating: max(0.01, d.emerge != nil ? min(1, 0.35 + d.spawnT) : d.spawnT))
            }
            let stunned = now < d.stunUntil
            if !stunned && state != .over {
                if kind == .defend, d.boss == nil, let k = d.kind {
                    // circle in, lose height, then dive at the core
                    let sp = DefendRules.approachSpeed(k, wave: defendWave) * worldSlow
                    d.radius = max(0, d.radius - dt * sp)
                    d.height = max(0.12, d.height - dt * sp * 0.45)
                    d.theta += d.omega * dt * worldSlow * (k == .dart ? 1.6 : 1)
                    d.parts.root.position = orbitPos(d)
                    if d.radius < 0.3 && d.spawnT >= 1 {
                        hitCore(by: d, kind: k)
                        continue
                    }
                } else if d.kind == .dart {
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
                        engineHurt(12, from: d.position, pose: pose)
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
                var fireEvery = d.boss?.fireEvery ?? d.kind?.fireEvery ?? 0
                if kind == .defend && d.kind != .stinger { fireEvery = 0 }
                if kind == .timeAttack && d.kind != .stinger && d.kind != .bastion { fireEvery = 0 }
                if fireEvery > 0 && state == .fighting {
                    d.fireTimer -= Double(dt)
                    if d.fireTimer <= 0 {
                        d.fireTimer = fireEvery * Double.random(in: 0.8...1.3)
                        fireOrb(from: d, pose: pose)
                    }
                }
            }
            // coming out of the portal: fly from the gate onto the flight path
            if d.spawnT < 1, let e = d.emerge {
                let k = d.spawnT * d.spawnT * (3 - 2 * d.spawnT)
                d.parts.root.position = e + (d.parts.root.position - e) * k
            }
            // face the player and bank into turns
            let p = d.parts.root.position
            let vel = (p - d.lastPos) / max(dt, 0.001)
            d.lastPos = p
            let toCam = simd_normalize(pose.pos - p + 0.0001)
            let side = simd_dot(vel, simd_normalize(simd_cross(toCam, SIMD3<Float>(0, 1, 0)) + 0.0001))
            d.bank += (max(-0.6, min(0.6, side * 0.8)) - d.bank) * min(1, dt * 4)
            if d.parts.grounded {
                d.parts.root.look(at: SIMD3<Float>(pose.pos.x, p.y, pose.pos.z), from: p, relativeTo: core.root)
            } else {
                d.parts.root.look(at: pose.pos, from: p, relativeTo: core.root)
            }
            // rotors: blades spin fast, slow right down when stunned
            if !d.parts.rotors.isEmpty {
                d.rotorPhase += dt * (stunned ? 6 : 48)
                for (i, r) in d.parts.rotors.enumerated() {
                    r.orientation = simd_quatf(angle: d.rotorPhase * (i % 2 == 0 ? 1 : -1), axis: [0, 1, 0])
                }
            }
            if d.parts.grounded {
                d.parts.body?.orientation = simd_quatf(angle: sin(Float(now) * 2.2 + d.bob) * 0.02, axis: [0, 0, 1])
            } else {
                d.parts.body?.orientation = simd_quatf(angle: d.bank, axis: [0, 0, 1]) * simd_quatf(angle: sin(Float(now) * 2 + d.bob) * 0.06, axis: [1, 0, 0])
            }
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
                engineHurt(o.damage, from: p - o.vel * 0.3, pose: pose)
                o.entity.removeFromParent()
                continue
            }
            if o.life <= 0 { o.entity.removeFromParent(); continue }
            let speed = simd_length(o.vel)
            let steer = simd_normalize(simd_normalize(o.vel) + simd_normalize(to) * (0.5 * dt))
            o.vel = steer * speed
            o.entity.position = p + o.vel * dt * worldSlow
            keep.append(o)
        }
        orbs = keep

        // buddy
        if let b = buddy {
            let a = Float(now) * 1.6
            b.position = pose.pos + pose.right * (cos(a) * 0.5) + pose.up * (0.25 + sin(a * 1.3) * 0.06) + pose.fwd * 0.35
            b.look(at: b.position + pose.fwd, from: b.position, relativeTo: core.root)
            buddyTimer -= Double(dt)
            if buddyTimer <= 0, state == .fighting,
               let target = drones.filter({ $0.spawnT >= 1 }).min(by: { simd_distance($0.position, pose.pos) < simd_distance($1.position, pose.pos) }) {
                buddyTimer = max(0.8, 1.9 - 0.3 * Double(engine.level(.buddy)))
                core.beam(from: b.position, to: target.position, color: UIColor(hex: 0x4DFFB0), width: 0.006)
                damage(target, 10 * engine.level(.buddy), pose: pose, sound: false)
            }
        }

        // time attack: keep the room busy, end on the clock
        if kind == .timeAttack && state == .fighting {
            let elapsed = now - (modeEnd - TimeAttackRules.duration)
            while drones.count + spawnQueue.count < TimeAttackRules.maxAlive {
                let k = TimeAttackRules.nextKind(elapsed: elapsed, roll: Double.random(in: 0..<1))
                spawnQueue.append((DroneSpec(kind: k, hp: TimeAttackRules.hp(k, elapsed: elapsed)), nil, TimeAttackRules.hp(k, elapsed: elapsed)))
            }
            if now >= modeEnd { endMode(won: TimeAttackRules.medal(tags: modeTags) >= 1) }
            return
        }
        if let cp = coreEntity {
            if let fy = core.floorY, abs(corePos.y - fy) > 0.01 {
                corePos.y = fy
                cp.position = corePos
            }
            cp.children.first { $0.name == "spin" }?.orientation = simd_quatf(angle: Float(now) * 0.9, axis: [0, 1, 0])
        }

        if state == .fighting && spawnQueue.isEmpty && drones.isEmpty {
            engine.waveClearedBonus()
            orbs.forEach { $0.entity.removeFromParent() }
            orbs.removeAll()
            if kind == .defend {
                missionEvent(.survive)
                if defendWave >= DefendRules.waves {
                    if coreHP * 2 >= DefendRules.coreHP { missionEvent(.coreSafe) }
                    endMode(won: true)
                } else {
                    banner(L.lang == .ar ? "الموجة انصدّت" : "WAVE HELD", sub: "\(defendWave)/\(DefendRules.waves)", color: 0x3DF5FF, sound: .streak)
                    state = .between(2.2)
                }
                return
            }
            if kind == .bossRush {
                rushIndex += 1
                if rushIndex >= BossRushRules.order.count {
                    endMode(won: true)
                } else {
                    engine.heal(BossRushRules.mendBetween)
                    state = .between(2.4)
                }
                return
            }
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
        let start = d.parts.eye.position(relativeTo: core.root)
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

    private func engineHurt(_ amount: Int, from src: SIMD3<Float>? = nil, pose: ArenaCore.Pose? = nil) {
        guard state != .over else { return }
        hud.hurtPulse += 1
        hud.shake += 1
        hurtThisWave = true
        combo.hurt()
        core.post.hurt = 1
        core.weapon.shake(0.8)
        if let src, let pose {
            let v = src - pose.pos
            let ang = atan2(Double(simd_dot(v, pose.right)), Double(simd_dot(v, pose.fwd)))
            fxID += 1
            hud.damage.append(DamageMark(id: fxID, angle: ang))
            let id = fxID
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in self?.hud.damage.removeAll { $0.id == id } }
        }
        SFX.shared.play(.taggedHit, volume: 0.9)
        Haptics.shared.tagged()
        if kind == .timeAttack {
            modeEnd -= TimeAttackRules.hitPenalty
            popup("-\(Int(TimeAttackRules.hitPenalty))s", at: nil, color: 0xFF4A4A, big: true)
            return
        }
        if engine.takeHit(amount) {
            if kind == .solo { endRun() } else { endMode(won: false) }
        }
    }

    private func endRun() {
        core.portal.close()
        state = .over
        trigger = false
        hud.over = true
        hud.banner = nil
        hud.aiming = false
        applyZoom()
        orbs.forEach { $0.entity.removeFromParent() }
        orbs.removeAll()
        pickups.forEach { $0.entity.removeFromParent() }
        pickups.removeAll()
        core.timeScale = 1
        core.post.slowmo = 0
        award = store.recordSolo(wave: engine.wave, score: engine.score, drones: engine.dronesCleared, bosses: engine.bossesBeaten,
                                 fired: engine.beamsFired, landed: engine.hitsLanded)
        if let o = OnlineSession.current, o.playing {
            let top = o.finish(score: engine.score)
            store.recordOnline(score: engine.score, won: top)
            GameCenter.shared.submitOnline(score: engine.score, seconds: now)
        } else {
            GameCenter.shared.submit(mode: .waves, score: engine.score, seconds: now, wave: engine.wave)
        }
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

    // MARK: - Round-4 modes

    /// Defend the Core: a light core on the floor ahead; drones dive at it.
    private func beginDefend(_ pose: ArenaCore.Pose) {
        let fwd = simd_normalize(SIMD3<Float>(pose.fwd.x, 0, pose.fwd.z) + 0.0001)
        let fy = core.floorY ?? (pose.pos.y - 1.35)
        corePos = SIMD3<Float>(pose.pos.x + fwd.x * 1.8, fy, pose.pos.z + fwd.z * 1.8)
        let e = DroneFactory.defenceCore()
        e.position = corePos
        core.root.addChild(e)
        coreEntity = e
        coreHP = DefendRules.coreHP
        core.sprite("fx_ring", at: corePos + SIMD3<Float>(0, 0.05, 0), size: 0.8, color: UIColor(hex: 0x3DF5FF), alpha: 0.9, life: 0.6, grow: 3)
        startDefendWave()
    }

    private func startDefendWave() {
        defendWave += 1
        hurtThisWave = false
        spawnQueue = DefendRules.plan(wave: defendWave).map { ($0, nil, $0.hp) }
        spawnTimer = 0.8
        hud.banner = L.lang == .ar ? "الموجة \(defendWave)/\(DefendRules.waves)" : "WAVE \(defendWave)/\(DefendRules.waves)"
        SFX.shared.play(.wave)
        Music.shared.play(defendWave >= DefendRules.waves ? .boss : .match)
        state = .intro(1.6)
    }

    /// A drone reached the core.
    private func hitCore(by d: Drone, kind k: DroneKind) {
        coreHP -= DefendRules.coreDamage(k)
        core.explosion(at: d.position, color: d.color, big: false, wreck: false)
        core.wreck(d.parts.pieces, at: d.position, power: 0.8)
        core.lightFlash(at: corePos + SIMD3<Float>(0, 0.3, 0), color: UIColor(hex: 0xFF4A4A), intensity: 60000, radius: 2.5, life: 0.3)
        SFX.shared.play(.explosion, volume: 0.9)
        Haptics.shared.warning()
        hud.hurtPulse += 1
        if let ce = coreEntity { DroneFactory.flashCore(ce, frac: Float(max(0, coreHP)) / Float(DefendRules.coreHP)) }
        popup(L.lang == .ar ? "النواة -\(DefendRules.coreDamage(k))" : "CORE -\(DefendRules.coreDamage(k))", at: corePos + SIMD3<Float>(0, 0.4, 0), color: 0xFF4A4A, big: false)
        d.hp = 0
        remove(d)
        if coreHP <= 0 {
            core.explosion(at: corePos + SIMD3<Float>(0, 0.25, 0), color: UIColor(hex: 0x3DF5FF), big: true)
            coreEntity?.isEnabled = false
            endMode(won: false)
        }
    }

    /// Time Attack: 90 s of non-stop drones.
    private func beginTimeAttack(_ pose: ArenaCore.Pose) {
        modeEnd = now + TimeAttackRules.duration
        hud.banner = L.lang == .ar ? "٩٠ ثانية!" : "90 SECONDS!"
        spawnTimer = 0.3
        state = .intro(1.0)
        SFX.shared.play(.go)
    }

    /// Boss Rush: the next boss with its escorts.
    private func startNextRush() {
        guard rushIndex < BossRushRules.order.count else { return }
        origin = core.pose().pos
        let b = BossRushRules.order[rushIndex]
        spawnQueue = [(nil, b, BossRushRules.hp(index: rushIndex))] + BossRushRules.escorts(index: rushIndex).map { ($0, nil, $0.hp) }
        spawnTimer = 0.6
        hud.banner = L.lang == .ar ? "زعيم \(rushIndex + 1)/\(BossRushRules.order.count) · \(b.name)" : "BOSS \(rushIndex + 1)/\(BossRushRules.order.count) · \(b.name)"
        SFX.shared.play(.boss)
        Haptics.shared.heavy()
        Music.shared.play(.boss)
        musicLevel = 2
        state = .intro(1.8)
    }

    /// End of a round-4 mode run: rewards, standings, results card.
    private func endMode(won: Bool) {
        guard state != .over, let m = mode, m != .waves else { return }
        core.portal.close()
        state = .over
        trigger = false
        hud.over = true
        hud.banner = nil
        hud.aiming = false
        applyZoom()
        orbs.forEach { $0.entity.removeFromParent() }
        orbs.removeAll()
        pickups.forEach { $0.entity.removeFromParent() }
        pickups.removeAll()
        core.timeScale = 1
        core.post.slowmo = 0
        var o = ModeOutcome(mode: m, score: engine.score, won: won)
        o.tags = modeTags
        o.bosses = modeBosses
        o.waves = m == .defend ? (won ? DefendRules.waves : max(0, defendWave - 1)) : 0
        o.seconds = m == .bossRush ? now - modeStart : 0
        o.coreLeft = max(0, coreHP)
        outcome = o
        award = store.recordMode(o, drones: engine.dronesCleared, fired: engine.beamsFired, landed: engine.hitsLanded)
        GameCenter.shared.submit(mode: m, score: o.score, seconds: now, wave: o.waves, rushClear: m == .bossRush && won ? o.seconds : nil)
        SFX.shared.play(won ? .win : .lose)
        Music.shared.play(.menu)
    }

    // MARK: - Practice

    private func beginPractice(_ pose: ArenaCore.Pose) {
        core.portal.close()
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
            e.look(at: pose.pos, from: e.position, relativeTo: core.root)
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

    private func tryFire(_ pose: ArenaCore.Pose, auto: Bool = false) {
        guard state != .over, state != .perk, !paused else { burstLeft = 0; return }
        if case .warmup = state { return }
        let b = loadout.current
        // auto-fire holds like a trigger for automatics and taps semi-autos at their own fire rate
        if !b.isAuto && pressConsumed && burstLeft == 0 && !auto { return }
        let wasReloading = loadout.isReloading
        switch loadout.fire(now: now, rateMultiplier: engine.fireRateMultiplier * (active(.rapid) ? 0.55 : 1)) {
        case .busy:
            return
        case .empty:
            pressConsumed = true
            burstLeft = 0
            SFX.shared.play(.empty, volume: 0.8)
            Haptics.shared.dryFire()
            if !wasReloading && loadout.isReloading {
                core.weapon.startReload(duration: b.reload(tune: loadout.currentTune))
            }
            return
        case .fired:
            break
        }
        pressConsumed = true
        if b.isBurst { burstLeft = burstLeft > 0 ? burstLeft - 1 : Blaster.burstCount - 1 }
        engine.fired()
        let base = Double(b.damage(tune: loadout.currentTune)) * (active(.double) ? 2 : 1)
        let muzzle = core.muzzle(pose)
        let cone = hud.aiming ? b.spread * 0.4 : b.spread + Float(spreadHeat) * 0.004
        let width: Float = b.cls == .sniper || b.cls == .launcher ? 0.016 : (b.cls == .shotgun ? 0.006 : 0.009)
        for _ in 0..<max(1, b.pellets) {
            let dir = ArenaCore.jitter(pose.fwd, up: pose.up, right: pose.right, cone: b.pellets > 1 ? b.spread : cone)
            castBeam(origin: pose.pos, dir: dir, muzzle: muzzle, power: base, pose: pose, width: width, splash: b.splash)
        }
        core.weapon.fire()
        spreadHeat = min(4, spreadHeat + Double(b.recoil))
        if b.suppressed { SFX.shared.playMuffled(named: b.sound, volume: b.isAuto ? 0.75 : 1) }
        else { SFX.shared.play(named: b.sound, volume: b.isAuto ? 0.75 : 1) }
        Haptics.shared.fire(b.cls, recoil: b.recoil)
        if loadout.rounds == 0 {
            // auto reload on the last round
            if loadout.startReload(now: now) {
                core.weapon.startReload(duration: b.reload(tune: loadout.currentTune))
            }
        }
    }

    private var hitBuf: [(Float, Drone)] = []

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
            } else if let w = roomHit(o, d) {
                endDist = w.distance
                core.room.impact(w, color: beamColor)
            }
            core.beam(from: muzzle, to: o + d * endDist, color: beamColor, width: width)
            return
        }

        // shooting a power-up collects it
        for (i, pk) in pickups.enumerated() {
            if ArenaCore.rayHit(origin: o, dir: d, center: pk.entity.position, radius: 0.16 * assist) != nil {
                collect(i, pose: pose)
                core.beam(from: muzzle, to: pk.entity.position, color: beamColor, width: width)
                return
            }
        }
        // reused buffer: no per-shot array allocation
        hitBuf.removeAll(keepingCapacity: true)
        for dr in drones where dr.spawnT >= 0.6 {
            if let t = ArenaCore.rayHit(origin: o, dir: d, center: dr.position, radius: dr.hitRadius * assist) { hitBuf.append((t, dr)) }
        }
        if hitBuf.count > 1 { hitBuf.sort { $0.0 < $1.0 } }
        // the real room blocks the shot: anything behind the wall it hit is out of reach
        let wall = roomHit(o, d)
        if let w = wall { hitBuf.removeAll { $0.0 > w.distance } }
        let hits = hitBuf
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
            var t = hits.first?.0 ?? 6
            if let w = wall, w.distance < t {
                t = w.distance
                core.room.impact(w, color: beamColor, heavy: true)
            }
            let at = o + d * t
            core.beam(from: muzzle, to: at, color: beamColor, width: width)
            core.explosion(at: at, color: beamColor, big: true, wreck: false)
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
            let eye = dr.parts.eye.position(relativeTo: core.root)
            var isCore = false
            if ArenaCore.rayHit(origin: o, dir: d, center: eye, radius: (dr.boss != nil ? 0.15 : 0.07) * assist) != nil {
                amount *= engine.coreMultiplier
                isCore = true
            }
            engine.droneHit()
            core.impact(at: o + d * t, color: beamColor)
            if n == 0 { landed(at: o + d * t, core: isCore) }
            damage(dr, Int(amount.rounded()), pose: pose, sound: n == 0)
            dmg *= 0.6
            endDist = max(endDist, t)
        }
        if hits.isEmpty, let w = wall {
            endDist = w.distance
            core.room.impact(w, color: beamColor)
        }
        core.beam(from: muzzle, to: o + d * endDist, color: beamColor, width: width)
    }

    /// The real surface a shot reaches (Settings › Graphics › Room damage; AR only).
    private func roomHit(_ o: SIMD3<Float>, _ d: SIMD3<Float>) -> RoomHit? {
        guard GameConfig.roomDamage, core.isAR else { return nil }
        return core.room.raycast(origin: o, dir: d, maxDist: 12)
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
        core.explosion(at: pos, color: d.color, big: d.boss != nil, wreck: d.boss != nil)
        core.wreck(d.parts.pieces, at: pos, power: d.boss != nil ? 1.5 : 1)
        if d.boss != nil { modeBosses += 1 } else { modeTags += 1 }
        SFX.shared.play(d.boss != nil ? .explosionBig : .explosion, volume: 0.9)
        SFX.shared.play(.tagConfirm, volume: 0.8)
        let before = engine.score
        if d.boss != nil {
            engine.bossCleared()
            Haptics.shared.success()
        } else if let k = d.kind {
            engine.droneCleared(k)
        }
        tagged(d, at: pos, points: engine.score - before)
        addFeed(store.profile.name, d.name, color: d.boss?.hex ?? d.kind?.hex ?? 0xFFFFFF)
        remove(d)
        let burst = engine.level(.burst)
        if burst > 0 {
            for other in drones where simd_distance(other.position, pos) < 0.9 {
                damage(other, Int(Double(loadout.current.damage(tune: loadout.currentTune)) * 0.5 * Double(burst)), pose: pose, sound: false)
            }
        }
    }

    // MARK: - Game feel

    private func active(_ p: PowerUp) -> Bool { (powerEnd[p] ?? 0) > now }

    /// Drones and orbs slow down while Slow Time is active (you don't).
    private var worldSlow: Float { active(.slowmo) ? 0.4 : 1 }

    private func popup(_ text: String, at world: SIMD3<Float>?, color: UInt32, big: Bool) {
        var x: CGFloat = 0.5 + CGFloat.random(in: -0.04...0.04), y: CGFloat = 0.42
        let b = core.view.bounds
        if let w = world, b.width > 0, let pt = core.project(w) {
            x = max(0.08, min(0.92, pt.x / b.width)); y = max(0.12, min(0.85, pt.y / b.height))
        }
        popupID += 1
        let id = popupID
        hud.popups.append(ScorePopup(id: id, text: text, color: color, x: x, y: y, big: big))
        if hud.popups.count > 8 { hud.popups.removeFirst() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in self?.hud.popups.removeAll { $0.id == id } }
    }

    private func banner(_ title: String, sub: String? = nil, color: UInt32 = 0xFFB547, sound: SFX.Sound = .streak) {
        fxID += 1
        let id = fxID
        hud.streak = StreakCall(id: id, title: title, sub: sub, color: color)
        SFX.shared.play(sound, volume: 0.85)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { [weak self] in if self?.hud.streak?.id == id { self?.hud.streak = nil } }
    }

    /// Every landed hit: hit-marker tick, combo, core-hit call-out.
    private func landed(at p: SIMD3<Float>, core isCore: Bool) {
        combo.hit(now: now)
        SFX.shared.play(isCore ? .crit : .hitmark, volume: isCore ? 0.7 : 0.55)
        if isCore {
            popup(L.lang == .ar ? "نواة!" : "CORE!", at: p, color: 0xFFB547, big: false)
            missionEvent(.cores)
        }
    }

    /// A drone or boss destroyed: score popup with the combo multiplier, multi-tags, streaks, missions, drops,
    /// and the slow-motion moment when a boss goes down.
    private func tagged(_ d: Drone, at pos: SIMD3<Float>, points: Int) {
        let mult = combo.multiplier
        let bonus = points * (mult - 1)
        if bonus > 0 { engine.bonus(bonus) }
        popup("+\(points + bonus)" + (mult > 1 ? " ×\(mult)" : ""), at: pos, color: d.boss != nil ? 0xFF4FD8 : 0xFFFFFF, big: true)
        let t = combo.tag(now: now)
        if d.boss != nil {
            missionEvent(.boss)
            banner(L.lang == .ar ? "الزعيم انطفى!" : "BOSS DOWN", sub: d.name, color: 0xFF4FD8, sound: .slowmo)
            startSlowmo(1.3)
        } else if let name = ComboTracker.multiName(t.multi) {
            banner(name, color: t.multi >= 3 ? 0xFF4FD8 : 0xFFB547)
            hud.shake += 1
            if t.multi >= 2 { missionEvent(.multi) }
        } else if let s = ComboTracker.streakName(t.streak) {
            banner(s, color: 0x3DF5FF)
        }
        missionEvent(.tags)
        let roll = Double.random(in: 0..<1), pick = Double.random(in: 0..<1)
        if let p = PowerUp.drop(roll: roll, boss: d.boss != nil, pick: pick) { spawnPickup(p, at: pos) }
    }

    private func startSlowmo(_ seconds: Float) {
        slowmoLeft = seconds
        core.timeScale = 0.25
        core.post.slowmo = 1
        hud.slowmo = true
        hud.letterbox = true
        Music.shared.duck(for: Double(seconds) + 0.3)
        Haptics.shared.heavy()
    }

    private func missionEvent(_ k: SoloMission.Kind) {
        for m in missions.record(k) {
            engine.bonus(m.reward)
            fxID += 1
            let id = fxID
            hud.toast = ToastNote(id: id, title: L.lang == .ar ? "مهمة منجزة · +\(m.reward)" : "MISSION COMPLETE · +\(m.reward)", detail: m.title)
            SFX.shared.play(.mission)
            Haptics.shared.success()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in if self?.hud.toast?.id == id { self?.hud.toast = nil } }
        }
    }

    private func spawnPickup(_ kind: PowerUp, at p: SIMD3<Float>) {
        let e = DroneFactory.powerUp(kind)
        e.position = p
        core.root.addChild(e)
        pickups.append(Pickup(entity: e, kind: kind, life: 11, t: 0))
        core.sprite("fx_ring", at: p, size: 0.3, color: UIColor(hex: kind.hex), alpha: 0.9, life: 0.4, grow: 2.2)
    }

    private func collect(_ i: Int, pose: ArenaCore.Pose) {
        let pk = pickups.remove(at: i)
        let c = UIColor(hex: pk.kind.hex)
        core.burst(at: pk.entity.position, color: c, count: 18, speed: 1.2)
        core.lightFlash(at: pk.entity.position, color: c, intensity: 40000, radius: 2, life: 0.3)
        pk.entity.removeFromParent()
        switch pk.kind {
        case .shield: engine.heal(30)
        default: powerEnd[pk.kind] = now + pk.kind.duration
        }
        popup(pk.kind.name, at: nil, color: pk.kind.hex, big: true)
        SFX.shared.play(.powerup)
        Haptics.shared.success()
        missionEvent(.pickups)
    }

    /// Per-frame feel: slow-motion clock (real time), pick-ups, low-shield heartbeat, adaptive music.
    private func updateFeel(_ dt: Float, _ pose: ArenaCore.Pose) {
        if slowmoLeft > 0 {
            slowmoLeft -= dt / max(0.05, core.timeScale)
            if slowmoLeft <= 0 {
                core.timeScale = 1
                hud.slowmo = false
                hud.letterbox = false
            }
        }
        if !hud.slowmo && core.post.slowmo > 0 { core.post.slowmo = max(0, core.post.slowmo - dt * 2.5) }
        var keep: [Pickup] = []
        var collectAt: Int? = nil
        for var pk in pickups {
            pk.life -= dt
            pk.t += dt
            if pk.life <= 0 { pk.entity.removeFromParent(); continue }
            // drift toward you and bob; walking into it collects it too
            let to = pose.pos - pk.entity.position
            if collectAt == nil && simd_length(to) < 0.45 { collectAt = keep.count; keep.append(pk); continue }
            pk.entity.position += simd_normalize(to) * dt * 0.12
            pk.entity.position.y += sin(pk.t * 3) * 0.002
            pk.entity.orientation = simd_quatf(angle: pk.t * 2, axis: [0, 1, 0])
            if pk.life < 3 { pk.entity.isEnabled = Int(pk.life * 8) % 2 == 0 }
            keep.append(pk)
        }
        pickups = keep
        if let ci = collectAt { collect(ci, pose: pose) }
        guard kind == .solo, state != .over else { return }
        if engine.shield < 30 && now - heartbeatAt > 1.05 {
            heartbeatAt = now
            SFX.shared.play(.heartbeat, volume: 0.8)
        }
        let boss = drones.contains { $0.boss != nil }
        let level = boss ? 2 : ((engine.shield < 35 || drones.count >= 8) ? 1 : 0)
        if level != musicLevel, state == .fighting {
            musicLevel = level
            Music.shared.intensity(level)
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
