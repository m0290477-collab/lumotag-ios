import CoreGraphics
import Foundation
import simd
import UIKit

// Build 26 (owner's screen recording 2026-12-27: ladder weapons drew huge across the screen, a giant block over the
// crosshair, and aiming put the camera inside the gear): every weapon is placed by the SAME screen-space rule.
// Its emitter tip goes to a fixed point low-right of the crosshair and its back to the bottom-right corner, at fixed
// depths, so every weapon reads at a consistent size, never covers the crosshair or the targets, and aiming only
// slides it a little inward (aiming = zoom + steadier shots, never "look down the gear").
// Rule values live in Resources/viewmodel26.json, which /gear/fp26.py also reads to render the first-person
// screenshots, so the pictures and the game use one source of truth.

struct Viewmodel26Config: Decodable {
    struct Cls: Decodable {
        var tip: [Float]
        var tipDepth: Float
        var back: [Float]
        var backDepth: Float
        var roll: Float?
    }
    var hfov: Float
    var classes: [String: Cls]
    var adsShift: [Float]
    var classOf: [String: String]

    static let fallback = Viewmodel26Config(
        hfov: 62,
        classes: ["short": Cls(tip: [0.70, 0.66], tipDepth: 0.40, back: [0.93, 0.88], backDepth: 0.29, roll: -0.3),
                  "mid": Cls(tip: [0.67, 0.64], tipDepth: 0.50, back: [1.0, 0.96], backDepth: 0.30, roll: -0.35),
                  "long": Cls(tip: [0.655, 0.625], tipDepth: 0.60, back: [1.04, 0.99], backDepth: 0.3, roll: -0.35)],
        adsShift: [-0.02, -0.012],
        classOf: ["pistol": "short", "smg": "mid", "scatter": "mid", "nova": "mid", "rifle": "long", "vortex": "long", "hail": "long", "lance": "long"])
}

enum Viewmodel26 {
    static let config: Viewmodel26Config = {
        if let u = Bundle.main.url(forResource: "viewmodel26", withExtension: "json"), let d = try? Data(contentsOf: u),
           let c = try? JSONDecoder().decode(Viewmodel26Config.self, from: d) { return c }
        return .fallback
    }()

    /// Landscape screen aspect (width / height) of this device.
    static var screenAspect: Float {
        let b = UIScreen.main.bounds
        return Float(max(b.width, b.height) / max(1, min(b.width, b.height)))
    }

    struct Placement {
        var scale: Float
        var rotation: simd_quatf
        var translation: SIMD3<Float>
        /// camera-space point for a gear-space point
        func apply(_ p: SIMD3<Float>) -> SIMD3<Float> { translation + rotation.act(p * scale) }
    }

    /// Conservative gear-space box of a design (same rule as fp26.py `bounds`).
    static func bounds(_ d: GearDesign) -> (SIMD3<Float>, SIMD3<Float>) {
        var mn = SIMD3<Float>(repeating: .greatestFiniteMagnitude), mx = -mn
        for p in d.parts where p.p.count == 3 && p.s.count == 3 {
            let c = SIMD3<Float>(p.p[0], p.p[1], p.p[2])
            let e: Float
            switch p.t {
            case "torus", "ring": e = p.s[0] + p.s[1]
            case "hull": e = max(p.s[0], p.s[1], p.s[2]) / 2
            case "ellip", "sphere": e = max(p.s[0], p.s[1], p.s[2])
            default: e = max(p.s[0], p.s[1], p.s[2]) / 2
            }
            mn = simd_min(mn, c - e); mx = simd_max(mx, c + e)
        }
        if mn.x > mx.x { return (SIMD3(-0.02, -0.02, -0.2), SIMD3(0.02, 0.02, 0.2)) }
        return (mn, mx)
    }

    static func cls(_ d: GearDesign) -> Viewmodel26Config.Cls {
        let key = config.classOf[d.cls ?? "rifle"] ?? "long"
        return config.classes[key] ?? Viewmodel26Config.fallback.classes["long"]!
    }

    /// Camera-space direction (z = -1) through normalized screen point (u right, v down).
    static func ray(_ u: Float, _ v: Float, aspect: Float) -> SIMD3<Float> {
        let th = tan(config.hfov * .pi / 360), tv = th / max(0.5, aspect)
        return SIMD3<Float>((2 * u - 1) * th, -(2 * v - 1) * tv, -1)
    }

    /// Normalized screen point of a camera-space point (nil behind the eye).
    static func project(_ p: SIMD3<Float>, aspect: Float) -> CGPoint? {
        guard p.z < -0.01 else { return nil }
        let th = tan(config.hfov * .pi / 360), tv = th / max(0.5, aspect)
        let x = p.x / -p.z / th, y = p.y / -p.z / tv
        return CGPoint(x: CGFloat((x + 1) / 2), y: CGFloat((1 - y) / 2))
    }

