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

/// Build 16 (owner: the portal "looks fake and meaningless, just colours"): the gate is now a small Ishtar Gate —
/// Babylon's blue glazed-brick gate with gold trim, rosette bands and a striding lion relief on each side. One
/// low-poly quad with one procedural texture (drawn once in code, no new asset files), a dark swirling opening that
/// the drones fly out of, a short gold flare each time one comes through, and a red-gold glow on boss waves.
/// No lights, no post-processing, nothing created during play.
final class PortalFX {
    let root = Entity()
    private let gate: ModelEntity
    private let vortex: ModelEntity
    private let core: ModelEntity
    private let spill: ModelEntity
    private let glow: ModelEntity
    /// Gate quad size (metres before the room scale) and where the opening's centre sits below the gate's centre.
    static let gateSize = SIMD2<Float>(1.2, 1.5)
    static let openingY: Float = -0.21
    private var t: Double = -1
    private var closedAt: Double?
    private var flare: Float = 0
    private var sparkT: Float = 0
    private var boss = false
    private var shownGlow: Float = -1
    private(set) var radius: Float = 0.62
    private let color: UIColor
    private let color2: UIColor
    private static let bossColor = UIColor(hex: 0xFF5A3D)

    var isOpen: Bool { t >= 0 && PortalTimeline.isOpen(at: t, closedAt: closedAt) }
    var canSpawn: Bool { t >= 0 && PortalTimeline.canSpawn(at: t, closedAt: closedAt) }
    private var sizeK: Float { radius / 0.62 }
    /// Centre of the gate's opening in the content root (where enemies come out).
    var center: SIMD3<Float> { root.position + root.orientation.act(SIMD3<Float>(0, Self.openingY * sizeK, 0)) }
    var normal: SIMD3<Float> { root.orientation.act(SIMD3<Float>(0, 0, 1)) }

    init(color: UIColor = UIColor(hex: 0xE2B04A), color2: UIColor = UIColor(hex: 0x2C6BE0)) {
        self.color = color
        self.color2 = color2
        func quad(_ tex: String, _ c: UIColor, _ a: Float, _ size: Float, _ y: Float, _ z: Float) -> ModelEntity {
            let m = ModelEntity(mesh: FX.unitPlane, materials: [])
            if let t = ModelLibrary.texture(tex) { m.model?.materials = [FX.sprite(t, color: c, alpha: a)] }
            m.scale = SIMD3<Float>(size, size, 1)
            m.position = [0, y, z]
            return m
        }
        let oy = Self.openingY
        spill = quad("fx_glow", UIColor(hex: 0x1D3A9E), 0.25, 1.9, 0, -0.004)
        core = quad("fx_glow", UIColor(hex: 0x05030F), 0.95, 1.0, oy, 0)
        vortex = quad("portal_vortex", color2, 0.8, 0.95, oy, 0.002)
        glow = quad("fx_glow", color, 0, 0.8, oy, 0.004)
        gate = ModelEntity(mesh: FX.unitPlane, materials: [IshtarGate.material])
        gate.scale = SIMD3<Float>(Self.gateSize.x, Self.gateSize.y, 1)
        gate.position.z = 0.006
        for e in [spill, core, vortex, glow, gate] { root.addChild(e) }
        root.isEnabled = false
        // the fade steps the opening glow uses, so no material is made while it plays
        for (tex, c) in [("portal_vortex", color2), ("fx_glow", color), ("fx_glow", Self.bossColor)] {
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
        boss = false
        SFX.shared.play(.portal, volume: 0.9)
    }

    func close() { if t >= 0 && closedAt == nil { closedAt = t } }

    /// A drone came through: brief gold flare in the opening.
    func pulse() { flare = min(1.4, flare + 0.6) }

    /// A new wave: the opening flares; boss waves glow red-gold until the next wave.
    func wave(boss b: Bool) {
        boss = b
        flare = 1.4
    }

    /// Per frame. `arena` is used for the pooled sparkles.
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
        let k = sizeK
        // the gate rises out of the wall: grows from its base line
        root.scale = SIMD3<Float>(repeating: max(0.001, s * k))
        let tt = Float(t)
        vortex.orientation = simd_quatf(angle: -tt * 2.4, axis: [0, 0, 1])
        let breathe: Float = 1 + 0.04 * sin(tt * 3.3) + flare * 0.06
        vortex.scale = SIMD3<Float>(0.95 * breathe, 0.95 * breathe, 1)
        // opening glow: flare on spawns / waves, a steady ember on boss waves (cached fade steps only)
        let g = FX.alphaStep(min(1, flare * 0.6 + (boss ? 0.35 : 0.08)), steps: 12)
        if abs(g - shownGlow) > 0.001, let tex = ModelLibrary.texture("fx_glow") {
            shownGlow = g
            glow.model?.materials = [FX.sprite(tex, color: boss ? Self.bossColor : color, alpha: g)]
        }
        // a few gold motes drawn into the opening (pooled sprites; none when the phone is busy)
        sparkT -= dt
        if sparkT <= 0, arena.perf.level >= 1 {
            sparkT = arena.perf.level >= 2 ? 0.14 : 0.3
            let a = Float.random(in: 0...(2 * .pi))
            let local = SIMD3<Float>(cos(a) * 0.3, Self.openingY + sin(a) * 0.36, 0.02)
            let rim = root.convert(position: local, to: arena.root)
            let c = root.convert(position: SIMD3<Float>(0, Self.openingY, 0.02), to: arena.root)
            arena.sprite("fx_flash", at: rim, size: 0.04 * k, color: boss ? Self.bossColor : color, alpha: 0.9, life: 0.45, grow: 0.4,
                         velocity: (c - rim) * 1.6)
        }
    }
}

