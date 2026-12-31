import Foundation
import RealityKit
import UIKit

/// Build 25: the whole game uses one original, imaginative "Babylon sci-fi" arsenal (owner 2026-12-27: no
/// real-world-looking firearms anywhere). Each weapon model id ("w_ar", "w_sniper", ...) has a design made of simple
/// primitives in Resources/gear_designs.json (made by /gear/design.py from the old weapon's size, muzzle, grip and
/// sight, so the gloved hands, the aim line and every hold keep working). The same file renders the menu thumbnails
/// and key art offline. Glowing energy core in floating rings, crystal emitters, floating fins, light strips, a
/// sensor dome and an orange tip. Fires light only. Own design; no third-party art.
struct GearDesign: Decodable {
    struct Part: Decodable {
        var t: String
        var p: [Float]
        var s: [Float]
        var m: String
        var r: [Float]
        var a: String?
        /// extra shape values for hull / blade (see GearMesh)
        var q: [Float]?
    }
    var id: String
    var accent: UInt32
    var parts: [Part]
    /// Build 26 arsenal v3: emitter point, length (m) and class for the screen-space placement (Viewmodel26).
    var muzzle: [Float]?
    var len: Float?
    var cls: String?
    /// Build 27 Babylon arsenal: body colour (the "pearl" shell), trim colour (gold / bronze / dark accents), how metallic
    /// the body is, and the old model whose size / grip metadata it borrows (`base`).
    var body: UInt32?
    var trim: UInt32?
    var metal: Float?
    var base: String?
}

enum GearCatalog {
    private static var cache: [String: GearDesign]?
    static var all: [String: GearDesign] {
        if let c = cache { return c }
        var out: [String: GearDesign] = [:]
        if let u = Bundle.main.url(forResource: "gear_designs", withExtension: "json"), let d = try? Data(contentsOf: u),
           let m = try? JSONDecoder().decode([String: GearDesign].self, from: d) { out = m }
        cache = out
        return out
    }
    static func design(_ model: String) -> GearDesign? { all[model] }
}

enum ArenaGearFactory {
    /// Moving parts by animation tag, found once when the gear is built.
    final class Anim {
        var spin: [Entity] = []
        var spinR: [Entity] = []
        var pulse: [Entity] = []
        var hover: [(Entity, SIMD3<Float>)] = []
        var time: Float = 0
        func step(_ dt: Float, firing: Float) {
            time += dt
            let k: Float = 1 + firing * 3
            for e in spin { e.orientation = simd_quatf(angle: time * 1.6 * k, axis: [0, 0, 1]) }
            for e in spinR { e.orientation = simd_quatf(angle: -time * 1.1 * k, axis: [0, 0, 1]) }
            let s = 1 + 0.08 * sin(time * 4) + 0.25 * firing
            for e in pulse { e.scale = SIMD3<Float>(repeating: s) }
            for (e, base) in hover { e.position = base + SIMD3<Float>(0, 0.0015 * sin(time * 2.6), 0) }
        }
    }