    /// Where the gear sits for a screen `aspect` (width / height) and aim blend `ads` (0 hip ... 1 aimed).
    /// `size` is Settings › weapon size relative to its default (1 = default).
    static func place(_ d: GearDesign, aspect: Float, ads: Float = 0, size: Float = 1) -> Placement {
        let c = cls(d)
        let a = max(0, min(1, ads))
        let sx = config.adsShift.count == 2 ? config.adsShift[0] * a : 0
        let sy = config.adsShift.count == 2 ? config.adsShift[1] * a : 0
        // a bigger weapon setting pulls the back closer (longer on screen), the tip stays put
        let backDepth = c.backDepth / max(0.7, min(1.4, size))
        let tip = ray(c.tip[0] + sx, c.tip[1] + sy, aspect: aspect) * c.tipDepth
        let back = ray(c.back[0] + sx, c.back[1] + sy, aspect: aspect) * backDepth
        let mz = SIMD3<Float>(d.muzzle?[0] ?? 0, d.muzzle?[1] ?? 0, d.muzzle?[2] ?? -0.2)
        let mx = bounds(d).1
        let bk = SIMD3<Float>(mz.x, mz.y, mx.z)
        let gearLen = max(0.01, simd_length(mz - bk))
        let span = tip - back
        let k = simd_length(span) / gearLen
        let f = simd_normalize(span)
        let z = -f
        var x = simd_cross(SIMD3<Float>(0, 1, 0), z)
        x = simd_length(x) < 1e-4 ? SIMD3<Float>(1, 0, 0) : simd_normalize(x)
        let y = simd_cross(z, x)
        var q = simd_quatf(simd_float3x3(columns: (x, y, z)))
        if let r = c.roll, r != 0 { q = q * simd_quatf(angle: r, axis: [0, 0, 1]) }
        let t = back - q.act(bk * k)
        return Placement(scale: k, rotation: q, translation: t)
    }

    /// Half-extents of a part in its own frame (generous: a hull's flare and top bias, a blade's full height).
    static func extents(_ p: GearDesign.Part) -> SIMD3<Float> {
        let s = p.s
        switch p.t {
        case "box", "diamond": return SIMD3(s[0], s[1], s[2]) / 2
        case "hull": return SIMD3(s[0] / 2 * 1.15, s[1] / 2 * 1.35, s[2] / 2)
        case "blade": return SIMD3(s[0] / 2, s[1], s[2] / 2)
        case "cone": let m = max(s[0], s[2]); return SIMD3(m, m, s[1] / 2)
        case "torus", "ring": return SIMD3(s[0] + s[1], s[0] + s[1], s[1])
        case "ellip": return SIMD3(s[0], s[1], s[2])
        case "sphere": return SIMD3(repeating: s[0])
        case "cyl": return SIMD3(s[0], s[1] / 2, s[0])
        default: return SIMD3(s[0], s[1], s[2]) / 2
        }
    }

    /// Screen box (normalized) the gear covers, from every part's box corners. Used by the bounds tests.
    static func screenBox(_ d: GearDesign, aspect: Float, ads: Float = 0) -> CGRect {
        let pl = place(d, aspect: aspect, ads: ads)
        var minX = CGFloat.greatestFiniteMagnitude, minY = minX, maxX = -minX, maxY = -minX
        for p in d.parts where p.p.count == 3 && p.s.count == 3 {
            let c = SIMD3<Float>(p.p[0], p.p[1], p.p[2])
            let e = extents(p)
            let r = p.r.count == 3 ? p.r : [0, 0, 0]
            let q = simd_quatf(angle: r[1], axis: [0, 1, 0]) * simd_quatf(angle: r[0], axis: [1, 0, 0]) * simd_quatf(angle: r[2], axis: [0, 0, 1])
            for i in 0..<8 {
                let o = SIMD3<Float>(i & 1 == 0 ? -e.x : e.x, i & 2 == 0 ? -e.y : e.y, i & 4 == 0 ? -e.z : e.z)
                guard let sp = project(pl.apply(c + q.act(o)), aspect: aspect) else { continue }
                minX = min(minX, sp.x); maxX = max(maxX, sp.x); minY = min(minY, sp.y); maxY = max(maxY, sp.y)
            }
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

extension Blaster {
    /// Build 26: the gear design key. Variants with their own look (Zawbaa, Barad) have their own design.
    var gearKey: String {
        let own = "w_" + id
        return GearCatalog.design(own) != nil ? own : model
    }
}
