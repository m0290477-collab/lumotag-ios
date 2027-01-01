import AVFoundation
import CoreHaptics
import UIKit

/// Sounds (build 37): one AVAudioEngine with 12 player voices and PCM buffers decoded once, all driven from a
/// private serial queue, so a sustained burst never touches the main thread (the build-6 freeze came back in b36
/// with per-shot AVAudioPlayer rewinds). Music stays a streamed AVAudioPlayer. Spoken callouts use the system voice.
final class SFX {
    static let shared = SFX()
    var soundOn = true
    var musicOn = true { didSet { if !musicOn { music?.stop() } } }
    var master: Float = 1 { didSet { applyMusicVolume() } }
    var sfxVolume: Float = 1
    var musicVolume: Float = 0.6 { didSet { applyMusicVolume() } }
    var voiceVolume: Float = 1

    private let engine = AVAudioEngine()
    private var voices: [AVAudioPlayerNode] = []
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)
    private let q = DispatchQueue(label: "babylon.sfx", qos: .userInteractive)
    private var nextVoice = 0
    private var ready = false
    private var music: AVAudioPlayer?
    private var musicName: String?
    private let speech = AVSpeechSynthesizer()
    private var observer: NSObjectProtocol?

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        q.async { self.setup() }
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
            self?.q.async { self?.restart() }
        }
    }

    private func setup() {
        guard let format else { return }
        for _ in 0..<12 {
            let n = AVAudioPlayerNode()
            engine.attach(n)
            engine.connect(n, to: engine.mainMixerNode, format: format)
            voices.append(n)
        }
        engine.prepare()
        ready = true
        restart()
    }

    /// (queue) Starts the engine when it is not running (first sound, after a call or a route change).
    @discardableResult
    private func restart() -> Bool {
        guard ready else { return false }
        if engine.isRunning { return true }
        do { try engine.start() } catch { return false }
        return engine.isRunning
    }

    /// (queue) Decodes a sound file once into the shared voice format.
    private func buffer(_ name: String) -> AVAudioPCMBuffer? {
        if let b = buffers[name] { return b }
        guard let format, let url = Bundle.main.url(forResource: name, withExtension: "m4a"),
              let file = try? AVAudioFile(forReading: url) else { return nil }
        let srcFormat = file.processingFormat
        guard let src = AVAudioPCMBuffer(pcmFormat: srcFormat, frameCapacity: AVAudioFrameCount(file.length)) else { return nil }
        do { try file.read(into: src) } catch { return nil }
        var out = src
        if srcFormat.sampleRate != format.sampleRate || srcFormat.channelCount != format.channelCount || srcFormat.commonFormat != format.commonFormat {
            guard let conv = AVAudioConverter(from: srcFormat, to: format) else { return nil }
            let cap = AVAudioFrameCount(Double(src.frameLength) * format.sampleRate / srcFormat.sampleRate) + 1_024
            guard let dst = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: cap) else { return nil }
            var fed = false
            var err: NSError?
            _ = conv.convert(to: dst, error: &err) { _, status in
                if fed { status.pointee = .endOfStream; return nil }
                fed = true
                status.pointee = .haveData
                return src
            }
            if err != nil { return nil }
            out = dst
        }
        buffers[name] = out
        return out
    }

    func preload(_ names: [String]) { q.async { for n in names { _ = self.buffer(n) } } }

    func play(_ name: String, volume: Float = 1) {
        guard soundOn else { return }
        let v = max(0, min(1, volume * sfxVolume * master))
        guard v > 0.001 else { return }
        q.async {
            guard self.restart(), let b = self.buffer(name), !self.voices.isEmpty else { return }
            let n = self.voices[self.nextVoice]
            self.nextVoice = (self.nextVoice + 1) % self.voices.count
            n.stop()
            n.volume = v
            n.scheduleBuffer(b, at: nil, options: [], completionHandler: nil)
            n.play()
        }
    }

    /// Spoken callout ("Behind you!") in the game's language.
    func say(_ text: String) {
        guard soundOn, voiceVolume > 0.01 else { return }
        DispatchQueue.main.async {
            if self.speech.isSpeaking { return }
            let u = AVSpeechUtterance(string: text)
            u.voice = AVSpeechSynthesisVoice(language: L.current.voiceCode)
            u.rate = 0.55
            u.volume = max(0, min(1, self.voiceVolume * self.master))
            self.speech.speak(u)
        }
    }

    /// Build 39 (owner: in-match music very annoying): match music plays at a fifth of the menu level.
    var inMatch = false { didSet { applyMusicVolume() } }
    private func applyMusicVolume() { music?.volume = 0.35 * musicVolume / 0.6 * master * (inMatch ? 0.2 : 1) }

    func playMusic(_ name: String?) {
        guard musicOn, let name else { music?.stop(); musicName = nil; return }
        if musicName == name, music?.isPlaying == true { return }
        music?.stop()
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a"), let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.numberOfLoops = -1
        music = p
        musicName = name
        applyMusicVolume()
        p.play()
    }
}

