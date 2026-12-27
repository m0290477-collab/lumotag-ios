import CoreGraphics
import Foundation
import simd

// Build 22: real artwork for every charm / medal, avatar and hit-effect tile (no SF Symbol placeholders).
// Each design is vector geometry in a unit box (-1...1, y down): `fills` are the silhouette pieces (they may overlap;
// together they form the charm's shape), `marks` are darker inlaid details, `lights` bright inlays, `lines` engraved
// strokes. The same design draws the 2D tile (EmblemCanvas) and, extruded, the 3D charm on the weapon (CharmModel).

struct EmblemDesign {
    var fills: [[CGPoint]] = []
    var marks: [[CGPoint]] = []
    var lights: [[CGPoint]] = []
    var lines: [[CGPoint]] = []
    /// Stroke width of `lines` in unit-box units.
    var lineWidth: CGFloat = 0.05

    /// Bounding box of the silhouette (unit-box units).
    var bounds: CGRect {
        let pts = fills.flatMap { $0 }
        guard let f = pts.first else { return .zero }
        var r = CGRect(origin: f, size: .zero)
        for p in pts { r = r.union(CGRect(origin: p, size: .zero)) }
        return r
    }

    /// A stable fingerprint of the geometry (the tests check every charm has its own shape).
    var signature: String {
        func q(_ v: CGFloat) -> Int { Int((v * 100).rounded()) }
        let all = (fills + marks + lights + lines).map { poly in poly.map { "\(q($0.x)),\(q($0.y))" }.joined(separator: ";") }
        return "\(fills.count)|\(marks.count)|\(lights.count)|\(lines.count)|" + all.joined(separator: "/")
    }
}

/// Small geometry helpers (all in the unit box, y down).
enum Geo {
    static func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, n: Int = 28) -> [CGPoint] { ellipse(cx, cy, r, r, n: n) }

    static func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, rot: CGFloat = 0, n: Int = 28) -> [CGPoint] {
        (0..<n).map { i in
            let a = CGFloat(i) / CGFloat(n) * 2 * .pi
            return rotate(CGPoint(x: cos(a) * rx, y: sin(a) * ry), rot, add: CGPoint(x: cx, y: cy))
        }
    }

    static func rect(_ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat, _ h: CGFloat, rot: CGFloat = 0) -> [CGPoint] {
        [CGPoint(x: -w / 2, y: -h / 2), CGPoint(x: w / 2, y: -h / 2), CGPoint(x: w / 2, y: h / 2), CGPoint(x: -w / 2, y: h / 2)]
            .map { rotate($0, rot, add: CGPoint(x: cx, y: cy)) }
    }

    static func roundRect(_ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat, n: Int = 5) -> [CGPoint] {
        var out: [CGPoint] = []
        let corners: [(CGFloat, CGFloat, CGFloat)] = [(w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, .pi / 2), (-w / 2 + r, -h / 2 + r, .pi), (w / 2 - r, -h / 2 + r, 1.5 * .pi)]
        for (x, y, a0) in corners {
            for k in 0...n {
                let a = a0 + CGFloat(k) / CGFloat(n) * .pi / 2
                out.append(CGPoint(x: cx + x + cos(a) * r, y: cy + y + sin(a) * r))
            }
        }
        return out
    }

    /// Star with `points` tips; `rot` 0 puts a tip straight up.
    static func star(_ cx: CGFloat, _ cy: CGFloat, _ ro: CGFloat, _ ri: CGFloat, _ points: Int, rot: CGFloat = 0) -> [CGPoint] {
        (0..<(points * 2)).map { i in
            let a = -CGFloat.pi / 2 + rot + CGFloat(i) / CGFloat(points * 2) * 2 * .pi
            let r = i % 2 == 0 ? ro : ri
            return CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r)
        }
    }

    static func regular(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ n: Int, rot: CGFloat = 0) -> [CGPoint] {
        (0..<n).map { i in
            let a = -CGFloat.pi / 2 + rot + CGFloat(i) / CGFloat(n) * 2 * .pi
            return CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r)
        }
    }

    /// A ring as quads (an annulus is not a simple polygon).
    static func ring(_ cx: CGFloat, _ cy: CGFloat, _ ro: CGFloat, _ ri: CGFloat, segments: Int = 20, sy: CGFloat = 1, rot: CGFloat = 0) -> [[CGPoint]] {
        (0..<segments).map { i in
            let a0 = CGFloat(i) / CGFloat(segments) * 2 * .pi
            let a1 = CGFloat(i + 1) / CGFloat(segments) * 2 * .pi + 0.02
            let pts = [CGPoint(x: cos(a0) * ro, y: sin(a0) * ro * sy), CGPoint(x: cos(a1) * ro, y: sin(a1) * ro * sy),
                       CGPoint(x: cos(a1) * ri, y: sin(a1) * ri * sy), CGPoint(x: cos(a0) * ri, y: sin(a0) * ri * sy)]
            return pts.map { rotate($0, rot, add: CGPoint(x: cx, y: cy)) }
        }
    }

    /// A band along an arc (angles in radians, 0 = right, clockwise on screen since y is down).
    static func arcBand(_ cx: CGFloat, _ cy: CGFloat, _ r0: CGFloat, _ r1: CGFloat, _ a0: CGFloat, _ a1: CGFloat, n: Int = 16) -> [CGPoint] {
        let outer = (0...n).map { k -> CGPoint in let a = a0 + (a1 - a0) * CGFloat(k) / CGFloat(n); return CGPoint(x: cx + cos(a) * r1, y: cy + sin(a) * r1) }
        let inner = (0...n).reversed().map { k -> CGPoint in let a = a0 + (a1 - a0) * CGFloat(k) / CGFloat(n); return CGPoint(x: cx + cos(a) * r0, y: cy + sin(a) * r0) }
        return outer + inner
    }

    static func arcLine(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ a0: CGFloat, _ a1: CGFloat, n: Int = 14, sy: CGFloat = 1) -> [CGPoint] {
        (0...n).map { k in let a = a0 + (a1 - a0) * CGFloat(k) / CGFloat(n); return CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r * sy) }
    }

    /// Crescent: disc (0,0,r1) with a disc of radius r2 at distance d in direction `dir` cut away.
    static func crescent(_ cx: CGFloat, _ cy: CGFloat, r1: CGFloat, r2: CGFloat, d: CGFloat, dir: CGFloat, n: Int = 20) -> [CGPoint] {
        let cosA = max(-1, min(1, (r1 * r1 + d * d - r2 * r2) / (2 * r1 * d)))
        let alpha = acos(cosA)
        // outer arc: from dir+alpha the long way round to dir+2pi-alpha
        var pts: [CGPoint] = []
        for k in 0...n {
            let a = dir + alpha + (2 * .pi - 2 * alpha) * CGFloat(k) / CGFloat(n)
            pts.append(CGPoint(x: cx + cos(a) * r1, y: cy + sin(a) * r1))
        }
        // inner arc on the cutting disc, back from the second meeting point to the first (through the inside)
        let c2 = CGPoint(x: cx + cos(dir) * d, y: cy + sin(dir) * d)
        let p1 = pts.last!, p0 = pts.first!
        var b0 = atan2(p1.y - c2.y, p1.x - c2.x)
        var b1 = atan2(p0.y - c2.y, p0.x - c2.x)
        // go the way that passes the side facing the first disc's centre
        let toward = atan2(cy - c2.y, cx - c2.x)
        func norm(_ a: CGFloat) -> CGFloat { var x = a; while x < 0 { x += 2 * .pi }; while x >= 2 * .pi { x -= 2 * .pi }; return x }
        b0 = norm(b0); b1 = norm(b1)
        var span = norm(b1 - b0)
        let mid = norm(b0 + span / 2)
        if abs(norm(mid - norm(toward) + .pi) - .pi) > .pi / 2 { span -= 2 * .pi }
        for k in 1..<n {
            let a = b0 + span * CGFloat(k) / CGFloat(n)
            pts.append(CGPoint(x: c2.x + cos(a) * r2, y: c2.y + sin(a) * r2))
        }
        return pts
    }

    /// Teardrop flame pointing in direction `dir` (radians), base circle at (cx, cy).
    static func flame(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, length: CGFloat, dir: CGFloat, n: Int = 14) -> [CGPoint] {
        var pts: [CGPoint] = []
        for k in 0...n {
            let a = dir + .pi / 2 + CGFloat(k) / CGFloat(n) * .pi
            pts.append(CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r))
        }
        // curved tip
        let tip = CGPoint(x: cx + cos(dir) * length, y: cy + sin(dir) * length)
        let side = CGPoint(x: cos(dir + .pi / 2), y: sin(dir + .pi / 2))
        pts.append(CGPoint(x: cx + cos(dir) * length * 0.55 - side.x * r * 0.55, y: cy + sin(dir) * length * 0.55 - side.y * r * 0.55))
        pts.append(tip)
        pts.append(CGPoint(x: cx + cos(dir) * length * 0.5 + side.x * r * 0.8, y: cy + sin(dir) * length * 0.5 + side.y * r * 0.8))
        return pts
    }

    static func rotate(_ p: CGPoint, _ a: CGFloat, add o: CGPoint = .zero) -> CGPoint {
        CGPoint(x: o.x + p.x * cos(a) - p.y * sin(a), y: o.y + p.x * sin(a) + p.y * cos(a))
    }

    static func transform(_ d: EmblemDesign, rot: CGFloat = 0, scale s: CGFloat = 1, dx: CGFloat = 0, dy: CGFloat = 0) -> EmblemDesign {
        func t(_ ps: [[CGPoint]]) -> [[CGPoint]] { ps.map { $0.map { rotate(CGPoint(x: $0.x * s, y: $0.y * s), rot, add: CGPoint(x: dx, y: dy)) } } }
        var o = d
        o.fills = t(d.fills); o.marks = t(d.marks); o.lights = t(d.lights); o.lines = t(d.lines)
        o.lineWidth = d.lineWidth * s
        return o
    }

    static func pts(_ xy: [(CGFloat, CGFloat)]) -> [CGPoint] { xy.map { CGPoint(x: $0.0, y: $0.1) } }
}

