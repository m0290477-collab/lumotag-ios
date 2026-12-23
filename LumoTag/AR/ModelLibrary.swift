import Foundation
import RealityKit
import UIKit

/// Baked 3D models (`Resources/Models/*.lmsh`). The files are made offline from CC0 source models
/// (see Credits): triangle parts with PBR material values and an optional texture, plus weapon metadata
/// such as the muzzle point. Parsing is pure Swift (unit-tested); RealityKit only builds the meshes.
struct LMesh {
    struct Material: Decodable, Equatable {
        var name: String?
        var color: [Float]
        var metallic: Float
        var roughness: Float
        var emissive: [Float]?
        var texture: String?
    }
    struct Part {
        var name: String
        var material: Material
        var positions: [SIMD3<Float>]
        var normals: [SIMD3<Float>]
        var uvs: [SIMD2<Float>]
        var indices: [UInt32]
    }
    private struct PartHeader: Decodable { var name: String; var material: Material; var vertexCount: Int; var indexCount: Int }
    private struct Header: Decodable {
        var kind: String
        var id: String
        var bboxMin: [Float]
        var bboxMax: [Float]
        var muzzle: [Float]?
        var parts: [PartHeader]
    }

    let id: String
    let kind: String
    let bboxMin: SIMD3<Float>
    let bboxMax: SIMD3<Float>
    let muzzle: SIMD3<Float>
    let parts: [Part]
    var triangleCount: Int { parts.reduce(0) { $0 + $1.indices.count / 3 } }

    enum LoadError: Error { case missing(String), badMagic, truncated, badHeader }

    static func url(_ name: String) -> URL? { Bundle.main.url(forResource: name, withExtension: "lmsh") }

    static func load(_ name: String) throws -> LMesh {
        guard let u = url(name) else { throw LoadError.missing(name) }
        return try parse(Data(contentsOf: u))
    }

    static func parse(_ data: Data) throws -> LMesh {
        guard data.count >= 12, data.prefix(4) == Data("LMSH".utf8) else { throw LoadError.badMagic }
        func u32(_ at: Int) -> Int {
            var v: UInt32 = 0
            _ = withUnsafeMutableBytes(of: &v) { data.copyBytes(to: $0, from: (data.startIndex + at)..<(data.startIndex + at + 4)) }
            return Int(UInt32(littleEndian: v))
        }
        let jsonLen = u32(8)
        guard data.count >= 12 + jsonLen else { throw LoadError.truncated }
        let hdrData = data.subdata(in: (data.startIndex + 12)..<(data.startIndex + 12 + jsonLen))
        guard let h = try? JSONDecoder().decode(Header.self, from: hdrData) else { throw LoadError.badHeader }
        var off = 12 + jsonLen
        func floats(_ n: Int) throws -> [Float] {
            let bytes = n * 4
            guard off + bytes <= data.count else { throw LoadError.truncated }
            let start = data.startIndex + off
            let out = [Float](unsafeUninitializedCapacity: n) { buf, count in
                _ = data.copyBytes(to: buf, from: start..<(start + bytes))
                count = n
            }
            off += bytes
            return out
        }
        func uints(_ n: Int) throws -> [UInt32] {
            let bytes = n * 4
            guard off + bytes <= data.count else { throw LoadError.truncated }
            let start = data.startIndex + off
            let out = [UInt32](unsafeUninitializedCapacity: n) { buf, count in
                _ = data.copyBytes(to: buf, from: start..<(start + bytes))
                count = n
            }
            off += bytes
            return out
        }
        var parts: [Part] = []
        for p in h.parts {
            let pf = try floats(p.vertexCount * 3)
            let nf = try floats(p.vertexCount * 3)
            let tf = try floats(p.vertexCount * 2)
            let idx = try uints(p.indexCount)
            var pos = [SIMD3<Float>](); pos.reserveCapacity(p.vertexCount)
            var nrm = [SIMD3<Float>](); nrm.reserveCapacity(p.vertexCount)
            var uv = [SIMD2<Float>](); uv.reserveCapacity(p.vertexCount)
            for i in 0..<p.vertexCount {
                pos.append(SIMD3<Float>(pf[i * 3], pf[i * 3 + 1], pf[i * 3 + 2]))
                nrm.append(SIMD3<Float>(nf[i * 3], nf[i * 3 + 1], nf[i * 3 + 2]))
                uv.append(SIMD2<Float>(tf[i * 2], tf[i * 2 + 1]))
            }
            parts.append(Part(name: p.name, material: p.material, positions: pos, normals: nrm, uvs: uv, indices: idx))
        }
        guard off == data.count else { throw LoadError.truncated }
        let mn = SIMD3<Float>(h.bboxMin[0], h.bboxMin[1], h.bboxMin[2])
        let mx = SIMD3<Float>(h.bboxMax[0], h.bboxMax[1], h.bboxMax[2])
        let mz = h.muzzle.map { SIMD3<Float>($0[0], $0[1], $0[2]) } ?? SIMD3<Float>(0, 0, mn.z)
        return LMesh(id: h.id, kind: h.kind, bboxMin: mn, bboxMax: mx, muzzle: mz, parts: parts)
    }
}

