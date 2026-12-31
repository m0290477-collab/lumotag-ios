import Foundation
import RealityKit
import UIKit

/// Build 30 realism + performance pass for the gear (owner 2026-12-29: "very heavy" and "cartoon / virtual in
/// everything"). Same 26 designs and silhouettes, but:
/// - every static part of a weapon is merged into ONE mesh per material (draw calls ~50-80 -> ~6-10 per weapon);
///   only animated parts (spin / pulse / hover) stay separate entities. The merged meshes are cached per design.
/// - all faces wound outward, so materials use back-face culling instead of double-sided rendering.
/// - boxes are chamfered hard-surface boxes (no toy rounded corners); spheres are the shared ellipsoid.
/// - toy colours become real finishes: matte ceramic / anodised alloy body, brushed brass trim, dark anodised paint;
///   only energy parts keep a strong colour. Large light parts render as energy glass (dark glossy shell lit from
///   inside) instead of a flat lamp. Hard surfaces get shared detail maps (panel seams, screw heads, fine grain and
///   roughness wear; gd_normal / gd_rough, drawn in code by gear30/tex30.py, own work).
/// The offline renderer (gear/gearmesh.py) mirrors every rule here so menu stage pictures match the game.
enum Real30 {
    /// One detail-map tile spans this many metres of gear (mirror of gearmesh.UVTILE).
    static let uvTile: Float = 0.16
    /// A glow / core part bigger than this (bounding box, metres) is energy glass (mirror of ENERGY_GLASS).
    static let energyGlass: Float = 0.045
    /// Chamfer size as a fraction of a box's smallest side (mirror of CH30).
    static let chamfer: Float = 0.28   // build 35: rounder, smoother edges (was 0.14)
    /// The detail roughness map averages ~0.8; a material's roughness is applied as scale = target / 0.8.
    static let roughMean: Float = 0.8

    enum Kind { case body, paint, trim, energy }

    /// Toy colour -> real finish (same numbers as gearmesh.real30).
    static func adjust(_ c: UIColor, _ k: Kind) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
        if !c.getHue(&h, saturation: &s, brightness: &v, alpha: &a) {
            var w: CGFloat = 0
            c.getWhite(&w, alpha: &a); h = 0; s = 0; v = w
        }
        switch k {
        case .body: s *= 0.38; v = 0.17 + v * 0.43
        case .paint: s *= 0.45; v = 0.10 + v * 0.36
        case .trim: s *= 0.50; v = 0.30 + v * 0.42
        case .energy: s *= 0.88; v *= 0.9
        }
        return UIColor(hue: h, saturation: s, brightness: v, alpha: 1)
    }

    /// Box projection in the builder's frame: the dominant normal axis picks the plane (mirror of gearmesh.boxuv).
    static func boxUV(_ pos: [SIMD3<Float>], _ nrm: [SIMD3<Float>]) -> [SIMD2<Float>] {
        var out: [SIMD2<Float>] = []
        out.reserveCapacity(pos.count)
        let k = 1 / uvTile
        for i in 0..<pos.count {
            let p = pos[i], n = i < nrm.count ? nrm[i] : SIMD3<Float>(0, 0, 1)
            let a = SIMD3<Float>(abs(n.x), abs(n.y), abs(n.z))
            if a.x >= a.y && a.x >= a.z { out.append(SIMD2<Float>(p.z, p.y) * k) }
            else if a.y >= a.z { out.append(SIMD2<Float>(p.x, p.z) * k) }
            else { out.append(SIMD2<Float>(p.x, p.y) * k) }
        }
        return out
    }

    /// Triangle list with every triangle wound counter-clockwise seen from where its normals point.
    static func outward(_ idx: [UInt32], _ pos: [SIMD3<Float>], _ nrm: [SIMD3<Float>]) -> [UInt32] {
        var out = idx
        var t = 0
        while t + 2 < out.count {
            let i0 = Int(out[t]), i1 = Int(out[t + 1]), i2 = Int(out[t + 2])
            if i0 < pos.count, i1 < pos.count, i2 < pos.count, i2 < nrm.count {
                let c = simd_cross(pos[i1] - pos[i0], pos[i2] - pos[i0])
                if simd_dot(c, nrm[i0] + nrm[i1] + nrm[i2]) < 0 { out.swapAt(t + 1, t + 2) }
            }
            t += 3
        }
        return out
    }

    /// How many triangles face away from their normals (0 for a correctly wound mesh). Used by the tests.
    static func inwardCount(_ idx: [UInt32], _ pos: [SIMD3<Float>], _ nrm: [SIMD3<Float>]) -> Int {
        var bad = 0, t = 0
        while t + 2 < idx.count {
            let i0 = Int(idx[t]), i1 = Int(idx[t + 1]), i2 = Int(idx[t + 2])
            if simd_dot(simd_cross(pos[i1] - pos[i0], pos[i2] - pos[i0]), nrm[i0] + nrm[i1] + nrm[i2]) < 0 { bad += 1 }
            t += 3
        }
        return bad
    }

    /// Bounding-box size (largest side) of a builder.
    static func extent(_ b: GearMesh.Builder) -> Float {
        guard var lo = b.pos.first else { return 0 }
        var hi = lo
        for p in b.pos { lo = simd_min(lo, p); hi = simd_max(hi, p) }
        let d = hi - lo
        return max(d.x, max(d.y, d.z))
    }

    /// The material a part really uses: big glow / core parts become energy glass.
    static func materialKey(_ m: String, extent: Float) -> String {
        (m == "glow" || m == "core") && extent > energyGlass ? "eglass" : m
    }

    /// Part placement as a matrix (same rotation order as ArenaGearFactory: yaw * pitch * roll).
    static func placement(_ p: [Float], _ r: [Float]) -> simd_float4x4 {
        let q = simd_quatf(angle: r[1], axis: [0, 1, 0]) * simd_quatf(angle: r[0], axis: [1, 0, 0]) * simd_quatf(angle: r[2], axis: [0, 0, 1])
        var m = simd_float4x4(q)
        m.columns.3 = SIMD4<Float>(p[0], p[1], p[2], 1)
        return m
    }

    // MARK: merged-mesh plan (pure data: used by the builder and by the tests, no RealityKit)

    struct Plan {
        /// material key -> merged static geometry
        var merged: [String: GearMesh.Builder] = [:]
        /// animated parts kept separate: (placement, material key, geometry, animation tag)
        var animated: [(simd_float4x4, String, GearMesh.Builder, String)] = []
        /// parts in the old one-entity-per-part build (beads counted one each), for the perf report
        var oldEntities = 0
        var entities: Int { merged.count + animated.count }
        var triangles: Int { merged.values.reduce(0) { $0 + $1.idx.count / 3 } + animated.reduce(0) { $0 + $1.2.idx.count / 3 } }
    }

    private static var plans: [String: Plan] = [:]
    /// The plan of a design, built once per model id.
    static func cachedPlan(_ model: String, _ d: GearDesign) -> Plan {
        if let p = plans[model] { return p }
        let p = plan(d)
        plans[model] = p
        return p
    }

    static func plan(_ d: GearDesign) -> Plan {
        var pl = Plan()
        for p in d.parts {
            guard p.p.count == 3, p.s.count == 3, let b = GearMesh.partBuilder(p.t, p.s, p.q) else { continue }
            pl.oldEntities += p.t == "ring" ? max(4, Int(p.s[2])) : 1
            let key = materialKey(p.m, extent: extent(b))
            let m = placement(p.p, p.r.count == 3 ? p.r : [0, 0, 0])
            if let a = p.a, ["spin", "spinR", "pulse", "hover"].contains(a) {
                pl.animated.append((m, key, b, a))
            } else {
                pl.merged[key, default: GearMesh.Builder()].append(b, m)
            }
        }
        return pl
    }
}