enum EmblemArt {
    /// Art id for a charm (free ids as they are; Pro charms and set emblems by their key).
    static func id(for c: Charm) -> String { c.id.hasPrefix("pro_") ? String(c.id.dropFirst(4)) : c.id }
    static func id(for e: TagEffect) -> String { "eff_" + e.rawValue }
    static func id(fx p: ProPack) -> String { p.kind == .fx ? "fx_" + p.key : p.key }
    /// Avatars: their own picture, or the set emblem for Pro avatars.
    static func id(avatar l: ProfileLook) -> String? {
        switch l.id {
        case "av_palm": return "palm"
        case "av_boat": return "boat"
        case "av_falcon": return "falcon"
        case "av_moon": return "moonstars"
        case "av_lion": return "lion"
        case "av_star": return "ishtarstar"
        case "av_crown": return "urcrown"
        default:
            if l.id.hasPrefix("av_pro_") { return String(l.id.dropFirst(7)) }
            return nil
        }
    }

    static func has(_ id: String) -> Bool { design(id) != nil }

    private static var cache: [String: EmblemDesign] = [:]
    private static let lock = NSLock()

    static func design(_ id: String) -> EmblemDesign? {
        lock.lock(); defer { lock.unlock() }
        if let d = cache[id] { return d }
        guard let d = make(id) else { return nil }
        cache[id] = d
        return d
    }

    /// Every id the catalogue uses (tests check each resolves and charms are all different).
    static let charmIDs = ["ziggurat", "palm", "lion", "ishtarstar", "wingedbull", "tablet",
                           "sigil", "firstseal", "crown", "orbit", "crescent", "prismeye", "warden", "emberring", "voidkey", "zenith",
                           "comet", "cryo", "hive", "lance", "nova", "prism", "breaker", "singularity", "weaver", "needle"]

    // MARK: - Designs

