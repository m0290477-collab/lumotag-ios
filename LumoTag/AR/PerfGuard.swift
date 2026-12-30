import Foundation
import SwiftUI

/// Frame-time and thermal guard. Watches the real frame time and the iPhone's thermal state, and lowers the
/// effects level automatically so the camera and the game stay smooth:
/// - level 2 (full): all particles, short light flashes, people occlusion if the player turned it on
/// - level 1 (reduced): fewer particles, at most one light flash at a time
/// - level 0 (light): minimal particles, no light flashes, people occlusion paused
/// It never raises the level while the phone is hot, and only steps back up after a long smooth stretch.
final class PerfGuard: ObservableObject {
    /// Shown in the optional FPS meter (Settings › Game › Show FPS).
    @Published private(set) var fps: Int = 60
    @Published private(set) var level: Int = 2
    /// Build 15: camera picture size · horizontal field of view · share of the picture's height on screen.
    @Published var cameraInfo = ""
    /// Build 16: the longest single frame (ms) in the first 10 s after the match screen appears (start hitch check,
    /// shown in the FPS meter). 0 = not measured yet.
    @Published private(set) var startHitchMS = 0
    private var hitchWatch: Double = -1
    private var hitchWorst: Double = 0
    /// Build 16: no level stepping while the camera and the match start up (slow first frames are expected and a
    /// level change would reconfigure the camera session right then, which made the start stutter worse).
    private var settleLeft: Double = 0

    /// Called when the level changes (ArenaCore pauses / resumes people occlusion).
    var onLevel: ((Int) -> Void)?
    /// Settings › Graphics quality preset: the highest level allowed (thermal can only lower it further).
    var presetCap = 2 { didSet { if level > thermalCap { set(thermalCap) } } }
    /// Settings › Graphics › 30 fps: a 30 fps camera is expected, so it is not treated as slow.
    var expect30 = false

    private var avgDT: Double = 1.0 / 60
    private var slowFor: Double = 0
    private var fastFor: Double = 0
    private var sinceFPS: Double = 0
    private var frames = 0
    private var thermal: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    private var token: NSObjectProtocol?