extension GearMesh {
    /// Geometry of one design part in its own frame (nil for unknown kinds).
    static func partBuilder(_ t: String, _ s: [Float], _ q: [Float]?) -> Builder? {
        switch t {
        case "box": return chamferBoxB(s)
        case "sphere": return ellipB([s[0], s[0], s[0]])
        case "cyl": return cylYB(s[0], s[1])
        case "diamond": return diamondB(s)
        case "hull": return hullB(s, q ?? [])
        case "torus": return torusB(s)
        case "ellip": return ellipB(s)
        case "cone": return coneB(s)
        case "blade": return bladeB(s, q ?? [])
        case "slab": return slabB(s, q ?? [])
        case "ring":
            let n = max(4, Int(s[2]))
            guard let bead = ellipB([s[1], s[1], s[1]]) else { return nil }
            var b = Builder()
            for k in 0..<n {
                let a = Float(k) / Float(n) * 2 * .pi
                var m = matrix_identity_float4x4
                m.columns.3 = SIMD4<Float>(s[0] * cos(a), s[0] * sin(a), 0, 1)
                b.append(bead, m)
            }
            return b
        default: return nil
        }
    }

    /// Chamfered hard-surface box: 6 faces, 12 edge bevels, 8 corner facets (mirror of gearmesh.box).
    static func chamferBoxB(_ s: [Float]) -> Builder? {
        guard s.count >= 3 else { return nil }
        let w = s[0] / 2, h = s[1] / 2, d = s[2] / 2, c = min(s[0], min(s[1], s[2])) * Real30.chamfer
        var b = Builder()
        let ext = SIMD3<Float>(w, h, d)
        // build 35: smooth bevels: each vertex takes the normal of the flat face it sits on, so a bevel shades as a
        // rounded edge (glossy highlights roll over it) instead of a hard facet (mirror of gearmesh.box vn)
        func vn(_ p: SIMD3<Float>) -> SIMD3<Float> {
            let q = simd_abs(p) - ext
            var k = 0
            if q.y > q[k] { k = 1 }
            if q.z > q[k] { k = 2 }
            var n = SIMD3<Float>(0, 0, 0)
            n[k] = p[k] > 0 ? 1 : -1
            return n
        }
        func tri(_ a: SIMD3<Float>, _ bb: SIMD3<Float>, _ cc: SIMD3<Float>, _ n: SIMD3<Float>) {
            let k = UInt32(b.pos.count)
            b.pos += [a, bb, cc]; b.nrm += [vn(a), vn(bb), vn(cc)]
            b.idx += simd_dot(simd_cross(bb - a, cc - a), n) < 0 ? [k, k + 2, k + 1] : [k, k + 1, k + 2]
        }
        func quad(_ a: SIMD3<Float>, _ bb: SIMD3<Float>, _ cc: SIMD3<Float>, _ dd: SIMD3<Float>, _ n0: SIMD3<Float>) {
            let n = simd_normalize(n0)
            tri(a, bb, cc, n); tri(a, cc, dd, n)
        }
        for sx: Float in [1, -1] {
            quad([sx * w, h - c, d - c], [sx * w, h - c, -(d - c)], [sx * w, -(h - c), -(d - c)], [sx * w, -(h - c), d - c], [sx, 0, 0])
            quad([w - c, sx * h, d - c], [w - c, sx * h, -(d - c)], [-(w - c), sx * h, -(d - c)], [-(w - c), sx * h, d - c], [0, sx, 0])
            quad([w - c, h - c, sx * d], [-(w - c), h - c, sx * d], [-(w - c), -(h - c), sx * d], [w - c, -(h - c), sx * d], [0, 0, sx])
        }
        for sx: Float in [1, -1] {
            for sy: Float in [1, -1] {
                quad([sx * w, sy * (h - c), d - c], [sx * w, sy * (h - c), -(d - c)], [sx * (w - c), sy * h, -(d - c)], [sx * (w - c), sy * h, d - c], [sx, sy, 0])
                quad([sx * w, h - c, sy * (d - c)], [sx * w, -(h - c), sy * (d - c)], [sx * (w - c), -(h - c), sy * d], [sx * (w - c), h - c, sy * d], [sx, 0, sy])
                quad([w - c, sx * (h - c), sy * d], [-(w - c), sx * (h - c), sy * d], [-(w - c), sx * h, sy * (d - c)], [w - c, sx * h, sy * (d - c)], [0, sx, sy])
                for sz: Float in [1, -1] {
                    tri([sx * w, sy * (h - c), sz * (d - c)], [sx * (w - c), sy * h, sz * (d - c)], [sx * (w - c), sy * (h - c), sz * d],
                        simd_normalize(SIMD3<Float>(sx, sy, sz)))
                }
            }
        }
        return b
    }

