import CoreGraphics
import Foundation
import simd
import UIKit

// Build 26 (owner's screen recording 2026-12-27: ladder weapons drew huge across the screen, a giant block over the
// crosshair, and aiming put the camera inside the gear): every weapon is placed by the SAME screen-space rule.
// Its emitter tip goes to a fixed point low-right of the crosshair and its back stays left of FIRE, the whole gear
// on screen (build 26b, owner: the pistol fin and the launcher touched FIRE, the HUD weapon was cut off), at fixed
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
        classes: ["short": Cls(tip: [0.5347, 0.6259], tipDepth: 0.3892, back: [0.74, 0.75], backDepth: 0.31, roll: -0.3),
                  "mid": Cls(tip: [0.5435, 0.6416], tipDepth: 0.4422, back: [0.755, 0.81], backDepth: 0.33, roll: -0.35),
                  "long": Cls(tip: [0.5276, 0.653], tipDepth: 0.4752, back: [0.71, 0.87], backDepth: 0.34, roll: -0.35)],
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

    /// Gear-space box of a design: every part's rotated box corners (same rule as gear27/vm27.py `bounds`).
    static func bounds(_ d: GearDesign) -> (SIMD3<Float>, SIMD3<Float>) {
        var mn = SIMD3<Float>(repeating: .greatestFiniteMagnitude), mx = -mn
        for p in d.parts {
            for c in corners(p) { mn = simd_min(mn, c); mx = simd_max(mx, c) }
        }
        if mn.x > mx.x { return (SIMD3(-0.02, -0.02, -0.2), SIMD3(0.02, 0.02, 0.2)) }
        return (mn, mx)
    }

    /// The 8 corners of a part's box in gear space (rotation applied; a slab uses its profile's extent).
    static func corners(_ p: GearDesign.Part) -> [SIMD3<Float>] {
        guard p.p.count == 3, p.s.count == 3 else { return [] }
        let c = SIMD3<Float>(p.p[0], p.p[1], p.p[2])
        let r = p.r.count == 3 ? p.r : [0, 0, 0]
        let q = simd_quatf(angle: r[1], axis: [0, 1, 0]) * simd_quatf(angle: r[0], axis: [1, 0, 0]) * simd_quatf(angle: r[2], axis: [0, 0, 1])
        var lo: SIMD3<Float>, hi: SIMD3<Float>
        if p.t == "slab", let pr = p.q, pr.count >= 6 {
            let ys = stride(from: 0, to: pr.count - 1, by: 2).map { pr[$0] }
            let zs = stride(from: 1, to: pr.count, by: 2).map { pr[$0] }
            lo = SIMD3(-p.s[0] / 2, ys.min() ?? 0, zs.min() ?? 0)
            hi = SIMD3(p.s[0] / 2, ys.max() ?? 0, zs.max() ?? 0)
        } else {
            let e = extents(p); lo = -e; hi = e
        }
        var out: [SIMD3<Float>] = []
        for i in 0..<8 {
            let o = SIMD3<Float>(i & 1 == 0 ? lo.x : hi.x, i & 2 == 0 ? lo.y : hi.y, i & 4 == 0 ? lo.z : hi.z)
            out.append(c + q.act(o))
        }
        return out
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
        // a smaller weapon setting pushes the back away (shorter on screen), the tip stays put. Build 26b: the
        // default is the largest size that keeps every weapon fully on screen and clear of FIRE, so it never grows past it
        let backDepth = c.backDepth / max(0.7, min(1.0, size))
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
        for p in d.parts {
            for c in corners(p) {
                guard let sp = project(pl.apply(c), aspect: aspect) else { continue }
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