    init() {
        level = 2
        token = NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.thermalChanged()
        }
        thermalChanged()
    }

    deinit { if let token { NotificationCenter.default.removeObserver(token) } }

    /// Particle budget multiplier for the current level (smaller again when the phone is hot).
    var particleScale: Float {
        let base: Float = level >= 2 ? 1 : (level == 1 ? 0.55 : (isHot ? 0.18 : 0.25))
        return thermal == .fair ? base * 0.8 : base
    }
    /// Max live effect entities (sparks, sprites, debris, beams).
    /// Build 11: lower caps (owner: the match must stay light; steady 60 fps on iPhone 12 and newer).
    var maxFX: Int { level >= 2 ? 120 : (level == 1 ? 80 : (isHot ? 32 : 44)) }
    /// Max short-lived point lights at once (explosions / pickups; the muzzle flash has its own single light).
    var maxLights: Int { level >= 2 ? 1 : 0 }

    /// Thermal state is serious or critical — or the build-9 cool-down step (fair for a sustained stretch):
    /// effects capped, 30 fps camera, HUD at 20 Hz.
    var isHot: Bool { thermal == .serious || thermal == .critical || coolDown }
    /// Build 9: set after `coolDownAfter` seconds at .fair in one match; stays on for the rest of the match.
    private(set) var coolDown = false
    static let coolDownAfter: Double = 45
    private var fairFor: Double = 0

    /// Build 16: the phone is warm (fair) or hot: the camera runs at 30 fps even when 60 fps Performance is chosen.
    var wantsLowPowerCamera: Bool { isHot || thermal == .fair }
    /// Build 16: lower render resolution when warm (fair 0.9, serious/critical 0.8); 1 = native.
    var thermalRenderScale: Double {
        switch thermal {
        case .serious, .critical: return 0.8
        case .fair: return 0.9
        default: return coolDown ? 0.9 : 1
        }
    }

    /// Build 16: ignore slow frames for `seconds` (camera start-up).
    func settle(_ seconds: Double) { settleLeft = max(settleLeft, seconds); slowFor = 0; fastFor = 0 }
    /// Build 16: start measuring the worst frame of the next 10 s.
    func beginHitchWatch() { hitchWatch = 10; hitchWorst = 0; startHitchMS = 0 }

    /// The highest level a thermal state allows: nominal 2, fair 1 (react early), serious / critical 0.
    static func cap(for t: ProcessInfo.ThermalState) -> Int {
        switch t {
        case .critical, .serious: return 0
        case .fair: return 1
        default: return 2
        }
    }
    private var thermalCap: Int { min(Self.cap(for: thermal), max(0, min(2, presetCap))) }

    private func thermalChanged() {
        let was = isHot
        let wasThermal = thermal
        thermal = ProcessInfo.processInfo.thermalState
        // build 16: any thermal change is passed on (fair now drops the camera to 30 fps and the render scale)
        if level > thermalCap { set(thermalCap) } else if isHot != was || thermal != wasThermal { onLevel?(level) }
    }

    /// Tests: drive the guard with a given thermal state.
    func simulateThermal(_ t: ProcessInfo.ThermalState) {
        thermal = t
        if t != .fair { fairFor = 0 }
        if level > thermalCap { set(thermalCap) }
    }

    /// Feed the real (unscaled) frame time every frame.
    /// Build 30: frame-time window for the perf log (FPS meter line 2).
    private(set) var stats30 = Perf30.FrameStats()
    @Published private(set) var perfLine30 = ""
    private var sinceLine30: Double = 0
    func tick(_ dt: Double) {
        guard dt > 0, dt < 0.5 else { return }
        stats30.add(dt)
        sinceLine30 += dt
        if sinceLine30 >= 1 {
            sinceLine30 = 0
            var l = stats30.summary(budget: expect30 ? 1.0 / 30 : 1.0 / 60)
                + (Perf30.launchMS > 0 ? " · launch \(Perf30.launchMS)" : "") + (Perf30.matchLoadMS > 0 ? " · load \(Perf30.matchLoadMS)" : "")
            l += Perf30.handsSuffix(Perf30.handsTris)   // build 32: arms on screen
            if l != perfLine30 { perfLine30 = l }
        }
        if thermal == .fair {
            fairFor += dt
            if fairFor >= Self.coolDownAfter && !coolDown { coolDown = true; onLevel?(level) }
        } else if thermal == .nominal {
            fairFor = 0
        }
        if hitchWatch > 0 {
            hitchWatch -= dt
            if dt > hitchWorst { hitchWorst = dt }
            if hitchWatch <= 0 { startHitchMS = Int((hitchWorst * 1000).rounded()) }
        }
        avgDT += (dt - avgDT) * 0.08
        if settleLeft > 0 {
            settleLeft -= dt
            frames += 1
            sinceFPS += dt
            if sinceFPS >= 0.5 { fps = Int((Double(frames) / sinceFPS).rounded()); frames = 0; sinceFPS = 0 }
            return
        }
        frames += 1
        sinceFPS += dt
        if sinceFPS >= 0.5 {
            let f = Int((Double(frames) / sinceFPS).rounded())
            if f != fps { fps = f }
            frames = 0
            sinceFPS = 0
        }
        // below ~45 fps for 1.5 s -> step down; above ~57 fps for 10 s (and the phone is cool) -> step up.
        // A 30 fps camera (hot phone) is expected to run at 30, so it is not treated as "slow".
        let slowLine = isHot || expect30 ? 1.0 / 26 : 1.0 / 45
        if avgDT > slowLine {
            slowFor += dt; fastFor = 0
            if slowFor > 1.5, level > 0 { set(level - 1); slowFor = 0 }
        } else if avgDT < 1.0 / 57 {
            fastFor += dt; slowFor = 0
            if fastFor > 12, level < thermalCap { set(level + 1); fastFor = 0 }
        } else {
            slowFor = max(0, slowFor - dt); fastFor = 0
        }
    }

    private func set(_ l: Int) {
        let v = max(0, min(2, l))
        guard v != level else { return }
        level = v
        onLevel?(v)
    }
}

/// Small FPS meter (top-left corner) when Settings › Game › Show FPS is on.
struct FPSMeter: View {
    @ObservedObject var perf: PerfGuard
    var body: some View {
        let hitch = perf.startHitchMS > 0 ? " · start max \(perf.startHitchMS)ms" : ""
        Text((perf.cameraInfo.isEmpty ? "\(perf.fps) FPS · L\(perf.level)" : "\(perf.fps) FPS · L\(perf.level) · \(perf.cameraInfo)") + hitch
             + (perf.perfLine30.isEmpty ? "" : "\n" + perf.perfLine30))
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundStyle(perf.fps >= 55 ? Color.green : (perf.fps >= 40 ? Color.yellow : Color.red))
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(Capsule().fill(Color.black.opacity(0.55)))
            .allowsHitTesting(false)
            .accessibilityIdentifier("fpsMeter")
    }
}

/// App-wide "a match is on screen" flag: menu 3D turntables and animated backdrops stop while you play.
final class AppActivity: ObservableObject {
    static let shared = AppActivity()
    @Published var inMatch = false
}

/// Shown while a match loads its models and textures (so nothing loads during play).
struct LoadingCurtain: View {
    @State private var spin = false
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 14) {
                Circle().trim(from: 0, to: 0.7)
                    .stroke(Color(hex: 0x3DF5FF), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: 42, height: 42)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: spin)
                Text(L.lang == .ar ? "جاري التجهيز…" : L.tr("Getting ready…"))
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
        .onAppear { spin = true }
        .accessibilityIdentifier("loading")
    }
}

/// Build 16: the AR view's width / height inside the screen (nil = fills the screen). The match HUD reads it to
/// move the side controls into the dark camera side bars (Wide / Whole picture).
final class StageLayout: ObservableObject {
    @Published var aspect: CGFloat?
}