    /// The gear for a weapon model, in `team` colour when given (play-with-friends), else the weapon's own accent.
    static func build(model: String, team: UIColor? = nil, skin: WeaponSkin? = nil) -> (Entity, Anim)? {
        guard let d = GearCatalog.design(model) else { return nil }
        let root = Entity()
        root.name = "arenaGear"
        // a finish recolours the shell (its tint) and the light (its glow, else its second colour)
        let skinGlow = skin.flatMap { $0.glow ?? ($0.colorB != 0 ? $0.colorB : nil) }
        let accent = team ?? UIColor(hex: skinGlow ?? d.accent)
        // build 35: obsidian lacquer + polished gold for every weapon (team colours keep the per-team look)
        var mats = (team == nil && Obsidian35.on && model.hasPrefix("w_"))
            ? Obsidian35.materials(glow: skinGlow.map { UIColor(hex: $0) })
            : materials(accent, body: d.body.map { UIColor(hex: $0) }, trim: d.trim.map { UIColor(hex: $0) }, metal: d.metal ?? 0.05)
        if let t = skin?.tint {
            var m = PhysicallyBasedMaterial()
            let c = UIColor(hex: t)
            var h: CGFloat = 0, sa: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            c.getHue(&h, saturation: &sa, brightness: &b, alpha: &a)
            m.baseColor = .init(tint: UIColor(hue: h, saturation: sa, brightness: max(0.12, b * 0.6), alpha: 1))
            m.metallic = .init(floatLiteral: skin?.metallic ?? 0.3)
            m.roughness = .init(floatLiteral: max(0.2, skin?.roughness ?? 0.5))
            Real30.detail(&m, roughness: max(0.2, skin?.roughness ?? 0.5))
            mats["shell"] = m
            // build 26: the pearl shell takes the finish too, kept light so the gear never turns into a dark blob
            var pm = m
            pm.baseColor = .init(tint: UIColor(hue: h, saturation: sa * 0.85, brightness: max(0.45, min(0.95, b * 0.95 + 0.15)), alpha: 1))
            mats["pearl"] = pm
        }
        let anim = Anim()
        // build 30: static parts merged into one mesh per material (cached per design + upgrade tune); only the
        // animated parts stay separate entities
        let upgradable = model.hasPrefix("w_") && team == nil && (d.muzzle?.count ?? 0) == 3
        let tune = upgradable ? (UpgradeLook28.tunes[String(model.dropFirst(2))] ?? 0) : 0
        let upgrades: [UpgradeLook28.Part] = upgradable
            ? UpgradeLook28.parts(tune: tune, muzzle: SIMD3<Float>(d.muzzle![0], d.muzzle![1], d.muzzle![2]), length: d.len ?? 0.4) : []
        let plan = Real30.cachedPlan(model, d)
        func upgradeBuilder(_ u: UpgradeLook28.Part) -> GearMesh.Builder? {
            let sz = [u.size.x, u.size.y, u.size.z]
            switch u.kind {
            case "sphere": return GearMesh.ellipB([u.size.x, u.size.x, u.size.x])
            case "cone": return GearMesh.coneB(sz)
            case "torus": return GearMesh.torusB(sz)
            case "diamond": return GearMesh.diamondB(sz)
            default: return GearMesh.chamferBoxB(sz)
            }
        }
        func upgradePlacement(_ u: UpgradeLook28.Part) -> simd_float4x4 {
            Real30.placement([u.pos.x, u.pos.y, u.pos.z], [u.rot.x, u.rot.y, u.rot.z])
        }
        let merged = GearMergeCache.meshes(model + "#\(tune)#\(upgrades.count)") {
            var m = plan.merged
            for u in upgrades where u.anim == nil || u.anim == "" {
                if let b = upgradeBuilder(u) { m[mats[u.mat] != nil ? u.mat : "trim", default: GearMesh.Builder()].append(b, upgradePlacement(u)) }
            }
            return m
        }
        for (key, mesh) in merged {
            let e = ModelEntity(mesh: mesh, materials: [mats[key] ?? mats["shell"]!])
            e.name = "gear30_" + key
            root.addChild(e)
        }
        func addAnimated(_ m: simd_float4x4, _ key: String, _ b: GearMesh.Builder, _ tag: String, name: String? = nil, cacheKey: String) {
            guard let mesh = GearMergeCache.single(cacheKey, b) else { return }
            let holder = Entity()
            holder.transform = Transform(matrix: m)
            let spinner = Entity()
            spinner.addChild(ModelEntity(mesh: mesh, materials: [mats[key] ?? mats["shell"]!]))
            holder.addChild(spinner)
            switch tag {
            case "spin": anim.spin.append(spinner)
            case "spinR": anim.spinR.append(spinner)
            case "pulse": anim.pulse.append(spinner)
            case "hover": anim.hover.append((holder, holder.position))
            default: break
            }
            if let name { holder.name = name }
            root.addChild(holder)
        }
        for (i, a) in plan.animated.enumerated() { addAnimated(a.0, a.1, a.2, a.3, cacheKey: model + "#a\(i)") }
        for (i, u) in upgrades.enumerated() {
            guard let tag = u.anim, !tag.isEmpty, let b = upgradeBuilder(u) else { continue }
            addAnimated(upgradePlacement(u), mats[u.mat] != nil ? u.mat : "trim", b, tag, name: "upgrade28", cacheKey: model + "#u\(tune)#\(i)")
        }
        return (root, anim)
    }

