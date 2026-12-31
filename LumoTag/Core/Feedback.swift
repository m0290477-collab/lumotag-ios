import AVFoundation
import CoreHaptics
import UIKit

/// Sounds and haptics. Small pools of AVAudioPlayers (no engine graph) keep it light on the CPU.
final class SFX {
    static let shared = SFX()
    var soundOn = true
    var musicOn = true { didSet { if !musicOn { music?.stop() } } }
    private var pools: [String: [AVAudioPlayer]] = [:]
    private var music: AVAudioPlayer?
    private var musicName: String?

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
    }

    private func player(_ name: String) -> AVAudioPlayer? {
        var pool = pools[name] ?? []
        if let free = pool.first(where: { !$0.isPlaying }) { return free }
        guard pool.count < 4, let url = Bundle.main.url(forResource: name, withExtension: "m4a"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return pool.first }
        p.prepareToPlay()
        pool.append(p)
        pools[name] = pool
        return p
    }

    func preload(_ names: [String]) { for n in names { _ = player(n) } }

    func play(_ name: String, volume: Float = 1) {
        guard soundOn, let p = player(name) else { return }
        p.volume = volume
        p.currentTime = 0
        p.play()
    }

    func playMusic(_ name: String?) {
        guard musicOn, let name else { music?.stop(); musicName = nil; return }
        if musicName == name, music?.isPlaying == true { return }
        music?.stop()
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a"), let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.numberOfLoops = -1
        p.volume = 0.35
        p.play()
        music = p
        musicName = name
    }
}

final class Haptics {
    static let shared = Haptics()
    var on = true
    private var engine: CHHapticEngine?
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let notify = UINotificationFeedbackGenerator()

    private init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = try? CHHapticEngine()
        engine?.isAutoShutdownEnabled = true
        engine?.resetHandler = { [weak self] in try? self?.engine?.start() }
        try? engine?.start()
    }

    private func pattern(_ events: [CHHapticEvent]) {
        guard on else { return }
        guard let engine, let p = try? CHHapticPattern(events: events, parameters: []), let pl = try? engine.makePlayer(with: p) else { return }
        try? engine.start()
        try? pl.start(atTime: CHHapticTimeImmediate)
    }

    private func tap(_ i: Float, _ s: Float, at t: TimeInterval = 0) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: i),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: s)], relativeTime: t)
    }
    private func rumble(_ i: Float, _ s: Float, _ d: TimeInterval, at t: TimeInterval = 0) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: i),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: s)], relativeTime: t, duration: d)
    }

    func ui() { guard on else { return }; light.impactOccurred(intensity: 0.7) }
    func shot() {
        guard on else { return }
        if engine != nil { pattern([tap(0.8, 0.9)]) } else { rigid.impactOccurred(intensity: 0.8) }
    }
    func hit() { if engine != nil { pattern([tap(0.6, 0.5), tap(0.4, 0.3, at: 0.04)]) } else if on { light.impactOccurred() } }
    func kill() { if engine != nil { pattern([tap(1, 0.7), rumble(0.7, 0.2, 0.18, at: 0.02)]) } else if on { heavy.impactOccurred() } }
    func damage() { if engine != nil { pattern([rumble(1, 0.1, 0.22)]) } else if on { heavy.impactOccurred(intensity: 1) } }
    func reward() { guard on else { return }; notify.notificationOccurred(.success) }
    func tick() { guard on else { return }; light.impactOccurred(intensity: 0.4) }
}
