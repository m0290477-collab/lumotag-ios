import Foundation
import RealityKit
import UIKit

/// Babylon v3 models (`Resources/Models/*.lmsh`, made by our own Blender scripts): triangle parts, one per
/// material role, with an optional pivot (drone rotors). Parsing is pure Swift and unit-tested.
struct LMesh {
    struct Material: Decodable, Equatable {
        var name: String
        var color: [Float]
        var metallic: Float
        var roughness: Float
        var emissive: [Float]?
    }
    struct Part {
        var name: String
        var material: Material
        var positions: [SIMD3<Float>]
        var normals: [SIMD3<Float>]
        var uvs: [SIMD2<Float>] = []
        var indices: [UInt32]
        var pivot: SIMD3<Float>
        /// Text after "|" is the material role; text before it a movable piece ("rotor0").
        var role: String { material.name }
        var piece: String? { name.contains("|") ? String(name.split(separator: "|").first ?? "") : nil }
    }
    private struct PartHeader: Decodable { var name: String; var material: Material; var vertexCount: Int; var indexCount: Int; var pivot: [Float]? }
    private struct Header: Decodable {
        var kind: String
        var id: String
        var bboxMin: [Float]
        var bboxMax: [Float]
        var muzzle: [Float]?
        var sight: [Float]?
        var grip: [Float]?
        var gripL: [Float]?
        var cell: [Float]?
        var core: [Float]?
        var parts: [PartHeader]
        /// Build 47 packed form ("LMSQ"): per-part quantisation ranges.
        var q: [QPart]?
    }
    private struct QPart: Decodable { var pmin: [Float]; var pmax: [Float]; var umin: [Float]; var umax: [Float]; var wide: Bool }
    enum LoadError: Error { case missing, badMagic, truncated, badHeader, badPack }

    let id: String
    let kind: String
    let bboxMin: SIMD3<Float>
    let bboxMax: SIMD3<Float>
    let muzzle: SIMD3<Float>
    let grip: SIMD3<Float>
    let parts: [Part]
    /// Build 38 sockets (USDZ weapons): support-hand grip, energy cell, core.
    var gripL: SIMD3<Float>? = nil
    var cell: SIMD3<Float>? = nil
    var core: SIMD3<Float>? = nil
    var triangleCount: Int { parts.reduce(0) { $0 + $1.indices.count / 3 } }

    static func url(_ name: String) -> URL? { Bundle.main.url(forResource: name, withExtension: "lmsh") }

    static func load(_ name: String) throws -> LMesh {
        guard let u = Bundle.main.url(forResource: name, withExtension: "lmsh") else { throw LoadError.missing }
        return try parse(Data(contentsOf: u))
    }

