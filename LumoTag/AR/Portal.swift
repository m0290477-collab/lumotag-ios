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

final class PortalFX {
    let root = Entity()
    private let ringA: ModelEntity
    private let ringB: ModelEntity
    private let vortex: ModelEntity
    private let core: ModelEntity
    private let spill: ModelEntity
    /// Build 9: the Ishtar-style glazed-brick gate (original art) framing the energy ring.
    private let gate: ModelEntity
    private static let inner: Float = 0.5
    private var t: Double = -1
    private var closedAt: Double?
    private var flare: Float = 0
    private var sparkT: Float = 0
    private(set) var radius: Float = 0.62
    private let color: UIColor
    private let color2: UIColor

    var isOpen: Bool { t >= 0 && PortalTimeline.isOpen(at: t, closedAt: closedAt) }
    var canSpawn: Bool { t >= 0 && PortalTimeline.canSpawn(at: t, closedAt: closedAt) }
    /// Centre in the content root.
    var center: SIMD3<Float> { root.position }
    var normal: SIMD3<Float> { root.orientation.act(SIMD3<Float>(0, 0, 1)) }

    init(color: UIColor = UIColor(hex: 0xE2B04A), color2: UIColor = UIColor(hex: 0x2CE0C8)) {
        self.color = color
        self.color2 = color2
        func quad(_ tex: String, _ c: UIColor, _ a: Float, _ size: Float, _ z: Float) -> ModelEntity {
            let m = ModelEntity(mesh: FX.unitPlane, materials: [])
            if let t = ModelLibrary.texture(tex) { m.model?.materials = [FX.sprite(t, color: c, alpha: a)] }
            m.scale = SIMD3<Float>(size, size, 1)
            m.position.z = z
            return m
        }
        let k = Self.inner
        let g = quad("portal_gate", .white, 1, 2.6, -0.008)
        g.position.y = 0.16 * 2.6
        gate = g
        spill = quad("fx_glow", color, 0.3, 2.6, -0.004)
        core = quad("fx_glow", UIColor(hex: 0x05030F), 0.9, 1.25 * k, 0)
        vortex = quad("portal_vortex", color2, 0.85, 1.15 * k, 0.002)
        ringB = quad("portal_ring", color2, 0.9, 1.3 * k, 0.004)
        ringA = quad("portal_ring", color, 1, 1.42 * k, 0.006)
        for e in [gate, spill, core, vortex, ringB, ringA] { root.addChild(e) }
        root.isEnabled = false
        // the fade steps the opening uses, so no material is made while it opens
        for (tex, c) in [("portal_ring", color), ("portal_ring", color2), ("portal_vortex", color2), ("fx_glow", color), ("portal_gate", UIColor.white)] {
            guard let tt = ModelLibrary.texture(tex) else { continue }
            for i in 0...12 { _ = FX.sprite(tt, color: c, alpha: Float(i) / 12) }
        }
    }

    /// Opens the gate at `p` (content root) facing `normal`, sized for a room.
    func open(at p: SIMD3<Float>, normal n: SIMD3<Float>, radius r: Float = 0.62) {
        radius = r
        root.position = p
        root.orientation = RoomDamage.align(n)
        root.scale = SIMD3<Float>(repeating: 0.001)
        root.isEnabled = true
        t = 0
        closedAt = nil
        flare = 1
        SFX.shared.play(.portal, volume: 0.9)
    }

    func close() { if t >= 0 && closedAt == nil { closedAt = t } }

    /// A drone came through: brief flare.
    func pulse() { flare = min(1.4, flare + 0.6) }

    /// Per frame. `core` is used for the pooled sparkles.
    func update(dt: Float, arena: ArenaCore) {
        guard t >= 0 else { return }
        t += Double(dt)
        let s = PortalTimeline.scale(at: t, closedAt: closedAt)
        if !PortalTimeline.isOpen(at: t, closedAt: closedAt) {
            root.isEnabled = false
            t = -1
            return
        }
        flare = max(0, flare - dt * 1.5)
        let k = radius / 0.62
        root.scale = SIMD3<Float>(repeating: max(0.001, s * k))
        let tt = Float(t)
        ringA.orientation = simd_quatf(angle: tt * 1.2, axis: [0, 0, 1])
        ringB.orientation = simd_quatf(angle: -tt * 1.9, axis: [0, 0, 1])
        vortex.orientation = simd_quatf(angle: -tt * 3.2, axis: [0, 0, 1])
        let pulse = 1 + 0.04 * sin(tt * 6) + flare * 0.12
        ringA.scale = SIMD3<Float>(1.42 * Self.inner * pulse, 1.42 * Self.inner * pulse, 1)
        vortex.scale = SIMD3<Float>(repeating: 1.15 * Self.inner * (1 + 0.05 * sin(tt * 3.3))).with(z: 1)
        // sparkles drawn in from the rim (pooled sprites; fewer when the phone is busy)
        sparkT -= dt
        if sparkT <= 0, arena.perf.level >= 1 {
            sparkT = arena.perf.level >= 2 ? 0.07 : 0.16
            let a = Float.random(in: 0...(2 * .pi))
            let rim = root.convert(position: SIMD3<Float>(cos(a) * 0.68 * Self.inner, sin(a) * 0.68 * Self.inner, 0.01), to: arena.root)
            let c = root.position(relativeTo: arena.root)
            arena.sprite("fx_flash", at: rim, size: 0.05 * k, color: Bool.random() ? color : color2, alpha: 0.9, life: 0.45, grow: 0.4,
                         velocity: (c - rim) * 1.6)
        }
    }
}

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
                Circle().fill(RadialGradient(colors: [Color(hex: 0x05030F), Color(hex: 0x0F1F5C), .clear], center: .center, startRadius: 0, endRadius: 160))
                AngularGradient(colors: [Color(hex: 0xFFD98A), Color(hex: 0x1D3A9E), Color(hex: 0xE2B04A).opacity(0.2), Color(hex: 0x2CE0C8), Color(hex: 0xFFD98A)], center: .center)
                    .mask(Circle().strokeBorder(lineWidth: 14))
                    .blur(radius: 1.5)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 2).padding(10)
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
