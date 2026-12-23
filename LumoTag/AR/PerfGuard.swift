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

    /// Called when the level changes (ArenaCore pauses / resumes people occlusion).
    var onLevel: ((Int) -> Void)?

    private var avgDT: Double = 1.0 / 60
    private var slowFor: Double = 0
    private var fastFor: Double = 0
    private var sinceFPS: Double = 0
    private var frames = 0
    private var thermal: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    private var token: NSObjectProtocol?

    init() {
        token = NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.thermalChanged()
        }
        thermalChanged()
    }

    deinit { if let token { NotificationCenter.default.removeObserver(token) } }

    /// Particle budget multiplier for the current level.
    var particleScale: Float { level >= 2 ? 1 : (level == 1 ? 0.55 : 0.25) }
    /// Max live effect entities (sparks, sprites, debris, beams).
    var maxFX: Int { level >= 2 ? 200 : (level == 1 ? 120 : 60) }
    /// Max short-lived point lights at once.
    var maxLights: Int { level >= 2 ? 2 : (level == 1 ? 1 : 0) }

    /// The highest level the thermal state allows.
    private var thermalCap: Int {
        switch thermal {
        case .critical: return 0
        case .serious: return 0
        case .fair: return 1
        default: return 2
        }
    }

    private func thermalChanged() {
        thermal = ProcessInfo.processInfo.thermalState
        if level > thermalCap { set(thermalCap) }
    }

    /// Feed the real (unscaled) frame time every frame.
    func tick(_ dt: Double) {
        guard dt > 0, dt < 0.5 else { return }
        avgDT += (dt - avgDT) * 0.08
        frames += 1
        sinceFPS += dt
        if sinceFPS >= 0.5 {
            let f = Int((Double(frames) / sinceFPS).rounded())
            if f != fps { fps = f }
            frames = 0
            sinceFPS = 0
        }
        // below ~45 fps for 1.5 s -> step down; above ~57 fps for 10 s (and the phone is cool) -> step up
        if avgDT > 1.0 / 45 {
            slowFor += dt; fastFor = 0
            if slowFor > 1.5, level > 0 { set(level - 1); slowFor = 0 }
        } else if avgDT < 1.0 / 57 {
            fastFor += dt; slowFor = 0
            if fastFor > 10, level < thermalCap { set(level + 1); fastFor = 0 }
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
        Text("\(perf.fps) FPS · L\(perf.level)")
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
                Text(L.lang == .ar ? "جاري التجهيز…" : "Getting ready…")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
        .onAppear { spin = true }
        .accessibilityIdentifier("loading")
    }
}