    // swiftlint:disable function_body_length cyclomatic_complexity
    private static func make(_ id: String) -> EmblemDesign? {
        typealias G = Geo
        var d = EmblemDesign()
        switch id {
        // ---------- free charms ----------
        case "ziggurat":
            d.fills = [G.rect(0, 0.62, 1.8, 0.32), G.rect(0, 0.3, 1.38, 0.34), G.rect(0, -0.03, 0.98, 0.34), G.rect(0, -0.34, 0.6, 0.3),
                       G.rect(0, -0.6, 0.3, 0.24), G.pts([(-0.2, -0.72), (0, -0.92), (0.2, -0.72)])]
            d.marks = [G.rect(0, 0.3, 0.18, 0.96), G.rect(0, -0.66, 0.1, 0.12)]
            d.lines = [G.pts([(-0.9, 0.46), (0.9, 0.46)]), G.pts([(-0.69, 0.13), (0.69, 0.13)]), G.pts([(-0.49, -0.2), (0.49, -0.2)])]
            for k in 0..<6 { let y = 0.72 - CGFloat(k) * 0.16; d.lines.append(G.pts([(-0.09, y), (0.09, y)])) }
        case "palm":
            d.fills = [G.pts([(-0.14, 0.95), (0.14, 0.95), (0.1, 0.2), (0.05, -0.3), (-0.05, -0.3), (-0.07, 0.2)])]
            let crown = CGPoint(x: 0, y: -0.34)
            for a in [-168.0, -140, -112, -84, -58, -30, -6, 200] as [CGFloat] {
                let r = a * .pi / 180
                let droop: CGFloat = abs(cos(r)) * 0.12
                d.fills.append(G.ellipse(crown.x + cos(r) * 0.42, crown.y + sin(r) * 0.36 + droop, 0.46, 0.1, rot: r + (cos(r) > 0 ? 0.25 : -0.25)))
                d.lines.append(G.pts([(crown.x, crown.y), (crown.x + cos(r) * 0.8, crown.y + sin(r) * 0.68 + droop * 2)]))
            }
            for (x, y) in [(-0.12, -0.16), (0.0, -0.1), (0.12, -0.16), (-0.06, -0.02), (0.07, -0.02)] as [(CGFloat, CGFloat)] { d.lights.append(G.circle(x, y, 0.065, n: 10)) }
            for k in 0..<6 { let y = 0.85 - CGFloat(k) * 0.18; d.lines.append(G.pts([(-0.11, y), (0.11, y - 0.05)])) }
        case "lion":
            d.fills = [G.ellipse(0.12, 0.08, 0.6, 0.26), G.star(-0.52, -0.14, 0.36, 0.27, 14), G.circle(-0.6, -0.1, 0.2),
                       G.rect(-0.3, 0.42, 0.13, 0.44, rot: 0.08), G.rect(-0.08, 0.44, 0.13, 0.42, rot: -0.1), G.rect(0.42, 0.42, 0.13, 0.44, rot: 0.1),
                       G.rect(0.62, 0.42, 0.13, 0.42, rot: -0.12), G.rect(0.8, -0.12, 0.06, 0.5, rot: 0.6), G.circle(0.96, -0.36, 0.09, n: 12),
                       G.circle(-0.68, -0.34, 0.07, n: 10)]
            d.marks = [G.circle(-0.68, -0.16, 0.035, n: 8), G.pts([(-0.8, -0.02), (-0.66, 0.02), (-0.8, 0.06)])]
            d.lines = [G.arcLine(-0.52, -0.14, 0.3, -2.4, 2.4, n: 16), G.pts([(-0.2, 0.0), (0.5, -0.04)])]
        case "ishtarstar":
            d.fills = [G.star(0, 0, 0.96, 0.4, 8), G.star(0, 0, 0.7, 0.3, 8, rot: .pi / 8)]
            d.lights = [G.circle(0, 0, 0.2)]
            d.lines = [G.circle(0, 0, 0.34) + [G.circle(0, 0, 0.34)[0]]]
            for i in 0..<8 { let a = CGFloat(i) / 8 * 2 * .pi - .pi / 2; d.lines.append([CGPoint(x: cos(a) * 0.38, y: sin(a) * 0.38), CGPoint(x: cos(a) * 0.82, y: sin(a) * 0.82)]) }
        case "wingedbull":
            // Lamassu, side view facing left: bull body, four legs, square-bearded head under a tall horned crown,
            // and the great Assyrian wing sweeping up and back with layered feather tips.
            d.fills = [G.ellipse(0.12, 0.28, 0.56, 0.26), G.ellipse(-0.3, 0.22, 0.22, 0.28),
                       G.rect(-0.32, 0.64, 0.13, 0.44), G.rect(-0.13, 0.64, 0.13, 0.44), G.rect(0.42, 0.64, 0.13, 0.44), G.rect(0.6, 0.64, 0.13, 0.44),
                       G.rect(-0.38, 0.02, 0.2, 0.32, rot: -0.3), G.circle(-0.5, -0.18, 0.17),
                       G.pts([(-0.67, -0.1), (-0.35, -0.1), (-0.37, 0.3), (-0.5, 0.34), (-0.64, 0.3)]),
                       G.pts([(-0.66, -0.3), (-0.34, -0.3), (-0.37, -0.62), (-0.63, -0.62)]), G.rect(-0.5, -0.64, 0.36, 0.07),
                       G.pts([(-0.22, 0.12), (-0.18, -0.1), (-0.05, -0.36), (0.15, -0.58), (0.4, -0.76), (0.66, -0.88), (0.94, -0.94),
                              (0.86, -0.78), (0.97, -0.69), (0.84, -0.58), (0.94, -0.47), (0.8, -0.37), (0.9, -0.26), (0.74, -0.17),
                              (0.82, -0.05), (0.6, 0.03), (0.3, 0.1)]),
                       G.rect(0.72, 0.28, 0.05, 0.38, rot: -0.4), G.circle(0.82, 0.46, 0.075, n: 10)]
            d.marks = [G.rect(-0.32, 0.85, 0.15, 0.05), G.rect(-0.13, 0.85, 0.15, 0.05), G.rect(0.42, 0.85, 0.15, 0.05), G.rect(0.6, 0.85, 0.15, 0.05),
                       G.circle(-0.58, -0.2, 0.03, n: 8)]
            // feather rows following the leading edge, then the long flight feathers to the tips
            for k in 0..<3 {
                let o = CGFloat(k + 1) * 0.13
                d.lines.append(G.pts([(-0.12 + o * 0.6, 0.06 - o * 0.2), (0.0 + o * 0.7, -0.3 + o * 0.5), (0.18 + o * 0.6, -0.52 + o * 0.6),
                                      (0.42 + o * 0.4, -0.7 + o * 0.6), (0.68 + o * 0.25, -0.82 + o * 0.6)]))
            }
            for (x0, y0, x1, y1) in [(0.5, -0.5, 0.9, -0.66), (0.5, -0.36, 0.88, -0.44), (0.48, -0.22, 0.84, -0.22), (0.44, -0.08, 0.76, -0.02)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
                d.lines.append(G.pts([(x0, y0), (x1, y1)]))
            }
            for k in 0..<4 { let y = -0.02 + CGFloat(k) * 0.08; d.lines.append(G.pts([(-0.64, y), (-0.38, y)])) }   // beard curls
            d.lines.append(G.arcLine(-0.5, -0.42, 0.16, 3.4, 6.0, n: 8))                                                // horns on the crown
            d.lines.append(G.arcLine(-0.5, -0.5, 0.14, 3.4, 6.0, n: 8))
            d.lineWidth = 0.035
        case "tablet":
            d.fills = [G.roundRect(0, 0, 1.3, 1.76, r: 0.22)]
            var k = 0
            for row in 0..<6 {
                let y = -0.66 + CGFloat(row) * 0.26
                d.lines.append(G.pts([(-0.56, y + 0.13), (0.56, y + 0.13)]))
                for col in 0..<4 where (row + col) % 3 != 2 {
                    let x = -0.44 + CGFloat(col) * 0.29 + (row % 2 == 0 ? 0 : 0.06)
                    let w: CGFloat = 0.11
                    d.marks.append(G.pts([(x - w, y - 0.07), (x + w, y - 0.07), (x, y + 0.06)]))
                    d.marks.append(G.rect(x, y + 0.02, 0.03, 0.1))
                    k += 1
                }
            }
        // ---------- Pro charms ----------
        case "sigil":
            d.fills = [G.star(0, 0, 0.96, 0.84, 16)]
            d.marks = [G.pts([(-0.08, -0.7), (0.14, -0.22), (-0.06, -0.12), (0.18, 0.36), (0.02, 0.7), (0.04, 0.32), (-0.2, 0.2), (0.0, -0.2)])]
            d.lines = [G.circle(0, 0, 0.66) + [G.circle(0, 0, 0.66)[0]]]
            for i in 0..<12 { let a = CGFloat(i) / 12 * 2 * .pi; d.lines.append([CGPoint(x: cos(a) * 0.7, y: sin(a) * 0.7), CGPoint(x: cos(a) * 0.8, y: sin(a) * 0.8)]) }
        case "firstseal":
            d.fills = [G.circle(0, 0, 0.92)]
            for i in 0..<8 { let a = CGFloat(i) / 8 * 2 * .pi; d.lights.append(G.ellipse(cos(a) * 0.4, sin(a) * 0.4, 0.3, 0.12, rot: a)) }
            d.marks = [G.circle(0, 0, 0.16)]
            d.lines = [G.circle(0, 0, 0.84) + [G.circle(0, 0, 0.84)[0]]]
        case "crown":
            d.fills = [G.rect(0, 0.5, 1.6, 0.34)]
            for (x, h) in [(-0.62, 0.5), (-0.31, 0.78), (0.0, 1.05), (0.31, 0.78), (0.62, 0.5)] as [(CGFloat, CGFloat)] {
                d.fills.append(G.pts([(x - 0.14, 0.36), (x - 0.1, 0.36 - h * 0.55), (x, 0.36 - h), (x + 0.1, 0.36 - h * 0.55), (x + 0.14, 0.36)]))
                d.lines.append(G.pts([(x, 0.36 - h + 0.06), (x, 0.3)]))
            }
            for x in [-0.5, 0.0, 0.5] as [CGFloat] { d.lights.append(G.regular(x, 0.5, 0.09, 4)) }
        case "orbit":
            d.fills = [G.circle(0, 0, 0.46)] + G.ring(0, 0, 0.98, 0.86, segments: 24, sy: 0.34, rot: -0.35) + [G.circle(0.72, -0.5, 0.12, n: 14)]
            d.lines = [G.arcLine(0, 0, 0.46, 2.6, 3.7 + .pi, n: 12, sy: 0.3).map { CGPoint(x: $0.x, y: $0.y - 0.12) },
                       G.arcLine(0, 0, 0.42, 2.6, 3.7 + .pi, n: 12, sy: 0.3).map { CGPoint(x: $0.x, y: $0.y + 0.14) }]
            d.lights = [G.circle(-0.16, -0.18, 0.08, n: 10)]
        case "crescent":
            d.fills = [G.crescent(-0.05, 0, r1: 0.9, r2: 0.74, d: 0.42, dir: -0.3), G.star(0.52, -0.08, 0.26, 0.11, 5)]
            d.lights = [G.circle(0.52, -0.08, 0.06, n: 8)]
        case "prismeye":
            var eye: [CGPoint] = []
            for k in 0...20 { let x = -1 + CGFloat(k) / 10; eye.append(CGPoint(x: x * 0.98, y: -0.5 * pow(max(0, 1 - x * x), 0.8))) }
            for k in (1..<20).reversed() { let x = -1 + CGFloat(k) / 10; eye.append(CGPoint(x: x * 0.98, y: 0.5 * pow(max(0, 1 - x * x), 0.8))) }
            d.fills = [eye]
            d.marks = [G.circle(0, 0, 0.36)]
            d.lights = [G.pts([(0, -0.22), (0.2, 0.14), (-0.2, 0.14)])]
            d.lines = [G.pts([(-0.5, -0.62), (-0.42, -0.74)]), G.pts([(0, -0.66), (0, -0.82)]), G.pts([(0.5, -0.62), (0.42, -0.74)])]
        case "warden":
            d.fills = [G.pts([(0, -0.96), (0.78, -0.62), (0.7, 0.2), (0, 0.96), (-0.7, 0.2), (-0.78, -0.62)])]
            d.lights = [G.star(0, -0.02, 0.5, 0.2, 5)]
            d.lines = [G.pts([(0, -0.8), (0.64, -0.52), (0.58, 0.16), (0, 0.8), (-0.58, 0.16), (-0.64, -0.52), (0, -0.8)])]
        case "emberring":
            d.fills = G.ring(0, 0.18, 0.66, 0.44, segments: 22)
            for (i, a) in ([-150, -118, -90, -62, -30] as [CGFloat]).enumerated() {
                let r = a * .pi / 180
                d.fills.append(G.flame(cos(r) * 0.6, 0.18 + sin(r) * 0.6, 0.12, length: i == 2 ? 0.52 : 0.38, dir: r))
            }
            d.lights = [G.circle(0, 0.18, 0.12, n: 12)]
            d.marks = [G.circle(-0.42, 0.52, 0.05, n: 8), G.circle(0.46, 0.5, 0.04, n: 8)]
        case "voidkey":
            d.fills = G.ring(-0.52, 0, 0.42, 0.22, segments: 18) + [G.rect(0.22, 0, 1.06, 0.15), G.rect(0.58, 0.18, 0.1, 0.24), G.rect(0.78, 0.2, 0.12, 0.3),
                                                                     G.rect(-0.06, 0, 0.1, 0.26)]
            d.lights = [G.regular(-0.52, 0, 0.13, 4)]
            d.lines = [G.pts([(0.0, -0.03), (0.7, -0.03)])]
        case "zenith":
            d.fills = [G.circle(0, 0, 0.82)]
            for s in [-1, 1] as [CGFloat] {
                d.fills.append(G.pts([(s * 0.78, -0.2), (s * 1.0, -0.42), (s * 0.98, 0.0), (s * 0.8, 0.22)]))
                for k in 0..<3 { let y = -0.3 + CGFloat(k) * 0.2; d.lines.append(G.pts([(s * 0.84, y), (s * 0.96, y - 0.08)])) }
            }
            d.lights = [G.pts([(0, -0.6), (0.46, -0.12), (0.3, -0.12), (0, -0.4), (-0.3, -0.12), (-0.46, -0.12)]),
                        G.pts([(0, -0.18), (0.46, 0.3), (0.3, 0.3), (0, 0.02), (-0.3, 0.3), (-0.46, 0.3)])]
            d.lines.append(G.circle(0, 0, 0.72) + [G.circle(0, 0, 0.72)[0]])
        // ---------- Pro set emblems ----------
        case "comet":
            d.fills = [G.circle(0.42, -0.42, 0.3), G.pts([(0.2, -0.64), (-0.92, 0.88), (0.64, -0.2)]),
                       G.pts([(0.12, -0.5), (-0.7, 0.3), (0.2, -0.34)]), G.pts([(0.56, -0.1), (0.0, 0.8), (0.66, -0.02)])]
            d.lights = [G.circle(0.46, -0.46, 0.14)]
            d.lines = [G.pts([(0.3, -0.3), (-0.6, 0.6)])]
        case "cryo":
            for i in 0..<6 {
                let a = CGFloat(i) / 6 * .pi
                d.fills.append(G.rect(0, 0, 1.9, 0.13, rot: a))
                for s in [-1, 1] as [CGFloat] {
                    for t in [0.5, 0.72] as [CGFloat] {
                        let c = CGPoint(x: cos(a) * t * s, y: sin(a) * t * s)
                        d.fills.append(G.rect(c.x, c.y, 0.32, 0.08, rot: a + s * 0.0 + .pi / 3))
                        d.fills.append(G.rect(c.x, c.y, 0.32, 0.08, rot: a - .pi / 3))
                    }
                }
            }
            d.fills.append(G.regular(0, 0, 0.24, 6))
            d.lights = [G.regular(0, 0, 0.12, 6)]
        case "hive":
            d.fills = [G.regular(0, 0, 0.33, 6, rot: .pi / 6)]
            for i in 0..<6 { let a = CGFloat(i) / 6 * 2 * .pi; d.fills.append(G.regular(cos(a) * 0.56, sin(a) * 0.56, 0.3, 6, rot: .pi / 6)) }
            d.marks = [G.regular(0, 0, 0.18, 6, rot: .pi / 6), G.regular(0.56, 0, 0.15, 6, rot: .pi / 6), G.regular(-0.28, 0.485, 0.15, 6, rot: .pi / 6)]
            d.lights = [G.regular(-0.28, -0.485, 0.14, 6, rot: .pi / 6)]
        case "lance":
            var l = EmblemDesign()
            l.fills = [G.pts([(0, -1.0), (0.22, -0.46), (0.08, -0.3), (-0.08, -0.3), (-0.22, -0.46)]), G.rect(0, 0.36, 0.11, 1.2), G.rect(0, -0.28, 0.54, 0.09),
                       G.regular(0, 0.98, 0.1, 4)]
            l.lights = [G.pts([(0, -0.86), (0.08, -0.48), (0, -0.4), (-0.08, -0.48)])]
            l.lines = [G.pts([(0, -0.9), (0, -0.36)])]
            d = Geo.transform(l, rot: 0.6, scale: 0.94)
        case "nova":
            d.fills = [G.star(0, 0, 0.98, 0.52, 12), G.circle(0, 0, 0.5)]
            d.lights = [G.circle(0, 0, 0.26), G.star(0, 0, 0.42, 0.3, 12, rot: .pi / 12)]
            d.marks = [G.circle(0, 0, 0.12)]
        case "prism":
            for i in 0..<5 {
                let a = (-56 + CGFloat(i) * 28) * .pi / 180
                d.fills.append([CGPoint(x: 0, y: 0.72), CGPoint(x: sin(a - 0.1) * 1.6, y: 0.72 - cos(a - 0.1) * 1.6),
                                CGPoint(x: sin(a) * 1.72, y: 0.72 - cos(a) * 1.72), CGPoint(x: sin(a + 0.1) * 1.6, y: 0.72 - cos(a + 0.1) * 1.6)])
                d.lines.append([CGPoint(x: 0, y: 0.72), CGPoint(x: sin(a) * 1.5, y: 0.72 - cos(a) * 1.5)])
            }
            d.fills.append(G.circle(0, 0.72, 0.2))
            d.lights = [G.pts([(0, 0.6), (0.12, 0.8), (-0.12, 0.8)])]
            d = Geo.transform(d, dy: -0.08)
        case "breaker":
            d.fills = [G.pts([(0, -1.0), (0.18, -0.52), (0.46, -0.72), (0.4, -0.3), (0.72, -0.2), (0.68, 0.3), (0.42, 0.78), (0, 0.96),
                              (-0.44, 0.78), (-0.7, 0.3), (-0.62, -0.18), (-0.36, -0.08), (-0.4, -0.6), (-0.14, -0.4)])]
            d.lights = [G.pts([(0, -0.3), (0.3, 0.2), (0.22, 0.6), (0, 0.72), (-0.22, 0.6), (-0.3, 0.2)])]
            d.marks = [G.pts([(-0.06, -0.04), (0.08, 0.2), (-0.06, 0.3), (0.06, 0.56), (-0.1, 0.32), (0.02, 0.22), (-0.12, 0.02)])]
        case "singularity":
            d.fills = G.ring(0, 0, 0.96, 0.8, segments: 26) + G.ring(0, 0, 0.66, 0.54, segments: 22, sy: 0.55, rot: -0.4) + [G.circle(0, 0, 0.36)]
            d.marks = [G.circle(0, 0, 0.26)]
            d.lines = [G.arcLine(0, 0, 0.46, 0, 4.2, n: 18), G.arcLine(0, 0, 0.62, 3.1, 7.6, n: 18).map { CGPoint(x: $0.x, y: $0.y * 0.8) }]
        case "weaver":
            d.fills = [G.pts([(0.18, -1.0), (-0.42, 0.06), (-0.02, 0.06), (-0.26, 0.98), (0.48, -0.22), (0.06, -0.22), (0.36, -1.0)])]
            d.lines = [G.arcLine(-0.4, -0.4, 0.32, 3.4, 6.0, n: 12), G.arcLine(0.46, 0.42, 0.3, 0.2, 2.9, n: 12), G.pts([(-0.95, -0.4), (-0.72, -0.4)]),
                       G.pts([(0.76, 0.42), (0.98, 0.42)])]
            d.lights = [G.pts([(0.2, -0.82), (-0.24, 0.0), (-0.1, 0.0), (0.26, -0.82)])]
        case "needle":
            d.fills = G.ring(0, 0, 0.84, 0.68, segments: 24) + [G.rect(0, -0.84, 0.1, 0.34), G.rect(0, 0.84, 0.1, 0.34), G.rect(-0.84, 0, 0.34, 0.1),
                                                              G.rect(0.84, 0, 0.34, 0.1), G.pts([(0, -0.6), (0.11, 0), (0, 0.6), (-0.11, 0)])]
            d.lights = [G.circle(0, 0, 0.06, n: 10)]
            d.lines = [G.pts([(-0.5, 0), (-0.2, 0)]), G.pts([(0.2, 0), (0.5, 0)])]
        // ---------- avatars ----------
        case "boat":
            d.fills = [G.pts([(-1.0, -0.06), (-0.6, 0.3), (0.6, 0.3), (1.0, -0.1), (0.62, 0.12), (-0.62, 0.12)]),
                       G.circle(0.12, -0.56, 0.12), G.rect(0.12, -0.24, 0.16, 0.42), G.rect(0.34, -0.38, 0.05, 1.0, rot: 0.32)]
            d.lines = [G.pts([(-0.8, 0.5), (-0.4, 0.44), (0.0, 0.5), (0.4, 0.44), (0.8, 0.5)]), G.pts([(-0.6, 0.66), (0.0, 0.6), (0.6, 0.66)])]
            for x in [-0.82, -0.7, 0.72, 0.84] as [CGFloat] { d.lines.append(G.pts([(x, 0.2), (x + 0.04, -0.6)])) }
        case "falcon":
            d.fills = [G.ellipse(0, 0.08, 0.18, 0.4), G.circle(0, -0.4, 0.15),
                       G.pts([(-0.12, -0.08), (-0.5, -0.42), (-0.96, -0.36), (-0.78, -0.18), (-0.94, -0.06), (-0.66, 0.04), (-0.74, 0.16), (-0.14, 0.12)]),
                       G.pts([(0.12, -0.08), (0.5, -0.42), (0.96, -0.36), (0.78, -0.18), (0.94, -0.06), (0.66, 0.04), (0.74, 0.16), (0.14, 0.12)]),
                       G.pts([(-0.14, 0.4), (0.14, 0.4), (0.24, 0.86), (0, 0.74), (-0.24, 0.86)]), G.pts([(-0.04, -0.34), (0.04, -0.34), (0, -0.22)])]
            d.marks = [G.circle(-0.06, -0.44, 0.03, n: 8), G.circle(0.06, -0.44, 0.03, n: 8)]
            d.lines = [G.pts([(-0.3, -0.1), (-0.7, -0.24)]), G.pts([(0.3, -0.1), (0.7, -0.24)])]
        case "moonstars":
            d.fills = [G.crescent(-0.12, 0.06, r1: 0.78, r2: 0.64, d: 0.36, dir: -0.4), G.star(0.5, -0.46, 0.22, 0.09, 5), G.star(0.66, 0.24, 0.14, 0.06, 5)]
        case "urcrown":
            d.fills = [G.rect(0, 0.48, 1.5, 0.3)]
            for (i, x) in ([-0.6, -0.3, 0.0, 0.3, 0.6] as [CGFloat]).enumerated() {
                let h: CGFloat = i == 2 ? 0.62 : (i % 2 == 0 ? 0.42 : 0.52)
                d.fills.append(G.rect(x, 0.33 - h / 2, 0.08, h))
                d.fills.append(G.circle(x, 0.33 - h, 0.12, n: 14))
            }
            d.fills.append(G.pts([(-0.75, 0.34), (0.75, 0.34), (0.6, 0.0), (-0.6, 0.0)]))
            d.lights = [G.circle(0, 0.48, 0.08, n: 10), G.circle(-0.45, 0.48, 0.06, n: 10), G.circle(0.45, 0.48, 0.06, n: 10)]
        // ---------- hit effects (tiles) ----------
        case "eff_spark":
            for i in 0..<8 { let a = CGFloat(i) / 8 * 2 * .pi; let l: CGFloat = i % 2 == 0 ? 0.95 : 0.6
                d.fills.append([CGPoint(x: cos(a) * 0.12 - sin(a) * 0.07, y: sin(a) * 0.12 + cos(a) * 0.07), CGPoint(x: cos(a) * l, y: sin(a) * l),
                                CGPoint(x: cos(a) * 0.12 + sin(a) * 0.07, y: sin(a) * 0.12 - cos(a) * 0.07)]) }
            d.fills.append(G.circle(0, 0, 0.2))
            d.lights = [G.circle(0, 0, 0.1, n: 10)]
        case "eff_prism":
            d.fills = [G.pts([(0, -0.9), (0.2, -0.2), (0, 0), (-0.2, -0.2)]), G.pts([(0.86, 0.3), (0.2, 0.18), (0, 0), (0.12, 0.22)]),
                       G.pts([(-0.8, 0.46), (-0.12, 0.24), (0, 0), (-0.22, 0.06)]), G.pts([(0.2, 0.92), (0.06, 0.24), (0, 0), (-0.1, 0.26)])]
            d.lights = [G.circle(0, 0, 0.14, n: 12)]
            d.lines = [G.arcLine(0, 0, 0.62, 0.5, 1.4), G.arcLine(0, 0, 0.62, 3.6, 4.4)]
        case "eff_nova":
            d.fills = G.ring(0, 0, 0.94, 0.8, segments: 24) + [G.star(0, 0, 0.56, 0.22, 6)]
            d.lights = [G.circle(0, 0, 0.14, n: 12)]
            d.lines = [G.circle(0, 0, 0.66) + [G.circle(0, 0, 0.66)[0]]]
        case "eff_star":
            d.fills = [G.star(0, 0, 0.98, 0.18, 4), G.star(0, 0, 0.55, 0.16, 4, rot: .pi / 4)]
            d.lights = [G.circle(0, 0, 0.12, n: 10)]
        // ---------- Pro effects (tiles) ----------
        case "fx_auroraseam":
            for k in 0..<3 {
                let y0 = -0.5 + CGFloat(k) * 0.42
                let top = (0...14).map { i -> CGPoint in let x = -0.95 + CGFloat(i) / 14 * 1.9; return CGPoint(x: x, y: y0 + sin(x * 3 + CGFloat(k)) * 0.14) }
                let bot = top.reversed().map { CGPoint(x: $0.x, y: $0.y + 0.16) }
                d.fills.append(top + bot)
            }
            d.lights = [G.circle(0.5, -0.66, 0.06, n: 8), G.circle(-0.6, 0.7, 0.05, n: 8)]
        case "fx_emberfault":
            d.fills = [G.pts([(-0.9, -0.3), (-0.3, -0.1), (-0.1, -0.5), (0.3, -0.2), (0.9, -0.4), (0.7, 0.1), (0.2, 0.3), (-0.1, 0.0), (-0.5, 0.4), (-0.8, 0.1)])]
            d.lights = [G.pts([(-0.7, -0.15), (-0.3, 0.0), (-0.1, -0.3), (0.3, -0.06), (0.7, -0.22), (0.3, 0.12), (-0.1, -0.12), (-0.5, 0.2)])]
            for (x, y, r) in [(-0.5, -0.7, 0.07), (0.1, -0.8, 0.05), (0.6, -0.7, 0.06), (0.3, 0.7, 0.06), (-0.4, 0.72, 0.05)] as [(CGFloat, CGFloat, CGFloat)] { d.fills.append(G.circle(x, y, r, n: 10)) }
        case "fx_glacier":
            d.fills = [G.pts([(0, -0.98), (0.2, -0.2), (0.12, 0.7), (-0.12, 0.7), (-0.2, -0.2)]), G.pts([(-0.7, -0.6), (-0.3, -0.1), (-0.3, 0.6), (-0.52, 0.6), (-0.64, 0.0)]),
                       G.pts([(0.72, -0.5), (0.62, 0.1), (0.5, 0.6), (0.3, 0.6), (0.32, -0.05)]), G.rect(0, 0.74, 1.4, 0.12)]
            d.lights = [G.pts([(0, -0.8), (0.07, -0.2), (0, 0.5), (-0.05, -0.2)])]
        case "fx_ionbloom":
            for i in 0..<3 { d.fills += G.ring(0, 0, 0.95, 0.85, segments: 22, sy: 0.36, rot: CGFloat(i) * .pi / 3) }
            d.fills.append(G.circle(0, 0, 0.24))
            d.lights = [G.circle(0, 0, 0.12, n: 12)]
            for i in 0..<3 { let a = CGFloat(i) * .pi / 3; d.fills.append(G.circle(cos(a) * 0.9, sin(a) * 0.9 * 0.36, 0.08, n: 10).map { Geo.rotate($0, a) }) }
        case "fx_magmavein":
            d.fills = [G.pts([(0, -0.98), (0.3, -0.4), (0.6, 0.1), (0.6, 0.42), (0.36, 0.8), (0, 0.92), (-0.36, 0.8), (-0.6, 0.42), (-0.6, 0.1), (-0.3, -0.4)])]
            d.marks = [G.pts([(-0.1, -0.5), (0.06, -0.1), (-0.12, 0.2), (0.1, 0.6), (-0.02, 0.62), (-0.24, 0.2), (-0.04, -0.12)])]
            d.lines = [G.pts([(0.06, -0.1), (0.4, 0.1)]), G.pts([(-0.12, 0.2), (-0.44, 0.36)])]
        case "fx_neontide":
            for k in 0..<3 {
                let y0 = -0.46 + CGFloat(k) * 0.46
                let top = (0...16).map { i -> CGPoint in let x = -0.95 + CGFloat(i) / 16 * 1.9; return CGPoint(x: x, y: y0 + sin(x * 4) * 0.16 - (k == 0 ? 0.04 : 0)) }
                d.fills.append(top + top.reversed().map { CGPoint(x: $0.x, y: $0.y + 0.18) })
            }
        case "fx_quantum":
            for (i, r) in ([0.96, 0.66, 0.36] as [CGFloat]).enumerated() {
                let hex = G.regular(0, 0, r, 6), inner = G.regular(0, 0, r - 0.12, 6)
                for j in 0..<6 { d.fills.append([hex[j], hex[(j + 1) % 6], inner[(j + 1) % 6], inner[j]]) }
                if i == 2 { d.lights = [G.regular(0, 0, 0.14, 6)] }
            }
        case "fx_solarflare":
            d.fills = [G.circle(-0.1, 0.12, 0.5), G.arcBand(-0.1, 0.12, 0.6, 0.76, -2.6, -0.2, n: 18), G.flame(0.46, -0.48, 0.1, length: 0.4, dir: -0.9)]
            d.lights = [G.circle(-0.2, 0.02, 0.2)]
            for i in 0..<8 { let a = CGFloat(i) / 8 * 2 * .pi + 0.3; d.lines.append([CGPoint(x: -0.1 + cos(a) * 0.56, y: 0.12 + sin(a) * 0.56), CGPoint(x: -0.1 + cos(a) * 0.68, y: 0.12 + sin(a) * 0.68)]) }
        case "fx_starfall":
            for (x, y, s) in [(0.4, -0.44, 0.36), (-0.36, 0.08, 0.26), (0.32, 0.56, 0.2)] as [(CGFloat, CGFloat, CGFloat)] {
                d.fills.append(G.star(x, y, s, s * 0.42, 5))
                d.fills.append([CGPoint(x: x - s * 0.3, y: y - s * 0.1), CGPoint(x: x - s * 2.6, y: y - s * 1.8), CGPoint(x: x - s * 0.1, y: y - s * 0.3)])
            }
            d.lights = [G.circle(0.4, -0.44, 0.08, n: 10)]
        case "fx_voidstatic":
            d.fills = G.ring(0, 0, 0.96, 0.84, segments: 26)
            var wave: [CGPoint] = []
            for i in 0...12 {
                let x = -0.7 + CGFloat(i) / 12 * 1.4
                let sgn: CGFloat = i % 2 == 0 ? -1 : 1
                let amp: CGFloat = 0.1 + 0.4 * CGFloat(6 - abs(i - 6)) / 6
                wave.append(CGPoint(x: x, y: sgn * amp))
            }
            d.lines = [wave]
            d.lineWidth = 0.09
            d.lights = [G.circle(0, 0, 0.1, n: 10)]
        default:
            return nil
        }
        return d
    }
    // swiftlint:enable function_body_length cyclomatic_complexity
}