    static func materials(_ accent: UIColor, body: UIColor? = nil, trim: UIColor? = nil, metal: Float = 0.05) -> [String: RealityKit.Material] {
        // build 30: real finishes + shared detail maps; back-face culling (meshes are wound outward)
        func hard(_ c: UIColor, metal: Float, rough: Float) -> PhysicallyBasedMaterial {
            var m = PhysicallyBasedMaterial()
            m.baseColor = .init(tint: c)
            m.metallic = .init(floatLiteral: metal)
            m.roughness = .init(floatLiteral: rough)
            Real30.detail(&m, roughness: rough)
            return m
        }
        let a = Real30.adjust(accent, .energy)
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
        a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        func scaled(_ k: CGFloat, _ add: CGFloat = 0) -> UIColor { UIColor(red: min(1, ar * k + add), green: min(1, ag * k + add), blue: min(1, ab * k + add), alpha: 1) }
        var crystal = PhysicallyBasedMaterial()
        crystal.baseColor = .init(tint: scaled(0.34, 0.04))
        crystal.metallic = .init(floatLiteral: 0.1)
        crystal.roughness = .init(floatLiteral: 0.07)
        crystal.emissiveColor = .init(color: a)
        crystal.emissiveIntensity = 0.35
        crystal.blending = .transparent(opacity: .init(floatLiteral: 0.9))
        crystal.faceCulling = .none
        var eglass = PhysicallyBasedMaterial()
        eglass.baseColor = .init(tint: scaled(0.22, 0.02))
        eglass.metallic = .init(floatLiteral: 0)
        eglass.roughness = .init(floatLiteral: 0.1)
        eglass.clearcoat = .init(floatLiteral: 1)
        eglass.emissiveColor = .init(color: a)
        eglass.emissiveIntensity = 0.3
        var dome = hard(UIColor(red: 0.05, green: 0.055, blue: 0.065, alpha: 1), metal: 0.5, rough: 0.14)
        dome.clearcoat = .init(floatLiteral: 1)
        let gold = Real30.adjust(UIColor(red: 0.98, green: 0.78, blue: 0.4, alpha: 1), .trim)
        var pr: CGFloat = 0, pg: CGFloat = 0, pb: CGFloat = 0, pa: CGFloat = 0
        accent.getRed(&pr, green: &pg, blue: &pb, alpha: &pa)
        let paint = Real30.adjust(UIColor(red: min(1, pr * 0.78 + 0.04), green: min(1, pg * 0.78 + 0.04), blue: min(1, pb * 0.78 + 0.04), alpha: 1), .paint)
        return [
            "shell": hard(UIColor(red: 0.05, green: 0.053, blue: 0.06, alpha: 1), metal: 0.45, rough: 0.5),
            "panel": hard(UIColor(red: 0.14, green: 0.145, blue: 0.155, alpha: 1), metal: 0.7, rough: 0.42),
            "gold": hard(gold, metal: 1.0, rough: 0.36),
            "lapis": hard(Real30.adjust(UIColor(red: 0.06, green: 0.12, blue: 0.36, alpha: 1), .body), metal: 0.3, rough: 0.4),
            "glow": UnlitMaterial(color: scaled(0.72)),
            "core": UnlitMaterial(color: a),
            "crystal": crystal,
            "eglass": eglass,
            "tip": UnlitMaterial(color: UIColor(red: 1, green: 0.45, blue: 0.05, alpha: 1)),
            "dome": dome,
            "pearl": hard(Real30.adjust(body ?? UIColor(red: 0.86, green: 0.85, blue: 0.82, alpha: 1), .body), metal: max(0.15, metal), rough: 0.5 - 0.14 * metal),
            "graphite": hard(UIColor(red: 0.1, green: 0.105, blue: 0.115, alpha: 1), metal: 0.6, rough: 0.45),
            "trim": hard(Real30.adjust(trim ?? UIColor(red: 0.98, green: 0.78, blue: 0.4, alpha: 1), .trim), metal: 1.0, rough: 0.38),
            "paint": hard(paint, metal: 0.35, rough: 0.44),
            "steel": hard(UIColor(red: 0.56, green: 0.57, blue: 0.59, alpha: 1), metal: 1.0, rough: 0.34),
            "dark": hard(UIColor(red: 0.03, green: 0.032, blue: 0.036, alpha: 1), metal: 0.3, rough: 0.6),
        ]
    }