/// Haptics (build 37): every pattern is built once into a player; plays go through a private queue. Strength
/// scales the intensity of every pattern (Settings > Audio > Haptics strength).
final class Haptics {
    static let shared = Haptics()
    var on = true
    var strength: Float = 1 { didSet { q.async { self.applyStrength() } } }
    enum Kind: CaseIterable { case shot, heavyShot, hit, kill, damage, overheat, dodge }

    private var engine: CHHapticEngine?
    private var players: [Kind: CHHapticPatternPlayer] = [:]
    private var running = false
    private let q = DispatchQueue(label: "babylon.haptics", qos: .userInteractive)
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let notify = UINotificationFeedbackGenerator()

    private init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        q.async { self.build() }
    }

    private func build() {
        guard let e = try? CHHapticEngine() else { return }
        e.isAutoShutdownEnabled = true
        e.playsHapticsOnly = true
        e.stoppedHandler = { [weak self] _ in self?.q.async { self?.running = false } }
        e.resetHandler = { [weak self] in self?.q.async { self?.running = false; self?.makePlayers() } }
        engine = e
        makePlayers()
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

    static func events(_ k: Kind) -> [(continuous: Bool, i: Float, s: Float, t: Double, d: Double)] {
        switch k {
        case .shot: return [(false, 0.75, 0.9, 0, 0)]
        case .heavyShot: return [(false, 1, 0.6, 0, 0), (true, 0.6, 0.2, 0.01, 0.12)]
        case .hit: return [(false, 0.6, 0.5, 0, 0), (false, 0.4, 0.3, 0.04, 0)]
        case .kill: return [(false, 1, 0.7, 0, 0), (true, 0.7, 0.2, 0.02, 0.18)]
        case .damage: return [(true, 1, 0.1, 0, 0.22)]
        case .overheat: return [(true, 0.5, 0.8, 0, 0.3)]
        case .dodge: return [(true, 0.45, 0.3, 0, 0.12), (false, 0.6, 0.4, 0.14, 0)]
        }
    }

    private func makePlayers() {
        guard let engine else { return }
        players = [:]
        for k in Kind.allCases {
            let ev = Self.events(k).map { $0.continuous ? rumble($0.i, $0.s, $0.d, at: $0.t) : tap($0.i, $0.s, at: $0.t) }
            if let p = try? CHHapticPattern(events: ev, parameters: []), let pl = try? engine.makePlayer(with: p) { players[k] = pl }
        }
        applyStrength()
    }

    private func applyStrength() {
        let v = max(0.05, min(1, strength))
        for (_, p) in players {
            try? p.sendParameters([CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: v, relativeTime: 0)], atTime: CHHapticTimeImmediate)
        }
    }

    private func play(_ k: Kind, fallback: @escaping () -> Void) {
        guard on else { return }
        guard engine != nil else { DispatchQueue.main.async(execute: fallback); return }
        q.async {
            guard let engine = self.engine, let p = self.players[k] else { return }
            if !self.running {
                do { try engine.start(); self.running = true } catch { return }
                self.applyStrength()
            }
            try? p.start(atTime: CHHapticTimeImmediate)
        }
    }

    func ui() { guard on else { return }; light.impactOccurred(intensity: CGFloat(0.7 * strength)) }
    func shot(heavy big: Bool = false) { play(big ? .heavyShot : .shot) { [weak self] in self?.rigid.impactOccurred(intensity: CGFloat(0.8 * (self?.strength ?? 1))) } }
    func hit() { play(.hit) { [weak self] in self?.light.impactOccurred() } }
    func kill() { play(.kill) { [weak self] in self?.heavy.impactOccurred() } }
    func damage() { play(.damage) { [weak self] in self?.heavy.impactOccurred(intensity: 1) } }
    func overheat() { play(.overheat) { [weak self] in self?.rigid.impactOccurred(intensity: 0.5) } }
    func dodge() { play(.dodge) { [weak self] in self?.light.impactOccurred(intensity: 0.8) } }
    func reward() { guard on else { return }; notify.notificationOccurred(.success) }
    func tick() { guard on else { return }; light.impactOccurred(intensity: CGFloat(0.4 * strength)) }
}