// MARK: - Drawing (shared by the 2D tiles and the 3D charm face texture)

enum EmblemDraw {
    /// Draws a design into `rect` of a CoreGraphics context (y down). `medallion` adds the round enamel badge behind it.
    static func draw(_ d: EmblemDesign, in ctx: CGContext, rect: CGRect, color: CGColor, medallion: Bool, glow: Bool = true) {
        let comps = color.components ?? [1, 1, 1, 1]
        let r = comps.count >= 3 ? comps[0] : comps[0], g = comps.count >= 3 ? comps[1] : comps[0], b = comps.count >= 3 ? comps[2] : comps[0]
        let space = CGColorSpaceCreateDeviceRGB()
        func rgb(_ k: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: space, components: [min(1, r * k), min(1, g * k), min(1, b * k), a])! }
        func mix(_ t: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: space, components: [r + (1 - r) * t, g + (1 - g) * t, b + (1 - b) * t, a])! }
        let gold = CGColor(colorSpace: space, components: [0.93, 0.76, 0.33, 1])!
        let goldHi = CGColor(colorSpace: space, components: [1.0, 0.93, 0.62, 1])!

        let side = min(rect.width, rect.height)
        let c = CGPoint(x: rect.midX, y: rect.midY)
        ctx.saveGState()
        if medallion {
            let disc = CGRect(x: c.x - side / 2, y: c.y - side / 2, width: side, height: side)
            ctx.saveGState()
            ctx.addEllipse(in: disc); ctx.clip()
            let grad = CGGradient(colorsSpace: space, colors: [rgb(0.55), rgb(0.18)] as CFArray, locations: [0, 1])!
            ctx.drawRadialGradient(grad, startCenter: CGPoint(x: c.x - side * 0.15, y: c.y - side * 0.2), startRadius: 0, endCenter: c, endRadius: side * 0.6, options: [.drawsAfterEndLocation])
            ctx.restoreGState()
            ctx.setStrokeColor(gold); ctx.setLineWidth(max(1, side * 0.05))
            ctx.strokeEllipse(in: disc.insetBy(dx: side * 0.025, dy: side * 0.025))
            ctx.setStrokeColor(goldHi.copy(alpha: 0.5)!); ctx.setLineWidth(max(0.5, side * 0.012))
            ctx.strokeEllipse(in: disc.insetBy(dx: side * 0.08, dy: side * 0.08))
        }
        // fit the art: medallion art sits inside the ring, bare art fills the rect
        let inner = medallion ? side * 0.34 : side * 0.47
        let bb = d.bounds
        let span = max(bb.width, bb.height, 0.01) / 2
        let k = inner / span
        let o = CGPoint(x: c.x - bb.midX * k, y: c.y - bb.midY * k)
        func path(_ polys: [[CGPoint]], closed: Bool) -> CGPath {
            let p = CGMutablePath()
            for poly in polys where poly.count > 1 {
                p.move(to: CGPoint(x: o.x + poly[0].x * k, y: o.y + poly[0].y * k))
                for q in poly.dropFirst() { p.addLine(to: CGPoint(x: o.x + q.x * k, y: o.y + q.y * k)) }
                if closed { p.closeSubpath() }
            }
            return p
        }
        let body = path(d.fills, closed: true)
        let lw = max(0.6, k * 0.06)
        // glow + gold edge under the enamel (each piece outlined, then the enamel covers inner edges = one outline)
        if glow {
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: side * 0.08, color: rgb(1, 0.85))
            ctx.addPath(body); ctx.setFillColor(gold); ctx.fillPath()
            ctx.restoreGState()
        }
        ctx.addPath(body); ctx.setStrokeColor(gold); ctx.setLineWidth(lw * 2.2); ctx.setLineJoin(.round); ctx.strokePath()
        // enamel: light from the top-left
        ctx.saveGState()
        ctx.addPath(body); ctx.clip()
        let bodyBox = body.boundingBox
        let eg = CGGradient(colorsSpace: space, colors: [mix(0.55), rgb(1), rgb(0.62)] as CFArray, locations: [0, 0.5, 1])!
        ctx.drawLinearGradient(eg, start: CGPoint(x: bodyBox.minX, y: bodyBox.minY), end: CGPoint(x: bodyBox.maxX, y: bodyBox.maxY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
        if !d.marks.isEmpty {
            ctx.addPath(path(d.marks, closed: true)); ctx.setFillColor(rgb(0.28)); ctx.fillPath()
        }
        if !d.lights.isEmpty {
            ctx.addPath(path(d.lights, closed: true)); ctx.setFillColor(mix(0.82)); ctx.fillPath()
            ctx.addPath(path(d.lights, closed: true)); ctx.setStrokeColor(goldHi); ctx.setLineWidth(lw * 0.7); ctx.strokePath()
        }
        if !d.lines.isEmpty {
            ctx.addPath(path(d.lines, closed: false)); ctx.setStrokeColor(rgb(0.32)); ctx.setLineWidth(max(0.6, d.lineWidth * k)); ctx.setLineCap(.round); ctx.setLineJoin(.round); ctx.strokePath()
        }
        ctx.restoreGState()
    }
}