    private static func diamond(_ s: [Float]) -> MeshResource {
        let w = s[0] / 2, h = s[1] / 2, d = s[2] / 2
        let v: [SIMD3<Float>] = [[0, 0, -d], [w, 0, 0], [0, h, 0], [-w, 0, 0], [0, -h, 0], [0, 0, d * 0.6]]
        let f: [[Int]] = [[0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 1], [5, 2, 1], [5, 3, 2], [5, 4, 3], [5, 1, 4]]
        var pos: [SIMD3<Float>] = [], nrm: [SIMD3<Float>] = [], idx: [UInt32] = []
        for t in f {
            let a = v[t[0]], b = v[t[1]], c = v[t[2]]
            let n = simd_normalize(simd_cross(b - a, c - a))
            for p in [a, b, c] { pos.append(p); nrm.append(n); idx.append(UInt32(idx.count)) }
        }
        var md = MeshDescriptor(name: "gearDiamond")
        md.positions = MeshBuffers.Positions(pos)
        md.normals = MeshBuffers.Normals(nrm)
        md.primitives = .triangles(idx)
        return (try? MeshResource.generate(from: [md])) ?? .generateBox(size: s[0])
    }
}


/// Build 25: smooth gear shapes made once per size (same maths as gear/gearmesh.py, which renders the thumbnails and
/// key art). Front is -z. Every surface gets outward normals; caps are flat.
enum GearMesh {
    private static var cache: [String: MeshResource] = [:]
    static var built: Int { cache.count }

    static func cached(_ kind: String, _ s: [Float], _ q: [Float]?, _ make: () -> MeshResource?) -> MeshResource {
        let key = kind + s.map { String(format: "%.5f", $0) }.joined(separator: ",") + "|" + (q ?? []).map { String(format: "%.4f", $0) }.joined(separator: ",")
        if let m = cache[key] { return m }
        let m = make() ?? .generateBox(size: max(0.005, s.first ?? 0.01))
        cache[key] = m
        return m
    }

    struct Builder {
        var pos: [SIMD3<Float>] = []
        var nrm: [SIMD3<Float>] = []
        var idx: [UInt32] = []

        /// rows x cols surface; normals point away from `ref(i, j)`.
        mutating func grid(rows: Int, cols: Int, wrap: Bool, point: (Int, Int) -> SIMD3<Float>, ref: (Int, Int) -> SIMD3<Float>) {
            var P = [[SIMD3<Float>]](repeating: [], count: rows)
            for i in 0..<rows { P[i] = (0..<cols).map { point(i, $0) } }
            let base = UInt32(pos.count)
            for i in 0..<rows {
                for j in 0..<cols {
                    let i0 = max(0, i - 1), i1 = min(rows - 1, i + 1)
                    let j0 = wrap ? (j - 1 + cols) % cols : max(0, j - 1)
                    let j1 = wrap ? (j + 1) % cols : min(cols - 1, j + 1)
                    var n = simd_cross(P[i1][j] - P[i0][j], P[i][j1] - P[i][j0])
                    let l = simd_length(n)
                    n = l > 1e-9 ? n / l : SIMD3<Float>(0, 1, 0)
                    if simd_dot(n, P[i][j] - ref(i, j)) < 0 { n = -n }
                    pos.append(P[i][j]); nrm.append(n)
                }
            }
            let cc = wrap ? cols : cols - 1
            for i in 0..<(rows - 1) {
                for j in 0..<cc {
                    let a = base + UInt32(i * cols + j), b = base + UInt32(i * cols + (j + 1) % cols)
                    let c = base + UInt32((i + 1) * cols + j), d = base + UInt32((i + 1) * cols + (j + 1) % cols)
                    idx += [a, c, b, b, c, d]
                }
            }
        }

