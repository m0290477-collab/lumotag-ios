import AVFoundation
import QuartzCore
import CoreHaptics
import UIKit

/// Sound effects: original synthesized UI/game sounds (WAV) plus CC0 weapon, reload and explosion sounds (M4A, see Credits).
final class SFX {
    enum Sound: String, CaseIterable {
        case beam, beamHeavy = "beam_heavy", hit, tag, tagged, count, go, win, lose, wave, boss, perk, pop, orb, hurt, tap, glare, cache, overheat, ring
        case shotPistol = "shot_pistol", shotMagnum = "shot_magnum", shotSMG = "shot_smg", shotRifle = "shot_rifle"
        case shotShotgun = "shot_shotgun", shotSniper = "shot_sniper", shotLauncher = "shot_launcher", shotAK = "shot_ak"
        // build 27: the new archetypes' own voices
        case shotBow = "shot_bow", shotCryo = "shot_cryo", shotBlade = "shot_blade", shotMaul = "shot_maul", shotStun = "shot_stun", shotGravity = "shot_gravity"
        // build 28: the 12 new weapons' own voices + spin / ability / callout cues
        case shotArc = "shot_arc", shotLance = "shot_lance", shotDisc2 = "shot_disc2", shotBeamC = "shot_beamc", shotNova = "shot_nova", shotTwin = "shot_twin"
        case shotScatter = "shot_scatter", shotPulse = "shot_pulse", shotSwarm = "shot_swarm", shotVoid = "shot_void", shotPrism = "shot_prism", shotComet = "shot_comet"
        case spinTick = "spin_tick", spinWin = "spin_win", spinMiss = "spin_miss", abilityOn = "ability_on", calloutPing = "callout_ping"
        case pump = "foley_pump", empty, impact
        case explosion, explosionBig = "explosion_big", droneShot = "drone_shot", taggedHit = "tagged_hit"
        // real weapon foley (CC0 field recordings)
        case magOut = "foley_mag_out", magIn = "foley_mag_in", slide = "foley_slide", charge = "foley_charge", bolt = "foley_bolt"
        case shell = "foley_shell", openGun = "foley_open", closeGun = "foley_close", draw = "foley_draw", casing
        // juice
        case hitmark, crit, tagConfirm = "tag_confirm", streak, levelup, unlock, powerup, mission, slowmo, whoosh, introHit = "intro_hit", xpTick = "xp_tick"
        case heartbeat, countdownTick = "countdown_tick"
        // build 9: frame-drum hits for the daily wheel (original synthesis)
        case drumDum = "drum_dum", drumTek = "drum_tek"
        case portal, hitWall = "hit_wall", hitWood = "hit_wood"

        static func url(_ s: Sound) -> URL? {
            Bundle.main.url(forResource: s.rawValue, withExtension: "wav") ?? Bundle.main.url(forResource: s.rawValue, withExtension: "m4a")
        }
    }

    static let shared = SFX()
    /// Read on the main thread, applied on the audio queue.
    var enabled = true
    /// Settings › Audio: master × SFX level, and master × voice level for announcer call-outs.
    var sfxLevel: Float = 1
    var voiceLevel: Float = 1
    /// Call-outs (countdown, wave, boss, streaks): follow the Voice slider instead of SFX.
    static let voice: Set<Sound> = [.count, .countdownTick, .go, .wave, .boss, .streak, .mission, .levelup, .unlock, .slowmo, .win, .lose, .perk, .portal]

    /// Everything audio runs on this serial queue, so the game loop never waits on Core Audio.
    let queue = DispatchQueue(label: "lumotag.sfx", qos: .userInteractive)

    // Hot sounds (every shot / hit): decoded ONCE into PCM buffers and played on a fixed set of pre-attached
    // AVAudioEngine voices. Nothing is created, decoded or seeked per shot (builds 3-6 used AVAudioPlayer with
    // compressed m4a files: every shot rewound and re-decoded AAC on the main thread, which hitched sustained fire).
    static let hot: Set<Sound> = [.shotPistol, .shotMagnum, .shotSMG, .shotRifle, .shotAK, .shotShotgun, .shotSniper, .shotLauncher,
                                  .casing, .impact, .hitmark, .crit, .hit, .empty, .droneShot, .tagConfirm, .explosion, .explosionBig,
                                  .beam, .beamHeavy, .ring, .taggedHit,
                                  .hitWall, .hitWood,
                                  .shotBeamC, .shotPrism, .shotArc, .shotTwin, .shotPulse]   // build 28: the new automatics
    static let voiceCount = 14
    private let engine = AVAudioEngine()
    private var format: AVAudioFormat?
    private var voices: [(node: AVAudioPlayerNode, speed: AVAudioUnitVarispeed)] = []
    private var nextVoice = 0
    private var buffers: [Sound: AVAudioPCMBuffer] = [:]
    private var engineOK = false
    private var lastRestart: CFTimeInterval = 0