    static func parse(_ data: Data) throws -> LMesh {
        if data.count >= 16, data.prefix(4) == Data("LMSQ".utf8) { return try parsePacked(data) }
        guard data.count >= 12, data.prefix(4) == Data("LMSH".utf8) else { throw LoadError.badMagic }
        let bytes = [UInt8](data)
        func u32(_ at: Int) -> Int {
            Int(UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at + 2]) << 16 | UInt32(bytes[at + 3]) << 24)
        }
        let jsonLen = u32(8)
        guard bytes.count >= 12 + jsonLen else { throw LoadError.truncated }
        guard let h = try? JSONDecoder().decode(Header.self, from: Data(bytes[12..<(12 + jsonLen)])) else { throw LoadError.badHeader }
        var off = 12 + jsonLen
        func floats(_ n: Int) throws -> [Float] {
            guard off + n * 4 <= bytes.count else { throw LoadError.truncated }
            var out = [Float](repeating: 0, count: n)
            out.withUnsafeMutableBytes { dst in
                bytes.withUnsafeBytes { src in
                    dst.copyMemory(from: UnsafeRawBufferPointer(rebasing: src[off..<(off + n * 4)]))
                }
            }
            off += n * 4
            return out
        }
        func uints(_ n: Int) throws -> [UInt32] {
            guard off + n * 4 <= bytes.count else { throw LoadError.truncated }
            var out = [UInt32](repeating: 0, count: n)
            out.withUnsafeMutableBytes { dst in
                bytes.withUnsafeBytes { src in
                    dst.copyMemory(from: UnsafeRawBufferPointer(rebasing: src[off..<(off + n * 4)]))
                }
            }
            off += n * 4
            return out
        }
        func v3(_ a: [Float]?, _ fallback: SIMD3<Float>) -> SIMD3<Float> {
            guard let a, a.count == 3 else { return fallback }
            return SIMD3<Float>(a[0], a[1], a[2])
        }
        var parts: [Part] = []
        for p in h.parts {
            let pf = try floats(p.vertexCount * 3)
            let nf = try floats(p.vertexCount * 3)
            let tf = try floats(p.vertexCount * 2)   // uv (gloves use them; the guns' are zero)
            let idx = try uints(p.indexCount)
            var pos = [SIMD3<Float>](), nrm = [SIMD3<Float>]()
            pos.reserveCapacity(p.vertexCount); nrm.reserveCapacity(p.vertexCount)
            for i in 0..<p.vertexCount {
                pos.append(SIMD3<Float>(pf[i * 3], pf[i * 3 + 1], pf[i * 3 + 2]))
                nrm.append(SIMD3<Float>(nf[i * 3], nf[i * 3 + 1], nf[i * 3 + 2]))
            }
            var uv = [SIMD2<Float>]()
            uv.reserveCapacity(p.vertexCount)
            for i in 0..<p.vertexCount { uv.append(SIMD2<Float>(tf[i * 2], tf[i * 2 + 1])) }
            parts.append(Part(name: p.name, material: p.material, positions: pos, normals: nrm, uvs: uv, indices: idx, pivot: v3(p.pivot, .zero)))
        }
        guard off == bytes.count else { throw LoadError.truncated }
        return assemble(h, parts)
    }

    private static func assemble(_ h: Header, _ parts: [Part]) -> LMesh {
        func v3(_ a: [Float]?, _ fallback: SIMD3<Float>) -> SIMD3<Float> {
            guard let a, a.count == 3 else { return fallback }
            return SIMD3<Float>(a[0], a[1], a[2])
        }
        let mn = v3(h.bboxMin, .zero), mx = v3(h.bboxMax, .zero)
        var out = LMesh(id: h.id, kind: h.kind, bboxMin: mn, bboxMax: mx, muzzle: v3(h.muzzle, SIMD3<Float>(0, 0, mn.z)),
                        grip: v3(h.grip, .zero), parts: parts)
        if let g = h.gripL, g.count == 3 { out.gripL = SIMD3<Float>(g[0], g[1], g[2]) }
        if let g = h.cell, g.count == 3 { out.cell = SIMD3<Float>(g[0], g[1], g[2]) }
        if let g = h.core, g.count == 3 { out.core = SIMD3<Float>(g[0], g[1], g[2]) }
        return out
    }

    /// Build 47 (app size): "LMSQ" = the same model packed. Positions and UVs are 16-bit steps inside each part's
    /// range (~0.01 mm on a suit), normals octahedral 2 x 16-bit (~0.03 degrees), indices 16-bit when they fit; every
    /// stream is stored planar and delta-coded, then raw-deflated. Made by b47/pack47.py from the LMSH files.
    static func parsePacked(_ data: Data) throws -> LMesh {
        let bytes = [UInt8](data)
        func u32(_ at: Int) -> Int {
            Int(UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at + 2]) << 16 | UInt32(bytes[at + 3]) << 24)
        }
        let jsonLen = u32(8), rawLen = u32(12)
        guard bytes.count >= 16 + jsonLen else { throw LoadError.truncated }
        guard let h = try? JSONDecoder().decode(Header.self, from: Data(bytes[16..<(16 + jsonLen)])), let q = h.q, q.count == h.parts.count
        else { throw LoadError.badHeader }
        let packed = Data(bytes[(16 + jsonLen)...])
        guard let raw = try? (packed as NSData).decompressed(using: .zlib) as Data, raw.count == rawLen else { throw LoadError.badPack }
        let rb = [UInt8](raw)
        var off = 0
        func stream16(_ n: Int) throws -> [UInt16] {
            guard off + n * 2 <= rb.count else { throw LoadError.truncated }
            var out = [UInt16](repeating: 0, count: n)
            var acc: UInt16 = 0
            for i in 0..<n {
                let d = UInt16(rb[off + i * 2]) | UInt16(rb[off + i * 2 + 1]) << 8
                acc = acc &+ d
                out[i] = acc
            }
            off += n * 2
            return out
        }
        func stream32(_ n: Int) throws -> [UInt32] {
            guard off + n * 4 <= rb.count else { throw LoadError.truncated }
            var out = [UInt32](repeating: 0, count: n)
            var acc: UInt32 = 0
            for i in 0..<n {
                let o = off + i * 4
                let d = UInt32(rb[o]) | UInt32(rb[o + 1]) << 8 | UInt32(rb[o + 2]) << 16 | UInt32(rb[o + 3]) << 24
                acc = acc &+ d
                out[i] = acc
            }
            off += n * 4
            return out
        }
        var parts: [Part] = []
        for (p, r) in zip(h.parts, q) {
            guard r.pmin.count == 3, r.pmax.count == 3, r.umin.count == 2, r.umax.count == 2 else { throw LoadError.badHeader }
            let n = p.vertexCount
            let px = try stream16(n), py = try stream16(n), pz = try stream16(n)
            let nx = try stream16(n), ny = try stream16(n)
            let uu = try stream16(n), vv = try stream16(n)
            let idx: [UInt32] = r.wide ? try stream32(p.indexCount) : try stream16(p.indexCount).map { UInt32($0) }
            let pmin = SIMD3<Float>(r.pmin[0], r.pmin[1], r.pmin[2])
            let pext = (SIMD3<Float>(r.pmax[0], r.pmax[1], r.pmax[2]) - pmin) / 65_535
            let umin = SIMD2<Float>(r.umin[0], r.umin[1])
            let uext = (SIMD2<Float>(r.umax[0], r.umax[1]) - umin) / 65_535
            var pos = [SIMD3<Float>](), nrm = [SIMD3<Float>](), uv = [SIMD2<Float>]()
            pos.reserveCapacity(n); nrm.reserveCapacity(n); uv.reserveCapacity(n)
            for i in 0..<n {
                pos.append(pmin + SIMD3<Float>(Float(px[i]), Float(py[i]), Float(pz[i])) * pext)
                nrm.append(octDecode(Int16(bitPattern: nx[i]), Int16(bitPattern: ny[i])))
                uv.append(umin + SIMD2<Float>(Float(uu[i]), Float(vv[i])) * uext)
            }
            guard idx.allSatisfy({ Int($0) < max(1, n) }) else { throw LoadError.badPack }
            parts.append(Part(name: p.name, material: p.material, positions: pos, normals: nrm, uvs: uv, indices: idx,
                              pivot: p.pivot.flatMap { $0.count == 3 ? SIMD3<Float>($0[0], $0[1], $0[2]) : nil } ?? .zero))
        }
        guard off == rb.count else { throw LoadError.truncated }
        return assemble(h, parts)
    }

    /// Octahedral unit vector from two signed 16-bit values.
    static func octDecode(_ a: Int16, _ b: Int16) -> SIMD3<Float> {
        var x = max(-1, Float(a) / 32_767), y = max(-1, Float(b) / 32_767)
        let z = 1 - abs(x) - abs(y)
        let t = max(-z, 0)
        x += x >= 0 ? -t : t
        y += y >= 0 ? -t : t
        let v = SIMD3<Float>(x, y, z)
        let l = (v * v).sum().squareRoot()
        return l > 1e-8 ? v / l : SIMD3<Float>(0, 0, 1)
    }
}

