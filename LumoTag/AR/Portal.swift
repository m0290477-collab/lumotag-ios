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

// Build 33: PortalFX (the gate) lives in Portal33.swift; the build-16 flat Ishtar quad is retired.

private extension SIMD3 where Scalar == Float {
    func with(z: Float) -> SIMD3<Float> { SIMD3<Float>(x, y, z) }
}

/// Home › PLAY: a short "through the gate" iris before the match screen (SwiftUI only, ~0.9 s).
struct PortalIris: View {
    @State private var open = false
    @State private var spin = false
    var body: some View {
        ZStack {
            Color.black.opacity(open ? 0.95 : 0).ignoresSafeArea()
            ZStack {
                // build 33: obsidian core with a gold rim (b16: lapis / teal)
                Circle().fill(RadialGradient(colors: [Color(hex: 0x050505), Color(hex: 0x16130C), .clear], center: .center, startRadius: 0, endRadius: 160))
                AngularGradient(colors: [Color(hex: 0xF0D592), Color(hex: 0x3A2E16), Color(hex: 0xD4AF5A).opacity(0.25), Color(hex: 0x8A6A2E), Color(hex: 0xF0D592)], center: .center)
                    .mask(Circle().strokeBorder(lineWidth: 14))
                    .blur(radius: 1.5)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                Circle().strokeBorder(Color(hex: 0xF0D592).opacity(0.8), lineWidth: 1.5).padding(10)
                    .rotationEffect(.degrees(spin ? -360 : 0))
            }
            .frame(width: 300, height: 300)
            .shadow(color: Color(hex: 0xE2B04A).opacity(0.8), radius: 30)
            .scaleEffect(open ? 6 : 0.05)
            .opacity(open ? 0 : 1)
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.linear(duration: 0.9)) { spin = true }
            withAnimation(.easeIn(duration: 0.85)) { open = true }
        }
        .accessibilityIdentifier("portalIris")
    }
}