/// The gate's one texture, drawn once in code: lapis glazed bricks, gold trim and rosette bands, two lion reliefs,
/// stepped battlements, and an arched opening left clear (a separate grey mask gives the opacity).
enum IshtarGate {
    static let material: UnlitMaterial = {
        var m = UnlitMaterial(color: UIColor(hex: 0x1D3A9E))
        guard let tex = textures() else { return m }
        m.color = .init(tint: .white, texture: .init(tex.0))
        m.blending = .transparent(opacity: .init(scale: 1, texture: .init(tex.1)))
        return m
    }()

    static let w = 256, h = 320

    /// Gate outline (battlements on top) minus the arched opening. Top-left origin, pixels.
    static func outline(opening: Bool) -> CGPath {
        let p = CGMutablePath()
        let left: CGFloat = 10, right: CGFloat = 246, top: CGFloat = 40, bottom: CGFloat = 318
        p.move(to: CGPoint(x: left, y: bottom))
        p.addLine(to: CGPoint(x: left, y: top))
        // stepped merlons
        let n = 7
        let step = (right - left) / CGFloat(n * 2 - 1)
        var x = left
        for i in 0..<(n * 2 - 1) {
            let up = i % 2 == 0
            if up {
                p.addLine(to: CGPoint(x: x, y: top - 22))
                p.addLine(to: CGPoint(x: x + step, y: top - 22))
                p.addLine(to: CGPoint(x: x + step, y: top))
            } else {
                p.addLine(to: CGPoint(x: x + step, y: top))
            }
            x += step
        }
        p.addLine(to: CGPoint(x: right, y: bottom))
        p.closeSubpath()
        if opening { p.addPath(arch(inset: 0)) }
        return p
    }

    /// The arched opening (inset > 0 = a smaller copy, for the gold trim).
    static func arch(inset d: CGFloat) -> CGPath {
        let p = CGMutablePath()
        let cx: CGFloat = 128, r: CGFloat = 50 - d, spring: CGFloat = 160, bottom: CGFloat = 318
        p.move(to: CGPoint(x: cx - r, y: bottom))
        p.addLine(to: CGPoint(x: cx - r, y: spring))
        p.addArc(center: CGPoint(x: cx, y: spring), radius: r, startAngle: .pi, endAngle: 0, clockwise: false)
        p.addLine(to: CGPoint(x: cx + r, y: bottom))
        p.closeSubpath()
        return p
    }

    private static func context() -> CGContext? {
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        // top-left origin
        ctx?.translateBy(x: 0, y: CGFloat(h))
        ctx?.scaleBy(x: 1, y: -1)
        return ctx
    }

    private static func rgb(_ v: UInt32, _ k: CGFloat = 1) -> CGColor {
        CGColor(red: CGFloat((v >> 16) & 0xFF) / 255 * k, green: CGFloat((v >> 8) & 0xFF) / 255 * k, blue: CGFloat(v & 0xFF) / 255 * k, alpha: 1)
    }