    // Everything else (menus, banners, foley): small pre-created AVAudioPlayer pools (as before), never grown.
    private var pools: [Sound: [AVAudioPlayer]] = [:]
    private var next: [Sound: Int] = [:]
    private(set) var ready = false

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        queue.async { self.setup() }
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
            self?.queue.async { self?.restartEngine() }
        }
        // build 14: after a phone call, Siri or an alarm the sound came back late (first shot after it) and the music
        // stayed silent. Now the audio session, the shot voices and the music come back as soon as it ends.
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw.flatMap(AVAudioSession.InterruptionType.init(rawValue:)) == .ended { self?.recover() }
        }
        nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in self?.recover() }
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.recover() }
        // build 25 (battery): the shot engine stops fully in the background; didBecomeActive → recover() restarts it
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.queue.async { if self.engine.isRunning { self.engine.pause() } }
        }
    }

    /// Brings audio back after an interruption (cheap when nothing was interrupted).
    func recover() {
        queue.async {
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            self.lastRestart = 0
            if !self.engine.isRunning { self.engineOK = false }
            self.restartEngine()
        }
        Music.shared.resumeIfNeeded()
    }

    private func setup() {
        let fmt = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)
        format = fmt
        // no usable audio output (e.g. a headless test machine): keep the AVAudioPlayer fallback only
        let out = engine.outputNode.outputFormat(forBus: 0)
        let hasOutput = out.channelCount > 0 && out.sampleRate > 0
        if let fmt, hasOutput {
            for s in Self.hot { if let url = Sound.url(s), let b = Self.decode(url, to: fmt) { buffers[s] = b } }
            for _ in 0..<Self.voiceCount {
                let n = AVAudioPlayerNode(), v = AVAudioUnitVarispeed()
                engine.attach(n); engine.attach(v)
                engine.connect(n, to: v, format: fmt)
                engine.connect(v, to: engine.mainMixerNode, format: fmt)
                voices.append((n, v))
            }
            engine.prepare()
            restartEngine()
        }
        for s in Sound.allCases where buffers[s] == nil || !engineOK {
            guard let url = Sound.url(s) else { continue }
            let n: Int
            switch s {
            case .shotSMG, .shotRifle, .shotAK: n = engineOK ? 0 : 6
            case .beam, .hit, .pop, .shotPistol, .impact, .droneShot, .hitmark, .casing, .xpTick: n = 3
            default: n = 2
            }
            guard n > 0 else { continue }
            let varies = Self.varied.contains(s)
            pools[s] = (0..<n).compactMap { _ in
                let p = try? AVAudioPlayer(contentsOf: url)
                if varies { p?.enableRate = true }
                p?.prepareToPlay()
                return p
            }
        }
        ready = true
    }

    private func restartEngine() {
        guard !voices.isEmpty else { return }
        if engine.isRunning { engineOK = true; return }
        do { try engine.start(); engineOK = true } catch { engineOK = false }
        if engineOK { for v in voices { v.node.play() } }
    }

    /// Decodes a sound file into one PCM buffer in the engine's format (done once, at launch).
    static func decode(_ url: URL, to fmt: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url),
              let src = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: src)) != nil else { return nil }
        if src.format == fmt { return src }
        guard let conv = AVAudioConverter(from: src.format, to: fmt) else { return nil }
        let ratio = fmt.sampleRate / src.format.sampleRate
        guard let out = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(Double(src.frameLength) * ratio) + 1024) else { return nil }
        var fed = false
        var err: NSError?
        conv.convert(to: out, error: &err) { _, status in
            if fed { status.pointee = .endOfStream; return nil }
            fed = true
            status.pointee = .haveData
            return src
        }
        return err == nil && out.frameLength > 0 ? out : nil
    }

    /// Gunshots and casings get a tiny random pitch so bursts never sound like a loop.
    private static let varied: Set<Sound> = [.shotPistol, .shotMagnum, .shotSMG, .shotRifle, .shotAK, .shotShotgun, .shotSniper, .shotBow, .shotCryo, .shotBlade, .shotMaul, .shotStun, .shotGravity, .shotArc, .shotLance, .shotDisc2, .shotBeamC, .shotNova, .shotTwin, .shotScatter, .shotPulse, .shotSwarm, .shotVoid, .shotPrism, .shotComet, .casing, .impact, .hitmark]

    func play(named name: String, volume: Float = 1) {
        if let s = Sound(rawValue: name) { play(s, volume: volume) }
    }

    /// Never blocks the caller: the work is queued on the audio queue.
    func play(_ s: Sound, volume: Float = 1) {
        Captions.note(s)   // build 17: optional text captions (shown even when the sound is muted)
        guard enabled else { return }
        let lv = volume * (Self.voice.contains(s) ? voiceLevel : sfxLevel)
        guard lv > 0.001 else { return }
        queue.async { self.playNow(s, volume: lv) }
    }

    /// Build 20: the room's answer to a shot: a darker, quieter copy ~70 ms later (a short reverb tail), so a shot
    /// is crack + tail instead of one dry click. Same pooled voices, nothing new is allocated.
    func playTail(named name: String, volume: Float = 1) {
        guard enabled, let s = Sound(rawValue: name) else { return }
        let lv = volume * sfxLevel * 0.24
        guard lv > 0.001 else { return }
        queue.asyncAfter(deadline: .now() + 0.07) { self.playNow(s, volume: lv, rate: Float.random(in: 0.7...0.76)) }
    }

    /// Suppressed gunshot: quieter and pitched down (a muffled crack) on the same pooled voices.
    func playMuffled(named name: String, volume: Float = 1) {
        guard enabled, let s = Sound(rawValue: name) else { return }
        let lv = volume * sfxLevel * 0.42
        guard lv > 0.001 else { return }
        queue.async { self.playNow(s, volume: lv, rate: Float.random(in: 0.78...0.84)) }
    }

    private func playNow(_ s: Sound, volume: Float, rate: Float? = nil) {
        if let b = buffers[s], !voices.isEmpty {
            if !engineOK || !engine.isRunning {
                // interrupted (call, Siri): try to bring the engine back at most once a second
                let t = CACurrentMediaTime()
                if t - lastRestart > 1 { lastRestart = t; engineOK = false; restartEngine() }
                guard engineOK else { return fallback(s, volume) }
            }
            let v = voices[nextVoice % voices.count]
            nextVoice = (nextVoice + 1) % voices.count
            v.node.volume = volume
            v.speed.rate = rate ?? (Self.varied.contains(s) ? Float.random(in: 0.94...1.06) : 1)
            v.node.scheduleBuffer(b, at: nil, options: .interrupts, completionHandler: nil)
            if !v.node.isPlaying { v.node.play() }
            return
        }
        fallback(s, volume)
    }

    private func fallback(_ s: Sound, _ volume: Float) {
        guard let pool = pools[s], !pool.isEmpty else { return }
        let i = next[s, default: 0] % pool.count
        next[s] = i + 1
        let p = pool[i]
        p.volume = volume
        p.currentTime = 0
        if p.enableRate { p.rate = Float.random(in: 0.94...1.06) }
        p.play()
    }

    /// Test hook: how many audio objects exist (must not grow with the number of shots).
    func objectCounts() -> (players: Int, voices: Int, buffers: Int) {
        queue.sync { (pools.values.reduce(0) { $0 + $1.count }, voices.count, buffers.count) }
    }
}

