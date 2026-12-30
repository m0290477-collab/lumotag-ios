import ARKit
import QuartzCore
import RealityKit
import SwiftUI

/// Solo (ship-drone waves + bosses) and Practice (rings) running on the shared arena, with the first-person weapon.
final class SoloGame: ObservableObject {
    enum Kind { case solo, practice, defend, timeAttack, bossRush, treasure }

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
        /// Build 27: charge of a hold-to-charge weapon (Shamash Ray, Ishtar Bow), 0...1.
        var charge27: Double = 0
        var otherModel = ""
        var aiming = false
        var zoom: Double = 1
        /// Build 23: scope step while aiming (1x red dot, 2x, 4x, 8x) and the range-finder text under the crosshair.
        var zoomStep: Double = 1
        var rangeText: String? = nil
        var longRange = false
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
        var killPulse = 0            // build 21: red hit marker on a kill
        var hurtAmount: Double = 0.7 // build 21: edge flash strength of the last hit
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
        /// Build 33: the obsidian gate's opening sequence is playing (shows Skip).
        var portalIntro = false
        var slowmo = false
        // round-4 modes
        var coreFrac: Double? = nil
        var modeWave = 0
        var rushIndex = 0
        var elapsed = 0
        var tags = 0
        // build 10
        var covered = false          // a real object is between you and every drone that could shoot
        var coverPulse = 0           // a drone shot was stopped by real cover
        var smallRoom = false        // the space check failed: warning card
        var shieldOn = false
        var shieldWait: Double = 0   // 0 = ready, else cooldown fraction left
        var ghostScore: Int? = nil
        var voiceOn = false
        var voiceHeard: String? = nil
        var found = 0
        var scanWait: Double = 0
        // build 14
        var howTo = false            // first match: short how-to-play card, countdown waits for "Got it"
        var cameraBlocked = false    // camera permission is off: explain instead of a frozen screen
        var cameraFailed = false     // the camera kept failing (pause card says so)
        // build 24: training / robot modes
        var arenaTitle: String? = nil
        var arenaLine: String? = nil
        var arenaFrac: Double? = nil
        var arenaFracB: Double? = nil
        var pickupName: String? = nil
        var respawnIn: Int? = nil
        // build 25: name + HP above each enemy, red edge arrows for the ones out of view, labels on pickups
        var tags25: [EnemyTag25] = []
        // build 25: carried gadget (nil = none in this mode)
        var gadget: String? = nil
        var gadgetCharges = 0
        var gadgetWait: Double = 0
        var gadgetOn = false
        // build 28: kill-streak abilities, callouts, training, emote wheel
        var b28 = HUD28()
    }

    /// Which solo mode this run plays (Practice has none).
    var mode: SoloModeKind? {
        switch kind {
        case .solo: return .waves
        case .defend: return .defend
        case .timeAttack: return .timeAttack
        case .bossRush: return .bossRush
        case .practice, .treasure: return nil
        }
    }

    final class Drone {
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
        /// Build 27: Enki Frost slows a drone until this time.
        var slowUntil: Double = 0
        var hits = 0
        var flashTimer: Float = 0
        var spawnT: Float = 0
        var lastPos: SIMD3<Float> = .zero
        var bank: Float = 0
        var rotorPhase = Float.random(in: 0...6)
        /// Build 8: where it came out of the portal (blends to its flight path while it materialises).
        var emerge: SIMD3<Float>?
        // build 10: room-aware cover (hide behind real furniture, peek, shoot)
        var hide: SIMD3<Float>?
        var peek: SIMD3<Float>?
        var coverPhase = 0          // 0 moving to cover, 1 hidden, 2 peeking
        var coverT: Float = 0
        var coverCycles = 0
        var planAfter: Double = 0
        /// Orbit centre override (room-built boss) and a limited arc so it never comes closer than 4 m (3 m in a small room).
        var center: SIMD3<Float>?
        var arcBase: Float?
        var arcSpan: Float = 0.6
        var arcPhase: Float = 0
        // build 24: robots (label always says BOT / روبوت), per-difficulty fire rate and damage, sniper charge
        var label: String?
        var fireOverride: Double?
        var damageOverride: Int?
        var chargeUntil: Double = 0
        var targetRadius: Float?
        init(parts: DroneFactory.Parts, kind: DroneKind?, boss: BossKind?, uid: Int, hp: Int, theta: Float, radius: Float, height: Float, omega: Float, fire: Double) {
            self.parts = parts; self.kind = kind; self.boss = boss; self.uid = uid; self.hp = hp; self.maxHP = hp
            self.theta = theta; self.radius = radius; self.height = height; self.omega = omega
            self.bob = Float.random(in: 0...6); self.fireTimer = fire
        }
        /// Position in the content root (true room space even while the scope magnifies the view).
        var position: SIMD3<Float> { parts.root.position }
        var hitRadius: Float { parts.radius * (boss != nil ? 1.1 : 1.25) }
        var color: UIColor { UIColor(hex: boss?.hex ?? kind?.hex ?? 0xFFFFFF) }
        var name: String { label ?? boss?.name ?? kind?.name ?? "" }
    }

    struct Orb { let entity: Entity; var vel: SIMD3<Float>; var life: Float; let damage: Int; var stopAt: Float? = nil; var traveled: Float = 0 }
    struct Pickup { let entity: Entity; let kind: PowerUp; var life: Float; var t: Float }
    struct Ring { let entity: Entity; var phase: Float; var size: Float = 1; var distance: Float = 0
        // build 24: training targets (spawn time for reaction, moving targets, reflex life)
        var born: Double = 0; var center: SIMD3<Float> = .zero; var sway: SIMD3<Float> = .zero; var swayHz: Float = 0; var dieAt: Double = 0 }

    enum State: Equatable { case warmup(Double), intro(Double), fighting, between(Double), perk, over, roomCheck }

    /// Not @Published: changes reach SwiftUI through `flushHUD()` (throttled).
    var hud = HUD()
    @Published var award: ProfileStore.Award?
    /// Round-4 modes: how the run ended (results card).
    var outcome: ModeOutcome?

    let kind: Kind
    let core: ArenaCore
    let store: ProfileStore
    var engine: SoloEngine
    var loadout: Loadout
    let beamColor: UIColor
    var drones: [Drone] = []
    var orbs: [Orb] = []
    var rings: [Ring] = []
    var spawnQueue: [(DroneSpec?, BossKind?, Int)] = []
    var spawnTimer: Double = 0
    var state: State = .warmup(3.6)
    var origin = SIMD3<Float>(0, 0, 0)
    var buddy: Entity?
    var buddyTimer: Double = 0
    var practiceEnd: Double = 0
    // round-4 mode state
    var modeEnd: Double = 0          // time attack
    var modeStart: Double = 0        // boss rush clock
    var defendWave = 0
    var coreHP = DefendRules.coreHP
    var corePos = SIMD3<Float>(0, 0, 0)
    var coreEntity: Entity?
    var rushIndex = 0
    var modeTags = 0
    var modeBosses = 0
    let seed: UInt64
    var paused = false
    /// Build 14: the first-match tips card holds the warm-up (no pause menu).
    var holding = false
    /// Build 16: true while the loading curtain warms everything up (the match clock does not run).
    var warming = false
    /// Build 16: room measurements spread over frames (one direction per frame).
    var probeJob: RoomProbeJob?
    var reprobeJob: RoomProbeJob?
    var nextUID = 1
    var feedID = 0
    var lastRadar: Double = 0
    var spreadHeat: Double = 0
    var wasReloading = false
    // game feel state
    var combo = ComboTracker()
    private(set) var missions: SoloMissions
    var pickups: [Pickup] = []
    var powerEnd: [PowerUp: Double] = [:]
    var popupID = 0
    var fxID = 0
    var hurtThisWave = false
    var slowmoLeft: Float = 0          // real seconds of slow-motion left
    var lastCountdown: Int? = nil
    var musicLevel = -1
    var heartbeatAt: Double = 0
    /// XP before this run (for the results XP bar and unlock reveal).
    let xpBefore: Int
    var bestCombo: Int { combo.best }

    /// Build 23: the fire button is an edge-triggered latch (see TriggerLatch). `trigger = false` from game code
    /// cancels everything (pause, results, safety); the button itself uses `setTrigger(_:)`.
    private(set) var latch = TriggerLatch()
    var trigger: Bool {
        get { latch.down }
        set { if newValue { setTrigger(true) } else { latch.cancel(); pressConsumed = false } }
    }
    var pressConsumed = false
    /// Build 23: Long Range challenge (practice variant: rift targets at 50 / 75 / 100 m).
    var longRange = false
    var longRangePoints = 0
    /// Build 24: training / robot modes (nil = the classic modes above).
    var arenaMode: ArenaMode?
    var botDifficulty: BotDifficulty = .normal
    var drill: DrillKind = .flick
    var b24 = Arena24State()
    var pickupPool: [Blaster] = []
    /// Build 23: scope step while aiming.
    var zoomStep: Double = 1
    /// Build 25: this run may go on Game Center leaderboards (base weapon stats, or online).
    let rankedEligible: Bool
    /// Build 28: kill streak / ability / callout state (SoloGame+Build28.swift).
    var b28 = Build28State()

    /// Finger down on a FIRE button: the first round leaves at once (no waiting for the next AR frame);
    /// finger up: stop (a tap that has not fired yet still fires one round on the next tick).
    func setTrigger(_ down: Bool) {
        if down {
            guard latch.press() else { return }
            pressConsumed = false
            tryFire(core.aimPose())
        } else {
            latch.release()
            if !latch.pending { pressConsumed = false }
        }
    }
    /// Burst weapons: rounds still to fire from the current trigger pull.
    var burstLeft = 0
    /// Build 27 hold-to-charge: current charge 0...1, the power of the shot being released, and the release flag.
    var chargeT: Double = 0
    var chargeShot: Double = 1
    var chargeRelease = false
    var portalOpened = false
    /// Build 33: the player tapped Skip on the gate's opening sequence.
    var skipPortalRequested = false
    func skipPortal() { skipPortalRequested = true; hud.portalIntro = false; Haptics.shared.tap() }
    var aiming: Bool { hud.aiming }

    // build 10 state
    /// The room around the player (horizontal probes): open space, walls, small-space check.
    private(set) var arena: RoomArena?
    var smallRoomAccepted = false
    let coverQueue = DispatchQueue(label: "lumo.cover", qos: .utility)
    var coverBusy = false
    var lastCoverPlan: Double = 0
    var lastCoverCheck: Double = 0
    var coverState = CoverState()
    var ghostRec: GhostRecorder?
    var ghostRun: GhostRun?
    var ghostEntity: Entity?
    var ghostFrame: GhostFrame?
    var runStart: Double = 0
    var lastGhostT: Float = 0
    var shieldUsed: Double?
    var shieldEnd: Double = 0
    var gadget25 = GadgetState25()
    var shieldEntity: Entity?
    var heardID = 0
    var lastHeatCheck: Double = 0
    struct Artifact { let entity: Entity; let pos: SIMD3<Float>; var found = false; var revealUntil: Double = 0 }
    var artifacts: [Artifact] = []
    var treasureEnd: Double = 0
    var lastPulse: Double = -10
    var nextPing: Double = 0
    var preGhost: GhostRun?
    // build 18
    let sense = PersonSense()
    var safetyBlockUntil: Double = 0
    var lastSafetyCheck: Double = 0
    /// Camera stopped / ARKit relocalizing: drones hold their fire (you cannot see them).
    var trackingHoldsFire = false
    var ghostKey: String {
        switch kind {
        case .solo: return "waves"
        case .practice: return "practice"
        case .defend: return "defend"
        case .timeAttack: return "timeAttack"
        case .bossRush: return "bossRush"
        case .treasure: return "treasure"
        }
    }
    /// Ghosts play in your own solo runs only (not practice, not the online race).
    var ghostAllowed: Bool { kind != .practice && OnlineSession.current == nil && arenaMode == nil }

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
        // build 25 (audit I5): online everyone plays base weapon stats (no Spark upgrades or attachments, which Sparks
        // bought with money could buy); solo runs with upgrades still play, but only base-stat runs go on leaderboards
        let online = kind == .solo && OnlineSession.current != nil
        let tunes = [store.tune(store.blaster.id), store.tune(store.secondary.id)]
        let upgraded = !FairPlay25.isBase(tunes: tunes, attachments: store.attachments(for: store.blaster).count + store.attachments(for: store.secondary).count)
        self.rankedEligible = online || !upgraded
        self.loadout = online ? Loadout(primary: store.blaster, secondary: store.secondary, tunes: [0, 0])
                              : Loadout(primary: store.moddedPrimary, secondary: store.moddedSecondary, tunes: tunes)
        self.beamColor = BeamColor.by(store.profile.colorID).ui
        core.tagEffect = TagEffect(rawValue: store.profile.tagEffect) ?? .spark
        core.proEffect = store.ownsProContent(store.profile.tagEffect) ? ProCatalog.effect(store.profile.tagEffect) : nil
        // build 21: the equipped charm hangs on the weapon in matches
        core.weapon.charm = ProCatalog.charm(id: store.profile.charmID).flatMap { store.ownsCharm($0) ? $0 : nil }
        core.impactScale = 1.3   // build 21: hit effects read clearly on drones
        core.weapon.beamColor = beamColor
        core.weapon.lightTag = false   // build 25: the shared rig may come from a friends match
        // build 16: the effect pools and drone shots are warmed in `prepare` (a step per frame, behind the curtain)
        for w in loadout.weapons { core.weapon.prebuild(w) }
        core.weapon.set(loadout.current, skin: store.skin(for: loadout.current), animated: false)
        core.virtualZoomEnabled = true
        core.ballistic = ShotStyle25.solo == .ballistic   // build 25: energy beams everywhere (no bullet tracers / holes)
        if core.isAR { state = .warmup(5.0) }
        let sh = Build10FX.shield()
        core.camRig.addChild(sh)
        shieldEntity = sh
        core.onFrame = { [weak self] dt in self?.frame(dt) }
        core.onInterrupted = { [weak self] in self?.autoPause() }
        core.onSessionProblem = { [weak self] denied in
            guard let self else { return }
            if denied { self.hud.cameraBlocked = true; self.trigger = false; self.flushHUD(force: true) }
            else { self.hud.cameraFailed = true; self.autoPause() }
        }
        if HowToPlay.shouldShow(uiTest: AppEnv.uiTest, online: OnlineSession.current != nil) {
            holding = true
            hud.howTo = true
        } else if Training28.shouldShow(uiTest: AppEnv.uiTest, online: OnlineSession.current != nil, calloutsOn: store.profile.settings.callouts28) {
            // build 28: first-time short callout training (arrows + voice), once
            holding = true
            hud.b28.training = true
        }
        core.onTracking = { [weak self] s in
            guard let self else { return }
            let h = TrackingHint(s)
            // build 25: small hint at the top before the fight; mid-match only camera stopped / finding your spot
            self.hud.tracking = TrackingHint25.visible(h, fighting: self.state == .fighting) ? h.text(ar: L.lang == .ar) : nil
            self.trackingHoldsFire = h.holdsEnemyFire
        }
        syncWeaponHUD()
    }

    /// Build 16 start-up (owner: "it stutters heavily as soon as a match opens"). Everything heavy now happens behind
    /// the loading curtain, a little per frame: effect pools and materials, drone shots, then the camera session and
    /// the music, then a wait for the first camera frames, then one hidden draw of every effect / drone material so
    /// no GPU pipeline is built mid-match. `done` lifts the curtain; the countdown starts after it.
    func prepare(_ done: @escaping () -> Void) {
        StartupLog.mark("match prepare")
        warming = true
        var steps: [() -> Void] = core.prewarmSteps(colors: [beamColor])
        steps.append { [weak self] in self?.prewarmOrbs() }
        steps.append { [weak self] in self?.start(); StartupLog.mark("session + music started") }
        let list = steps
        func run(_ i: Int) {
            guard i < list.count else {
                self.core.whenCameraLive { [weak self] in
                    guard let self else { return }
                    self.core.warmRender(models: self.warmModels()) { [weak self] in
                        guard let self else { return }
                        self.warming = false
                        self.core.perf.settle(1.5)
                        self.core.perf.beginHitchWatch()
                        StartupLog.mark("curtain up"); Perf30.matchReady()
                        done()
                    }
                }
                return
            }
            list[i]()
            DispatchQueue.main.async { run(i + 1) }
        }
        run(0)
    }

    /// One of each enemy model this mode can show, plus a drone shot, for the hidden warm-up draw.
    func warmModels() -> [Entity] {
        var list: [Entity] = DroneKind.allCases.map { DroneFactory.drone($0).root }
        if kind != .practice && kind != .treasure { list.append(DroneFactory.boss(BossKind.allCases[0]).root) }
        list.append(buildOrb())
        return list
    }

    func start() {
        // build 11: the LiDAR room mesh only runs for the optional room features (cover setting / treasure hunt)
        GameConfig.wantsRoomMesh = GameConfig.settings.roomCover || kind == .treasure
        // the saved ghost is read off the main thread while the warm-up runs
        if ghostAllowed && GameConfig.settings.ghost {
            let key = ghostKey
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let r = GhostStore.load(key)
                DispatchQueue.main.async { self?.preGhost = r }
            }
        }
        core.runAR(collaboration: false)
        Music.shared.play(kind == .practice || kind == .treasure ? .match2 : .match)
        startVoice()
    }

    /// Build 31: true once `stop()` ran (it is safe to call more than once).
    private(set) var stopped = false

    /// Build 31: the match screen is covered (not left): pause the run, the camera and the frame loop, keep everything
    /// else (kill-streak meter, gadgets, resume point, loaded weapons). `resume()` carries on.
    func suspend() {
        guard !stopped else { return }
        trigger = false
        burstLeft = 0
        autoPause()
        core.pause()
        core.onFrame = nil
        VoiceCommander.shared.stop()
    }

    func stop() {
        guard !stopped else { return }
        stopped = true
        MatchResume.clear()   // build 23: left on purpose (or Play again): nothing to resume
        gadgetCleanup()
        b28Cleanup()
        core.pause()
        core.onFrame = nil
        trigger = false
        VoiceCommander.shared.stop()
        VoiceCommander.shared.onCommand = nil
        if kind == .treasure { core.setRoomOcclusion(false) }
        // build 25 (audit I6): free the ladder / pickup weapons' maps when the match ends
        ModelLibrary.leaveMatch(keepingModels: [store.blaster.model, store.secondary.model])
    }

    // MARK: Build 23: background / foreground (iOS may end a big AR app left in the background)

    var backgrounded = false

    /// The app went to the background: pause the run, stop the camera session (frees the camera buffers), drop
    /// cached textures nothing uses, and save the run so it survives if iOS ends the app.
    func enterBackground() {
        autoPause()
        saveSnapshot()
        guard !backgrounded else { return }
        backgrounded = true
        core.pause()
        ModelLibrary.trimTextures()
    }

    /// Back on screen: the same match carries on (never reset). ARKit relocalizes against the same session; the
    /// pause card stays up until the player taps Resume.
    func enterForeground() {
        guard backgrounded else { return }
        backgrounded = false
        // build 25 (battery): the camera stays off while the pause card is up; Resume starts it again
        if core.onFrame != nil && !PauseCamera25.shouldStop(paused: paused, backgrounded: false, online: OnlineSession.current != nil) { core.resume() }
        Music.shared.resumeIfNeeded()
    }

    /// iOS memory warning while playing: drop what can be rebuilt.
    func memoryWarning() { ModelLibrary.trimTextures() }

    func saveSnapshot() {
        guard state != .over, OnlineSession.current == nil, arenaMode == nil else { return }
        if case .warmup = state { return }
        if state == .roomCheck { return }
        let name: String
        switch kind {
        case .solo: name = "solo"
        case .practice: name = "practice"
        case .defend: name = "defend"
        case .timeAttack: name = "timeAttack"
        case .bossRush: name = "bossRush"
        case .treasure: name = "treasure"
        }
        MatchResume.save(SoloSnapshot(kind: name, longRange: longRange, wave: engine.wave, score: engine.score, shield: engine.shield,
                                      elapsed: now, rounds: loadout.rounds, savedAt: Date().timeIntervalSince1970))
    }

    /// Carry on a run from a snapshot (Waves only): the next wave is the saved one, same score and shield.
    func applyRestore(_ s: SoloSnapshot) {
        guard kind == .solo, s.resumable else { return }
        engine.restore(wave: s.wave, score: s.score, shield: s.shield)
        MatchResume.clear()
    }

    /// The screen came back after `stop()` (it was covered): pick the same match up again.
    func resume() {
        guard !stopped, core.onFrame == nil, state != .over else { return }
        core.onFrame = { [weak self] dt in self?.frame(dt) }
        // build 31: the camera stays off while the pause card is up (Resume starts it), as after backgrounding
        if MatchLife31.cameraOnReturn(paused: paused, backgrounded: backgrounded, online: OnlineSession.current != nil) { core.resume() }
        startVoice()
    }

    func setPaused(_ p: Bool) {
        guard state != .over else { return }
        paused = p
        hud.paused = p
        if p { trigger = false } else { hud.cameraFailed = false }
        // build 25 (battery): the pause card stops the camera / AR session; Resume continues the same session
        if PauseCamera25.shouldStop(paused: p, backgrounded: backgrounded, online: OnlineSession.current != nil) {
            core.pause()
        } else if !p, !backgrounded, core.onFrame != nil {
            core.resume()
        }
        flushHUD(force: true)
    }

    /// Build 14: the app left the screen (call, Control Centre, home swipe) or the camera was interrupted: pause the
    /// run so drones do not keep shooting while you are away. Not in the online race (its clock is shared).
    func autoPause() {
        trigger = false
        burstLeft = 0
        guard AutoPauseRule.shouldPause(over: state == .over, alreadyPaused: paused, pickingPerk: state == .perk,
                                        roomCheck: state == .roomCheck, online: OnlineSession.current != nil) else { return }
        setPaused(true)
    }

    /// Build 18: leaving from the pause menu keeps what the run earned (XP, Sparks, stats, best scores) instead of
    /// throwing it away (a top complaint about other AR shooters: "coins not credited after leaving Solo").
    func bankBeforeLeaving() {
        guard state != .over else { return }
        if case .warmup = state { return }
        guard engine.score > 0 || engine.dronesCleared > 0 || hud.rings > 0 || hud.found > 0 else { return }
        if arenaMode != nil { endArena(won: false); return }
        switch kind {
        case .solo: endRun()
        case .practice: endPractice()
        case .defend, .timeAttack, .bossRush: endMode(won: false)
        case .treasure: endTreasure()
        }
    }

    /// First-match tips closed: remember it and start the warm-up.
    func finishHowTo() {
        HowToPlay.markSeen()
        hud.howTo = false
        if Training28.shouldShow(uiTest: AppEnv.uiTest, online: OnlineSession.current != nil, calloutsOn: store.profile.settings.callouts28) {
            hud.b28.training = true   // build 28: the callout training follows the tips (still holding the warm-up)
        } else { holding = false }
        flushHUD(force: true)
    }

    func look(dx: Float, dy: Float) { core.look(dx: dx, dy: dy) }

    // MARK: - Controls

    func toggleAim() { setAim(!hud.aiming) }

    /// Build 23: ADS on/off (AIM tap toggles; Settings › Controls › Hold to aim uses press / release).
    func setAim(_ on: Bool) {
        guard on != hud.aiming else { return }
        hud.aiming = on
        // build 28: aiming always opens the scope view (owner: "aiming shows nothing"): 2x, or 4x for snipers / 4x scope
        if on { let b = loadout.current; zoomStep = max(2, ScopeZoom.defaultStep(sniper: b.cls == .sniper, scope4x: b.attachments.contains(.scope4x))) }
        core.weapon.aiming = hud.aiming
        core.aimingDownSights = hud.aiming
        applyZoom()
        Haptics.shared.tap()
    }

    /// Build 23: zoom chip while aiming: 1x → 2x → 4x → 8x (sniper; 4x scope up to 4x, others up to 2x).
    func cycleZoom() {
        guard hud.aiming else { setAim(true); return }
        let b = loadout.current
        zoomStep = ScopeZoom.next(after: zoomStep, sniper: b.cls == .sniper, scope4x: b.attachments.contains(.scope4x))
        applyZoom()
        Haptics.shared.tap()
    }

    /// Pinch on the scope: any value inside the weapon's range.
    func setZoomStep(_ z: Double) {
        guard hud.aiming else { return }
        let b = loadout.current
        let c = ScopeZoom.clamp(z, sniper: b.cls == .sniper, scope4x: b.attachments.contains(.scope4x))
        guard abs(c - zoomStep) > 0.05 else { return }
        zoomStep = c
        applyZoom()
    }

    func applyZoom() {
        let b = loadout.current
        let sniper = b.cls == .sniper, s4 = b.attachments.contains(.scope4x)
        if hud.aiming { zoomStep = ScopeZoom.clamp(zoomStep, sniper: sniper, scope4x: s4) } else { zoomStep = 1 }
        hud.zoomStep = zoomStep
        hud.zoom = hud.aiming ? max(b.zoom, zoomStep) : 1
        // build 23: 2x and up use the lens (magnified camera crop inside the lens + the virtual scene by the same
        // factor, so drones stay aligned); 1x is the plain red-dot sight. Outside the lens the feed is untouched.
        hud.scope = hud.aiming && zoomStep >= 2
        core.weapon.hidden = hud.scope
        core.setScope(hud.scope, zoom: zoomStep)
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

    func syncWeaponHUD() {
        // build 28: room marks in the equipped weapon's own style and colour
        core.room.style28 = DecalStyle28.texture(for: loadout.current.arch)
        core.room.tint28 = UIColor(hex: GearCatalog.design(loadout.current.gearKey)?.accent ?? 0x3DF5FF)
        hud.rounds = loadout.rounds
        hud.mag = loadout.current.mag
        hud.weaponName = loadout.current.name
        hud.weaponModel = loadout.current.gearKey
        hud.otherModel = loadout.other.gearKey
        hud.reload = loadout.reloadProgress(now: now)
    }

    // MARK: - Loop

    var now: Double { core.time }

    func frame(_ dt: Float) {
        if paused || holding || warming { flushHUD(); return }
        let pose = core.pose()
        // build 9 Online Arena: send the real score, end the run when the 5 minutes are up
        if kind == .solo, let o = OnlineSession.current, state != .over {
            o.tick(score: engine.score, wave: engine.wave, alive: true)
            if o.timeUp { endRun(); return }
        }

        updateFeel(dt, pose)
        stepReprobe()
        switch state {
        case .warmup(let t):
            var left = t - Double(dt)
            // build 33: Skip on the gate's opening sequence = gate open now and GO in a second
            if skipPortalRequested {
                skipPortalRequested = false
                core.portal.skipIntro()
                left = min(left, 1.0)
            }
            if hud.portalIntro && !core.portal.introRunning { hud.portalIntro = false }
            // build 16: the room is measured one direction per frame from the start of the warm-up
            if !portalOpened {
                if probeJob == nil { probeJob = RoomProbeJob(pose: pose) }
                probeJob?.step(core)
            }
            // build 10: measure the room first. Too small (a car, a corridor) -> warning card, countdown on hold.
            // Then the gate opens only on a real wall (3 m away when the room has one, 2.5 m in a small room).
            if !portalOpened && left <= 3.3 {
                portalOpened = true
                let a = probeJob?.finish(core) ?? core.probeRoom(pose)
                probeJob = nil
                arena = a
                if core.isAR && a.tooSmall && !smallRoomAccepted {
                    state = .roomCheck
                    hud.smallRoom = true
                    hud.countdown = nil
                    hud.letterbox = false
                    hud.banner = nil
                    Haptics.shared.warning()
                    publish()
                    return
                }
                if kind != .practice && kind != .treasure, core.openPortal(pose, arena: a) != nil {
                    hud.banner = L.lang == .ar ? "البوابة تنفتح…" : L.tr("PORTAL OPENING…")
                    hud.portalIntro = true   // build 33: the gate's opening sequence (skippable)
                }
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
                if hud.banner == (L.lang == .ar ? "البوابة تنفتح…" : L.tr("PORTAL OPENING…")) { hud.banner = nil }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.hud.countdown = nil }
                origin = pose.pos
                if kind != .treasure {
                    core.placeFloorMarker(near: pose.pos + simd_normalize(SIMD3<Float>(pose.fwd.x, 0, pose.fwd.z) + 0.0001) * 3.2)
                }
                beginGhost(pose)
                if arenaMode != nil { beginArena(pose) } else {
                switch kind {
                case .practice: beginPractice(pose)
                case .solo: startNextWave()
                case .defend: beginDefend(pose)
                case .timeAttack: beginTimeAttack(pose)
                case .bossRush: modeStart = now; startNextRush()
                case .treasure: beginTreasure(pose)
                }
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
        case .fighting, .perk, .over, .roomCheck:
            break
        }
        if state == .roomCheck { publish(); return }

        if arenaMode != nil { arenaFrame(dt, pose) } else {
        switch kind {
        case .practice: practiceFrame(dt, pose)
        case .treasure: treasureFrame(dt, pose)
        default: soloFrame(dt, pose)
        }
        }
        build10Frame(dt, pose)
        gadgetFrame(dt, pose)
        build28Frame(dt, pose)
        loadout.update(now: now)
        // auto-fire (Settings › Controls): fires while the crosshair is on a target
        // build 23: Settings › Controls › Fire mode = Simple fires by itself while the crosshair is on a drone
        let auto = SimpleFireRule.shouldFire(mode: GameConfig.settings.fireMode, onTarget: hud.onTarget, fighting: state == .fighting,
                                             safetyBlocked: CACurrentMediaTime() < safetyBlockUntil, competitive: OnlineSession.current != nil)
        if loadout.current.arch.charges {
            chargeFrame(dt, auto: auto)
        } else {
            if chargeT > 0 { chargeT = 0; hud.charge27 = 0 }
            let wants = latch.wantsShot(isAuto: loadout.current.isAuto)
            if wants || burstLeft > 0 || auto { tryFire(core.aimPose(), auto: auto && !wants) }
        }
        core.weapon.setLoaded(loadout.rounds > 0 || loadout.isReloading)
        // build 23: crosshair bloom recovers slowly while firing, fast once you let go
        spreadHeat = max(0, spreadHeat - Double(dt) * (latch.down ? CrosshairBloom.recoverHeld : CrosshairBloom.recoverReleased))
        updateTargetLock(pose)
        if now - lastRadar > 0.1 { lastRadar = now; updateRadar(pose); updateTags25(pose) }
        publish()
    }


    // HUD publishing (build 7): `hud` is mutated freely by game code, but SwiftUI hears about it at most 30 times a
    // second (20 when the phone is hot), never once per bullet / hit / popup.
    var sentHUD = HUD()
    var hudThrottle = PublishThrottle(hz: 30)
    func flushHUD(force: Bool = false) {
        guard hud != sentHUD else { return }
        hudThrottle.interval = Perf30.hudInterval(level: core.perf.level)
        guard hudThrottle.ready(CACurrentMediaTime(), force: force) else { return }
        sentHUD = hud
        objectWillChange.send()
    }

    func publish() {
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
        if kind == .practice && arenaMode == nil { h.timeLeft = max(0, Int(ceil(practiceEnd - now))) }
        switch kind {
        case .timeAttack:
            h.timeLeft = modeEnd > 0 ? max(0, Int(ceil(modeEnd - now))) : Int(TimeAttackRules.duration)
            h.tags = modeTags
        case .defend:
            h.coreFrac = (Double(max(0, coreHP)) / Double(DefendRules.coreHP) * 50).rounded() / 50
            h.modeWave = defendWave
        case .treasure:
            h.timeLeft = treasureEnd > 0 ? max(0, Int(ceil(treasureEnd - now))) : Int(TreasureRules.duration)
        case .bossRush:
            h.rushIndex = rushIndex
            h.elapsed = modeStart > 0 && state != .over ? Int(now - modeStart) : h.elapsed
        default: break
        }
        wasReloading = r != nil
        hud = h
        flushHUD()
    }

    func updateRadar(_ pose: ArenaCore.Pose) {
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

    /// Build 25: screen tags for the minimal HUD (10 Hz, positions rounded so the HUD only redraws when they move).
    func updateTags25(_ pose: ArenaCore.Pose) {
        guard GameConfig.settings.enemyTags || radarRevealing, state != .over else { if !hud.tags25.isEmpty { hud.tags25 = [] }; return }
        let v = core.view
        let screen = v.superview?.bounds.size ?? v.bounds.size
        let o = v.frame.origin
        func tag(_ id: String, _ kind: EnemyTag25.Kind, _ name: String, _ hp: Double, _ p: SIMD3<Float>) -> EnemyTag25 {
            let front = simd_dot(p - pose.pos, pose.fwd) > 0.05
            let pt = core.project(p).map { CGPoint(x: $0.x + o.x, y: $0.y + o.y) }
            let r = EnemyTagRule.place(point: pt, inFront: front, screen: screen)
            let m = Int(SpawnRules.flatDistance(p, pose.pos).rounded())
            return EnemyTag25(id: id, kind: kind, name: name, hp: (hp * 20).rounded() / 20,
                              x: (r.x / 2).rounded() * 2, y: (r.y / 2).rounded() * 2, onScreen: r.onScreen,
                              angle: (r.angle * 20).rounded() / 20, metres: m)
        }
        var out: [EnemyTag25] = []
        for d in drones where d.spawnT > 0.3 {
            let lift: Float = d.parts.grounded ? d.parts.halfHeight * 1.15 + 0.1 : d.parts.radius + 0.12
            let head = d.position + SIMD3<Float>(0, lift, 0)
            let hp = Double(max(0, d.hp)) / Double(max(1, d.maxHP))
            out.append(tag("d\(d.uid)", d.boss != nil ? .boss : .enemy, d.name, hp, head))
        }
        for (i, w) in b24.pickups.enumerated() where w.readyAt <= now {
            let t = tag("p\(i)", .pickup, w.blaster.name, 1, w.pos + SIMD3<Float>(0, 0.55, 0))
            if t.onScreen { out.append(t) }   // pickups: no edge arrows, only a small label when in view
        }
        if out != hud.tags25 { hud.tags25 = out }
    }

    func addFeed(_ left: String, _ right: String, color: UInt32, mine: Bool = true) {
        feedID += 1
        var f = hud.feed
        f.append(FeedLine(id: feedID, left: left, right: right, weapon: loadout.current.gearKey, color: color, mine: mine))
        if f.count > 4 { f.removeFirst(f.count - 4) }
        hud.feed = f
    }

    // MARK: - Waves

    func startNextWave() {
        if engine.wave > 0 && !hurtThisWave { missionEvent(.cleanWave) }
        hurtThisWave = false
        let plan = engine.nextWave()
        origin = core.pose().pos
        reprobe()
        spawnQueue = plan.drones.map { spec -> (DroneSpec?, BossKind?, Int) in (spec, nil, spec.hp) }
        if let b = plan.boss { spawnQueue.insert((nil, b, plan.bossHP), at: 0) }
        spawnTimer = 0.6
        core.portal.wave(boss: plan.boss != nil)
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

    func spawn(_ spec: DroneSpec?, _ boss: BossKind?, hp: Int, pose: ArenaCore.Pose) {
        let facing = atan2(pose.fwd.z, pose.fwd.x)
        // build 25: new enemies are spread across the view in front of you (not stacked, not behind you), away from
        // the ones already there, 8-12 m away (never under 6 m); they hold 3.5 m+ from you (Spawn25)
        let taken = drones.map { atan2($0.position.z - pose.pos.z, $0.position.x - pose.pos.x) }
        let theta = Spawn25.angle(facing: facing, existing: taken, pick: Float.random(in: 0...1))
        let d: Drone
        if let boss {
            let parts = DroneFactory.boss(boss)
            d = Drone(parts: parts, kind: nil, boss: boss, uid: nextUID, hp: hp, theta: facing, radius: SpawnRules.bossMin + (parts.grounded ? 0.2 : 0), height: 0.45, omega: 0.12, fire: 2.0)
            // room-built boss: its arena is the most open part of the room; it breaks in through the far wall
            if let a = arena ?? (core.isAR ? core.probeRoom(pose) : nil) {
                let l = a.bossLayout(facing: facing)
                let dir = SIMD3<Float>(cos(l.angle), 0, sin(l.angle))
                d.center = SIMD3<Float>(origin.x, origin.y, origin.z) + dir * l.center
                d.radius = l.orbit
                d.arcBase = l.angle
                d.theta = l.angle
                // build 11: no wall-breaking entrance (room destruction removed); it comes through the portal or appears
            }
        } else if let spec {
            let parts = DroneFactory.drone(spec.kind)
            if kind == .defend {
                // drones come in from the far side of the core (never next to you), high, then dive at it
                let toCore = corePos - pose.pos
                let away = atan2(toCore.z, toCore.x)
                let th = away + Float.random(in: -1.3...1.3)
                d = Drone(parts: parts, kind: spec.kind, boss: nil, uid: nextUID, hp: spec.hp, theta: th, radius: Float.random(in: 2.4...3.4),
                          height: Float.random(in: 0.9...1.6), omega: Float.random(in: 0.25...0.5) * (Bool.random() ? 1 : -1),
                          fire: spec.kind == .stinger ? spec.kind.fireEvery * Double.random(in: 0.8...1.6) : 999)
            } else {
                let roomFree = arena.map { $0.free(atAngle: theta) }
                let radius = Spawn25.radius(unit: Float.random(in: 0...1), roomFree: roomFree)
                let w = spec.kind.speed / radius * (Bool.random() ? 1 : -1)
                // build 24: robot modes use humanoid sci-fi robots (clearly machines) instead of drones
                let unitParts = arenaMode?.usesRobots == true ? DroneFactory.robot(ally: false) : parts
                d = Drone(parts: unitParts, kind: spec.kind, boss: nil, uid: nextUID, hp: spec.hp, theta: theta, radius: radius,
                          height: Float.random(in: -0.35...0.6), omega: w, fire: spec.kind.fireEvery * Double.random(in: 0.8...1.6))
            }
        } else { return }
        nextUID += 1
        d.planAfter = now + Double.random(in: 1.5...3.5)
        d.parts.root.scale = SIMD3<Float>(repeating: 0.01)
        d.parts.root.position = orbitPos(d)
        if core.portal.canSpawn {
            d.emerge = core.portal.center + core.portal.normal * 0.05
            d.parts.root.position = d.emerge!
            core.portal.pulse()
        }
        if d.emerge == nil {
            // no gate / wall: materialise in open space, at least 3.5 m from you (2.5 m in a small room; bosses 4 m)
            let minD = d.boss != nil ? Spawn25.bossMin : Spawn25.spawnMin
            d.parts.root.position = SpawnRules.pushOut(d.parts.root.position, from: pose.pos, fallbackDir: pose.fwd, minimum: minD)
        }
        d.lastPos = d.parts.root.position
        d.waypoint = d.parts.root.position
        core.root.addChild(d.parts.root)
        core.addBlobShadow(under: d.parts.root, size: d.parts.radius * 2.2)
        drones.append(d)
        if arenaMode != nil { arenaDecorate(d) }
        core.sprite("fx_ring", at: d.parts.root.position, size: d.boss != nil ? 1.6 : 0.6, color: d.color, alpha: 0.9, life: 0.5, grow: 2)
        if d.emerge != nil { SFX.shared.play(.whoosh, volume: 0.45) }
        core.burst(at: d.parts.root.position, color: d.color, count: 10, speed: 0.8, size: 0.012)
    }

    var waveActive: Bool {
        switch state {
        case .fighting, .intro: return true
        default: return false
        }
    }

    func orbitPos(_ d: Drone) -> SIMD3<Float> {
        if kind == .defend && d.boss == nil {
            return SIMD3<Float>(corePos.x + cos(d.theta) * d.radius,
                                corePos.y + d.height + sin(Float(now) * 1.4 + d.bob) * 0.05,
                                corePos.z + sin(d.theta) * d.radius)
        }
        let c = d.center ?? origin
        if d.parts.grounded {
            // walkers stay on the floor; a slow stomp bob
            let fy = core.floorY ?? (origin.y - 1.35)
            return SIMD3<Float>(c.x + cos(d.theta) * d.radius,
                                fy + d.parts.halfHeight * max(0.01, d.spawnT) + abs(sin(Float(now) * 2.2 + d.bob)) * 0.012,
                                c.z + sin(d.theta) * d.radius)
        }
        return SIMD3<Float>(c.x + cos(d.theta) * d.radius,
                            origin.y + d.height + sin(Float(now) * 1.4 + d.bob) * 0.1,
                            c.z + sin(d.theta) * d.radius)
    }

    func soloFrame(_ dt: Float, _ pose: ArenaCore.Pose) {
        if waveActive {
            spawnTimer -= Double(dt)
            // build 25: at most 3 enemies at once on Normal (Easy 2, Hard+ 4); the rest wait in the queue
            if spawnTimer <= 0, !spawnQueue.isEmpty,
               kind == .defend || Spawn25.mayRelease(alive: drones.count, difficulty: arenaMode?.usesRobots == true ? botDifficulty : nil,
                                                     bossAlive: drones.contains { $0.boss != nil }) {
                let s = spawnQueue.removeFirst()
                spawn(s.0, s.1, hp: s.2, pose: pose)
                spawnTimer = s.1 != nil ? 1.2 : 0.42
            }
        }

        let speedScale = Float(1 + 0.025 * Double(engine.wave)) * worldSlow
        let dtAll = dt
        for d in drones {
            // build 27: a drone hit by the cryo ray moves at 40 % for a moment
            let dt = now < d.slowUntil ? dtAll * Arsenal27.cryoSlow : dtAll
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
                        d.radius = Spawn25.band(unit: Float.random(in: 0...1))
                        d.height = Float.random(in: -0.4...0.7)
                        d.waypoint = orbitPos(d)
                    }
                    let p = d.parts.root.position
                    d.parts.root.position = p + (d.waypoint - p) * min(1, dt * 3.2 * speedScale)
                } else if d.kind == .seeker {
                    // build 15: seekers close in only to 2.5 m, then burst there (never in your face)
                    d.radius = max(Spawn25.holdMin, d.radius - dt * (d.kind?.speed ?? 0.5) * 0.4 * speedScale)
                    d.theta += dt * 0.25
                    d.parts.root.position = orbitPos(d)
                    if d.spawnT >= 1 && (d.radius <= Spawn25.holdMin + 0.001 || SpawnRules.flatDistance(d.parts.root.position, pose.pos) <= Spawn25.holdMin + 0.15) {
                        engineHurt(12, from: d.position, pose: pose)
                        core.explosion(at: d.position, color: d.color)
                        SFX.shared.play(.explosion)
                        d.hp = 0
                        remove(d)
                        continue
                    }
                } else if d.hide != nil {
                    coverMove(d, dt: dt * speedScale)
                } else if let base = d.arcBase {
                    // room-built boss: paces an arc on the far side of its arena (stays ≥ 4 m away, 3 m in a small room)
                    d.arcPhase += d.omega * 4 * dt * speedScale
                    d.theta = base + d.arcSpan * sin(d.arcPhase)
                    d.parts.root.position = orbitPos(d)
                } else {
                    d.theta += d.omega * dt * speedScale
                    d.parts.root.position = orbitPos(d)
                }
                var fireEvery = d.fireOverride ?? d.boss?.fireEvery ?? d.kind?.fireEvery ?? 0
                if arenaMode != nil && (b24.respawnUntil > now || state != .fighting) { fireEvery = 0 }
                if d.hide != nil && d.coverPhase != 2 { fireEvery = 0 }   // hidden drones only shoot while peeking
                if kind == .defend && d.kind != .stinger { fireEvery = 0 }
                if kind == .timeAttack && d.kind != .stinger && d.kind != .bastion { fireEvery = 0 }
                if fireEvery > 0 && state == .fighting && !trackingHoldsFire {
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
            // build 15: hold range from where you are now (you may have walked): never under 2.5 m (bosses 4 m,
            // 3 m in a small room); a drone that would come closer slides back out and keeps strafing
            if kind != .defend || d.boss != nil {
                let hold = Spawn25.hold(boss: d.boss != nil)
                let p0 = d.parts.root.position
                if SpawnRules.flatDistance(p0, pose.pos) < hold {
                    let out = SpawnRules.pushOut(p0, from: pose.pos, fallbackDir: pose.fwd, minimum: hold)
                    // build 25: slide back out smoothly (a hard snap every frame read as jitter); never under 2.5 m
                    let k = SpawnRules.flatDistance(p0, pose.pos) < SpawnRules.holdMin ? 1 : Arena25.holdBlend(dt: dt)
                    d.parts.root.position = p0 + (out - p0) * k
                }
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
        var keep = orbKeep
        orbKeep = []                     // `keep` owns the spare buffer alone (no copy on write)
        keep.removeAll(keepingCapacity: true)
        for var o in orbs {
            if state == .over { break }   // the run just ended: every orb is already back in the pool
            o.life -= dt
            let p = o.entity.position
            let to = pose.pos - p
            let dist = simd_length(to)
            if let stop = o.stopAt, o.traveled >= stop {
                // build 10: a real object was between the drone and you: the shot splashes on it
                coverBlocked(at: p)
                releaseOrb(o.entity)
                continue
            }
            if dist < 0.22 {
                engineHurt(o.damage, from: p - o.vel * 0.3, pose: pose)
                releaseOrb(o.entity)
                continue
            }
            if now < shieldEnd && dist < 0.75 {
                core.impact(at: p, color: UIColor(hex: 0x3D6BFF))
                SFX.shared.play(.impact, volume: 0.5)
                releaseOrb(o.entity)
                continue
            }
            if o.life <= 0 { releaseOrb(o.entity); continue }
            let speed = simd_length(o.vel)
            if o.stopAt == nil {
                let steer = simd_normalize(simd_normalize(o.vel) + simd_normalize(to) * (0.5 * dt))
                o.vel = steer * speed
            }
            o.traveled += speed * dt * worldSlow
            o.entity.position = p + o.vel * dt * worldSlow
            keep.append(o)
        }
        // a hit above can end the run (endRun / endMode already returned every orb to the pool)
        if state == .over { keep.removeAll(keepingCapacity: true) }
        orbKeep = orbs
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

        if arenaMode == nil && state == .fighting && spawnQueue.isEmpty && drones.isEmpty {
            engine.waveClearedBonus()
            orbs.forEach { releaseOrb($0.entity) }
            orbs.removeAll()
            if kind == .defend {
                missionEvent(.survive)
                if defendWave >= DefendRules.waves {
                    if coreHP * 2 >= DefendRules.coreHP { missionEvent(.coreSafe) }
                    endMode(won: true)
                } else {
                    banner(L.lang == .ar ? "الموجة انصدّت" : L.tr("WAVE HELD"), sub: "\(defendWave)/\(DefendRules.waves)", color: 0x3DF5FF, sound: .streak)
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

    func fireOrb(from d: Drone, pose: ArenaCore.Pose) {
        let shots = d.boss == .twinComets || d.boss == .glacierEye ? 2 : (d.boss != nil ? 3 : 1)
        let start = d.parts.eye.position(relativeTo: core.root)
        let speed = Float(min(2.3, 1.05 + 0.03 * Double(engine.wave)))
        // build 10: is a real object (LiDAR mesh, or a plane without LiDAR) between this drone and you?
        let blockAt = GameConfig.settings.roomCover ? core.lineBlocked(from: start, to: pose.pos) : nil   // build 11: optional, off by default
        for i in 0..<shots {
            let spread = Float(i - shots / 2) * 0.35
            var target = pose.pos + pose.right * spread
            target.y += Float.random(in: -0.08...0.08)
            let dir = simd_normalize(target - start)
            let e = acquireOrb(color: d.color)
            e.position = start
            orbs.append(Orb(entity: e, vel: dir * speed, life: 7, damage: d.damageOverride ?? (d.boss != nil ? 12 : 8), stopAt: blockAt))
        }
        core.sprite("fx_flash", at: start, size: d.boss != nil ? 0.3 : 0.14, color: d.color, alpha: 1, life: 0.1, grow: 1.4)
        SFX.shared.play(.droneShot, volume: 0.55)
    }

    func engineHurt(_ amount: Int, from src: SIMD3<Float>? = nil, pose: ArenaCore.Pose? = nil) {
        guard state != .over else { return }
        if b28.streak.active == .shieldAura {
            popup(L.lang == .ar ? "الهالة صدّتها" : L.tr("AURA BLOCKED"), at: nil, color: Ability28.shieldAura.hex, big: false)
            return
        }
        if now < shieldEnd {
            popup(L.lang == .ar ? "الدرع صدّها" : L.tr("SHIELDED"), at: nil, color: 0x3D6BFF, big: false)
            return
        }
        hud.hurtAmount = HurtLook.flash(damage: amount, maxHP: max(1, hud.maxShield))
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
        if arenaMode == .oneShot { b28Down(); arenaKnocked(); return }
        if engine.takeHit(amount) {
            b28Down()
            if arenaMode != nil { arenaKnocked(); return }
            if kind == .solo { endRun() } else { endMode(won: false) }
        }
    }

    func endRun() {
        core.portal.close()
        state = .over
        trigger = false
        hud.over = true
        hud.banner = nil
        hud.aiming = false
        applyZoom()
        orbs.forEach { releaseOrb($0.entity) }
        orbs.removeAll()
        pickups.forEach { $0.entity.removeFromParent() }
        pickups.removeAll()
        core.timeScale = 1
        core.post.slowmo = 0
        saveGhost(score: engine.score)
        award = store.recordSolo(wave: engine.wave, score: engine.score, drones: engine.dronesCleared, bosses: engine.bossesBeaten,
                                 fired: engine.beamsFired, landed: engine.hitsLanded)
        store.addPlayTime(now)
        if let o = OnlineSession.current, o.playing {
            let top = o.finish(score: engine.score)
            store.recordOnline(score: engine.score, won: top)
            GameCenter.shared.submitOnline(score: engine.score, seconds: now)
        } else {
            if rankedEligible { GameCenter.shared.submit(mode: .waves, score: engine.score, seconds: now, wave: engine.wave) }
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
    func beginDefend(_ pose: ArenaCore.Pose) {
        let fwd = simd_normalize(SIMD3<Float>(pose.fwd.x, 0, pose.fwd.z) + 0.0001)
        let fy = core.floorY ?? (pose.pos.y - 1.35)
        // build 15: the core sits 3 m ahead (2.5 m in a tight room) so drones diving at it stay off your face
        let coreD = EngageRules.coreDistance(arena: arena, facing: atan2(fwd.z, fwd.x))
        corePos = SIMD3<Float>(pose.pos.x + fwd.x * coreD, fy, pose.pos.z + fwd.z * coreD)
        let e = DroneFactory.defenceCore()
        e.position = corePos
        core.root.addChild(e)
        coreEntity = e
        coreHP = DefendRules.coreHP
        core.sprite("fx_ring", at: corePos + SIMD3<Float>(0, 0.05, 0), size: 0.8, color: UIColor(hex: 0x3DF5FF), alpha: 0.9, life: 0.6, grow: 3)
        startDefendWave()
    }

    func startDefendWave() {
        defendWave += 1
        hurtThisWave = false
        reprobe()
        spawnQueue = DefendRules.plan(wave: defendWave).map { ($0, nil, $0.hp) }
        spawnTimer = 0.8
        hud.banner = L.lang == .ar ? "الموجة \(defendWave)/\(DefendRules.waves)" : L.trf("WAVE {0}/{1}", "\(defendWave)", "\(DefendRules.waves)")
        SFX.shared.play(.wave)
        Music.shared.play(defendWave >= DefendRules.waves ? .boss : .match)
        state = .intro(1.6)
    }

    /// A drone reached the core.
    func hitCore(by d: Drone, kind k: DroneKind) {
        coreHP -= DefendRules.coreDamage(k)
        core.explosion(at: d.position, color: d.color, big: false, wreck: false)
        core.wreck(d.parts.pieces, at: d.position, power: 0.8)
        core.lightFlash(at: corePos + SIMD3<Float>(0, 0.3, 0), color: UIColor(hex: 0xFF4A4A), intensity: 60000, radius: 2.5, life: 0.3)
        SFX.shared.play(.explosion, volume: 0.9)
        Haptics.shared.warning()
        hud.hurtPulse += 1
        if let ce = coreEntity { DroneFactory.flashCore(ce, frac: Float(max(0, coreHP)) / Float(DefendRules.coreHP)) }
        popup(L.lang == .ar ? "النواة -\(DefendRules.coreDamage(k))" : L.trf("CORE -{0}", "\(DefendRules.coreDamage(k))"), at: corePos + SIMD3<Float>(0, 0.4, 0), color: 0xFF4A4A, big: false)
        d.hp = 0
        remove(d)
        if coreHP <= 0 {
            core.explosion(at: corePos + SIMD3<Float>(0, 0.25, 0), color: UIColor(hex: 0x3DF5FF), big: true)
            coreEntity?.isEnabled = false
            endMode(won: false)
        }
    }

    /// Time Attack: 90 s of non-stop drones.
    func beginTimeAttack(_ pose: ArenaCore.Pose) {
        modeEnd = now + TimeAttackRules.duration
        hud.banner = L.lang == .ar ? "90 ثانية!" : L.tr("90 SECONDS!")
        spawnTimer = 0.3
        state = .intro(1.0)
        SFX.shared.play(.go)
    }

    /// Boss Rush: the next boss with its escorts.
    func startNextRush() {
        guard rushIndex < BossRushRules.order.count else { return }
        origin = core.pose().pos
        reprobe()
        let b = BossRushRules.order[rushIndex]
        spawnQueue = [(nil, b, BossRushRules.hp(index: rushIndex))] + BossRushRules.escorts(index: rushIndex).map { ($0, nil, $0.hp) }
        spawnTimer = 0.6
        hud.banner = L.lang == .ar ? "زعيم \(rushIndex + 1)/\(BossRushRules.order.count) · \(b.name)" : L.trf("BOSS {0}/{1} · {2}", "\(rushIndex + 1)", "\(BossRushRules.order.count)", "\(b.name)")
        SFX.shared.play(.boss)
        Haptics.shared.heavy()
        Music.shared.play(.boss)
        musicLevel = 2
        state = .intro(1.8)
    }

    /// End of a round-4 mode run: rewards, standings, results card.
    func endMode(won: Bool) {
        guard state != .over, let m = mode, m != .waves else { return }
        core.portal.close()
        state = .over
        trigger = false
        hud.over = true
        hud.banner = nil
        hud.aiming = false
        applyZoom()
        orbs.forEach { releaseOrb($0.entity) }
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
        saveGhost(score: o.rankValue)
        award = store.recordMode(o, drones: engine.dronesCleared, fired: engine.beamsFired, landed: engine.hitsLanded)
        store.addPlayTime(now)
        if rankedEligible { GameCenter.shared.submit(mode: m, score: o.score, seconds: now, wave: o.waves, rushClear: m == .bossRush && won ? o.seconds : nil) }
        SFX.shared.play(won ? .win : .lose)
        Music.shared.play(.menu)
    }

    // MARK: - Practice

    func beginPractice(_ pose: ArenaCore.Pose) {
        core.portal.close()
        practiceEnd = now + (longRange ? LongRangeRules.seconds : 60)
        hud.longRange = longRange
        hud.banner = longRange ? (L.lang == .ar ? "المدى البعيد" : L.tr("LONG RANGE")) : L.t("home.practice")
        state = .intro(1.2)
        if longRange {
            // build 23: one rift target at each range (50 / 75 / 100 m) out past the real walls
            let cap = ThermalPolicy.make(ThermalLevel(ProcessInfo.processInfo.thermalState), wantedFPS: GameConfig.settings.frameRate, batterySaver: PowerSaver25.now).farTargetCap
            for i in 0..<min(LongRangeRules.distances.count, cap) { addRing(pose, index: i) }
        } else {
            for i in 0..<5 { addRing(pose, index: i) }
        }
        SFX.shared.play(.go)
    }

    func addRing(_ pose: ArenaCore.Pose, index: Int) {
        if longRange { addFarRing(pose, index: index); return }
        let facing = atan2(pose.fwd.z, pose.fwd.x)
        var th = facing + Float.random(in: -1.3...1.3)
        if let a = arena, let open = a.openAngle(near: th) { th = open + Float.random(in: -0.2...0.2) }
        let wanted = SpawnRules.wantedRadius(small: arena?.isSmall ?? false, unit: Float.random(in: 0...0.7))
        let r = arena?.radius(atAngle: th, wanted: wanted) ?? wanted
        let colors = BeamColor.all
        let e = DroneFactory.ring(color: colors[(index + rings.count) % colors.count].ui)
        e.position = SIMD3<Float>(origin.x + cos(th) * r, origin.y + Float.random(in: -0.4...0.6), origin.z + sin(th) * r)
        e.scale = SIMD3<Float>(repeating: 0.01)
        core.root.addChild(e)
        rings.append(Ring(entity: e, phase: 0))
    }

    /// Build 23: a far rift target (virtual, beyond the real walls; nothing occludes it by default, so it reads as
    /// seen through the rift). Bigger with distance so 100 m is small at 1x and clear at 4x / 8x.
    func addFarRing(_ pose: ArenaCore.Pose, index: Int) {
        let d = LongRangeRules.distance(forHit: index)
        let facing = atan2(pose.fwd.z, pose.fwd.x)
        let th = facing + Float.random(in: -0.45...0.45)
        let colors = BeamColor.all
        let e = DroneFactory.ring(color: colors[index % colors.count].ui)
        e.position = SIMD3<Float>(origin.x + cos(th) * d, origin.y + d * Float.random(in: 0.02...0.08), origin.z + sin(th) * d)
        e.scale = SIMD3<Float>(repeating: 0.01)
        core.root.addChild(e)
        rings.append(Ring(entity: e, phase: 0, size: LongRangeRules.scale(d), distance: d))
    }

    func practiceFrame(_ dt: Float, _ pose: ArenaCore.Pose) {
        if case .warmup = state { return }
        for i in rings.indices {
            rings[i].phase = min(1, rings[i].phase + dt * 3)
            let e = rings[i].entity
            e.scale = SIMD3<Float>(repeating: max(0.01, rings[i].phase) * rings[i].size)
            e.look(at: pose.pos, from: e.position, relativeTo: core.root)
            e.position.y += sin(Float(now) * 1.5 + Float(i)) * 0.0015
        }
        if state != .over && practiceEnd > 0 && now >= practiceEnd { endPractice() }
    }

    func endPractice() {
        state = .over
        trigger = false
        hud.over = true
        hud.aiming = false
        applyZoom()
        award = longRange ? store.recordLongRange(hits: hud.rings, points: longRangePoints) : store.recordPractice(rings: hud.rings)
        SFX.shared.play(.win)
        Music.shared.play(.menu)
    }

    // MARK: - Firing

    private var lastSafetyNotice: Double = -100

    func tryFire(_ pose: ArenaCore.Pose, auto: Bool = false) {
        guard state != .over, state != .perk, !paused else { burstLeft = 0; return }
        if case .warmup = state { return }
        if arenaMode != nil && b24.respawnUntil > now { return }   // build 24: knocked down, back in a moment
        // build 18 people safety: solo modes are against drones only. When the camera sees a person under the
        // crosshair the shot is held back for a moment (on-device Vision, nothing stored).
        if core.isAR {
            let t = CACurrentMediaTime()
            if t < safetyBlockUntil { return }
            if t - lastSafetyCheck > SoloSafetyRule.checkEvery {
                lastSafetyCheck = t
                sense.check(view: core.view, solo: true) { [weak self] sight in
                    guard let self, case .body = sight else { return }
                    self.safetyBlockUntil = CACurrentMediaTime() + SoloSafetyRule.blockFor
                    self.trigger = false
                    self.burstLeft = 0
                    guard CACurrentMediaTime() - self.lastSafetyNotice > SoloSafetyRule.noticeEvery else { return }
                    self.lastSafetyNotice = CACurrentMediaTime()
                    self.hud.tracking = L.lang == .ar ? "لا تصوّب على الناس — الفردي ضد الدرونات بس" : L.tr("Don't aim at people — solo is drones only")
                    self.flushHUD(force: true)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
                        guard let self else { return }
                        if self.hud.tracking?.hasPrefix(L.lang == .ar ? "لا تصوّب" : L.tr("Don't aim")) == true { self.hud.tracking = nil }
                    }
                }
            }
        }
        let b = loadout.current
        // build 27: hold-to-charge weapons only fire when the charge is released
        if b.arch.charges && !chargeRelease { return }
        // auto-fire holds like a trigger for automatics and taps semi-autos at their own fire rate
        if !b.isAuto && !latch.pending && burstLeft == 0 && !auto { return }
        let wasReloading = loadout.isReloading
        switch loadout.fire(now: now, rateMultiplier: engine.fireRateMultiplier * (active(.rapid) ? 0.55 : 1)) {
        case .busy:
            return
        case .empty:
            pressConsumed = true
            latch.consumed()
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
        latch.consumed()
        if b.isBurst { burstLeft = burstLeft > 0 ? burstLeft - 1 : Blaster.burstCount - 1 }
        engine.fired()
        let base = Double(b.damage(tune: loadout.currentTune)) * (active(.double) ? 2 : 1) * (b.arch.charges ? chargeShot : 1)
        let muzzle = core.muzzle(pose)
        // build 25: aimed shots go exactly down the screen-centre ray (what is in the reticle is what gets hit)
        // build 28: 100% straight down the crosshair ray (no hip drift); only multi-pellet weapons spread
        let cone = Straight28.cone(pellets: b.pellets, spread: b.spread)
        // build 27: every archetype draws its own shot
        let width: Float = b.arch.beamWidth * (b.arch.charges ? Float(0.5 + 0.5 * chargeShot) : 1)
        if !fireArchetype(b.arch, pose: pose, muzzle: muzzle, power: base) {
            for _ in 0..<max(1, b.pellets) {
                let dir = ArenaCore.jitter(pose.fwd, up: pose.up, right: pose.right, cone: b.pellets > 1 ? b.spread : cone)
                castBeam(origin: pose.pos, dir: dir, muzzle: muzzle, power: base, pose: pose, width: width, splash: b.splash)
            }
        }
        core.weapon.fire()
        spreadHeat = min(CrosshairBloom.maxValue, spreadHeat + Double(b.recoil))
        if b.suppressed { SFX.shared.playMuffled(named: b.sound, volume: b.isAuto ? 0.75 : 1) }
        else { SFX.shared.play(named: b.sound, volume: b.isAuto ? 0.75 : 1); SFX.shared.playTail(named: b.sound, volume: b.isAuto ? 0.75 : 1) }
        Haptics.shared.fire(b.cls, recoil: b.recoil)
        if loadout.rounds == 0 {
            // auto reload on the last round
            if loadout.startReload(now: now) {
                core.weapon.startReload(duration: b.reload(tune: loadout.currentTune))
            }
        }
    }

    var hitBuf: [(Float, Drone)] = []

    /// Build 17: the Aim help setting scales the hit test (Standard = ×1; the online race always uses Standard).
    var assist: Float {
        loadout.current.assist * (hud.aiming ? 0.85 : 1) * AimAssistLevel.effective(GameConfig.settings.aimAssist, competitive: OnlineSession.current != nil)
    }

    func castBeam(origin o: SIMD3<Float>, dir d: SIMD3<Float>, muzzle: SIMD3<Float>, power: Double, pose: ArenaCore.Pose, width: Float, splash: Float) {
        var endDist: Float = Straight28.missLength
        if kind == .practice {
            var best: (Int, Float)? = nil
            for (i, r) in rings.enumerated() where r.phase >= 0.3 {
                if let t = ArenaCore.rayHit(origin: o, dir: d, center: Straight28.testPoint(r.entity.position), radius: 0.27 * r.size * assist * EngageRules.aimScale(o, r.entity.position)), t < (best?.1 ?? .infinity) { best = (i, t) }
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
                SFX.shared.play(.hitmark, volume: 0.55)
                if r.distance >= LongShotRule.minDistance, let text = LongShotRule.banner(r.distance) {
                    // build 23: "LONG SHOT 87 m" + bonus points
                    longRangePoints += LongRangeRules.points(r.distance) + LongShotRule.bonus(r.distance)
                    popup(text, at: r.entity.position, color: 0xFFD45A, big: true)
                }
                Haptics.shared.hit()
                if arenaMode != nil { arenaTargetHit(r, pose: pose) } else { addRing(pose, index: hud.rings) }
            } else if let w = roomHit(o, d) {
                endDist = w.distance
                core.room.impact(w, color: beamColor)
            }
            core.beam(from: muzzle, to: o + d * endDist, color: beamColor, width: width)
            return
        }

        if kind == .treasure {
            if let i = treasureShot(o, d) {
                collectArtifact(i, pose: pose)
                core.beam(from: muzzle, to: artifacts[i].pos, color: beamColor, width: width)
                return
            }
            if let w = roomHit(o, d) { endDist = w.distance; core.room.impact(w, color: beamColor) }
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
        let cls = loadout.current.cls
        for dr in drones where dr.spawnT >= HitBox29.minSpawn && dr.hp > 0 {
            // build 29: the visible model box (or the old sphere, whichever is larger) on the exact crosshair ray
            if let t = droneRayT(dr, o, d) { hitBuf.append((t, dr)) }
        }
        if hitBuf.count > 1 { hitBuf.sort { $0.0 < $1.0 } }
        // build 29: the real room only stops shots at drones hiding behind real cover (it used to drop every hit
        // behind any detected wall or plane, though the drone is drawn over the wall and looks hittable)
        let wall = roomHit(o, d)
        if let w = wall { hitBuf.removeAll { HitBox29.wallBlocks(hiding: $0.1.hide != nil, wallDistance: w.distance, targetDistance: $0.0) } }
        let hits = hitBuf
        var orbHit: (Int, Float)? = nil
        for (i, ob) in orbs.enumerated() {
            if let t = ArenaCore.rayHit(origin: o, dir: d, center: ob.entity.position, radius: 0.12 * assist), t < (orbHit?.1 ?? .infinity) { orbHit = (i, t) }
        }
        if let oh = orbHit, oh.1 < (hits.first?.0 ?? .infinity) {
            let i = oh.0, t = oh.1
            let ob = orbs.remove(at: i)
            core.impact(at: ob.entity.position, color: .white)
            releaseOrb(ob.entity)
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
            let caught = drones.filter { simd_distance($0.position, at) < splash + $0.hitRadius }
            for dr in caught {
                any = true
                damage(dr, Int(power.rounded()), pose: pose, sound: false)
                // build 27: Ereshkigal Grip pulls the caught drones to the centre and holds them there
                if loadout.current.arch == .gravity {
                    dr.stunUntil = max(dr.stunUntil, now + Arsenal27.gravityHold)
                    dr.parts.root.position += (at - dr.position) * 0.6
                }
            }
            if loadout.current.arch == .gravity { core.sprite("fx_ring", at: at, size: 0.9, color: beamColor, alpha: 0.9, life: 0.45, grow: 0.2) }
            if any { engine.droneHit(); hud.hitPulse += 1 }
            return
        }
        let arch = loadout.current.arch
        let pierce = engine.level(.pierce) + Arsenal27.pierce(arch)
        var dmg = power
        for (n, h) in hits.prefix(1 + pierce).enumerated() {
            let t = h.0, dr = h.1
            if n == 0 { endDist = t }
            var amount = dmg * Ballistics.falloff(Double(simd_distance(o, dr.position)), loadout.current.cls)
            let eye = dr.parts.eye.position(relativeTo: core.root)
            var isCore = false
            if ArenaCore.rayHit(origin: o, dir: d, center: eye, radius: (dr.boss != nil ? 0.15 : 0.07) * assist * EngageRules.aimScale(o, eye)) != nil {
                amount *= engine.coreMultiplier
                isCore = true
            }
            engine.droneHit()
            core.impact(at: o + d * t, color: beamColor)
            if n == 0 { landed(at: o + d * t, core: isCore) }
            damage(dr, Int(amount.rounded()), pose: pose, sound: n == 0, crit: isCore)
            applyArchetypeEffect(arch, to: dr)
            dmg *= Arsenal27.pierce(arch) > 0 ? Arsenal27.pierceKeep : 0.6
            endDist = max(endDist, t)
        }
        if arch == .disc, let first = hits.first {
            ricochet(from: o + d * first.0, first: first.1, power: power, pose: pose)
        }
        if hits.isEmpty, let w = wall {
            endDist = w.distance
            core.room.impact(w, color: beamColor)
        }
        core.beam(from: muzzle, to: o + d * endDist, color: beamColor, width: width)
    }

    /// The real surface a shot reaches (Settings › Graphics › Room damage; AR only).
    /// Build 29: ray vs the drone's visible box (scaled and turned with it) OR its old hit sphere.
    func droneRayT(_ dr: Drone, _ o: SIMD3<Float>, _ d: SIMD3<Float>) -> Float? {
        let root = dr.parts.root
        let dist = simd_distance(o, dr.position)
        let a = assist * EngageRules.aimScale(o, dr.position)
        let box = HitBox29.ray(origin: o, dir: d, center: root.position, rotation: root.orientation, scale: max(0.01, root.scale.x),
                               min: dr.parts.boxMin, max: dr.parts.boxMax, pad: HitBox29.pad(distance: dist, assist: a))
        let sphere = ArenaCore.rayHit(origin: o, dir: d, center: Straight28.testPoint(dr.position), radius: dr.hitRadius * max(0.01, root.scale.x) * a)
        let boxIn = box.flatMap { $0 <= Straight28.missLength ? $0 : nil }
        switch (boxIn, sphere) {
        case let (b?, s?): return min(b, s)
        case let (b?, nil): return b
        case let (nil, s?): return s
        default: return nil
        }
    }

    /// Build 29: the drone under the crosshair right now (closest), for archetypes that are not a straight beam.
    func aimedDrone(_ pose: ArenaCore.Pose) -> Int? {
        var best: (Int, Float)? = nil
        for (i, dr) in drones.enumerated() where dr.spawnT >= HitBox29.minSpawn && dr.hp > 0 {
            if let t = droneRayT(dr, pose.pos, pose.fwd), t < (best?.1 ?? .infinity) { best = (i, t) }
        }
        return best?.0
    }

    func roomHit(_ o: SIMD3<Float>, _ d: SIMD3<Float>) -> RoomHit? {
        guard GameConfig.roomDamage, core.isAR else { return nil }
        return core.room.raycast(origin: o, dir: d, maxDist: 12)
    }

    func damage(_ d: Drone, _ amount: Int, pose: ArenaCore.Pose, sound: Bool, crit: Bool = false) {
        guard d.hp > 0 else { return }
        d.hp -= amount
        // build 21: small floating damage number (white; red on a weak-point hit) — Settings › Damage numbers
        if GameConfig.settings.damageNumbers && amount > 0 {
            popup("\(amount)", at: d.position + SIMD3<Float>(Float.random(in: -0.06...0.06), 0.12, 0), color: HitMarkLook.numberColor(crit: crit), big: false)
        }
        d.hits += 1
        d.flashTimer = 0.07
        hud.hitPulse += 1
        if sound { SFX.shared.play(.impact, volume: 0.6); Haptics.shared.hit() }
        let every = engine.stunEvery
        if every > 0 && d.hits % every == 0 { d.stunUntil = now + (d.boss != nil ? 0.8 : 1.6) }
        guard d.hp <= 0 else { return }
        hud.killPulse += 1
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
        if arenaMode != nil { arenaKilled(d, at: pos, crit: crit, from: pose.pos) }
        // build 10: no kill-feed line per drone in solo ("Molier … كشّاف" repeated); a compact "+100 كشّاف" popup instead
        remove(d)
        b28Killed(at: pos, pose: pose)
        let burst = engine.level(.burst)
        if burst > 0 {
            for other in drones where simd_distance(other.position, pos) < 0.9 {
                damage(other, Int(Double(loadout.current.damage(tune: loadout.currentTune)) * 0.5 * Double(burst)), pose: pose, sound: false)
            }
        }
    }

    // MARK: - Game feel

    func active(_ p: PowerUp) -> Bool { (powerEnd[p] ?? 0) > now }

    /// Drones and orbs slow down while Slow Time is active (you don't).
    var worldSlow: Float { active(.slowmo) ? 0.4 : 1 }

    func popup(_ text: String, at world: SIMD3<Float>?, color: UInt32, big: Bool) {
        var x: CGFloat = 0.5 + CGFloat.random(in: -0.04...0.04), y: CGFloat = 0.42
        // build 15: the camera view can be narrower than the screen (Wide camera view): map into the host
        let host = core.view.superview
        let b = host?.bounds ?? core.view.bounds
        if let w = world, b.width > 0, let p0 = core.project(w) {
            let pt = host.map { core.view.convert(p0, to: $0) } ?? p0
            x = max(0.08, min(0.92, pt.x / b.width)); y = max(0.12, min(0.85, pt.y / b.height))
        }
        popupID += 1
        let id = popupID
        hud.popups.append(ScorePopup(id: id, text: text, color: color, x: x, y: y, big: big))
        if hud.popups.count > 8 { hud.popups.removeFirst() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in self?.hud.popups.removeAll { $0.id == id } }
    }

    func banner(_ title: String, sub: String? = nil, color: UInt32 = 0xFFB547, sound: SFX.Sound = .streak) {
        fxID += 1
        let id = fxID
        hud.streak = StreakCall(id: id, title: title, sub: sub, color: color)
        SFX.shared.play(sound, volume: 0.85)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { [weak self] in if self?.hud.streak?.id == id { self?.hud.streak = nil } }
    }

    /// Every landed hit: hit-marker tick, combo, core-hit call-out.
    func landed(at p: SIMD3<Float>, core isCore: Bool) {
        combo.hit(now: now)
        ghostHit(p)
        SFX.shared.play(isCore ? .crit : .hitmark, volume: isCore ? 0.7 : 0.55)
        if isCore {
            popup(L.lang == .ar ? "نواة!" : L.tr("CORE!"), at: p, color: 0xFFB547, big: false)
            missionEvent(.cores)
        }
    }

    /// A drone or boss destroyed: score popup with the combo multiplier, multi-tags, streaks, missions, drops,
    /// and the slow-motion moment when a boss goes down.
    func tagged(_ d: Drone, at pos: SIMD3<Float>, points: Int) {
        let mult = combo.multiplier
        let bonus = points * (mult - 1)
        if bonus > 0 { engine.bonus(bonus) }
        popup(Bidi.killPopup(points: points + bonus, name: d.name, mult: mult), at: pos, color: d.boss != nil ? 0xFF4FD8 : 0xFFD98A, big: d.boss != nil)
        let t = combo.tag(now: now)
        if d.boss != nil {
            missionEvent(.boss)
            banner(L.lang == .ar ? "الزعيم انطفى!" : L.tr("BOSS DOWN"), sub: d.name, color: 0xFF4FD8, sound: .slowmo)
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

    func startSlowmo(_ seconds: Float) {
        slowmoLeft = seconds
        core.timeScale = 0.25
        core.post.slowmo = 1
        hud.slowmo = true
        hud.letterbox = true
        Music.shared.duck(for: Double(seconds) + 0.3)
        Haptics.shared.heavy()
    }

    func missionEvent(_ k: SoloMission.Kind) {
        for m in missions.record(k) {
            engine.bonus(m.reward)
            fxID += 1
            let id = fxID
            hud.toast = ToastNote(id: id, title: L.lang == .ar ? "مهمة منجزة · +\(m.reward)" : L.trf("MISSION COMPLETE · +{0}", "\(m.reward)"), detail: m.title)
            SFX.shared.play(.mission)
            Haptics.shared.success()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in if self?.hud.toast?.id == id { self?.hud.toast = nil } }
        }
    }

    func spawnPickup(_ kind: PowerUp, at p: SIMD3<Float>) {
        let e = DroneFactory.powerUp(kind)
        e.position = p
        core.root.addChild(e)
        pickups.append(Pickup(entity: e, kind: kind, life: 11, t: 0))
        core.sprite("fx_ring", at: p, size: 0.3, color: UIColor(hex: kind.hex), alpha: 0.9, life: 0.4, grow: 2.2)
    }

    func collect(_ i: Int, pose: ArenaCore.Pose) {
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
    func updateFeel(_ dt: Float, _ pose: ArenaCore.Pose) {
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

    // MARK: - Build 14: drone shots come from a fixed pool (no entities created or added to the scene during play)

    var orbPool: [Entity] = []
    var orbKeep: [Orb] = []
    /// Test / diagnostics: how many drone-shot entities were ever built (stays flat during long waves).
    private(set) var orbsBuilt = 0

    func buildOrb() -> Entity {
        let e = DroneFactory.orb(color: .white)
        e.isEnabled = false
        core.root.addChild(e)
        orbsBuilt += 1
        return e
    }

    func prewarmOrbs(_ n: Int = 24) {
        while orbPool.count < n { orbPool.append(buildOrb()) }
        orbKeep.reserveCapacity(n)
        orbs.reserveCapacity(n)
    }

    func acquireOrb(color: UIColor) -> Entity {
        let e = orbPool.popLast() ?? buildOrb()
        if e.children.count > 1, let glow = e.children[1] as? ModelEntity {
            glow.model?.materials = [FX.glow(color, alpha: 0.5)]   // cached material: no new material per shot
        }
        e.isEnabled = true
        return e
    }

    func releaseOrb(_ e: Entity) {
        guard e.isEnabled else { return }   // already back in the pool (safe to call twice)
        e.isEnabled = false
        if e.parent == nil { core.root.addChild(e) }
        orbPool.append(e)
    }

    func remove(_ d: Drone) {
        d.parts.root.removeFromParent()
        drones.removeAll { $0 === d }
    }

    func updateTargetLock(_ pose: ArenaCore.Pose) {
        var lock = false
        var range: Float? = nil
        if kind == .practice {
            for r in rings where ArenaCore.rayHit(origin: pose.pos, dir: pose.fwd, center: r.entity.position, radius: 0.27 * r.size * assist * EngageRules.aimScale(pose.pos, r.entity.position)) != nil {
                lock = true
                let d = RangeFinder.distance(pose.pos, r.entity.position)
                range = min(range ?? .infinity, d)
            }
        } else {
            for dr in drones where ArenaCore.rayHit(origin: pose.pos, dir: pose.fwd, center: dr.position, radius: dr.hitRadius * assist * EngageRules.aimScale(pose.pos, dr.position)) != nil {
                lock = true
                let d = RangeFinder.distance(pose.pos, dr.position)
                range = min(range ?? .infinity, d)
            }
        }
        if lock != hud.onTarget { hud.onTarget = lock }
        // build 23: range finder (half-metre steps so the HUD is not republished every frame)
        let text = RangeFinder.readout(range.map { ($0 * 2).rounded() / 2 })
        if text != hud.rangeText { hud.rangeText = text }
    }
}

// MARK: - Build 10: room check, cover, room-built boss, treasure hunt, ghost replay, shield, voice

extension SoloGame {
    var inPlay: Bool {
        switch state {
        case .fighting, .intro, .between: return true
        default: return false
        }
    }

    // MARK: small-space check (warning card buttons)

    /// "Check again" on the warning card: measure the room again; start the countdown if it is big enough now.
    func recheckRoom() {
        guard state == .roomCheck else { return }
        let a = core.probeRoom(core.pose())
        arena = a
        if a.tooSmall {
            Haptics.shared.warning()
            popup(L.lang == .ar ? "بعده ضيّق" : L.tr("STILL TOO TIGHT"), at: nil, color: 0xFF4A4A, big: false)
        } else {
            hud.smallRoom = false
            portalOpened = false
            state = .warmup(3.35)
            Haptics.shared.success()
        }
        flushHUD(force: true)
    }

    /// "Play anyway" on the warning card (your call; spawns still keep 2.5 m away).
    func playAnyway() {
        guard state == .roomCheck else { return }
        smallRoomAccepted = true
        hud.smallRoom = false
        portalOpened = false
        state = .warmup(3.35)
        flushHUD(force: true)
    }

    /// Build 16: the wave-start room check runs over the next frames instead of 24 ray casts at once.
    func reprobe() {
        guard core.isAR else { return }
        reprobeJob = RoomProbeJob(pose: core.pose())
    }

    func stepReprobe() {
        guard let job = reprobeJob, let a = job.step(core) else { return }
        reprobeJob = nil
        applyReprobe(a)
    }

    func applyReprobe(_ a: RoomArena) {
        if a.probes.contains(where: { $0.distance != nil }) { arena = a }
        if a.tooSmall && !smallRoomAccepted {
            let ar = L.lang == .ar
            toast(ar ? "المكان هنا ضيّق" : L.tr("THIS SPOT IS TIGHT"),
                  ar ? "ارجع لمكان أوسع (3 متر فاضية على الأقل)" : L.tr("Move back to open space (at least 3 m clear)"))
        }
    }

    func toast(_ title: String, _ detail: String) {
        fxID += 1
        let id = fxID
        hud.toast = ToastNote(id: id, title: title, detail: detail)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in if self?.hud.toast?.id == id { self?.hud.toast = nil } }
    }

    // MARK: per frame

    func build10Frame(_ dt: Float, _ pose: ArenaCore.Pose) {
        let on = now < shieldEnd
        if let s = shieldEntity, s.isEnabled != on { s.isEnabled = on }
        hud.shieldOn = on
        hud.shieldWait = (ShieldRules.cooldownLeft(lastUsed: shieldUsed, now: now) / ShieldRules.cooldown * 20).rounded() / 20
        if kind == .treasure {
            hud.scanWait = (max(0, TreasureRules.pulseCooldown - (now - lastPulse)) / TreasureRules.pulseCooldown * 10).rounded() / 10
        }
        // build 11: every optional system below is skipped completely unless its Settings switch is on
        if ghostFrame != nil { updateGhost(pose) }
        if GameConfig.settings.roomCover && kind != .practice && kind != .treasure && state == .fighting {
            planCover(pose)
            checkPlayerCover(pose)
        } else if hud.covered {
            hud.covered = false
        }
        // heat: the microphone stops when the iPhone is hot (buttons keep working)
        if GameConfig.settings.voiceCommands && now - lastHeatCheck > 2 {
            lastHeatCheck = now
            if core.perf.isHot && VoiceCommander.shared.listening {
                VoiceCommander.shared.stop()
                let ar = L.lang == .ar
                toast(ar ? "الأوامر الصوتية توقفت" : L.tr("VOICE COMMANDS PAUSED"), ar ? "الجهاز حار؛ الأزرار شغالة" : L.tr("The device is hot; buttons still work"))
            }
        }
    }

    // MARK: drones use real cover (LiDAR)

    /// Every ~0.7 s, up to 3 drones look for a real object near them to hide behind (worked out off the main thread
    /// on a snapshot of the LiDAR class grid). They then hide, peek out to shoot, and hide again.
    func planCover(_ pose: ArenaCore.Pose) {
        guard core.room.meshActive, !coverBusy, now - lastCoverPlan > 0.7, core.perf.level >= 1, kind != .defend else { return }
        lastCoverPlan = now
        let ready = drones.filter { d in
            guard d.hide == nil, d.boss == nil, d.spawnT >= 1, now >= d.planAfter, now >= d.stunUntil, let k = d.kind else { return false }
            return k == .mote || k == .stinger || k == .bastion
        }.prefix(3)
        guard !ready.isEmpty else { return }
        let g = core.room.gridSnapshot
        guard !g.isEmpty else { return }
        let player = pose.pos
        let fy = core.floorY
        let jobs = ready.map { ($0.uid, core.root.convert(position: $0.position, to: nil)) }
        for d in ready { d.planAfter = now + 4 }
        coverBusy = true
        coverQueue.async { [weak self] in
            let list = CoverMath.candidates(g, player: player, floorY: fy)
            var out: [(Int, SIMD3<Float>, SIMD3<Float>)] = []
            for (uid, pos) in jobs {
                if let pl = CoverMath.plan(drone: pos, player: player, grid: g, candidates: list) { out.append((uid, pl.hide, pl.peek)) }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.coverBusy = false
                guard self.state != .over else { return }
                for (uid, h, pk) in out {
                    guard let d = self.drones.first(where: { $0.uid == uid }), d.hide == nil, d.hp > 0 else { continue }
                    let hr = self.core.root.convert(position: h, from: nil)
                    // two drones never share a hiding spot
                    if self.drones.contains(where: { o in o !== d && (o.hide.map { simd_distance($0, hr) < 0.5 } ?? false) }) { continue }
                    d.hide = hr
                    d.peek = self.core.root.convert(position: pk, from: nil)
                    d.coverPhase = 0
                    d.coverCycles = 0
                }
            }
        }
    }

    func coverMove(_ d: Drone, dt: Float) {
        guard let hide = d.hide, let peek = d.peek else { return }
        let p = d.parts.root.position
        switch d.coverPhase {
        case 0:
            let np = p + (hide - p) * min(1, dt * 1.8)
            d.parts.root.position = np
            if simd_distance(np, hide) < 0.08 { d.coverPhase = 1; d.coverT = Float.random(in: 1.3...2.4) }
        case 1:
            d.parts.root.position = hide + SIMD3<Float>(0, sin(Float(now) * 1.6 + d.bob) * 0.02, 0)
            d.coverT -= dt
            if d.coverT <= 0 { d.coverPhase = 2; d.coverT = 1.4; d.fireTimer = min(d.fireTimer, 0.55) }
        default:
            d.parts.root.position = p + (peek - p) * min(1, dt * 4)
            d.coverT -= dt
            if d.coverT <= 0 {
                d.coverCycles += 1
                if d.coverCycles >= 3 { releaseCover(d) } else { d.coverPhase = 1; d.coverT = Float.random(in: 1.2...2.2) }
            }
        }
    }

    func releaseCover(_ d: Drone) {
        let p = d.parts.root.position
        let c = d.center ?? origin
        d.theta = atan2(p.z - c.z, p.x - c.x)
        d.radius = max(SpawnRules.preferredMin, SpawnRules.flatDistance(p, c))
        d.height = p.y - origin.y
        d.hide = nil
        d.peek = nil
        d.coverPhase = 0
        d.coverCycles = 0
        d.planAfter = now + Double.random(in: 5...9)
    }

    // MARK: you use real cover

    /// 4 times a second: is a real object between you and every drone that could shoot? (HUD "محمي").
    func checkPlayerCover(_ pose: ArenaCore.Pose) {
        guard now - lastCoverCheck > 0.25 else { return }
        lastCoverCheck = now
        guard GameConfig.settings.roomCover, core.isAR, kind != .defend else { if hud.covered { hud.covered = false }; return }
        let g: RoomGrid? = core.room.meshActive ? core.room.gridSnapshot : nil
        var threats = 0, blocked = 0
        for d in drones where d.spawnT >= 1 && (d.boss?.fireEvery ?? d.kind?.fireEvery ?? 0) > 0 {
            let p = core.root.convert(position: d.parts.eye.position(relativeTo: core.root), to: nil)
            guard simd_distance(p, pose.pos) < 7 else { continue }
            threats += 1
            if core.lineBlocked(from: p, to: pose.pos, grid: g) != nil { blocked += 1 }
            if threats >= 6 { break }
        }
        let was = hud.covered
        hud.covered = coverState.update(threats: threats, blocked: blocked)
        if hud.covered && !was { Haptics.shared.tap() }
    }

    /// A drone shot stopped by a real object between you and the drone.
    func coverBlocked(at p: SIMD3<Float>) {
        core.impact(at: p, color: UIColor(hex: 0x2CE0C8))
        SFX.shared.play(.impact, volume: 0.45)
        hud.coverPulse += 1
        popup(L.lang == .ar ? "محمي" : L.tr("COVERED"), at: p, color: 0x2CE0C8, big: false)
    }

    // MARK: Babylon Shield (voice "درع" or the button)

    func useShield() {
        guard inPlay, kind != .practice, kind != .treasure, !paused else { return }
        guard ShieldRules.ready(lastUsed: shieldUsed, now: now) else { SFX.shared.play(.empty, volume: 0.5); return }
        shieldUsed = now
        shieldEnd = now + ShieldRules.duration
        SFX.shared.play(.powerup)
        Haptics.shared.heavy()
        popup(L.lang == .ar ? "درع بابل" : L.tr("BABYLON SHIELD"), at: nil, color: 0x3D6BFF, big: true)
        flushHUD(force: true)
    }

    // MARK: voice

    func startVoice() {
        guard GameConfig.settings.voiceCommands, state != .over else { return }
        let vc = VoiceCommander.shared
        vc.onCommand = { [weak self] c in self?.voice(c) }
        vc.onState = { [weak self] on in
            self?.hud.voiceOn = on
            self?.flushHUD(force: true)
        }
        vc.start()
    }

    func voice(_ c: VoiceCommand) {
        guard state != .over else { return }
        switch c {
        case .reload: reload()
        case .swap: switchWeapon()
        case .shield: useShield()
        case .pause: setPaused(true)
        case .resume: setPaused(false)
        case .aim: toggleAim()
        case .scan: scanPulse()
        }
        heardID += 1
        let id = heardID
        hud.voiceHeard = c.label
        flushHUD(force: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { [weak self] in
            guard let self, self.heardID == id else { return }
            self.hud.voiceHeard = nil
            self.flushHUD(force: true)
        }
    }

    // MARK: ghost replay

    func beginGhost(_ pose: ArenaCore.Pose) {
        // build 11: ghost is optional (Settings, off by default); when off nothing is recorded or drawn
        guard ghostAllowed, GameConfig.settings.ghost else { return }
        let f = GhostFrame(origin: pose.pos, forward: pose.fwd)
        ghostFrame = f
        runStart = now
        lastGhostT = 0
        ghostRec = GhostRecorder(kind: ghostKey)
        guard let run = preGhost, run.samples.count > 5 else { return }
        ghostRun = run
        let e = Build10FX.ghost()
        e.isEnabled = false
        core.root.addChild(e)
        ghostEntity = e
        let ar = L.lang == .ar
        toast(ar ? "شبح أفضل جولة وياك" : L.tr("YOUR BEST RUN'S GHOST"), (ar ? "نقاطه " : L.tr("Its score ")) + Bidi.num(run.score))
    }

    func updateGhost(_ pose: ArenaCore.Pose) {
        guard let f = ghostFrame, runStart > 0, state != .over else { return }
        let t = Float(now - runStart)
        ghostRec?.sample(t: t, local: f.toLocal(pose.pos), yaw: atan2(pose.fwd.x, pose.fwd.z) - f.yaw, score: engine.score)
        guard let run = ghostRun, let e = ghostEntity else { lastGhostT = t; return }
        if let g = GhostPlayback.at(run, t: t) {
            let w = f.toWorld(g.pos)
            e.position = core.root.convert(position: w, from: nil)
            e.orientation = simd_quatf(angle: f.yaw + g.yaw, axis: [0, 1, 0])
            e.isEnabled = SpawnRules.flatDistance(w, pose.pos) > 0.8 && t <= run.duration + 1
            if hud.ghostScore != g.score { hud.ghostScore = g.score }
            if e.isEnabled {
                for h in GhostPlayback.hits(run, from: lastGhostT, to: t).prefix(3) {
                    let hw = core.root.convert(position: f.toWorld(SIMD3<Float>(h.x, h.y, h.z)), from: nil)
                    let gun = e.convert(position: SIMD3<Float>(0.14, -0.28, 0.32), to: core.root)
                    core.beam(from: gun, to: hw, color: UIColor(hex: 0xFFD98A), width: 0.005, life: 0.08)
                    core.sprite("fx_flash", at: hw, size: 0.12, color: UIColor(hex: 0xFFD98A), alpha: 0.8, life: 0.15, grow: 1.5)
                }
            }
        }
        lastGhostT = t
    }

    /// A landed hit / found artifact (content-root position) for the recording.
    func ghostHit(_ p: SIMD3<Float>) {
        guard let f = ghostFrame, runStart > 0 else { return }
        ghostRec?.hit(t: Float(now - runStart), local: f.toLocal(core.root.convert(position: p, to: nil)))
    }

    /// End of a run: keep it as the ghost if it beat the saved best (on this iPhone only).
    func saveGhost(score: Int) {
        guard var rec = ghostRec else { return }
        ghostRec = nil
        let run = rec.finish(score: score)
        DispatchQueue.global(qos: .utility).async { GhostStore.offer(run) }
        ghostEntity?.isEnabled = false
    }

    // MARK: treasure hunt

    /// Six Babylonian artifacts hidden under tables and behind seats the LiDAR mesh found (real furniture hides them
    /// thanks to scene occlusion); without LiDAR they lie around the floor, invisible until a scanner pulse.
    func beginTreasure(_ pose: ArenaCore.Pose) {
        core.portal.close()
        core.setRoomOcclusion(true)
        let fy = core.floorY ?? (pose.pos.y - 1.35)
        var spots: [SIMD3<Float>] = []
        if core.room.meshActive {
            let g = core.room.gridSnapshot
            var cands: [SIMD3<Float>] = []
            for (k, c) in g.cells where c == 4 || c == 5 {
                let q = RoomGrid.center(k, cell: g.cell)
                let h = q.y - fy
                if c == 4 && h > 0.4 && h < 1.2 {
                    cands.append(SIMD3<Float>(q.x, fy + 0.05, q.z))                // under a table
                } else if c == 5 && h > 0.2 && h < 1.0 {
                    var dir = SIMD3<Float>(q.x - pose.pos.x, 0, q.z - pose.pos.z)
                    if simd_length(dir) < 0.01 { dir = SIMD3<Float>(0, 0, -1) }
                    let b = q + simd_normalize(dir) * 0.4                          // behind a seat, seen from the start
                    cands.append(SIMD3<Float>(b.x, fy + 0.05, b.z))
                }
                if cands.count > 600 { break }
            }
            spots = TreasureRules.choose(cands, player: pose.pos, seed: seed)
        }
        if spots.count < TreasureRules.count {
            for e in TreasureRules.floorRing(player: pose.pos, floorY: fy, arena: arena, seed: seed &+ 7)
            where spots.count < TreasureRules.count && spots.allSatisfy({ simd_distance($0, e) >= 0.9 }) {
                spots.append(e)
            }
        }
        for (i, sp) in spots.enumerated() {
            let e = Build10FX.artifact(i)
            let lp = core.root.convert(position: sp, from: nil)
            e.position = lp
            e.isEnabled = core.room.meshActive
            core.root.addChild(e)
            artifacts.append(Artifact(entity: e, pos: lp))
        }
        treasureEnd = now + TreasureRules.duration
        hud.found = 0
        hud.banner = L.lang == .ar ? "صيد كنوز بابل" : L.tr("TREASURE HUNT")
        state = .intro(1.4)
        SFX.shared.play(.go)
        let ar = L.lang == .ar
        toast(ar ? "دوّر \(Bidi.num(artifacts.count)) آثار مخفية" : L.trf("FIND {0} HIDDEN ARTIFACTS", "\(artifacts.count)"),
              ar ? "«سكان» يكشف اللي قريبة. اطلق عليها أو امشِ لها." : L.tr("SCAN reveals the near ones. Shoot them or walk up to them."))
    }

    func scanPulse() {
        guard kind == .treasure, inPlay, !paused, now - lastPulse >= TreasureRules.pulseCooldown else { return }
        lastPulse = now
        let pose = core.pose()
        let p = core.root.convert(position: pose.pos, from: nil)
        var n = 0
        for i in artifacts.indices where !artifacts[i].found && simd_distance(artifacts[i].pos, p) <= TreasureRules.revealRadius + 1.4 {
            artifacts[i].revealUntil = now + TreasureRules.revealTime
            n += 1
            let a = artifacts[i].pos
            core.sprite("fx_ring", at: a + SIMD3<Float>(0, 0.08, 0), size: 0.25, color: UIColor(hex: 0xFFD98A), alpha: 1, life: 1.2, grow: 3)
            // a beacon above it (visible over the furniture that hides it)
            core.sprite("fx_glow", at: a + SIMD3<Float>(0, 0.95, 0), size: 0.22, color: UIColor(hex: 0xFFD98A), alpha: 1, life: Float(TreasureRules.revealTime), grow: 1)
        }
        core.sprite("fx_ring", at: p + pose.fwd * 0.9, size: 0.3, color: UIColor(hex: 0x2CE0C8), alpha: 0.9, life: 0.7, grow: 8)
        SFX.shared.play(.whoosh, volume: 0.7)
        Haptics.shared.tap()
        let ar = L.lang == .ar
        popup(n > 0 ? (ar ? "لگيت \(Bidi.num(n)) قريبة" : L.trf("{0} NEARBY", "\(n)")) : (ar ? "ماكو شي قريب، تحرّك" : L.tr("NOTHING NEAR, MOVE")),
              at: nil, color: n > 0 ? 0xFFD98A : 0xFFFFFF, big: false)
        flushHUD(force: true)
    }

    func treasureFrame(_ dt: Float, _ pose: ArenaCore.Pose) {
        if case .warmup = state { return }
        guard state != .over else { return }
        let me = core.root.convert(position: pose.pos, from: nil)
        var nearest: Float? = nil
        var collectAt: Int? = nil
        for i in artifacts.indices where !artifacts[i].found {
            let a = artifacts[i]
            let revealed = now < a.revealUntil
            let show = core.room.meshActive || revealed
            if a.entity.isEnabled != show { a.entity.isEnabled = show }
            a.entity.orientation = simd_quatf(angle: Float(now) * 0.8 + Float(i), axis: [0, 1, 0])
            if let g = a.entity.findEntity(named: "glow"), g.isEnabled != revealed { g.isEnabled = revealed }
            let d = SpawnRules.flatDistance(a.pos, me)
            nearest = min(nearest ?? .infinity, d)
            if d < TreasureRules.collectRadius && collectAt == nil { collectAt = i }
        }
        if let c = collectAt { collectArtifact(c, pose: pose) }
        if now >= nextPing && inPlay, let n = nearest {
            nextPing = now + TreasureRules.pingInterval(n)
            SFX.shared.play(.ring, volume: n < 1.5 ? 0.3 : 0.12)
        }
        if treasureEnd > 0 && now >= treasureEnd { endTreasure() }
    }

    /// A shot at an artifact (revealed, or visible through the LiDAR occlusion); real surfaces in front block it.
    func treasureShot(_ o: SIMD3<Float>, _ d: SIMD3<Float>) -> Int? {
        var best: (Int, Float)? = nil
        for (i, a) in artifacts.enumerated() where !a.found && (core.room.meshActive || now < a.revealUntil) {
            if let t = ArenaCore.rayHit(origin: o, dir: d, center: a.pos + SIMD3<Float>(0, 0.09, 0), radius: 0.2 * assist), t < (best?.1 ?? .infinity) {
                best = (i, t)
            }
        }
        guard let b = best else { return nil }
        if let w = roomHit(o, d), w.distance < b.1 - 0.12 { return nil }
        return b.0
    }

    func collectArtifact(_ i: Int, pose: ArenaCore.Pose) {
        guard artifacts.indices.contains(i), !artifacts[i].found, state != .over else { return }
        artifacts[i].found = true
        let a = artifacts[i]
        let gold = UIColor(hex: 0xFFD98A)
        core.burst(at: a.pos + SIMD3<Float>(0, 0.1, 0), color: gold, count: 22, speed: 1.2)
        core.lightFlash(at: a.pos + SIMD3<Float>(0, 0.2, 0), color: gold, intensity: 40000, radius: 2, life: 0.3)
        a.entity.removeFromParent()
        engine.bonus(TreasureRules.points)
        hud.found += 1
        ghostHit(a.pos)
        let ar = L.lang == .ar
        let names = ar ? ["لوح مسماري", "ختم أسطواني", "تمثال صغير"] : ["Cuneiform tablet", "Cylinder seal", "Statuette"].map(L.tr)
        popup(Bidi.num("+\(TreasureRules.points)") + " " + names[i % 3], at: a.pos, color: 0xFFD98A, big: true)
        SFX.shared.play(.powerup)
        Haptics.shared.success()
        if hud.found >= artifacts.count { endTreasure() }
    }

    func endTreasure() {
        guard state != .over else { return }
        state = .over
        trigger = false
        hud.over = true
        hud.banner = nil
        hud.aiming = false
        applyZoom()
        core.setRoomOcclusion(false)
        let found = hud.found
        let extra = TreasureRules.score(found: found, timeLeft: max(0, treasureEnd - now)) - found * TreasureRules.points
        if extra > 0 { engine.bonus(extra) }
        hud.score = engine.score
        saveGhost(score: engine.score)
        award = store.recordTreasure(found: found, score: engine.score)
        SFX.shared.play(found >= TreasureRules.count ? .win : .lose)
        Music.shared.play(.menu)
    }

    /// Results card numbers for the treasure hunt.
    var treasureFound: (found: Int, total: Int) { (hud.found, max(artifacts.count, TreasureRules.count)) }
}

// MARK: - Build 27: archetype firing (Babylon arsenal)

extension SoloGame {
    /// Hold-to-charge weapons: holding the trigger (or Simple fire on a target) charges; letting go fires. Simple fire
    /// lets go by itself at a full charge.
    func chargeFrame(_ dt: Float, auto: Bool) {
        let arch = loadout.current.arch
        let holding = latch.down || auto
        if holding && !paused && state != .over && !loadout.isReloading && loadout.rounds > 0 {
            let before = chargeT
            chargeT = min(1, chargeT + Double(dt) / max(0.1, arch.chargeTime))
            if before < 1 && chargeT >= 1 { Haptics.shared.tap(); SFX.shared.play(.charge, volume: 0.35) }
            if auto && !latch.down && chargeT >= 1 { releaseCharge() }
        } else if chargeT > 0 {
            releaseCharge()
        }
        if abs(hud.charge27 - chargeT) > 0.02 || (chargeT == 0 && hud.charge27 != 0) { hud.charge27 = chargeT }
    }

    func releaseCharge() {
        let c = chargeT
        chargeT = 0
        hud.charge27 = 0
        latch.consumed()
        guard c >= 0.12 else { return }
        chargeShot = Arsenal27.chargePower(c)
        chargeRelease = true
        tryFire(core.aimPose(), auto: true)
        chargeRelease = false
        chargeShot = 1
    }

    /// Live drones a shot can reach (index ids for the pure rules).
    private func liveTargets() -> [(id: Int, pos: SIMD3<Float>)] {
        drones.enumerated().compactMap { i, d in d.spawnT >= HitBox29.minSpawn && d.hp > 0 ? (i, d.position) : nil }
    }

    /// Archetypes whose shot is not a straight line. Returns false to let the normal shot run.
    func fireArchetype(_ arch: Archetype27, pose: ArenaCore.Pose, muzzle: SIMD3<Float>, power: Double) -> Bool {
        guard kind != .practice, kind != .treasure else { return false }
        let targets = liveTargets()
        switch arch {
        case .smart:
            var ids = Arsenal27.smartTargets(origin: pose.pos, fwd: pose.fwd, candidates: targets)
            // build 29: the drone under the crosshair always gets the first rocket
            if let a = aimedDrone(pose) { if ids.isEmpty { ids = Array(repeating: a, count: Arsenal27.smartRockets) } else { ids[0] = a } }
            guard !ids.isEmpty else { return false }
            let hit = ids.map { drones[$0] }
            for (k, dr) in hit.enumerated() {
                let delay = Double(k) * 0.07
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    guard let self, dr.hp > 0, dr.parts.root.parent != nil else { return }
                    let side = SIMD3<Float>(Float(k % 2 == 0 ? -1 : 1) * 0.12, 0.08, 0)
                    let mid = (muzzle + dr.position) / 2 + side
                    self.core.beam(from: muzzle, to: mid, color: self.beamColor, width: 0.006, life: 0.12)
                    self.core.beam(from: mid, to: dr.position, color: self.beamColor, width: 0.006, life: 0.12)
                    self.core.explosion(at: dr.position, color: self.beamColor, big: false, wreck: false)
                    self.engine.droneHit()
                    self.hud.hitPulse += 1
                    self.damage(dr, Int(power.rounded()), pose: pose, sound: k == 0)
                }
            }
            return true
        case .blade:
            var ids = Arsenal27.bladeHits(origin: pose.pos, fwd: pose.fwd, candidates: targets)
            // build 29: whatever the crosshair is on is always cut (drones hold 4–8 m away; the 4.5 m blade reach
            // meant Enlil Edge / Comet Glaive often did nothing to the drone you aimed at)
            if let a = aimedDrone(pose), !ids.contains(a) { ids.append(a) }
            // the sweep: a fan of short light strokes across the view
            for k in 0..<7 {
                let a = (Float(k) / 6 - 0.5) * 2 * Arsenal27.bladeCone
                let dir = simd_normalize(pose.fwd * cos(a) + pose.right * sin(a))
                core.beam(from: muzzle, to: pose.pos + dir * 2.2 + pose.up * (0.25 - Float(k) * 0.07), color: beamColor, width: 0.01, life: 0.1)
            }
            for dr in ids.map({ drones[$0] }) {
                core.impact(at: dr.position, color: beamColor)
                engine.droneHit()
                damage(dr, Int(power.rounded()), pose: pose, sound: true)
            }
            if let f = ids.first { hud.hitPulse += 1; landed(at: drones[f].position, core: false) }
            return true
        case .maul:
            var ids = Arsenal27.maulHits(origin: pose.pos, dir: pose.fwd, candidates: targets)
            if let a = aimedDrone(pose), !ids.contains(a) { ids.append(a) }
            let far = ids.map { simd_distance(drones[$0].position, pose.pos) }.max() ?? 6
            let end = pose.pos + pose.fwd * min(Arsenal27.maulRange, far + 0.5)
            core.beam(from: muzzle, to: end, color: beamColor, width: 0.03, life: 0.25)
            core.lightFlash(at: end, color: beamColor, intensity: 50000, radius: 2.5, life: 0.3)
            for dr in ids.map({ drones[$0] }) {
                core.explosion(at: dr.position, color: beamColor, big: false, wreck: false)
                engine.droneHit()
                damage(dr, Int(power.rounded()), pose: pose, sound: true)
            }
            if !ids.isEmpty { hud.hitPulse += 1 }
            // it flies back to your hand
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self else { return }
                self.core.beam(from: end, to: self.core.muzzle(self.core.aimPose()), color: self.beamColor, width: 0.02, life: 0.2)
                SFX.shared.play(.whoosh, volume: 0.5)
            }
            return true
        default:
            return false
        }
    }

    /// Hit effects that stay on a drone (cryo slow, stun freeze).
    func applyArchetypeEffect(_ arch: Archetype27, to dr: Drone) {
        switch arch {
        case .cryo:
            dr.slowUntil = max(dr.slowUntil, now + Arsenal27.cryoFor)
        case .stun:
            dr.stunUntil = max(dr.stunUntil, now + (dr.boss != nil ? Arsenal27.stunFor * 0.5 : Arsenal27.stunFor))
            core.sprite("fx_ring", at: dr.position, size: 0.35, color: beamColor, alpha: 0.9, life: 0.3, grow: 1.6)
        default:
            break
        }
    }

    /// Crescent of Sin: the disc bounces to up to two more drones.
    func ricochet(from p: SIMD3<Float>, first: Drone, power: Double, pose: ArenaCore.Pose) {
        let targets = liveTargets()
        guard let firstID = drones.firstIndex(where: { $0 === first }) else { return }
        let ids = Arsenal27.ricochet(from: p, first: firstID, candidates: targets)
        var at = p
        var dmg = power
        for dr in ids.map({ drones[$0] }) {
            dmg *= Arsenal27.ricochetKeep
            core.beam(from: at, to: dr.position, color: beamColor, width: 0.012, life: 0.14)
            core.impact(at: dr.position, color: beamColor)
            engine.droneHit()
            damage(dr, Int(dmg.rounded()), pose: pose, sound: false)
            at = dr.position
        }
    }
}
