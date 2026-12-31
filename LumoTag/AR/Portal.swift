import RealityKit
import SwiftUI
import UIKit

// Build 8: the entry portal. At match start a glowing gate opens on a real wall (or stands on the floor ahead when
// no wall is found); drones and bosses fly out of it. Built once on the loading screen from a few textured quads
// (two counter-rotating energy rings, a spiral vortex, a dark core and a soft light spill) — no lights left on,
// no camera post-processing, nothing created during play.

/// Portal timing (pure; unit-tested).
struct PortalTimeline {
    static let openTime: Double = 0.9
    static let closeTime: Double = 0.6
    /// Enemies may come out once the gate is this far open.
    static let spawnFrom: Double = 0.7

    /// 0...1 size of the gate at `t` seconds after it started opening; `closedAt` = when closing started.
    static func scale(at t: Double, closedAt: Double? = nil) -> Float {
        guard t > 0 else { return 0 }
        var s: Double
        if t < openTime {
            let k = t / openTime
            // ease-out-back: a little overshoot as it snaps open
            let c1 = 1.70158, c3 = c1 + 1
            s = 1 + c3 * pow(k - 1, 3) + c1 * pow(k - 1, 2)
        } else { s = 1 }
        if let c = closedAt, t >= c {
            let k = min(1, (t - c) / closeTime)
            s *= 1 - k * k
        }
        return Float(max(0, s))
    }

    static func isOpen(at t: Double, closedAt: Double? = nil) -> Bool { scale(at: t, closedAt: closedAt) > 0.001 && (closedAt == nil || t < closedAt! + closeTime) }
    static func canSpawn(at t: Double, closedAt: Double? = nil) -> Bool { t >= spawnFrom && closedAt == nil }
}

// Build 34: no gate / portal in the room at all (b33 obsidian gate removed: owner said it messed up the camera view).
// PortalTimeline above is kept as a pure helper for the older unit tests only.

/// Build 34: the match camera stays fully clear. Owner (2026-12-30, on build 33): "the gate that appears messes up
/// the whole camera". Nothing big is drawn into the room or over the camera image at match start or during play.
enum CameraClear34 {
    /// No entry gate / portal in the room (b8-b32 wall portal, b33 obsidian gate: all gone).
    static let gate = false
    /// No black letterbox bars over the camera (countdown, final-tag slow motion).
    static let letterbox = false
    /// No glowing ring on the floor at GO (an invisible anchor still finds the real floor).
    static let floorRing = false
    /// Home › PLAY goes straight to the match screen (no full-screen portal iris).
    static let playIris = false
}

private extension SIMD3 where Scalar == Float {
    func with(z: Float) -> SIMD3<Float> { SIMD3<Float>(x, y, z) }
}