/// Looping background music (CC0 tracks, see Credits) with cross-fades.
final class Music {
    enum Track: String { case menu = "music_menu", match = "music_match", match2 = "music_match2", boss = "music_boss" }
    static let shared = Music()
    var enabled = true { didSet { if !enabled { stop() } else if let t = wanted { play(t) } } }
    /// Settings › Audio: master × music level (applied to the playing track right away).
    var level: Float = 0.8 { didSet { player?.volume = (current == .menu ? MusicRule25.menuVolume : 0.45) * level } }
    private var player: AVAudioPlayer?
    private var current: Track?
    private var wanted: Track?

    /// Build 16: the track file is opened and decoded on a background queue (it took tens of ms on the main thread,
    /// right at match start and at every boss wave); only the swap happens on the main thread.
    private let loadQueue = DispatchQueue(label: "babylon.music.load", qos: .userInitiated)
    private var loading: Track?

    /// Build 25: Settings › Audio › Music during matches (default off). Sound effects are not affected.
    static var matchMusic = false
    var isMatchTrack: Bool { current != nil && current != .menu }

    func play(_ t: Track, volume: Float = 0.45) {
        wanted = t
        // build 25: match / boss music only when the player turned it on; otherwise the menu track fades out
        if !MusicRule25.allowed(matchTrack: t != .menu, matchMusic: Self.matchMusic) {
            if current != nil { stop() }
            return
        }
        let volume = t == .menu ? min(volume, MusicRule25.menuVolume) : volume
        guard enabled, !AppEnv.uiTest, current != t, loading != t,
              let url = Bundle.main.url(forResource: t.rawValue, withExtension: "m4a") else { return }
        loading = t
        loadQueue.async { [weak self] in
            let p = try? AVAudioPlayer(contentsOf: url)
            p?.numberOfLoops = -1
            p?.volume = 0
            p?.prepareToPlay()
            DispatchQueue.main.async {
                guard let self else { return }
                if self.loading == t { self.loading = nil }
                guard let p, self.enabled, self.wanted == t, self.current != t else { return }
                let old = self.player
                old?.setVolume(0, fadeDuration: 0.6)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { old?.stop() }
                p.play()
                p.setVolume(volume * self.level, fadeDuration: 0.8)
                self.player = p
                self.current = t
            }
        }
    }