/// Builds RealityKit entities from the models, with materials from the role + skin. Meshes are cached.
enum Models {
    private static var meshes: [String: (LMesh, [MeshResource])] = [:]

    static func mesh(_ name: String) -> (LMesh, [MeshResource])? {
        if let c = meshes[name] { return c }
        guard let m = try? LMesh.load(name) else { return nil }
        var res: [MeshResource] = []
        for p in m.parts {
            var d = MeshDescriptor(name: p.name)
            d.positions = MeshBuffers.Positions(p.positions)
            d.normals = MeshBuffers.Normals(p.normals)
            if m.kind == "hands", p.uvs.count == p.positions.count { d.textureCoordinates = MeshBuffers.TextureCoordinates(p.uvs) }
            d.primitives = .triangles(p.indices)
            guard let r = try? MeshResource.generate(from: [d]) else { return nil }
            res.append(r)
        }
        meshes[name] = (m, res)
        return (m, res)
    }

    static func purge() { meshes.removeAll() }

    private static func ui(_ v: SIMD3<Float>, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat(v.x), green: CGFloat(v.y), blue: CGFloat(v.z), alpha: a)
    }
    private static func ui(_ a: [Float]) -> UIColor {
        UIColor(red: CGFloat(a.count > 0 ? a[0] : 1), green: CGFloat(a.count > 1 ? a[1] : 1), blue: CGFloat(a.count > 2 ? a[2] : 1), alpha: 1)
    }

    /// Build 38 weapon materials: the model's own PBR palette ("factory"), or the skin's colours on the paint, frame and
    /// glow parts. Drones use their header colours. Emissive parts glow; glass is see-through; lenses get a clear coat.
    static func material(role: String, header: LMesh.Material, skin: Skin?) -> RealityKit.Material {
        var m = PhysicallyBasedMaterial()
        var color = ui(header.color)
        var metal = header.metallic
        var rough = header.roughness
        var emissive: UIColor? = header.emissive.map { ui($0) }
        if let s = skin, s.id != "factory" {
            switch role {
            case "paint", "body": color = ui(s.body); metal = s.bodyMetal; rough = s.bodyRough
            case "gunmetal", "frame": color = ui(s.frame)
            case "glow", "accent", "arc": color = ui(s.accent); emissive = ui(s.accent)
            default: break
            }
        }
        m.baseColor = .init(tint: color)
        m.metallic = .init(floatLiteral: metal)
        m.roughness = .init(floatLiteral: rough)
        if let e = emissive {
            m.emissiveColor = .init(color: e)
            switch role {
            case "core": m.emissiveIntensity = 3.0
            case "lens": m.emissiveIntensity = 0.6
            case "glass": m.emissiveIntensity = 0.5
            case "eye", "eyeR": m.emissiveIntensity = 3.2
            default: m.emissiveIntensity = 2.2
            }
        }
        switch role {
        case "glass": m.blending = .transparent(opacity: .init(floatLiteral: 0.4))
        case "lens", "paint", "body": m.clearcoat = .init(floatLiteral: 0.7)
        default: break
        }
        return m
    }

    /// The model as an entity tree. Parts with a pivot sit under their own entity named after the piece ("rotor0").
    static func entity(_ name: String, skin: Skin? = nil) -> (Entity, LMesh)? {
        guard let built = mesh(name) else { return nil }
        let m = built.0, res = built.1
        let root = Entity()
        root.name = name
        var mats: [String: RealityKit.Material] = [:]
        for (i, p) in m.parts.enumerated() {
            let mat = mats[p.role] ?? material(role: p.role, header: p.material, skin: skin)
            mats[p.role] = mat
            let me = ModelEntity(mesh: res[i], materials: [mat])
            if let piece = p.piece {
                let holder = root.findEntity(named: piece) ?? {
                    let e = Entity(); e.name = piece; e.position = p.pivot; root.addChild(e); return e
                }()
                holder.addChild(me)
            } else {
                root.addChild(me)
            }
        }
        return (root, m)
    }
}
