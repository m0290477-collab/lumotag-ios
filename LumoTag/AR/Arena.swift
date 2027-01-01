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
    /// Behind or outside the screen (an edge arrow points to it).
    var offscreen = false
    /// Direction on screen from the centre (radians, 0 = right, positive = down), for the edge arrow.
    var angle: Double = 0
    /// Bearing relative to where the player looks (radians, 0 = ahead, positive = right) + distance, for the radar.
    var bearing: Double = 0
    var distance: Double = 0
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
    // build 37
    var overheats = false
    var overheated = false
    var weaponName = ""
    var dodgeReady: Double = 1
    var canSwitch = false
    // build 39
    var objective = ""
    var timed = false
    // build 41: charge beam charge (0...1, 0 = not charging) and the minigun's spin
    var charge: Double = 0
    var spin: Double = 0
}

/// What the HUD shows when a shot lands.
struct HitEvent {
    let point: CGPoint
    let damage: Int
    let kill: Bool
    let crit: Bool
    let points: Int
}

enum Tracking: Equatable {
    case initializing, normal, limited(String), lost
    var ok: Bool { self == .normal }
    var text: String {
        switch self {
        case .initializing: return T("Scanning the room…", "جاري مسح الغرفة…")
        case .normal: return ""
        case .limited(let r): return r
        case .lost: return T("Tracking lost", "ضاع التتبع")
        }
    }
}

/// One match in the real room: ARKit world tracking (no scene mesh, no people occlusion), drones that fly around the
/// player, the held weapon with first-person hands, beams, sparks and debris (pooled). Pure rules live in
/// MatchLogic; this class moves things and reports what happened. Build 37: ARSessionDelegate (tracking indicator,
/// recalibrate, interruptions), pooled FX, 8 laser weapons, dodge, weapon switch, scorch marks.
final class Arena: NSObject, ObservableObject, ARSessionDelegate {
    @Published private(set) var hud = HUDState()
    @Published private(set) var tags: [DroneTag] = []
    @Published private(set) var ready = false
    @Published private(set) var tracking: Tracking = .initializing
    @Published private(set) var fps = 0

    var onKill: ((CGPoint, Int) -> Void)?
    var onHit: ((HitEvent) -> Void)?
    var onDamage: ((Double) -> Void)?
    var onOver: (() -> Void)?
    var onInterrupted: (() -> Void)?
    var onCallout: ((String) -> Void)?
    /// Settings > Accessibility > Sound captions (build 38): short text for important sounds.
    var onCaption: ((String) -> Void)?
    /// Metres to what is under the crosshair (scope read-out), 0 = nothing.
    @Published private(set) var range: Int = 0

    let logic: MatchLogic
    let skin: Skin
    var settings = GameSettings()
    /// Cosmetics worn for this match (beam colour override, hit/kill colours, glove tint).
    var beamOverride: SIMD3<Float>?
    /// Build 40 laser trail colour (store cosmetic).
    var trailColor: SIMD3<Float>?
    var hitColor: SIMD3<Float> = [1, 0.62, 0.2]
    var killColor: SIMD3<Float> = [1, 0.55, 0.15]
    var gloveTint: UIColor?
    /// The other weapon the switch button swaps to.
    var secondary: (Weapon, Skin)?
    private var current: (Weapon, Skin)
    private(set) var arView: ARView?
    private var sub: Cancellable?
    private lazy var world = AnchorEntity(world: .zero)
    private lazy var fx = FX37(world: world)
    private var vm: Viewmodel37
    private var playing = false
    private var now: Double = 0
    private var hudClock: Double = 0
    private var tagClock: Double = 0
    private var fpsClock: Double = 0
    private var fpsFrames = 0
    private var trackingBad: Double = 0
    private var replaceDrones = false
    private var lastCallout: Double = -10
    private var lastScorch: Double = -10
    private var slowmo: Double = 0
    private var dodgeLeft: Double = 0
    private var dodgeCooldown: Double = 0
    private var hurtCooldown: Double = 0
    private var lastCamPos: SIMD3<Float> = .zero
    private var walkSpeed: Float = 0
    private(set) var triggerDown = false
    private var latch = false
    private var burstLeft = 0
    /// Build 41 fire classes: minigun spin (0...1), when the charge beam started charging, the rifle's burst count and
    /// rest, the time of the last class shot.
    private var spin: Double = 0
    private var chargeFrom: Double?
    private var autoBurst = 0
    private var burstRestUntil: Double = 0
    private var lastClassShot: Double = -10
    static let dodgeTime: Double = 0.45
    static let dodgeRecharge: Double = 2.5

    private struct Drone {
        let id: Int
        let entity: Entity
        let enemy: MatchLogic.Enemy
        var hp: Int
        let maxHP: Int
        var center: SIMD3<Float>
        var target: SIMD3<Float>
        var phase: Float
        let orbit: Float
        let speed: Float
        var fireIn: Double
        var born: Double
        var moveIn: Double
        var rotors: [Entity]
        var flash: Float = 0
        /// Hit sphere (m) from the model size at its drawn scale.
        var radius: Float = 0.34
        /// Build 41 enemy kind (owner 20:31 PST: every mode its own enemies), shield hits left, boss phase 2,
        /// dodge cooldown (VS Bots darts), the flashing core of a kamikaze.
        var kind: Foe41 = .drone
        var shieldLeft = 0
        var phase2 = false
        var dodgeIn: Double = 0
        var pos: SIMD3<Float> { entity.position(relativeTo: nil) }
        var isBoss: Bool { if case .boss = enemy { return true }; return false }
    }
    private struct Orb { let entity: ModelEntity; var vel: SIMD3<Float>; var life: Float; var dodged: Bool }
    /// Build 41: slow homing missiles (walkers, phase-2 bosses, Survival); shoot them down or dodge.
    private struct Missile { let entity: Entity; var vel: SIMD3<Float>; var life: Float; var dodged: Bool }
    private var missiles: [Missile] = []
    private var missileClock: Double = 0

    private var drones: [Drone] = []
    private var orbs: [Orb] = []
    private var orbPool: [ModelEntity] = []
    private var nextID = 1