    /// Build 14: the track was stopped by an interruption (call, Siri): carry on playing it.
    func resumeIfNeeded() {
        guard enabled, !AppEnv.uiTest, let p = player, !p.isPlaying else { return }
        p.play()
    }

    /// Duck the music for a moment (slow-motion final tag, cinematics).
    func duck(for seconds: Double, to level: Float = 0.1) {
        guard let p = player else { return }
        let v = p.volume
        p.setVolume(level, fadeDuration: 0.15)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak p] in p?.setVolume(v, fadeDuration: 0.6) }
    }

    /// Adaptive score: calm/normal fights use the main match loop, pressure (low shield, crowded wave) switches
    /// to the faster loop, bosses get their own track.
    func intensity(_ level: Int) {
        switch level {
        case 2: play(.boss)
        case 1: play(.match2)
        default: play(.match)
        }
    }

    func stop() {
        let old = player
        old?.setVolume(0, fadeDuration: 0.4)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { old?.stop() }
        player = nil
        current = nil
    }
}

final class Haptics {
    static let shared = Haptics()
    /// Settings › Audio › Haptics intensity (0 = off).
    var strength: Float = 1
    private var _enabled = true
    var enabled: Bool {
        get { _enabled && strength > 0.04 }
        set { _enabled = newValue }
    }
    private var k: CGFloat { CGFloat(max(0.05, min(1, strength))) }
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let heavyGen = UIImpactFeedbackGenerator(style: .heavy)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let notify = UINotificationFeedbackGenerator()
    private let select = UISelectionFeedbackGenerator()
    // Core Haptics: one designed pattern per weapon class (falls back to impact feedback where unsupported)
    private var engine: CHHapticEngine?
    private var players: [WeaponClass: CHHapticPatternPlayer] = [:]
    private var engineOK = false
    private var needsStart = false
    private var lastFire: CFTimeInterval = 0
    private let hq = DispatchQueue(label: "lumotag.haptics", qos: .userInteractive)

    private init() { setupEngine() }