    static func textures() -> (TextureResource, TextureResource)? {
        guard let c = context(), let mk = context() else { return nil }
        let full = CGRect(x: 0, y: 0, width: w, height: h)
        // colour
        c.setFillColor(rgb(0x0F1F5C)); c.fill(full)   // mortar
        var g = SeededRandom(seed: 0x15174A)
        let bh: CGFloat = 12, bw: CGFloat = 24
        var row = 0
        var y: CGFloat = 0
        while y < CGFloat(h) {
            var x: CGFloat = row % 2 == 0 ? 0 : -bw / 2
            while x < CGFloat(w) {
                let k = 0.82 + CGFloat(g.next() % 30) / 100
                c.setFillColor(rgb(0x2147B8, k))
                c.fill(CGRect(x: x + 1, y: y + 1, width: bw - 2, height: bh - 2))
                // glaze highlight
                c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.10))
                c.fill(CGRect(x: x + 2, y: y + 2, width: bw - 6, height: 2))
                x += bw
            }
            y += bh; row += 1
        }
        let gold = rgb(0xE2B04A), cream = rgb(0xF2E2B0)
        // rosette bands (white-and-gold Babylonian rosettes)
        for by in [CGFloat(58), CGFloat(300)] {
            c.setFillColor(rgb(0x0B1A50)); c.fill(CGRect(x: 10, y: by - 10, width: 236, height: 20))
            var x: CGFloat = 24
            while x < 240 {
                c.setFillColor(cream)
                for i in 0..<8 {
                    let a = CGFloat(i) * .pi / 4
                    c.fillEllipse(in: CGRect(x: x + cos(a) * 4.5 - 2.5, y: by + sin(a) * 4.5 - 2.5, width: 5, height: 5))
                }
                c.setFillColor(gold); c.fillEllipse(in: CGRect(x: x - 3, y: by - 3, width: 6, height: 6))
                x += 22
            }
        }
        // lion reliefs, striding toward the opening
        func lion(_ cx: CGFloat, _ cy: CGFloat, facingRight: Bool) {
            c.saveGState()
            c.translateBy(x: cx, y: cy)
            if !facingRight { c.scaleBy(x: -1, y: 1) }
            c.setFillColor(rgb(0xD9A441))
            c.fillEllipse(in: CGRect(x: -22, y: -9, width: 40, height: 18))            // body
            c.fillEllipse(in: CGRect(x: 12, y: -17, width: 17, height: 17))            // head
            c.setFillColor(rgb(0xB8862E))
            c.fillEllipse(in: CGRect(x: 8, y: -20, width: 20, height: 22))             // mane
            c.setFillColor(rgb(0xD9A441))
            c.fillEllipse(in: CGRect(x: 15, y: -15, width: 13, height: 13))
            c.fill(CGRect(x: 26, y: -10, width: 5, height: 4))                         // muzzle
            for lx in [CGFloat(-18), -9, 4, 11] { c.fill(CGRect(x: lx, y: 4, width: 4, height: 13)) }   // legs
            c.setStrokeColor(rgb(0xD9A441)); c.setLineWidth(2.5)
            c.move(to: CGPoint(x: -21, y: -2)); c.addQuadCurve(to: CGPoint(x: -30, y: -16), control: CGPoint(x: -32, y: -2)); c.strokePath()  // tail
            c.restoreGState()
        }
        lion(40, 200, facingRight: true)
        lion(216, 200, facingRight: false)
        // gold trim: outer edge and around the arch
        c.setStrokeColor(gold); c.setLineWidth(5)
        c.addPath(outline(opening: false)); c.strokePath()
        c.setLineWidth(6)
        c.addPath(arch(inset: -4)); c.strokePath()
        c.setStrokeColor(cream); c.setLineWidth(1.5)
        c.addPath(arch(inset: -8)); c.strokePath()
        // mask: the gate, minus the opening (even-odd), white = opaque; soft gold rim stays inside the gate
        mk.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0)); mk.clear(full)
        mk.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        mk.addPath(outline(opening: true))
        mk.fillPath(using: .evenOdd)
        guard let ci = c.makeImage(), let mi = mk.makeImage(),
              let ct = try? TextureResource.generate(from: ci, options: .init(semantic: .color)),
              let mt = try? TextureResource.generate(from: mi, options: .init(semantic: .raw)) else { return nil }
        return (ct, mt)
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