    static var arAvailable: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        if GameCenter.disabled { return false }
        return ARWorldTrackingConfiguration.isSupported
        #endif
    }

    init(mode: GameMode, weapon: Weapon, skin: Skin, level: Int = 1) {
        logic = MatchLogic(mode: mode, weapon: weapon, level: level)
        self.skin = skin
        current = (weapon, skin)
        vm = Viewmodel37(weapon: weapon)
        super.init()
        hud = state()
    }

    private var beamColor: SIMD3<Float> { beamOverride ?? logic.weapon.beam }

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
        let key = DirectionalLight()
        key.light.intensity = 1_400
        key.light.color = UIColor(red: 1, green: 0.95, blue: 0.88, alpha: 1)
        key.look(at: [0, 0, -1], from: [0.4, 0.8, 0.3], relativeTo: nil)
        cam.addChild(key)
        // build 38: a soft fill from the lower left so the arms and the gun's shadow side are not flat black
        let fill = DirectionalLight()
        fill.light.intensity = 420
        fill.light.color = UIColor(red: 0.82, green: 0.88, blue: 1, alpha: 1)
        fill.look(at: [0, 0, -1], from: [-0.6, -0.4, 0.2], relativeTo: nil)
        cam.addChild(fill)
        vm.reduceMotion = settings.reduceMotion
        vm.size = Float(settings.weaponSize)
        vm.distance = Float(settings.weaponDistance)
        vm.steady = settings.steadyAim
        vm.sensitivity = Float(settings.sensitivity)
        vm.zoom = Float(Self.zoom(for: logic.weapon))
        vm.load(logic.weapon, skin: skin, glove: gloveTint, simple: Quality.shared.tier == .saver)
        fx.beamScale = Tiers.fxScale(logic.weapon.tier)
        fx.trailColor = trailColor
        cam.addChild(vm.root)
        fx.prewarm()
        sub = v.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in self?.update(e.deltaTime) }
        v.session.delegate = self
        arView = v
        return v
    }

    /// Camera zoom while aiming (build 39, owner: zoom blurred the picture): rifles and pistols 1.15x (the gun moves to the
    /// sight line instead), the sniper 2.5x with its scope. The ARKit picture is never more than ~2.5x digitally enlarged.
    static func zoom(for w: Weapon) -> Double { w.scoped ? 2.5 : 1.15 }
    private static var sharp = false
    private static func videoFormat(fps: Int, tier: QualityTier) -> ARConfiguration.VideoFormat? {
        let all = ARWorldTrackingConfiguration.supportedVideoFormats.filter { $0.framesPerSecond == fps }
        let wide = all.filter { $0.captureDeviceType == .builtInWideAngleCamera }
        let list = (wide.isEmpty ? all : wide).sorted { $0.imageResolution.width < $1.imageResolution.width }
        let want: CGFloat = tier == .high ? 1920 : 1280
        // build 39: a scoped weapon zooms, so it gets the largest picture the phone offers at this frame rate
        if sharp && tier != .saver, let big = list.last, big.imageResolution.width > want { return big }
        return list.first { $0.imageResolution.width >= want } ?? list.last
    }

    private func makeConfig(_ tier: QualityTier) -> ARWorldTrackingConfiguration {
        let c = ARWorldTrackingConfiguration()
        c.planeDetection = []
        c.environmentTexturing = tier.reflections ? .automatic : .none
        c.isLightEstimationEnabled = true
        c.isAutoFocusEnabled = true
        if let f = Self.videoFormat(fps: Quality.shared.matchFPS, tier: tier) { c.videoFormat = f }
        return c
    }

    /// Starts the camera while the gate plays (assets warm up meanwhile).
    func start() {
        _ = makeView()
        SFX.shared.preload([logic.weapon.sound, "explosion", "explosion_big", "impact", "drone_shot", "tagged_hit", "empty", "foley_mag_in", "foley_charge"]
                           + (secondary.map { [$0.0.sound] } ?? []))
        Self.sharp = logic.weapon.scoped || (secondary?.0.scoped ?? false)
        guard let v = arView else { ready = true; tracking = .normal; return }
        // the camera format is chosen once per match (a mid-match change made the picture hitch); hot phones only
        // lose effects live, through the quality tier budgets
        v.session.run(makeConfig(Quality.shared.tier), options: [.resetTracking, .removeExistingAnchors])
        _ = Models.mesh("d_scout")
        _ = Models.mesh("d_boss")
    }

    func begin() {
        playing = true
        hud = state()
    }

    func setPaused(_ p: Bool) {
        playing = !p && !logic.over
        setTrigger(false)
    }

    /// Re-starts world tracking from here (tracking lost / drifted). Drones are placed again around the player.
    func recalibrate() {
        guard let v = arView else { return }
        v.session.run(makeConfig(Quality.shared.tier), options: [.resetTracking])
        tracking = .initializing
        replaceDrones = true
    }

    /// Leaves the match: the AR session is paused and everything is released. Always called outside the
    /// SceneEvents.Update callback (the match end is deferred to the next run-loop turn).
    func stop() {
        playing = false
        triggerDown = false
        sub?.cancel(); sub = nil
        if let v = arView {
            v.session.delegate = nil
            v.session.pause()
            for a in Array(v.scene.anchors) { v.scene.removeAnchor(a) }
        }
        fx.clear()
        drones.removeAll(); orbs.removeAll(); orbPool.removeAll(); missiles.removeAll()
        arView = nil
    }

    // MARK: - ARSessionDelegate (main queue)

    func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        let t: Tracking
        switch camera.trackingState {
        case .normal: t = .normal
        case .notAvailable: t = .lost
        case .limited(let r):
            switch r {
            case .initializing: t = .initializing
            case .relocalizing: t = .limited(T("Finding your room again…", "جاري التعرف على الغرفة…"))
            case .excessiveMotion: t = .limited(T("Move more slowly", "تحرك بشويش"))
            case .insufficientFeatures: t = .limited(T("Point at a lit, textured area", "وجّه الكاميرا لمكان مضوي وبي تفاصيل"))
            @unknown default: t = .limited(T("Tracking limited", "التتبع ضعيف"))
            }
        @unknown default: t = .limited(T("Tracking limited", "التتبع ضعيف"))
        }
        DispatchQueue.main.async { if self.tracking != t { self.tracking = t } }
    }

    func sessionWasInterrupted(_ session: ARSession) {
        DispatchQueue.main.async { self.setTrigger(false); self.onInterrupted?() }
    }

    func sessionInterruptionEnded(_ session: ARSession) {
        DispatchQueue.main.async { self.replaceDrones = true }
    }

    func session(_ session: ARSession, didFailWithError error: Error) {
        DispatchQueue.main.async { self.tracking = .lost; self.onInterrupted?() }
    }

    // MARK: - Input

    /// FIRE pressed / released (both fire buttons). Quick taps always fire (latch); single / burst modes.
    func setTrigger(_ down: Bool) {
        if down && !triggerDown {
            latch = true
            burstLeft = settings.fireMode == 2 ? 3 : (settings.fireMode == 1 ? 1 : 0)
        }
        triggerDown = down && playing
        if !down && settings.fireMode == 0 { burstLeft = 0 }
    }

    func tapReload() {
        logic.reload()
        if logic.reloading { SFX.shared.play(logic.weapon.overheats ? "foley_charge" : "foley_mag_in", volume: 0.8) }
    }

    func dodge() {
        guard playing, dodgeCooldown <= 0 else { return }
        dodgeLeft = Self.dodgeTime
        dodgeCooldown = Self.dodgeRecharge
        // lean away from the nearest incoming orb (else to a random side)
        var dir: Float = Bool.random() ? 1 : -1
        if let o = orbs.min(by: { simd_length($0.entity.position(relativeTo: nil) - cameraPos) < simd_length($1.entity.position(relativeTo: nil) - cameraPos) }) {
            let right = simd_normalize(simd_cross(cameraFwd, [0, 1, 0]))
            dir = simd_dot(o.entity.position(relativeTo: nil) - cameraPos, right) > 0 ? -1 : 1
        }
        vm.dodge(dir: dir)
        Haptics.shared.dodge()
        SFX.shared.play("foley_charge", volume: 0.5)
        hud = state()
    }

    func inspect() { vm.inspect() }

    /// Zoom / aim-down-sights button held (build 38): the view zooms (sniper 4x scope, others 1.5-2x) and the gun comes
    /// to the middle; the crosshair ray, hits and beams are unchanged (the zoom is around the screen centre).
    func setAim(_ on: Bool) { aiming = on && playing }
    private(set) var aiming = false

    func switchWeapon() {
        guard playing || !logic.over, let next = secondary, logic.switchLeft <= 0 else { return }
        secondary = current
        current = next
        logic.switchWeapon(next.0)
        SFX.shared.play("foley_charge", volume: 0.7)
        SFX.shared.preload([next.0.sound])
        let glove = gloveTint, simple = Quality.shared.tier == .saver
        vm.beginSwitch { [weak self] in self?.vm.load(next.0, skin: next.1, glove: glove, simple: simple); self?.vm.zoom = next.0.zoom }
        hud = state()
    }

    // MARK: - Frame

    private var cameraPos: SIMD3<Float> = .zero
    private var cameraFwd: SIMD3<Float> = [0, 0, -1]

    private func update(_ dtRaw: TimeInterval) {
        var dt = min(dtRaw, 1.0 / 20)
        now += dt
        guard let v = arView else { return }
        let m = v.cameraTransform.matrix
        cameraPos = SIMD3<Float>(m.columns.3.x, m.columns.3.y, m.columns.3.z)
        cameraFwd = simd_normalize(-SIMD3<Float>(m.columns.2.x, m.columns.2.y, m.columns.2.z))
        let moved = simd_length(cameraPos - lastCamPos)
        lastCamPos = cameraPos
        let yawNow = atan2(cameraFwd.x, -cameraFwd.z), pitchNow = asin(max(-1, min(1, cameraFwd.y)))
        var dyaw = yawNow - lastYaw
        if dyaw > .pi { dyaw -= 2 * .pi } else if dyaw < -.pi { dyaw += 2 * .pi }
        let idt = Float(1 / max(dt, 0.001))
        turnRate = turnRate * 0.8 + SIMD2<Float>(dyaw * idt, (pitchNow - lastPitch) * idt) * 0.2
        lastYaw = yawNow; lastPitch = pitchNow
        walkSpeed = walkSpeed * 0.9 + (moved / Float(max(dt, 0.001))) * 0.1
        if !ready, tracking.ok { ready = true }
        // fps read-out
        fpsFrames += 1
        fpsClock += dtRaw
        if fpsClock >= 0.5 { let f = Int((Double(fpsFrames) / fpsClock).rounded()); fpsFrames = 0; fpsClock = 0; if settings.showFPS && f != fps { fps = f } }
        let w = logic.weapon
        let reloadU: Float = logic.reloading ? Float(1 - logic.reloadLeft / max(0.01, w.overheats ? w.reload : w.reload)) : 0
        let adsTarget: Float = aiming ? 1 : 0
        vm.ads += (adsTarget - vm.ads) * min(1, Float(dt) * 12)
        vm.update(dt: Float(dt), reload: reloadU, speed: walkSpeed, overheated: logic.overheated, turn: turnRate)
        fx.update(Float(dt))
        guard playing else { return }
        // tracking lost: the world stops (drones freeze) until tracking is back
        if !tracking.ok {
            trackingBad += dt
            if trackingBad > 0.4 { return }
        } else {
            trackingBad = 0
            if replaceDrones { replaceDrones = false; placeAgain() }
        }
        if slowmo > 0 { slowmo -= dt; dt *= 0.3 }
        dodgeLeft = max(0, dodgeLeft - dt)
        dodgeCooldown = max(0, dodgeCooldown - dt)
        hurtCooldown = max(0, hurtCooldown - dt)
        let wasHot = logic.overheated
        logic.tick(dt)
        if logic.ladderChanged {
            logic.ladderChanged = false
            let w = logic.weapon
            vm.beginSwitch { [weak self] in
                guard let self else { return }
                self.vm.zoom = Float(Self.zoom(for: w))
                self.vm.load(w, skin: Catalog.skin(w.defaultSkin), glove: self.gloveTint, simple: Quality.shared.tier == .saver)
                self.fx.beamScale = Tiers.fxScale(w.tier)
            }
            SFX.shared.preload([w.sound])
            onCallout?(w.name)
        }
        // build 41 (owner items 15 / 15b): every fire class has its own trigger rule (semi, burst, auto, spin-up spray,
        // scatter, hold-to-charge, stream, sniper, orb, homing)
        let fc = FireClass41.of(logic.weapon)
        if fc == .spray { spin = triggerDown ? min(1, spin + dt / Arsenal41.spinUp) : max(0, spin - dt * 1.5) } else { spin = 0 }
        if !triggerDown { autoBurst = 0 }
        if fc == .charge {
            chargeTick()
        } else if (triggerDown || latch || burstLeft > 0) && logic.canFire(now: now) && classReady(fc) {
            if settings.fireMode == 0 { if latch || (triggerDown && fc.holdRepeats) { shootClass(fc) } } else if burstLeft > 0 { burstLeft -= 1; shootClass(fc) }
            latch = false
        } else if triggerDown && logic.ammo == 0 && !logic.reloading && now - lastEmpty > 0.4 {
            lastEmpty = now
            SFX.shared.play("empty", volume: 0.6)
        }
        if !wasHot && logic.overheated {
            Haptics.shared.overheat(); SFX.shared.play("empty", volume: 0.7)
            if settings.captions { onCaption?(T("[Overheated hiss]", "[صوت سخونة]")) }
        }
        spawnIfNeeded()
        moveDrones(Float(dt))
        moveOrbs(Float(dt))
        moveMissiles(Float(dt))
        hudClock += dt
        if hudClock > 1.0 / 12 { hudClock = 0; let s = state(); if s != hud { hud = s } }
        tagClock += dt
        if tagClock > 1.0 / 12 { tagClock = 0; publishTags(v) }
        if logic.over { finish() }
    }
    private var lastEmpty: Double = -10
    private var lastYaw: Float = 0
    private var lastPitch: Float = 0
    private var turnRate = SIMD2<Float>(0, 0)
    /// Drones are drawn 1.7x (build 39: they fly 6-12 m away, so they are bigger to read as clear robots, not dots).
    static let droneScale: Float = 1.7
    /// Build 39 distances: spawn 6-12 m (bosses 8-12 m); they come closer over time but never nearer than `minNear`.
    static let spawnFar: ClosedRange<Float> = 6.0...12.0
    static let bossFar: ClosedRange<Float> = 8.0...12.0
    static let minNear: Float = 4.0
    /// Distance a drone picks for its next move: a little closer than now (it approaches), never under 4 m.
    static func nextDistance(current: Float, boss: Bool, u: Float) -> Float {
        let step = 0.4 + u * 1.6
        let back = u > 0.8          // sometimes it backs off again
        let d = back ? current + step : current - step
        return max(boss ? 5.0 : minNear, min(12, d))
    }

    private func finish() {
        guard playing else { return }
        playing = false
        triggerDown = false
        hud = state()
        // never tear the session down from inside the scene update callback
        DispatchQueue.main.async { [weak self] in self?.onOver?() }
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
        s.overheats = logic.weapon.overheats
        s.overheated = logic.overheated
        s.weaponName = logic.weapon.name
        s.dodgeReady = 1 - dodgeCooldown / Self.dodgeRecharge
        s.canSwitch = secondary != nil && logic.mode != .ladder && logic.mode != .sniperDuel
        s.objective = logic.objective
        s.timed = logic.timeLeft != nil
        if let from = chargeFrom { s.charge = max(0.05, min(1, ((now - from) / Arsenal41.chargeTime * 20).rounded() / 20)) }
        s.spin = (spin * 10).rounded() / 10
        return s
    }

    private func publishTags(_ v: ARView) {
        var out: [DroneTag] = []
        let right = simd_normalize(simd_cross(cameraFwd, [0, 1, 0]))
        let size = v.bounds.size
        for d in drones {
            let p = d.pos
            let to = p - cameraPos
            let dist = simd_length(to)
            let flatF = simd_normalize(SIMD3<Float>(cameraFwd.x, 0, cameraFwd.z) + SIMD3<Float>(0.0001, 0, 0))
            let flatT = simd_normalize(SIMD3<Float>(to.x, 0, to.z) + SIMD3<Float>(0.0001, 0, 0))
            let bearing = atan2(Double(simd_dot(flatT, right)), Double(simd_dot(flatT, flatF)))
            var tag = DroneTag(id: d.id, point: .zero, meters: max(1, Int(dist.rounded())), boss: d.isBoss, hp: Double(d.hp) / Double(d.maxHP),
                               bearing: bearing, distance: Double(dist))
            let ahead = simd_dot(simd_normalize(to), cameraFwd) > 0.2
            let top = p + SIMD3<Float>(0, d.isBoss ? 0.45 : 0.28, 0)
            if ahead, let pt = v.project(top), pt.x > 0, pt.y > 0, pt.x < size.width, pt.y < size.height {
                tag.point = pt
            } else {
                tag.offscreen = true
                let sx = Double(simd_dot(to, right)), sy = Double(-to.y)
                tag.angle = ahead ? atan2(sy, sx) : atan2(sy * 0.3, sx >= 0 ? max(0.4, abs(sx)) : -max(0.4, abs(sx)))
            }
            out.append(tag)
        }
        if out != tags { tags = out }
        // scope / zoom range read-out: nearest drone on the crosshair ray, else the real surface there
        let (o, dir) = centerRay()
        var r: Float = 0
        for d in drones {
            if let h = Self.rayHit(origin: o, dir: dir, center: d.pos, radius: d.radius, maxDist: 60), r == 0 || h.t < r { r = h.t }
        }
        if r == 0, aiming, let hit = v.raycast(from: CGPoint(x: v.bounds.midX, y: v.bounds.midY), allowing: .estimatedPlane, alignment: .any).first {
            let tt = hit.worldTransform
            r = simd_length(SIMD3<Float>(tt.columns.3.x, tt.columns.3.y, tt.columns.3.z) - cameraPos)
        }
        let m = Int(r.rounded())
        if m != range { range = m }
    }

    // MARK: - Weapon

    /// The ray through the crosshair (the exact screen centre), in world space.
    private func centerRay() -> (o: SIMD3<Float>, d: SIMD3<Float>) {
        if let v = arView, let r = v.ray(through: CGPoint(x: v.bounds.midX, y: v.bounds.midY)) {
            return (r.origin, simd_normalize(r.direction))
        }
        return (cameraPos, cameraFwd)
    }

    /// Build 38 (owner 11:52 PST: "the crosshair is in one place, the beam goes somewhere else"): a shot hits ONLY what is
    /// on the ray through the crosshair (drone hit sphere = its model size), nearest first; the beam is drawn from the
    /// muzzle to that exact hit point. Aim help is off by default; when switched on it only widens the sphere a little.
    static func rayHit(origin o: SIMD3<Float>, dir d: SIMD3<Float>, center c: SIMD3<Float>, radius r: Float, maxDist: Float) -> (t: Float, perp: Float)? {
        let to = c - o
        let t = simd_dot(to, d)
        guard t > 0.15, t < maxDist else { return nil }
        let perp = simd_length(to - d * t)
        guard perp <= r else { return nil }
        return (t - sqrt(max(0, r * r - perp * perp)), perp)
    }

    // MARK: - Build 41 fire classes

    private func classReady(_ fc: FireClass41) -> Bool {
        switch fc {
        case .spray: return now - lastClassShot >= Arsenal41.sprayInterval(logic.weapon, spin: spin)
        case .burst: return settings.fireMode != 0 || now >= burstRestUntil
        default: return true
        }
    }

    private func shootClass(_ fc: FireClass41) {
        lastClassShot = now
        switch fc {
        case .scatter: fireScatter()
        case .spray: fire(spread: aiming ? Arsenal41.spray * 0.4 : Arsenal41.spray)
        case .homing: fire(lock: Arsenal41.homingCone)
        case .burst:
            fire()
            if settings.fireMode == 0 {
                autoBurst += 1
                if autoBurst >= 3 { autoBurst = 0; burstRestUntil = now + Arsenal41.burstRest }
            }
        default: fire()
        }
    }

    /// Charge beam: press starts charging, release fires (a quick tap fires a weak shot).
    private func chargeTick() {
        if triggerDown {
            if chargeFrom == nil && logic.canFire(now: now) {
                chargeFrom = now
                SFX.shared.play("foley_charge", volume: 0.7)
                Haptics.shared.tick()
            }
        } else if let from = chargeFrom {
            chargeFrom = nil
            if logic.canFire(now: now) { fire(damageK: Float(Arsenal41.chargeK(now - from))) }
        } else if latch && logic.canFire(now: now) {
            fire(damageK: Float(Arsenal41.chargeMin))
        }
        latch = false
    }

    /// A direction inside a cone of `degrees` around `d` (spray and pellets).
    static func jitter(_ d: SIMD3<Float>, degrees: Float) -> SIMD3<Float> {
        var r = simd_cross(d, SIMD3<Float>(0, 1, 0))
        if simd_length(r) < 0.01 { r = SIMD3<Float>(1, 0, 0) }
        r = simd_normalize(r)
        let u = simd_normalize(simd_cross(r, d))
        let a = Float.random(in: 0..<(2 * Float.pi))
        let m = tan(degrees * Float.pi / 180) * sqrt(Float.random(in: 0...1))
        return simd_normalize(d + (r * cos(a) + u * sin(a)) * m)
    }

    /// Scatter laser: seven pellets; each drone takes the pellets that hit it (less from far away).
    private func fireScatter() {
        let w = logic.weapon
        logic.fired(now: now)
        SFX.shared.play(w.sound, volume: min(1, 0.85 + Float(w.tier) * 0.05))
        if w.tier >= 2 { SFX.shared.play("impact", volume: 0.2 + Float(w.tier) * 0.05) }
        Haptics.shared.shot(heavy: true)
        vm.fired()
        let (o, d0) = centerRay()
        let from = vm.muzzleWorld ?? (cameraPos + cameraFwd * 0.4 + SIMD3<Float>(0, -0.1, 0))
        var got: [Int: (dmg: Int, at: SIMD3<Float>)] = [:]
        for k in 0..<Arsenal41.pellets {
            let d = k == 0 ? d0 : Self.jitter(d0, degrees: Arsenal41.scatterCone)
            var best: (id: Int, t: Float)?
            for dr in drones where now - dr.born > 0.3 {
                if let h = Self.rayHit(origin: o, dir: d, center: dr.pos, radius: dr.radius, maxDist: w.maxDistance), h.t < (best?.t ?? .infinity) { best = (dr.id, h.t) }
            }
            if let b = best {
                let p = o + d * b.t
                let fall: Float = max(0.33, min(1, 1 - (b.t - 4) / max(1, w.maxDistance - 4) * 0.67))
                let add = max(1, Int((Float(w.damage) * fall).rounded()))
                got[b.id] = (dmg: (got[b.id]?.dmg ?? 0) + add, at: p)
                fx.beam(from: from, to: p, color: beamColor, style: w.style)
            } else if k % 2 == 0 {
                fx.beam(from: from, to: o + d * 6, color: beamColor, style: w.style)
            }
        }
        for (id, v) in got {
            if let j = drones.firstIndex(where: { $0.id == id }) { hitDrone(j, at: v.at, damage: v.dmg, crit: false, chainsLeft: 0) }
        }
        hud = state()
    }

    private func fire(damageK: Float = 1, spread: Float = 0, lock: Float = 0) {
        let w = logic.weapon
        logic.fired(now: now)
        // build 40: every tier sounds and feels stronger (Special adds a low layer, Pro+ the charge layer, heavy haptics)
        SFX.shared.play(w.sound, volume: min(1, 0.8 + Float(w.tier) * 0.06))
        if w.tier >= 1 { SFX.shared.play("impact", volume: 0.12 + Float(w.tier) * 0.05) }
        if w.tier >= 2 { SFX.shared.play("foley_charge", volume: 0.12 + Float(w.tier) * 0.06) }
        Haptics.shared.shot(heavy: w.kick >= 1.3 || w.tier >= 2)
        vm.fired()
        let (o, dir0) = centerRay()
        let dir = spread > 0 ? Self.jitter(dir0, degrees: spread) : dir0
        let helpDeg: Float = max(lock, [0, 1, 1.6, 2.2][max(0, min(3, settings.aimHelp))] * w.assist)
        var best: (i: Int, t: Float, perp: Float, r: Float)?
        for (i, d) in drones.enumerated() where now - d.born > 0.3 {
            let dist = simd_length(d.pos - o)
            let r = d.radius + (helpDeg > 0 ? dist * tan(helpDeg * .pi / 180) : 0)
            if let h = Self.rayHit(origin: o, dir: dir, center: d.pos, radius: r, maxDist: w.maxDistance), h.t < (best?.t ?? .infinity) {
                best = (i, h.t, h.perp, d.radius)
            }
        }
        var orbHit: (Int, Float)?
        for (i, ob) in orbs.enumerated() {
            if let h = Self.rayHit(origin: o, dir: dir, center: ob.entity.position(relativeTo: nil), radius: 0.11, maxDist: 12),
               h.t < (best?.t ?? .infinity), h.t < (orbHit?.1 ?? .infinity) { orbHit = (i, h.t) }
        }
        var missileHit: (Int, Float)?
        for (i, m) in missiles.enumerated() {
            if let h = Self.rayHit(origin: o, dir: dir, center: m.entity.position(relativeTo: nil), radius: 0.2, maxDist: w.maxDistance),
               h.t < (best?.t ?? .infinity), h.t < (orbHit?.1 ?? .infinity), h.t < (missileHit?.1 ?? .infinity) { missileHit = (i, h.t) }
        }
        let from = vm.muzzleWorld ?? (cameraPos + cameraFwd * 0.4 + SIMD3<Float>(0, -0.1, 0))
        if let mh = missileHit {
            let p = o + dir * mh.1
            fx.beam(from: from, to: p, color: beamColor, style: w.style)
            missiles[mh.0].entity.removeFromParent()
            missiles.remove(at: mh.0)
            fx.explode(at: p, big: false, color: killColor, budget: Quality.shared.sparks / 2)
            SFX.shared.play("explosion", volume: 0.6)
            logic.bonus(50)
            let pt = arView.flatMap { $0.project(p) } ?? .zero
            onHit?(HitEvent(point: pt, damage: w.damage, kill: true, crit: false, points: 50))
        } else if let oh = orbHit {
            let oi = oh.0
            let p = o + dir * oh.1
            fx.beam(from: from, to: p, color: beamColor, style: w.style)
            releaseOrb(oi)
            fx.sparks(at: p, count: Quality.shared.sparks / 2, color: beamColor)
        } else if let b = best {
            // homing: the mini-missile flies to the locked drone itself
            let target = lock > 0 ? drones[b.i].pos : o + dir * b.t
            fx.beam(from: from, to: target, color: beamColor, style: w.style)
            let crit = b.perp < b.r * 0.3
            let dmg = max(1, Int((Float(w.damage) * damageK).rounded()))
            hitDrone(b.i, at: target, damage: crit ? dmg * 3 / 2 : dmg, crit: crit, chainsLeft: w.chains)
        } else {
            var end = o + dir * 8
            if settings.shotMarks, now - lastScorch > 0.25, let v = arView {
                let c = CGPoint(x: v.bounds.midX, y: v.bounds.midY)
                if let r = v.raycast(from: c, allowing: .estimatedPlane, alignment: .any).first {
                    let tt = r.worldTransform
                    let p = SIMD3<Float>(tt.columns.3.x, tt.columns.3.y, tt.columns.3.z)
                    if simd_length(p - cameraPos) < w.maxDistance {
                        end = p
                        lastScorch = now
                        let n = SIMD3<Float>(tt.columns.1.x, tt.columns.1.y, tt.columns.1.z)
                        fx.scorch(at: p, normal: simd_length(n) > 0.1 ? n : -cameraFwd, color: beamColor)
                    }
                }
            }
            fx.beam(from: from, to: end, color: beamColor, style: w.style)
        }
        hud = state()
    }

    private func hitDrone(_ i: Int, at p: SIMD3<Float>, damage: Int, crit: Bool, chainsLeft: Int) {
        guard drones.indices.contains(i) else { return }
        // build 41: a shield drone (or a phase-2 boss) soaks hits on its shield; a hit on the core goes through
        if drones[i].shieldLeft > 0 && !crit {
            drones[i].shieldLeft -= 1
            drones[i].flash = 0.08
            fx.shield(at: p, radius: 0.5, color: [0.45, 0.75, 1])
            SFX.shared.play("impact", volume: 0.5)
            Haptics.shared.hit()
            if drones[i].shieldLeft == 0 {
                drones[i].entity.findEntity(named: "shield")?.isEnabled = false
                logic.bonus(50)
                if settings.captions { onCaption?(T("[Shield down]", "[انكسر الدرع]")) }
            }
            let pt = arView.flatMap { $0.project(p) } ?? .zero
            onHit?(HitEvent(point: pt, damage: 0, kill: false, crit: false, points: 0))
            return
        }
        drones[i].hp -= damage
        drones[i].flash = 0.12
        let d = drones[i]
        let toward = simd_normalize(cameraPos - p)
        let tk = Tiers.fxScale(logic.weapon.tier)
        fx.sparks(at: p + toward * (d.isBoss ? 0.3 : 0.18), count: Int(Float(Quality.shared.sparks) * tk), color: hitColor)
        if d.isBoss { fx.shield(at: p, radius: 0.42, color: [0.3, 0.9, 1]) }
        let pt = arView.flatMap { $0.project(p) } ?? .zero
        // the arc gun jumps to two more drones; the cannon splashes the ones next to it
        var extra: [(Int, Int)] = []
        let w = logic.weapon
        if chainsLeft > 0 {
            let near = drones.indices.filter { $0 != i && simd_length(drones[$0].pos - p) < 1.6 }.sorted { simd_length(drones[$0].pos - p) < simd_length(drones[$1].pos - p) }
            for j in near.prefix(chainsLeft) { extra.append((drones[j].id, damage * 3 / 5)); fx.beam(from: p, to: drones[j].pos, color: beamColor, style: .arc) }
        }
        if w.splash > 0 {
            for j in drones.indices where j != i && simd_length(drones[j].pos - p) < w.splash { extra.append((drones[j].id, damage / 2)) }
        }
        if d.hp <= 0 {
            let pts = logic.hit(d.enemy, killed: true)
            fx.explode(at: p, big: d.isBoss || logic.weapon.tier >= 3, color: killColor, budget: Int(Float(Quality.shared.sparks) * tk))
            SFX.shared.play(d.isBoss ? "explosion_big" : "explosion", volume: d.isBoss ? 1 : 0.8)
            if settings.captions { onCaption?(d.isBoss ? T("[Big explosion]", "[انفجار كبير]") : T("[Explosion]", "[انفجار]")) }
            Haptics.shared.kill()
            if d.isBoss && settings.cinematic && !settings.reduceMotion { slowmo = 0.3 }
            onKill?(pt, pts)
            onHit?(HitEvent(point: pt, damage: damage, kill: true, crit: crit, points: pts))
            d.entity.removeFromParent()
            drones.remove(at: i)
        } else {
            logic.hit(d.enemy, killed: false)
            SFX.shared.play("impact", volume: 0.7)
            Haptics.shared.hit()
            onHit?(HitEvent(point: pt, damage: damage, kill: false, crit: crit, points: 0))
        }
        for (id, dmg) in extra {
            if let j = drones.firstIndex(where: { $0.id == id }) { hitDrone(j, at: drones[j].pos, damage: dmg, crit: false, chainsLeft: 0) }
        }
    }

    // MARK: - Drones

    private func spawnIfNeeded() {
        guard drones.count < Quality.shared.tier.droneCap || logic.mode == .bossRush else { return }
        guard let e = logic.nextSpawn() else { return }
        let boss: Bool
        if case .boss = e { boss = true } else { boss = false }
        // build 41: the mode's enemy mix picks the kind (the Weapon Ladder: one kind per rung)
        let kind: Foe41 = boss ? .drone : Foes41.pick(logic.mode, wave: logic.wave, rung: logic.rung, u: Double.random(in: 0..<1))
        if kind != .drone, let made = Realism43.arFoe(kind) ?? Models41.foe(kind) {   // b43: realistic craft
            spawnFoe(e, kind: kind, entity: made.0, radius: made.1)
            return
        }
        guard let built = Realism43.arScout(boss: boss) ?? Models.entity(boss ? "d_boss" : "d_scout") else { return }
        let ent = built.0
        let c = spot(boss: boss)
        ent.position = c
        ent.scale = SIMD3<Float>(repeating: 0.01)
        world.addChild(ent)
        let rotors = (0..<4).compactMap { ent.findEntity(named: "rotor\($0)") }
        let hp = logic.health(of: e)
        var dr = Drone(id: nextID, entity: ent, enemy: e, hp: hp, maxHP: hp, center: c, target: c, phase: Float.random(in: 0...6.28),
                       orbit: boss ? 0.5 : Float.random(in: 0.25...0.6), speed: boss ? 0.5 : Float.random(in: 0.7...1.3),
                       fireIn: boss ? 2.0 : Double.random(in: 2.2...3.8), born: now, moveIn: Double.random(in: 3...6), rotors: rotors)
        let ext = built.1.bboxMax - built.1.bboxMin
        dr.radius = max(0.2, (ext.x + ext.z) * 0.25 * Self.droneScale * 0.95)
        drones.append(dr)
        nextID += 1
        fx.sparks(at: c, count: Quality.shared.sparks, color: [0.3, 0.95, 0.9])
    }

    /// Build 41: a new enemy kind enters (its own model, health, speed and behaviour).
    private func spawnFoe(_ e: MatchLogic.Enemy, kind: Foe41, entity ent: Entity, radius: Float) {
        var c = spot(boss: false)
        // walkers stay low (about the floor of a room); turrets float a little higher
        if kind == .walker { c.y = cameraPos.y - 1.1 }
        if kind == .turret { c.y = cameraPos.y + Float.random(in: 0.2...0.6) }
        ent.position = c
        ent.scale = SIMD3<Float>(repeating: 0.01)
        world.addChild(ent)
        let base = logic.health(of: e)
        let hp = logic.mode == .oneShot ? base : max(1, Int((Double(base) * kind.hpFactor).rounded()))
        var dr = Drone(id: nextID, entity: ent, enemy: e, hp: hp, maxHP: hp, center: c, target: c, phase: Float.random(in: 0...6.28),
                       orbit: kind == .turret || kind == .walker ? 0 : (kind == .dart ? Float.random(in: 0.5...0.9) : Float.random(in: 0.25...0.6)),
                       speed: max(0.2, kind.speed) * Float.random(in: 0.8...1.2),
                       fireIn: kind == .turret ? Double.random(in: 1.2...2.0) : Double.random(in: 2.4...4.0), born: now,
                       moveIn: kind == .dart ? Double.random(in: 1.2...2.4) : Double.random(in: 3...6), rotors: [])
        dr.kind = kind
        dr.radius = radius * Self.droneScale * kind.scale
        if kind == .shield { dr.shieldLeft = logic.mode == .oneShot ? 0 : Foe41.shieldHits }
        drones.append(dr)
        nextID += 1
        fx.sparks(at: c, count: Quality.shared.sparks, color: [0.3, 0.95, 0.9])
    }

    /// A place in front of the player (closer than before so drones stay inside a normal room).
    private func spot(boss: Bool) -> SIMD3<Float> {
        var flat = SIMD3<Float>(cameraFwd.x, 0, cameraFwd.z)
        if simd_length(flat) < 0.1 { flat = [0, 0, -1] }
        flat = simd_normalize(flat)
        let dir = simd_quatf(angle: Float.random(in: -1.2...1.2), axis: [0, 1, 0]).act(flat)
        // build 39 (owner: "robots far too close"): drones appear 6-12 m away (bosses 8-12 m)
        let dist = boss ? Float.random(in: Self.bossFar) : Float.random(in: Self.spawnFar)
        var c = cameraPos + dir * dist
        c.y = cameraPos.y + Float.random(in: -0.15...0.45)
        return c
    }

    private func placeAgain() {
        for i in drones.indices {
            let c = spot(boss: drones[i].isBoss)
            drones[i].center = c
            drones[i].target = c
        }
        for o in orbs { o.entity.isEnabled = false }
        orbPool.append(contentsOf: orbs.map(\.entity))
        orbs.removeAll()
    }

    private func moveDrones(_ dt: Float) {
        var gone: [Int] = []
        for i in drones.indices {
            var d = drones[i]
            let age = Float(now - d.born)
            let s = min(1, age / 0.35)
            let pop: Float = d.flash > 0 ? 1.08 : 1
            d.flash = max(0, d.flash - dt)
            d.entity.scale = SIMD3<Float>(repeating: s * s * (3 - 2 * s) * pop * Self.droneScale * d.kind.scale)
            d.phase += dt * d.speed
            d.moveIn -= Double(dt)
            // build 41: a kamikaze dives straight at the player and blows up next to them
            if d.kind == .kamikaze && age > 1.0 {
                let toCam = cameraPos - d.center
                let dist = simd_length(toCam)
                let speed: Float = (logic.mode == .oneShot ? 1.5 : 1.2) * logic.difficulty.speed
                d.center += toCam / max(0.01, dist) * min(dist, speed * dt)
                d.entity.position = d.center
                d.entity.look(at: d.center * 2 - cameraPos, from: d.center, relativeTo: nil)   // +Z (its face) toward the player
                let blink = Int(now * (dist < 2.5 ? 12 : 4)) % 2 == 0
                d.entity.findEntity(named: "core")?.isEnabled = blink
                if dist < 0.9 {
                    fx.explode(at: d.center, big: false, color: [1, 0.3, 0.2], budget: Quality.shared.sparks)
                    SFX.shared.play("explosion", volume: 0.9)
                    if dodgeLeft <= 0 {
                        logic.hurtScaled(logic.mode == .oneShot ? logic.hitDamage : 18)
                        Haptics.shared.damage()
                        vm.hit()
                        onDamage?(0)
                    }
                    d.entity.removeFromParent()
                    logic.lost(d.enemy)
                    drones[i] = d
                    gone.append(d.id)
                    continue
                }
                drones[i] = d
                continue
            }
            // build 41: VS Bots darts side-step when the crosshair is on them
            if d.kind == .dart && logic.mode == .vsBots {
                d.dodgeIn -= Double(dt)
                let to = d.center - cameraPos
                let ahead = simd_dot(simd_normalize(to), cameraFwd)
                if d.dodgeIn <= 0 && ahead > 0.985 {
                    d.dodgeIn = 1.6
                    let right = simd_normalize(simd_cross(cameraFwd, [0, 1, 0]))
                    d.target = d.center + right * (Bool.random() ? 1.2 : -1.2)
                }
            }
            // build 41: a boss at half health raises a shield (3 hits) and starts firing homing missiles
            if d.isBoss && !d.phase2 && d.hp * 2 <= d.maxHP && logic.mode != .oneShot {
                d.phase2 = true
                d.shieldLeft = Foe41.shieldHits
                fx.shield(at: d.center, radius: 0.7, color: [1, 0.4, 0.3])
                onCallout?(T("BOSS PHASE 2!", "المرحلة الثانية!"))
            }
            if d.moveIn <= 0 && (d.kind == .turret) { d.moveIn = 99 }
            if d.moveIn <= 0 {
                d.moveIn = Double.random(in: 3...6)
                var flat = SIMD3<Float>(d.center.x - cameraPos.x, 0, d.center.z - cameraPos.z)
                if simd_length(flat) < 0.1 { flat = [0, 0, -1] }
                let cur = simd_length(flat)
                let dir = simd_quatf(angle: Float.random(in: -0.5...0.5), axis: [0, 1, 0]).act(simd_normalize(flat))
                var t = cameraPos + dir * Self.nextDistance(current: cur, boss: d.isBoss, u: Float.random(in: 0...1))
                t.y = cameraPos.y + Float.random(in: -0.2...0.5)
                d.target = t
            }
            d.center += (d.target - d.center) * min(1, dt * 0.6 * logic.difficulty.speed * (d.kind == .dart ? 2.2 : (d.kind == .walker ? 0.5 : 1)))
            if d.kind == .walker { d.center.y = cameraPos.y - 1.1; d.target.y = d.center.y }
            // never inside 4 m of the player, even when the player walks toward it
            var away = SIMD3<Float>(d.center.x - cameraPos.x, 0, d.center.z - cameraPos.z)
            let ad = simd_length(away)
            let floorD: Float = d.isBoss ? 5.0 : Self.minNear
            if ad < floorD { away = ad < 0.05 ? -cameraFwd * floorD : away / ad * floorD; d.center.x = cameraPos.x + away.x; d.center.z = cameraPos.z + away.z }
            let bob: Float = d.kind == .walker ? 0.02 : 0.12
            let off = SIMD3<Float>(cos(d.phase) * d.orbit, sin(d.phase * 2) * bob, sin(d.phase) * d.orbit * 0.6)
            let p = d.center + off
            d.entity.position = p
            let to = simd_normalize(cameraPos - p)
            let yaw = atan2(to.x, to.z)
            let pitch: Float = d.kind == .walker ? 0 : max(-0.5, min(0.5, -asin(max(-1, min(1, to.y)))))
            d.entity.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: pitch, axis: [1, 0, 0])
                * simd_quatf(angle: sin(d.phase) * 0.12, axis: [0, 0, 1])
            for (k, r) in d.rotors.enumerated() { r.orientation = simd_quatf(angle: Float(now) * (k % 2 == 0 ? 38 : -38), axis: [0, 1, 0]) }
            d.fireIn -= Double(dt)
            if d.fireIn <= 0 && age > 1.2 {
                let k = logic.fireFactor
                switch d.kind {
                case .turret: d.fireIn = Double.random(in: 1.1...1.6) * k
                case .walker: d.fireIn = Double.random(in: 3.2...4.4) * k
                default: d.fireIn = (d.isBoss ? Double.random(in: 1.6...2.4) : max(1.6, Double.random(in: 2.6...4.2) - Double(logic.wave) * 0.08)) * k
                }
                if logic.dronesShoot {
                    // walkers and phase-2 bosses fire a homing missile every other time
                    if (d.kind == .walker || d.phase2) && Bool.random() { launchMissile(from: p + to * 0.3) }
                    else { shoot(from: p + to * 0.25, boss: d.isBoss) }
                }
            }
            drones[i] = d
        }
        if !gone.isEmpty { drones.removeAll { gone.contains($0.id) } }
        // build 41: modes with a missile rhythm (Survival, Boss Rush) launch one from a random enemy now and then
        if let every = Foes41.missileEvery(logic.mode), logic.dronesShoot, logic.mode != .survival || logic.wave >= 2 {
            missileClock += Double(dt)
            if missileClock >= every, let src = drones.randomElement() {
                missileClock = 0
                launchMissile(from: src.pos)
            }
        }
    }

    // MARK: - Build 41 homing missiles

    private func launchMissile(from p: SIMD3<Float>) {
        guard missiles.count < 4, let made = Realism43.arFoe(.missile) ?? Models41.foe(.missile) else { return }
        let e = made.0
        e.position = p
        e.scale = SIMD3<Float>(repeating: Self.droneScale * Foe41.missile.scale)
        world.addChild(e)
        let dir = simd_normalize(cameraPos - p)
        missiles.append(Missile(entity: e, vel: dir * 1.1, life: 9, dodged: false))
        SFX.shared.play("foley_charge", volume: 0.5)
        if settings.captions { onCaption?(T("[Missile incoming]", "[صاروخ جاي]")) }
        if settings.callouts && now - lastCallout > 2.5 { lastCallout = now; onCallout?(T("MISSILE!", "صاروخ!")) }
    }

    private func moveMissiles(_ dt: Float) {
        var i = 0
        while i < missiles.count {
            missiles[i].life -= dt
            let p0 = missiles[i].entity.position(relativeTo: nil)
            // turns toward the player a little each frame (dodge makes it fly past)
            if !missiles[i].dodged {
                let want = simd_normalize(cameraPos - p0) * 1.3
                missiles[i].vel += (want - missiles[i].vel) * min(1, dt * 1.2)
            }
            let p = p0 + missiles[i].vel * dt
            missiles[i].entity.position = p
            missiles[i].entity.look(at: p - missiles[i].vel, from: p, relativeTo: nil)   // the model's nose is +Z
            if !missiles[i].dodged && simd_length(p - cameraPos) < 0.45 {
                if dodgeLeft > 0 {
                    missiles[i].dodged = true
                } else {
                    logic.hurtScaled(logic.mode == .oneShot ? logic.hitDamage : 14)
                    SFX.shared.play("explosion", volume: 0.8)
                    Haptics.shared.damage()
                    vm.hit()
                    onDamage?(0)
                    missiles[i].entity.removeFromParent()
                    missiles.remove(at: i)
                    hud = state()
                    continue
                }
            }
            if missiles[i].life <= 0 {
                missiles[i].entity.removeFromParent()
                missiles.remove(at: i)
                continue
            }
            i += 1
        }
    }

    private lazy var orbMesh: MeshResource = .generateSphere(radius: 0.045)

    private func takeOrb() -> ModelEntity {
        if let o = orbPool.popLast() { o.isEnabled = true; return o }
        let o = ModelEntity(mesh: orbMesh, materials: [fx.unlit(Palette.enemyOrb(settings.colorBlind), 1)])
        world.addChild(o)
        return o
    }
    private func releaseOrb(_ i: Int) {
        let o = orbs[i].entity
        o.isEnabled = false
        orbPool.append(o)
        orbs.remove(at: i)
    }

    private func shoot(from p: SIMD3<Float>, boss: Bool) {
        let n = boss ? 3 : 1
        for k in 0..<n {
            var aim = cameraPos + SIMD3<Float>(0, -0.05, 0)
            if boss { aim += SIMD3<Float>(Float(k - 1) * 0.35, 0, 0) }
            let o = takeOrb()
            o.position = p
            orbs.append(Orb(entity: o, vel: simd_normalize(aim - p) * (boss ? 3.6 : 3.2), life: 5, dodged: false))
        }
        SFX.shared.play("drone_shot", volume: 0.55)
        if settings.captions && boss { onCaption?(T("[Boss firing]", "[الزعيم يرمي]")) }
        // callout when the shot comes from behind or the side
        let to = p - cameraPos
        let ahead = simd_dot(simd_normalize(to), cameraFwd)
        if settings.callouts && ahead < 0.1 && now - lastCallout > 2.5 {
            lastCallout = now
            let right = simd_normalize(simd_cross(cameraFwd, [0, 1, 0]))
            let side = simd_dot(to, right)
            let text = ahead < -0.4 ? T("BEHIND YOU!", "وراك!") : (side > 0 ? T("RIGHT!", "يمينك!") : T("LEFT!", "يسارك!"))
            onCallout?(text)
            if settings.spokenCallouts { SFX.shared.say(text) }
        }
    }

    private func moveOrbs(_ dt: Float) {
        var i = 0
        while i < orbs.count {
            orbs[i].life -= dt
            let p = orbs[i].entity.position(relativeTo: nil) + orbs[i].vel * dt
            orbs[i].entity.position = p
            if !orbs[i].dodged && simd_length(p - cameraPos) < 0.4 {
                if dodgeLeft > 0 {
                    // dodged: it flies past
                    orbs[i].dodged = true
                } else if hurtCooldown <= 0 {
                    hurtCooldown = 0.25
                    logic.hurtScaled(logic.hitDamage)
                    SFX.shared.play("tagged_hit", volume: 0.9)
                    if settings.captions { onCaption?(T("[You were hit]", "[انصبت]")) }
                    Haptics.shared.damage()
                    vm.hit()
                    let right = simd_normalize(simd_cross(cameraFwd, [0, 1, 0]))
                    let from = simd_normalize(-orbs[i].vel)
                    onDamage?(atan2(Double(simd_dot(from, right)), Double(simd_dot(from, cameraFwd))))
                    releaseOrb(i)
                    hud = state()
                    continue
                } else {
                    releaseOrb(i)
                    continue
                }
            }
            if orbs[i].life <= 0 { releaseOrb(i); continue }
            i += 1
        }
    }
}
