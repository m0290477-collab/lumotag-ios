import AVFoundation
import Foundation
import Speech

/// Build 10: Iraqi Arabic voice commands during a match (Settings › Gameplay, off by default).
/// - Speech is recognised ON THE IPHONE only (`requiresOnDeviceRecognition`); if this iPhone cannot do Arabic
///   on-device, the feature stays off. No audio or text is recorded, saved or sent anywhere.
/// - Listens only while a match is on screen and not paused by heat; the buttons always work as well.
final class VoiceCommander {
    static let shared = VoiceCommander()

    /// Called on the main thread with each recognised command.
    var onCommand: ((VoiceCommand) -> Void)?
    /// Called on the main thread when listening starts / stops (HUD mic chip).
    var onState: ((Bool) -> Void)?
    private(set) var listening = false

    private let engine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var handledSegments = 0
    private var lastFire: [VoiceCommand: CFTimeInterval] = [:]
    private var wanted = false
    private var restartAt: CFTimeInterval = 0

    /// Locales tried in order: Iraqi, Saudi, generic Arabic.
    static let localeIDs = ["ar-IQ", "ar-SA", "ar-AE", "ar"]

    static func makeRecognizer() -> SFSpeechRecognizer? {
        for id in localeIDs {
            if let r = SFSpeechRecognizer(locale: Locale(identifier: id)), r.supportsOnDeviceRecognition { return r }
        }
        return nil
    }

    /// Asks for speech + microphone permission (from the Settings toggle). `ok` = can be turned on.
    static func requestAccess(_ done: @escaping (Bool, String?) -> Void) {
        let ar = L.lang == .ar
        SFSpeechRecognizer.requestAuthorization { st in
            guard st == .authorized else {
                DispatchQueue.main.async { done(false, ar ? "ما عندنا إذن التعرف على الكلام. فعّله من تطبيق الإعدادات › الخصوصية." : L.tr("Speech recognition permission is off. Turn it on in the Settings app › Privacy.")) }
                return
            }
            AVAudioApplication.requestRecordPermission { granted in
                DispatchQueue.main.async {
                    guard granted else {
                        done(false, ar ? "ما عندنا إذن المايك. فعّله من تطبيق الإعدادات › الخصوصية." : L.tr("Microphone permission is off. Turn it on in the Settings app › Privacy."))
                        return
                    }
                    guard makeRecognizer() != nil else {
                        done(false, ar ? "جهازك ما يدعم التعرف على العربي بدون إنترنت، فالأوامر الصوتية تبقى مطفية (نستعمل الأزرار)." : L.tr("This device can't recognise Arabic offline, so voice commands stay off (use the buttons)."))
                        return
                    }
                    done(true, ar ? "شغّالة: كول «ريلود»، «بدّل»، «درع»، «وكف»، «كمّل»، «نيشان»، «سكان»." : L.tr("On: say “reload”, “swap”, “shield”, “stop”, “go on”, “aim”, “scan” (Arabic or English)."))
                }
            }
        }
    }

    static var authorized: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized && AVAudioApplication.shared.recordPermission == .granted
    }

    /// Start listening (match screen). Safe to call repeatedly.
    func start() {
        wanted = true
        guard !listening, Self.authorized, !AppEnv.uiTest else { return }
        guard let r = recognizer ?? Self.makeRecognizer() else { return }
        recognizer = r
        let session = AVAudioSession.sharedInstance()
        do {
            // keep game sound on the speaker and mixed with other audio while the mic is open
            try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch { return }
        let input = engine.inputNode
        let fmt = input.outputFormat(forBus: 0)
        guard fmt.sampleRate > 0, fmt.channelCount > 0 else { restoreSession(); return }
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: fmt) { [weak self] buf, _ in
            self?.request?.append(buf)
        }
        engine.prepare()
        do { try engine.start() } catch { input.removeTap(onBus: 0); restoreSession(); return }
        listening = true
        beginTask()
        DispatchQueue.main.async { self.onState?(true) }
    }

    func stop() {
        wanted = false
        guard listening else { return }
        listening = false
        task?.cancel()
        task = nil
        request?.endAudio()
        request = nil
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        restoreSession()
        DispatchQueue.main.async { self.onState?(false) }
    }

    private func restoreSession() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func beginTask() {
        guard let r = recognizer, listening else { return }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.requiresOnDeviceRecognition = true       // never leaves the iPhone
        req.shouldReportPartialResults = true
        req.taskHint = .confirmation
        req.contextualStrings = VoiceCommand.contextual
        if #available(iOS 16.0, *) { req.addsPunctuation = false }
        request = req
        handledSegments = 0
        task = r.recognitionTask(with: req) { [weak self] result, error in
            guard let self else { return }
            if let result {
                let segs = result.bestTranscription.segments
                if segs.count > self.handledSegments {
                    let fresh = segs[self.handledSegments...].map(\.substring)
                    self.handledSegments = segs.count
                    for w in fresh { if let c = VoiceCommand.parse(w) { self.fire(c) } }
                }
                if result.isFinal { self.restartTask() }
            } else if error != nil {
                self.restartTask()
            }
        }
    }

    /// Recognition tasks end after a pause or ~1 minute: start a fresh one (at most once a second).
    private func restartTask() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.listening, self.wanted else { return }
            let now = CACurrentMediaTime()
            let wait = max(0, 1.0 - (now - self.restartAt))
            self.restartAt = now + wait
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                guard let self, self.listening else { return }
                self.task?.cancel()
                self.request?.endAudio()
                self.beginTask()
            }
        }
    }

    private func fire(_ c: VoiceCommand) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let now = CACurrentMediaTime()
            // the same word can show up in two partial results: ignore repeats within 0.8 s
            if let t = self.lastFire[c], now - t < 0.8 { return }
            self.lastFire[c] = now
            self.onCommand?(c)
        }
    }
}