    func tap() { if enabled { select.selectionChanged() } }
    func fire() { if enabled { light.impactOccurred(intensity: 0.7 * k) } }
    /// Hit confirmation. Skipped when a shot haptic played a moment ago (one shot = one buzz, not two).
    func hit() {
        guard enabled else { return }
        let t = CACurrentMediaTime()
        if t - lastFire < 0.07 { return }
        if feel(.hit) { return }
        medium.impactOccurred(intensity: k)
    }
    /// Build 35: a confirmed takedown: a firm double knock.
    func kill() {
        guard enabled else { return }
        if feel(.kill) { return }
        heavyGen.impactOccurred(intensity: k)
    }
    func heavy() { if enabled { heavyGen.impactOccurred(intensity: k) } }
    func success() { if enabled { notify.notificationOccurred(.success) } }
    func warning() { if enabled { notify.notificationOccurred(.warning) } }
    /// Being tagged: a strong double thump.
    func tagged() {
        guard enabled else { return }
        if feel(.damage) { return }
        heavyGen.impactOccurred(intensity: k)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { self.notify.notificationOccurred(.error) }
    }
    /// Build 21: low-health heartbeat: two soft thumps.
    func heartbeat() {
        guard enabled else { return }
        light.impactOccurred(intensity: 0.55 * k)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { self.light.impactOccurred(intensity: 0.35 * self.k) }
    }
    func recoil(_ k: Float) { if enabled { medium.impactOccurred(intensity: CGFloat(min(1, max(0.3, k))) * self.k) } }