        mutating func cap(_ ring: [SIMD3<Float>], center: SIMD3<Float>, normal: SIMD3<Float>) {
            let base = UInt32(pos.count), n = UInt32(ring.count)
            pos += ring; nrm += [SIMD3<Float>](repeating: normal, count: ring.count)
            pos.append(center); nrm.append(normal)
            for k in 0..<n { idx += [base + n, base + k, base + (k + 1) % n] }
        }

        mutating func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ n: SIMD3<Float>) {
            let k = UInt32(pos.count)
            pos += [a, b, c, d]; nrm += [n, n, n, n]
            idx += [k, k + 1, k + 2, k, k + 2, k + 3]
        }

        func mesh(_ name: String) -> MeshResource? {
            guard !idx.isEmpty else { return nil }
            var md = MeshDescriptor(name: name)
            md.positions = MeshBuffers.Positions(pos)
            md.normals = MeshBuffers.Normals(nrm)
            // build 30: box-projected UVs for the shared detail maps, and every triangle wound outward so the
            // gear can render with back-face culling (half the fragment work of the old double-sided materials)
            md.textureCoordinates = MeshBuffers.TextureCoordinates(Real30.boxUV(pos, nrm))
            md.primitives = .triangles(Real30.outward(idx, pos, nrm))
            return try? MeshResource.generate(from: [md])
        }

