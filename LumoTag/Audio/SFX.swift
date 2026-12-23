import AVFoundation
import UIKit

/// Original synthesized sound effects (generated for Lumo Tag, bundled as small WAV files).
final class SFX {
    enum Sound: String, CaseIterable {
        case beam, beamHeavy = "beam_heavy", hit, tag, tagged, count, go, win, lose, wave, boss, perk, pop, orb, hurt, tap, glare, cache, overheat, ring
    }

    static let shared = SFX()
    var enabled = true
    private var pools: [Sound: [AVAudioPlayer]] = [:]
    private var next: [Sound: Int] = [:]

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        for s in Sound.allCases {
            guard let url = Bundle.main.url(forResource: s.rawValue, withExtension: "wav") else { continue }
            let n = (s == .beam || s == .hit || s == .pop) ? 4 : 2
            pools[s] = (0..<n).compactMap { _ in
                let p = try? AVAudioPlayer(contentsOf: url)
                p?.prepareToPlay()
                return p
            }
        }
    }

    func play(_ s: Sound, volume: Float = 1) {
        guard enabled, let pool = pools[s], !pool.isEmpty else { return }
        let i = next[s, default: 0] % pool.count
        next[s] = i + 1
        let p = pool[i]
        p.volume = volume
        p.currentTime = 0
        p.play()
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
}
