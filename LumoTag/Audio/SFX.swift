import AVFoundation
import UIKit

/// Sound effects: original synthesized UI/game sounds (WAV) plus CC0 weapon, reload and explosion sounds (M4A, see Credits).
final class SFX {
    enum Sound: String, CaseIterable {
        case beam, beamHeavy = "beam_heavy", hit, tag, tagged, count, go, win, lose, wave, boss, perk, pop, orb, hurt, tap, glare, cache, overheat, ring
        case shotPistol = "shot_pistol", shotMagnum = "shot_magnum", shotSMG = "shot_smg", shotRifle = "shot_rifle"
        case shotShotgun = "shot_shotgun", shotSniper = "shot_sniper", shotLauncher = "shot_launcher", shotAK = "shot_ak"
        case pump = "foley_pump", empty, impact
        case explosion, explosionBig = "explosion_big", droneShot = "drone_shot", taggedHit = "tagged_hit"
        // real weapon foley (CC0 field recordings)
        case magOut = "foley_mag_out", magIn = "foley_mag_in", slide = "foley_slide", charge = "foley_charge", bolt = "foley_bolt"
        case shell = "foley_shell", openGun = "foley_open", closeGun = "foley_close", draw = "foley_draw", casing
        // juice
        case hitmark, crit, tagConfirm = "tag_confirm", streak, levelup, unlock, powerup, mission, slowmo, whoosh, introHit = "intro_hit", xpTick = "xp_tick"
        case heartbeat, countdownTick = "countdown_tick"

        static func url(_ s: Sound) -> URL? {
            Bundle.main.url(forResource: s.rawValue, withExtension: "wav") ?? Bundle.main.url(forResource: s.rawValue, withExtension: "m4a")
        }
    }

    static let shared = SFX()
    var enabled = true
    private var pools: [Sound: [AVAudioPlayer]] = [:]
    private var next: [Sound: Int] = [:]

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        for s in Sound.allCases {
            guard let url = Sound.url(s) else { continue }
            let n: Int
            switch s {
            case .shotSMG, .shotRifle, .shotAK: n = 6
            case .beam, .hit, .pop, .shotPistol, .impact, .droneShot, .hitmark, .casing, .xpTick: n = 4
            default: n = 2
            }
            let varies = Self.varied.contains(s)
            pools[s] = (0..<n).compactMap { _ in
                let p = try? AVAudioPlayer(contentsOf: url)
                if varies { p?.enableRate = true }
                p?.prepareToPlay()
                return p
            }
        }
    }

    /// Gunshots and casings get a tiny random pitch so bursts never sound like a loop.
    private static let varied: Set<Sound> = [.shotPistol, .shotMagnum, .shotSMG, .shotRifle, .shotAK, .shotShotgun, .shotSniper, .casing, .impact, .hitmark]

    func play(named name: String, volume: Float = 1) {
        if let s = Sound(rawValue: name) { play(s, volume: volume) }
    }

    func play(_ s: Sound, volume: Float = 1) {
        guard enabled, let pool = pools[s], !pool.isEmpty else { return }
        let i = next[s, default: 0] % pool.count
        next[s] = i + 1
        let p = pool[i]
        p.volume = volume
        p.currentTime = 0
        if p.enableRate { p.rate = Float.random(in: 0.94...1.06) }
        p.play()
    }
}

/// Looping background music (CC0 tracks, see Credits) with cross-fades.
final class Music {
    enum Track: String { case menu = "music_menu", match = "music_match", match2 = "music_match2", boss = "music_boss" }
    static let shared = Music()
    var enabled = true { didSet { if !enabled { stop() } else if let t = wanted { play(t) } } }
    private var player: AVAudioPlayer?
    private var current: Track?
    private var wanted: Track?

    func play(_ t: Track, volume: Float = 0.45) {
        wanted = t
        guard enabled, !AppEnv.uiTest, current != t,
              let url = Bundle.main.url(forResource: t.rawValue, withExtension: "m4a"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return }
        let old = player
        old?.setVolume(0, fadeDuration: 0.6)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { old?.stop() }
        p.numberOfLoops = -1
        p.volume = 0
        p.prepareToPlay()
        p.play()
        p.setVolume(volume, fadeDuration: 0.8)
        player = p
        current = t
    }

    /// Duck the music for a moment (slow-motion final tag, cinematics).
    func duck(for seconds: Double, to level: Float = 0.1) {
        guard let p = player else { return }
        let v = p.volume
        p.setVolume(level, fadeDuration: 0.15)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak p] in p?.setVolume(max(v, 0.3), fadeDuration: 0.6) }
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
    var enabled = true
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let heavyGen = UIImpactFeedbackGenerator(style: .heavy)
    private let notify = UINotificationFeedbackGenerator()
    private let select = UISelectionFeedbackGenerator()

    func tap() { if enabled { select.selectionChanged() } }
    func fire() { if enabled { light.impactOccurred(intensity: 0.7) } }
    func hit() { if enabled { medium.impactOccurred() } }
    func heavy() { if enabled { heavyGen.impactOccurred() } }
    func success() { if enabled { notify.notificationOccurred(.success) } }
    func warning() { if enabled { notify.notificationOccurred(.warning) } }
    /// Being tagged: a strong double thump.
    func tagged() {
        guard enabled else { return }
        heavyGen.impactOccurred(intensity: 1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { self.notify.notificationOccurred(.error) }
    }
    func recoil(_ k: Float) { if enabled { medium.impactOccurred(intensity: CGFloat(min(1, max(0.3, k)))) } }
}