/// Builds and caches RealityKit meshes/materials from baked models.
enum ModelLibrary {
    private static var meshCache: [String: (LMesh, [MeshResource])] = [:]
    private static var texCache: [String: TextureResource] = [:]

    static let weaponIDs = ["w_ar", "w_p9", "w_smg", "w_shotgun", "w_magnum", "w_ak", "w_sniper", "w_launcher"]
    static let shipIDs = ["ship_bob", "ship_challenger", "ship_dispatcher", "ship_executioner", "ship_imperial", "ship_insurgent",
                          "ship_omen", "ship_pancake", "ship_spitfire", "ship_striker", "ship_zenith"]

    static func mesh(_ name: String) -> (LMesh, [MeshResource])? {
        if let c = meshCache[name] { return c }
        guard let m = try? LMesh.load(name) else { return nil }
        var res: [MeshResource] = []
        for p in m.parts {
            var d = MeshDescriptor(name: p.name)
            d.positions = MeshBuffers.Positions(p.positions)
            d.normals = MeshBuffers.Normals(p.normals)
            d.textureCoordinates = MeshBuffers.TextureCoordinates(p.uvs)
            d.primitives = .triangles(p.indices)
            guard let r = try? MeshResource.generate(from: [d]) else { return nil }
            res.append(r)
        }
        meshCache[name] = (m, res)
        return (m, res)
    }

    static func texture(_ name: String) -> TextureResource? {
        if let t = texCache[name] { return t }
        guard let u = Bundle.main.url(forResource: name, withExtension: "png"),
              let t = try? TextureResource.load(contentsOf: u) else { return nil }
        texCache[name] = t
        return t
    }

    static func material(_ m: LMesh.Material, skin: WeaponSkin? = nil) -> RealityKit.Material {
        var pbr = PhysicallyBasedMaterial()
        var r = m.color.count > 0 ? m.color[0] : 0.3, g = m.color.count > 1 ? m.color[1] : 0.3, b = m.color.count > 2 ? m.color[2] : 0.3
        var metal = m.metallic, rough = m.roughness
        let isGlass = (m.name ?? "").lowercased().contains("glass")
        if let s = skin, let tint = s.tint, !isGlass {
            // keep the model's light/dark panel structure, recolor it with the skin
            let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
            let k = min(1.4, 0.45 + lum * 2.2)
            r = Float((tint >> 16) & 0xFF) / 255 * k
            g = Float((tint >> 8) & 0xFF) / 255 * k
            b = Float(tint & 0xFF) / 255 * k
            metal = s.metallic; rough = s.roughness
        }
        var tex: MaterialParameters.Texture? = nil
        if let tn = m.texture, let t = ModelLibrary.texture(tn) { tex = MaterialParameters.Texture(t) }
        pbr.baseColor = PhysicallyBasedMaterial.BaseColor(tint: UIColor(red: CGFloat(min(1, r)), green: CGFloat(min(1, g)), blue: CGFloat(min(1, b)), alpha: 1),
                                                          texture: tex)
        pbr.metallic = .init(floatLiteral: metal)
        pbr.roughness = .init(floatLiteral: rough)
        if let e = m.emissive, e.count == 3 {
            pbr.emissiveColor = .init(color: UIColor(red: CGFloat(e[0]), green: CGFloat(e[1]), blue: CGFloat(e[2]), alpha: 1))
            pbr.emissiveIntensity = 1.5
        } else if let s = skin, let glow = s.glow, (m.name ?? "").lowercased().contains("light") || (m.name ?? "").lowercased().contains("metal") {
            pbr.emissiveColor = .init(color: UIColor(hex: glow))
            pbr.emissiveIntensity = 0.6
        }
        pbr.faceCulling = .none
        return pbr
    }

    /// A model as an entity tree (one ModelEntity per part). Returns nil if the file is missing.
    static func entity(_ name: String, skin: WeaponSkin? = nil) -> (Entity, LMesh)? {
        guard let built = mesh(name) else { return nil }
        let m = built.0, res = built.1
        let root = Entity()
        root.name = name
        for (i, p) in m.parts.enumerated() {
            let e = ModelEntity(mesh: res[i], materials: [material(p.material, skin: skin)])
            e.name = p.name
            root.addChild(e)
        }
        return (root, m)
    }

    /// Builds every mesh once (call when a match screen opens so the first shot never hitches).
    static func preload(_ names: [String]) { for n in names { _ = mesh(n) } }
}
