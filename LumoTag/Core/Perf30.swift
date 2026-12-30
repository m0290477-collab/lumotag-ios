import Foundation
import QuartzCore

/// Build 30 performance log (owner: "the game is very heavy"). Three numbers, shown in the FPS meter
/// (Settings › HUD › Show FPS) and printed by StartupLog in debug builds:
/// - launch: process start -> first menu frame (ms)
/// - match load: match screen opened -> loading curtain lifted (ms)
/// - frame time: p50 / p95 / worst frame of the last ~10 s of play, and the share of frames over the frame budget
///   (33.3 ms at 30 fps, 16.7 ms at 60 fps).
enum Perf30 {
    /// HUD publishes to SwiftUI at most 20 Hz (15 Hz when the effects level has dropped). Was 30 / 20: every publish
    /// re-evaluates the whole match HUD, so this halves that CPU cost; 20 Hz still reads as instant for ammo,
    /// crosshair and hit markers.
    static func hudInterval(level: Int) -> Double { level == 0 ? 1.0 / 15 : 1.0 / 20 }

    private(set) static var launchMS: Int = 0
    /// Build 32: triangles of the arms on screen now, and how many arm sets the last match load warmed.
    static var handsTris: Int = 0
    private(set) static var handsSets: Int = 0
    static func handsLoaded(count: Int) { handsSets = count; StartupLog.mark("perf32 hands \(count) sets") }
    /// FPS meter suffix for the arms (" · hands 4.1k tri").
    static func handsSuffix(_ tris: Int) -> String { tris > 0 ? String(format: " · hands %.1fk tri", Double(tris) / 1000) : "" }
    private(set) static var matchLoadMS: Int = 0
    private static var matchStart: CFTimeInterval = 0

    /// Process start time (kernel), so launch time includes dyld + app init, not just our code.
    static func processStart() -> Date? {
        var kinfo = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &kinfo, &size, nil, 0) == 0 else { return nil }
        let t = kinfo.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: TimeInterval(t.tv_sec) + TimeInterval(t.tv_usec) / 1_000_000)
    }

    static func markLaunchDone() {
        guard launchMS == 0, let s = processStart() else { return }
        launchMS = max(1, Int((Date().timeIntervalSince(s) * 1000).rounded()))
        StartupLog.mark("perf30 launch \(launchMS) ms")
    }
    static func matchOpened() { matchStart = CACurrentMediaTime() }
    static func matchReady() {
        guard matchStart > 0 else { return }
        matchLoadMS = Int(((CACurrentMediaTime() - matchStart) * 1000).rounded())
        matchStart = 0
        StartupLog.mark("perf30 match load \(matchLoadMS) ms")
    }

    /// Rolling frame-time window (pure maths, unit-tested).
    struct FrameStats {
        private(set) var samples: [Double] = []
        let capacity: Int
        init(capacity: Int = 600) { self.capacity = capacity; samples.reserveCapacity(capacity) }
        private var head = 0
        mutating func add(_ dt: Double) {
            guard dt > 0, dt < 1 else { return }
            if samples.count < capacity { samples.append(dt) } else { samples[head] = dt; head = (head + 1) % capacity }
        }
        func percentile(_ p: Double) -> Double {
            guard !samples.isEmpty else { return 0 }
            let s = samples.sorted()
            let i = min(s.count - 1, max(0, Int((Double(s.count - 1) * p).rounded())))
            return s[i]
        }
        var worst: Double { samples.max() ?? 0 }
        /// Share (0...1) of frames longer than `budget` plus a 10 % tolerance (vsync jitter).
        func overBudget(_ budget: Double) -> Double {
            guard !samples.isEmpty else { return 0 }
            return Double(samples.filter { $0 > budget * 1.1 }.count) / Double(samples.count)
        }
        func summary(budget: Double) -> String {
            String(format: "p50 %.0f · p95 %.0f · max %.0f ms · over %.0f%%",
                   percentile(0.5) * 1000, percentile(0.95) * 1000, worst * 1000, overBudget(budget) * 100)
        }
    }
}

/// Build 30 AR realism switches (pure rules, unit-tested).
enum Realism30 {
    /// ARKit environment texturing (room reflections): on unless the phone is hot or effects are at the lowest level.
    static func wantsEnvironment(level: Int, hot: Bool) -> Bool { level >= 1 && !hot }
    /// The held gear's soft key light (was 900 lux, studio look).
    static let keyLight: Float = 520
}