    /// Faceted gem (same maths as the build 25 diamond).
    static func diamondB(_ s: [Float]) -> Builder? {
        guard s.count >= 3 else { return nil }
        let w = s[0] / 2, h = s[1] / 2, d = s[2] / 2
        let v: [SIMD3<Float>] = [[0, 0, -d], [w, 0, 0], [0, h, 0], [-w, 0, 0], [0, -h, 0], [0, 0, d * 0.6]]
        let f: [[Int]] = [[0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 1], [5, 2, 1], [5, 3, 2], [5, 4, 3], [5, 1, 4]]
        var b = Builder()
        for t in f {
            let a = v[t[0]], bb = v[t[1]], c = v[t[2]]
            var n = simd_normalize(simd_cross(bb - a, c - a))
            if simd_dot(n, (a + bb + c) / 3) < 0 { n = -n }
            let k = UInt32(b.pos.count)
            b.pos += [a, bb, c]; b.nrm += [n, n, n]; b.idx += [k, k + 1, k + 2]
        }
        return b
    }
}

/// Build 30: merged static meshes per design (and upgrade tune), built once.
enum GearMergeCache {
    private static var cache: [String: [(String, MeshResource)]] = [:]
    static var count: Int { cache.count }
    private static var singles: [String: MeshResource] = [:]
    /// One animated part's mesh, built once.
    static func single(_ key: String, _ b: GearMesh.Builder) -> MeshResource? {
        if let m = singles[key] { return m }
        guard let m = b.mesh("gear30a") else { return nil }
        singles[key] = m
        return m
    }
    static func meshes(_ key: String, _ make: () -> [String: GearMesh.Builder]) -> [(String, MeshResource)] {
        if let c = cache[key] { return c }
        var out: [(String, MeshResource)] = []
        for (k, b) in make().sorted(by: { $0.key < $1.key }) {
            if let m = b.mesh("gear30_" + k) { out.append((k, m)) }
        }
        cache[key] = out
        return out
    }
}

extension Real30 {
    /// Shared detail maps (loaded once, mipmapped; nil in the rare case the files are missing).
    static let normalMap: TextureResource? = ModelLibrary.map("gd_normal", semantic: .normal)
    static let roughMap: TextureResource? = ModelLibrary.map("gd_rough", semantic: .raw)
    /// Adds the panel-seam normal map and the wear roughness map to a hard-surface material.
    static func detail(_ m: inout PhysicallyBasedMaterial, roughness: Float) {
        if let n = normalMap { m.normal = .init(texture: .init(n)) }
        if let r = roughMap { m.roughness = .init(scale: min(1.25, roughness / roughMean), texture: .init(r)) }
    }
}