        /// Build 30: appends another builder's triangles moved by `m` (rotation + translation, no scale).
        mutating func append(_ o: Builder, _ m: simd_float4x4) {
            let base = UInt32(pos.count)
            let r = simd_float3x3(SIMD3<Float>(m.columns.0.x, m.columns.0.y, m.columns.0.z),
                                  SIMD3<Float>(m.columns.1.x, m.columns.1.y, m.columns.1.z),
                                  SIMD3<Float>(m.columns.2.x, m.columns.2.y, m.columns.2.z))
            let t = SIMD3<Float>(m.columns.3.x, m.columns.3.y, m.columns.3.z)
            pos.reserveCapacity(pos.count + o.pos.count)
            for p in o.pos { pos.append(r * p + t) }
            for n in o.nrm { nrm.append(r * n) }
            idx += o.idx.map { $0 + base }
        }
    }

    static func smooth(_ t: Float) -> Float { t * t * (3 - 2 * t) }

    static func superellipse(_ k: Int, _ n: Int, _ a: Float, _ b: Float, _ e: Float) -> (Float, Float) {
        let t = 2 * Float.pi * Float(k) / Float(n)
        let c = cos(t), s = sin(t)
        let x = a * (c < 0 ? -1 : 1) * pow(abs(c), 2 / e)
        let y = b * (s < 0 ? -1 : 1) * pow(abs(s), 2 / e)
        return (x, y)
    }

    static let hullRows = 9, hullCols = 20

    /// Lofted rounded hull along z: s = (width, height, length); q = (back scale, front scale, nose drop, exponent, top bias).
    static func hull(_ s: [Float], _ q: [Float]) -> MeshResource? { hullB(s, q)?.mesh("gearHull") }
    static func hullB(_ s: [Float], _ q: [Float]) -> Builder? {
        guard s.count >= 3 else { return nil }
        let d: [Float] = [1, 1, 0, 4, 0]
        let v = (0..<5).map { $0 < q.count ? q[$0] : d[$0] }
        let w = s[0], h = s[1], L = s[2]
        func st(_ i: Int) -> (k: Float, z: Float, yo: Float) {
            let t = Float(i) / Float(hullRows - 1)
            return (v[0] + (v[1] - v[0]) * smooth(t), L / 2 - t * L, -v[2] * h * t * t)
        }
        func pt(_ i: Int, _ j: Int) -> SIMD3<Float> {
            let a = st(i)
            var (x, y) = superellipse(j, hullCols, w / 2 * a.k, h / 2 * a.k, v[3])
            if y > 0 { y *= 1 + v[4] }
            return SIMD3<Float>(x, y + a.yo, a.z)
        }
        var b = Builder()
        b.grid(rows: hullRows, cols: hullCols, wrap: true, point: pt, ref: { i, _ in let a = st(i); return SIMD3<Float>(0, a.yo, a.z) })
        for (i, nz) in [(0, Float(1)), (hullRows - 1, Float(-1))] {
            let a = st(i)
            b.cap((0..<hullCols).map { pt(i, $0) }, center: SIMD3<Float>(0, a.yo, a.z), normal: SIMD3<Float>(0, 0, nz))
        }
        return b
    }

    /// Ring tube around the z axis: s = (radius, tube radius, segments).
    static func torus(_ s: [Float]) -> MeshResource? { torusB(s)?.mesh("gearTorus") }
    static func torusB(_ s: [Float]) -> Builder? {
        guard s.count >= 3 else { return nil }
        let R = s[0], r = s[1], seg = max(8, Int(s[2])), m = 8
        var b = Builder()
        b.grid(rows: m + 1, cols: seg, wrap: true, point: { i, j in
            let a = 2 * Float.pi * Float(j) / Float(seg), c = 2 * Float.pi * Float(i) / Float(m)
            return SIMD3<Float>((R + r * cos(c)) * cos(a), (R + r * cos(c)) * sin(a), r * sin(c))
        }, ref: { _, j in
            let a = 2 * Float.pi * Float(j) / Float(seg)
            return SIMD3<Float>(R * cos(a), R * sin(a), 0)
        })
        return b
    }

    /// Ellipsoid with radii s = (x, y, z).
    static func ellip(_ s: [Float]) -> MeshResource? { ellipB(s)?.mesh("gearEllip") }
    static func ellipB(_ s: [Float]) -> Builder? {
        guard s.count >= 3 else { return nil }
        let rows = 10, cols = 18
        var b = Builder()
        b.grid(rows: rows, cols: cols, wrap: true, point: { i, j in
            let th = Float.pi * Float(i) / Float(rows - 1), ph = 2 * Float.pi * Float(j) / Float(cols)
            return SIMD3<Float>(s[0] * sin(th) * cos(ph), s[1] * cos(th), s[2] * sin(th) * sin(ph))
        }, ref: { _, _ in .zero })
        return b
    }

    /// Cone along z: s = (back radius, length, front radius).
    static func cone(_ s: [Float]) -> MeshResource? { coneB(s)?.mesh("gearCone") }
    static func coneB(_ s: [Float]) -> Builder? {
        guard s.count >= 3 else { return nil }
        let r0 = s[0], L = s[1], r1 = s[2], cols = 18
        func pt(_ i: Int, _ j: Int) -> SIMD3<Float> {
            let a = 2 * Float.pi * Float(j) / Float(cols)
            let r = i == 0 ? r0 : r1
            return SIMD3<Float>(r * cos(a), r * sin(a), i == 0 ? L / 2 : -L / 2)
        }
        var b = Builder()
        b.grid(rows: 2, cols: cols, wrap: true, point: pt, ref: { i, _ in SIMD3<Float>(0, 0, i == 0 ? L / 2 : -L / 2) })
        b.cap((0..<cols).map { pt(0, $0) }, center: SIMD3<Float>(0, 0, L / 2), normal: SIMD3<Float>(0, 0, 1))
        b.cap((0..<cols).map { pt(1, $0) }, center: SIMD3<Float>(0, 0, -L / 2), normal: SIMD3<Float>(0, 0, -1))
        return b
    }

    /// Cylinder along y (radius, height); RealityKit's generateCylinder needs iOS 18.
    static func cylY(_ r: Float, _ h: Float) -> MeshResource? { cylYB(r, h)?.mesh("gearCyl") }
    static func cylYB(_ r: Float, _ h: Float) -> Builder? {
        let cols = 20
        func pt(_ i: Int, _ j: Int) -> SIMD3<Float> {
            let a = 2 * Float.pi * Float(j) / Float(cols)
            return SIMD3<Float>(r * cos(a), i == 0 ? -h / 2 : h / 2, r * sin(a))
        }
        var b = Builder()
        b.grid(rows: 2, cols: cols, wrap: true, point: pt, ref: { i, _ in SIMD3<Float>(0, i == 0 ? -h / 2 : h / 2, 0) })
        b.cap((0..<cols).map { pt(0, $0) }, center: SIMD3<Float>(0, -h / 2, 0), normal: SIMD3<Float>(0, -1, 0))
        b.cap((0..<cols).map { pt(1, $0) }, center: SIMD3<Float>(0, h / 2, 0), normal: SIMD3<Float>(0, 1, 0))
        return b
    }

    /// Build 27 hard-surface slab: side-profile polygon q = (y0, z0, y1, z1, ...) extruded across x, width s0, bevel s1.
    /// Flat-shaded faces with chamfered edges (same maths as gear/gearmesh.py `slab`).
    static func slab(_ s: [Float], _ q: [Float]) -> MeshResource? { slabB(s, q)?.mesh("gearSlab") }
    static func slabB(_ s: [Float], _ q: [Float]) -> Builder? {
        guard s.count >= 2, q.count >= 6 else { return nil }
        var P: [SIMD2<Float>] = stride(from: 0, to: q.count - 1, by: 2).map { SIMD2<Float>(q[$0 + 1], q[$0]) }   // (u = z, v = y)
        var area: Float = 0
        for i in 0..<P.count { let a = P[i], b = P[(i + 1) % P.count]; area += a.x * b.y - b.x * a.y }
        if area < 0 { P.reverse() }
        let w = s[0], bev = min(s[1], s[0] * 0.45)
        func en(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> SIMD2<Float> {
            let d = b - a, l = max(1e-6, simd_length(d)); return SIMD2<Float>(d.y / l, -d.x / l)
        }
        let n = P.count
        var I = P
        if bev > 0 {
            for i in 0..<n {
                let p0 = P[(i - 1 + n) % n], p1 = P[i], p2 = P[(i + 1) % n]
                let n1 = en(p0, p1), n2 = en(p1, p2)
                let d = 1 + simd_dot(n1, n2)
                I[i] = p1 - (n1 + n2) * (bev / max(d, 0.25))
            }
        }
        let hw = w / 2, xi = hw - bev
        var b = Builder()
        let tris = earclip(I)
        for sx: Float in [1, -1] {
            let base = UInt32(b.pos.count)
            for p in I { b.pos.append(SIMD3<Float>(sx * hw, p.y, p.x)); b.nrm.append(SIMD3<Float>(sx, 0, 0)) }
            for t in tris { b.idx += sx < 0 ? [base + t.0, base + t.2, base + t.1] : [base + t.0, base + t.1, base + t.2] }
        }
        for i in 0..<n {
            let j = (i + 1) % n
            let e = en(P[i], P[j])
            let e3 = SIMD3<Float>(0, e.y, e.x)
            b.quad(SIMD3<Float>(xi, P[i].y, P[i].x), SIMD3<Float>(xi, P[j].y, P[j].x), SIMD3<Float>(-xi, P[j].y, P[j].x), SIMD3<Float>(-xi, P[i].y, P[i].x), e3)
            if bev > 0 {
                for sx: Float in [1, -1] {
                    let nb = simd_normalize(SIMD3<Float>(sx * 0.75, e.y, e.x))
                    b.quad(SIMD3<Float>(sx * hw, I[i].y, I[i].x), SIMD3<Float>(sx * hw, I[j].y, I[j].x), SIMD3<Float>(sx * xi, P[j].y, P[j].x), SIMD3<Float>(sx * xi, P[i].y, P[i].x), nb)
                }
            }
        }
        return b
    }

    /// Ear-clipping triangulation of a simple counter-clockwise polygon (indices).
    static func earclip(_ pts: [SIMD2<Float>]) -> [(UInt32, UInt32, UInt32)] {
        var idx = Array(0..<pts.count)
        var out: [(UInt32, UInt32, UInt32)] = []
        func cross(_ o: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        func inside(_ p: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>) -> Bool {
            cross(a, b, p) >= -1e-12 && cross(b, c, p) >= -1e-12 && cross(c, a, p) >= -1e-12
        }
        var guardN = 0
        while idx.count > 3 && guardN < 10_000 {
            guardN += 1
            var done = false
            for k in 0..<idx.count {
                let i0 = idx[(k - 1 + idx.count) % idx.count], i1 = idx[k], i2 = idx[(k + 1) % idx.count]
                let a = pts[i0], bb = pts[i1], c = pts[i2]
                if cross(a, bb, c) <= 1e-12 { continue }
                var blocked = false
                for j in idx where j != i0 && j != i1 && j != i2 { if inside(pts[j], a, bb, c) { blocked = true; break } }
                if blocked { continue }
                out.append((UInt32(i0), UInt32(i1), UInt32(i2)))
                idx.remove(at: k)
                done = true
                break
            }
            if !done { break }
        }
        if idx.count == 3 { out.append((UInt32(idx[0]), UInt32(idx[1]), UInt32(idx[2]))) }
        return out
    }

    /// Thin trapezoid fin in the y-z plane: s = (thickness, height, base length); q = (top length fraction, sweep).
    static func blade(_ s: [Float], _ q: [Float]) -> MeshResource? { bladeB(s, q)?.mesh("gearBlade") }
    static func bladeB(_ s: [Float], _ q: [Float]) -> Builder? {
        guard s.count >= 3 else { return nil }
        let th = s[0], h = s[1], L = s[2]
        let tf = q.count > 0 ? q[0] : 0.5, sw = q.count > 1 ? q[1] : 0.3
        let zt1 = -L / 2 + sw * L, zt0 = zt1 + L * tf
        let prof: [(Float, Float)] = [(0, L / 2), (0, -L / 2), (h, zt1), (h, zt0)]
        var b = Builder()
        let R = prof.map { SIMD3<Float>(th / 2, $0.0, $0.1) }, Lf = prof.map { SIMD3<Float>(-th / 2, $0.0, $0.1) }
        b.quad(R[0], R[1], R[2], R[3], SIMD3<Float>(1, 0, 0))
        b.quad(Lf[3], Lf[2], Lf[1], Lf[0], SIMD3<Float>(-1, 0, 0))
        for k in 0..<4 {
            let a = prof[k], c = prof[(k + 1) % 4]
            let e = SIMD3<Float>(0, c.0 - a.0, c.1 - a.1)
            var n = simd_normalize(simd_cross(e, SIMD3<Float>(1, 0, 0)))
            let mid = SIMD3<Float>(0, (a.0 + c.0) / 2 - h / 2, (a.1 + c.1) / 2)
            if simd_dot(n, mid) < 0 { n = -n }
            b.quad(SIMD3<Float>(-th / 2, a.0, a.1), SIMD3<Float>(th / 2, a.0, a.1), SIMD3<Float>(th / 2, c.0, c.1), SIMD3<Float>(-th / 2, c.0, c.1), n)
        }
        return b
    }
}