// MARK: - 3D: extrude a design into a mesh (pure geometry, unit-tested)

enum EmblemMesh {
    struct Data {
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []
    }

    /// Ear-clipping triangulation of a simple polygon (either winding). Returns index triples into `poly`.
    static func triangulate(_ poly: [CGPoint]) -> [Int] {
        let n = poly.count
        guard n >= 3 else { return [] }
        var area: CGFloat = 0
        for i in 0..<n { let a = poly[i], b = poly[(i + 1) % n]; area += a.x * b.y - b.x * a.y }
        var idx = Array(0..<n)
        if area < 0 { idx.reverse() }
        func cross(_ o: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        func inside(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> Bool {
            cross(a, b, p) >= 0 && cross(b, c, p) >= 0 && cross(c, a, p) >= 0
        }
        var out: [Int] = []
        var guardCount = 0
        while idx.count > 3 && guardCount < n * n {
            guardCount += 1
            var clipped = false
            for i in 0..<idx.count {
                let i0 = idx[(i + idx.count - 1) % idx.count], i1 = idx[i], i2 = idx[(i + 1) % idx.count]
                let a = poly[i0], b = poly[i1], c = poly[i2]
                guard cross(a, b, c) > 1e-9 else { continue }
                var ear = true
                for j in idx where j != i0 && j != i1 && j != i2 {
                    if inside(poly[j], a, b, c) { ear = false; break }
                }
                if ear { out += [i0, i1, i2]; idx.remove(at: i); clipped = true; break }
            }
            if !clipped { break }
        }
        if idx.count == 3 { out += idx }
        else if idx.count > 3 { for i in 1..<(idx.count - 1) { out += [idx[0], idx[i], idx[i + 1]] } }  // fallback fan
        return out
    }

    /// Extrudes every fill piece `depth` thick along x (charm faces look along ±x). Art x → model +z, art y → model −y,
    /// scaled by `scale`. Both windings are emitted so the mesh shows from every side without culling settings.
    static func extrude(_ d: EmblemDesign, scale s: Float, depth: Float) -> Data {
        var m = Data()
        func add(_ p: SIMD3<Float>, _ n: SIMD3<Float>) -> UInt32 { m.positions.append(p); m.normals.append(n); return UInt32(m.positions.count - 1) }
        func tri(_ a: UInt32, _ b: UInt32, _ c: UInt32) { m.indices += [a, b, c] }
        let hx = depth / 2
        for poly in d.fills where poly.count >= 3 {
            let pts = poly.map { SIMD2<Float>(Float($0.x) * s, -Float($0.y) * s) }   // (z, y)
            let t = triangulate(poly)
            for side: Float in [-1, 1] {
                let nrm = SIMD3<Float>(side, 0, 0)
                let base = UInt32(m.positions.count)
                for p in pts { _ = add(SIMD3<Float>(side * hx, p.y, p.x), nrm) }
                var k = 0
                while k + 2 < t.count {
                    let a = base + UInt32(t[k]), b = base + UInt32(t[k + 1]), c = base + UInt32(t[k + 2])
                    tri(a, b, c); tri(a, c, b)
                    k += 3
                }
            }
            for i in 0..<pts.count {
                let p0 = pts[i], p1 = pts[(i + 1) % pts.count]
                let e = p1 - p0
                let len = simd_length(e)
                guard len > 1e-6 else { continue }
                let n2 = SIMD2<Float>(e.y, -e.x) / len
                let nrm = SIMD3<Float>(0, n2.y, n2.x)
                let a = add(SIMD3<Float>(-hx, p0.y, p0.x), nrm), b = add(SIMD3<Float>(hx, p0.y, p0.x), nrm)
                let c = add(SIMD3<Float>(hx, p1.y, p1.x), nrm), dd = add(SIMD3<Float>(-hx, p1.y, p1.x), nrm)
                tri(a, b, c); tri(a, c, dd); tri(a, c, b); tri(a, dd, c)
            }
        }
        return m
    }
}

// MARK: - Close-up framing (pure, unit-tested)

enum CloseUpFit {
    /// How far below the charm slot the hanging charm reaches, in charm radii (chain + clip + art), at scale 1.
    static let dropRadii: Float = 4.2
    /// Charm size in the Try-it close-up (bigger than on the gun in a match so its design reads).
    static let charmScale: Float = 1.8

    /// Box (min, max) holding the gun and its hanging charm.
    static func box(gunMin a: SIMD3<Float>, gunMax b: SIMD3<Float>, slot: SIMD3<Float>, radius r: Float, charmScale k: Float = charmScale) -> (SIMD3<Float>, SIMD3<Float>) {
        let drop = r * dropRadii * k
        let half = r * 1.3 * k
        let lo = SIMD3<Float>(min(a.x, slot.x - half * 0.3), min(a.y, slot.y - drop), min(a.z, slot.z - half))
        let hi = SIMD3<Float>(max(b.x, slot.x + half * 0.3), b.y, max(b.z, slot.z + half))
        return (lo, hi)
    }

    /// Uniform scale so the gun + charm box, seen side-on (it sways ±0.5 rad), fills at most `fill` of the view width
    /// and `fillH` of its height from `distance` metres with a vertical field of view `fovY`.
    static func scale(size: SIMD3<Float>, fovY: Float, distance: Float, aspect: Float, fill: Float = 0.74, fillH: Float = 0.6) -> Float {
        let visH = 2 * distance * tan(fovY * .pi / 360)
        let visW = visH * max(0.4, aspect)
        // side-on width with the sway: length·cos + depth·sin at 0.5 rad
        let w = max(0.01, size.z * cos(0.5) + size.x * sin(0.5) + size.z * 0.06)
        let h = max(0.01, size.y)
        return min(visW * fill / w, visH * fillH / h)
    }

    /// True when a box of `size` scaled by `k` fits inside the view with at least `margin` (share) on every side.
    static func fits(size: SIMD3<Float>, k: Float, fovY: Float, distance: Float, aspect: Float, margin: Float = 0.1) -> Bool {
        let visH = 2 * distance * tan(fovY * .pi / 360)
        let visW = visH * aspect
        let w = (size.z * cos(0.5) + size.x * sin(0.5)) * k
        // the near end comes ~half the depth closer while it sways: allow for perspective
        let persp = 1 + (size.z * sin(0.5) * k * 0.5) / distance
        return w * persp <= visW * (1 - 2 * margin) && size.y * k * persp <= visH * (1 - 2 * margin)
    }
}