    /// A shot: the weapon class's own pattern (snappy pistol, buzzy SMG, punchy rifle, heavy shotgun boom,
    /// sniper crack with a rolling tail, launcher thump). The players were built once at launch; starting one is
    /// queued off the main thread, so sustained fire never waits on the haptic server.
    func fire(_ cls: WeaponClass, recoil k: Float) {
        guard enabled else { return }
        lastFire = CACurrentMediaTime()
        if engineOK {
            // build 35: Core Haptics at every strength (scaled by the intensity control), not only above 70 %
            let level = Self.control(strength)
            hq.async {
                guard let p = self.players[cls] else { DispatchQueue.main.async { self.recoil(k) }; return }
                if self.needsStart, let e = self.engine { try? e.start(); self.needsStart = false }
                do {
                    try p.sendParameters([CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: level, relativeTime: 0)], atTime: CHHapticTimeImmediate)
                    try p.start(atTime: CHHapticTimeImmediate)
                } catch {
                    self.needsStart = true
                    DispatchQueue.main.async { self.recoil(k) }
                }
            }
            return
        }
        recoil(k)
    }

    /// Dry fire: a thin, sharp click.
    func dryFire() { if enabled { rigid.impactOccurred(intensity: 0.45 * k) } }
    /// Magazine seated / reload complete.
    func reloadDone() {
        guard enabled else { return }
        if feel(.reloadIn) { return }
        rigid.impactOccurred(intensity: 0.75 * k)
    }
    /// Build 35: reload starts: the cell / magazine unlatches (a light sharp click).
    func reloadStart() {
        guard enabled else { return }
        if feel(.reloadOut) { return }
        rigid.impactOccurred(intensity: 0.4 * k)
    }

    /// Build 35: Core Haptics feel for hits, takedowns, damage and reloads (one player each, built with the engine).
    enum Feel35: String, CaseIterable { case hit, kill, damage, reloadOut, reloadIn }
    private var feelPlayers: [Feel35: CHHapticPatternPlayer] = [:]
    /// Settings strength -> Core Haptics intensity control (never fully silent while haptics are on).
    static func control(_ strength: Float) -> Float { max(0.25, min(1, strength)) }

    /// Plays a designed pattern; false when Core Haptics is unavailable (the caller uses the simple feedback).
    @discardableResult
    func feel(_ f: Feel35) -> Bool {
        guard enabled, engineOK, feelPlayers[f] != nil else { return false }
        let level = Self.control(strength)
        hq.async {
            guard let p = self.feelPlayers[f] else { return }
            if self.needsStart, let e = self.engine { try? e.start(); self.needsStart = false }
            do {
                try p.sendParameters([CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: level, relativeTime: 0)], atTime: CHHapticTimeImmediate)
                try p.start(atTime: CHHapticTimeImmediate)
            } catch { self.needsStart = true }
        }
        return true
    }

    private func makeFeelPlayers(_ e: CHHapticEngine) {
        feelPlayers = [:]
        for f in Feel35.allCases {
            if let pat = try? CHHapticPattern(events: Self.feelEvents(f), parameters: []) { feelPlayers[f] = try? e.makePlayer(with: pat) }
        }
    }

    static func feelEvents(_ f: Feel35) -> [CHHapticEvent] {
        func tr(_ i: Float, _ s: Float, _ t: TimeInterval = 0) -> CHHapticEvent {
            CHHapticEvent(eventType: .hapticTransient, parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: i),
                                                                   CHHapticEventParameter(parameterID: .hapticSharpness, value: s)], relativeTime: t)
        }
        func co(_ i: Float, _ s: Float, _ t: TimeInterval, _ d: TimeInterval) -> CHHapticEvent {
            CHHapticEvent(eventType: .hapticContinuous, parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: i),
                                                                    CHHapticEventParameter(parameterID: .hapticSharpness, value: s)], relativeTime: t, duration: d)
        }
        switch f {
        case .hit: return [tr(0.75, 0.9), tr(0.45, 1.0, 0.045)]                       // crisp tick-tick on the target
        case .kill: return [tr(1.0, 0.7), co(0.6, 0.25, 0.01, 0.08), tr(0.8, 0.5, 0.11)]  // firm double knock
        case .damage: return [tr(1.0, 0.2), co(0.9, 0.1, 0.0, 0.18), co(0.35, 0.05, 0.2, 0.22)] // body thump + rumble
        case .reloadOut: return [tr(0.55, 0.95), tr(0.35, 0.6, 0.06)]                   // latch click + slide
        case .reloadIn: return [tr(0.95, 0.75), co(0.4, 0.3, 0.012, 0.04), tr(0.6, 0.95, 0.09)] // seat clunk + lock
        }
    }

    private func setupEngine() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let e = try CHHapticEngine()
            e.playsHapticsOnly = true
            e.isAutoShutdownEnabled = true
            e.resetHandler = { [weak self] in self?.hq.async { self?.restart() } }
            // auto-shutdown / interruption: the players stay valid, the engine just starts again on the next shot
            e.stoppedHandler = { [weak self] _ in self?.hq.async { self?.needsStart = true } }
            try e.start()
            engine = e
            for c in WeaponClass.allCases {
                if let pat = try? CHHapticPattern(events: Self.events(c), parameters: []) {
                    players[c] = try? e.makePlayer(with: pat)
                }
            }
            makeFeelPlayers(e)
            engineOK = true
        } catch {
            engineOK = false
        }
    }

    private func restart() {
        guard let e = engine else { return }
        do {
            try e.start()
            players = [:]
            for c in WeaponClass.allCases {
                if let pat = try? CHHapticPattern(events: Self.events(c), parameters: []) { players[c] = try? e.makePlayer(with: pat) }
            }
            makeFeelPlayers(e)
            engineOK = true
        } catch { engineOK = false }
    }

    static func events(_ c: WeaponClass) -> [CHHapticEvent] {
        func tr(_ i: Float, _ s: Float, _ t: TimeInterval = 0) -> CHHapticEvent {
            CHHapticEvent(eventType: .hapticTransient, parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: i),
                                                                   CHHapticEventParameter(parameterID: .hapticSharpness, value: s)], relativeTime: t)
        }
        func co(_ i: Float, _ s: Float, _ t: TimeInterval, _ d: TimeInterval) -> CHHapticEvent {
            CHHapticEvent(eventType: .hapticContinuous, parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: i),
                                                                    CHHapticEventParameter(parameterID: .hapticSharpness, value: s)], relativeTime: t, duration: d)
        }
        switch c {
        // build 35: every shot a little stronger with a short low tail (weight in the hand)
        case .pistol: return [tr(1.0, 0.9), co(0.45, 0.4, 0.01, 0.05)]
        case .smg: return [tr(0.75, 0.75), co(0.32, 0.5, 0.005, 0.035)]
        case .rifle: return [tr(1.0, 0.6), co(0.6, 0.3, 0.008, 0.065)]
        case .shotgun: return [tr(1.0, 0.3), co(0.85, 0.18, 0.005, 0.12), tr(0.4, 0.2, 0.12)]
        case .sniper: return [tr(1.0, 0.85), co(0.7, 0.15, 0.01, 0.16), tr(0.35, 0.3, 0.2)]
        case .launcher: return [tr(1.0, 0.15), co(1.0, 0.05, 0.0, 0.28), co(0.4, 0.05, 0.3, 0.2)]
        }
    }
}
