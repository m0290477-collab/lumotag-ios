import ImageIO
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
        var normalMap: String?
        var roughMap: String?
        var metalMap: String?
        var aoMap: String?
    }
    struct Part {
        var name: String
        var material: Material
        var positions: [SIMD3<Float>]
        var normals: [SIMD3<Float>]
        var uvs: [SIMD2<Float>]
        var indices: [UInt32]
        /// Where the part turns / slides from (model space). Vertices are stored relative to it.
        var pivot: SIMD3<Float> = .zero
        /// "body", "slide", "magazine", "bolt", "pump", "cylinder", ... (text before "|").
        var role: String { String(name.split(separator: "|").first ?? "body") }
        /// The visible rounds riding in a magazine / cylinder / tube.
        var isAmmo: Bool { name.hasSuffix("|ammo") }
    }
    private struct PartHeader: Decodable { var name: String; var material: Material; var vertexCount: Int; var indexCount: Int; var pivot: [Float]? }
    private struct Header: Decodable {
        var kind: String
        var id: String
        var bboxMin: [Float]
        var bboxMax: [Float]
        var muzzle: [Float]?
        var sight: [Float]?
        var eject: [Float]?
        var grip: [Float]?
        var arch: String?
        var parts: [PartHeader]
    }

    let id: String
    let kind: String
    let bboxMin: SIMD3<Float>
    let bboxMax: SIMD3<Float>
    let muzzle: SIMD3<Float>
    /// Top of the sights (iron sight / optic) — used to line the gun up when aiming down sights.
    var sight: SIMD3<Float>? = nil
    /// Ejection port (casings fly out of here).
    var eject: SIMD3<Float>? = nil
    var grip: SIMD3<Float>? = nil
    /// Reload style: pistol, mag, pump, bolt, revolver, cylinder.
    var arch: String = "mag"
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
            var part = Part(name: p.name, material: p.material, positions: pos, normals: nrm, uvs: uv, indices: idx)
            if let pv = p.pivot, pv.count == 3 { part.pivot = SIMD3<Float>(pv[0], pv[1], pv[2]) }
            parts.append(part)
        }
        guard off == data.count else { throw LoadError.truncated }
        let mn = SIMD3<Float>(h.bboxMin[0], h.bboxMin[1], h.bboxMin[2])
        let mx = SIMD3<Float>(h.bboxMax[0], h.bboxMax[1], h.bboxMax[2])
        let mz = h.muzzle.map { SIMD3<Float>($0[0], $0[1], $0[2]) } ?? SIMD3<Float>(0, 0, mn.z)
        func v3(_ a: [Float]?) -> SIMD3<Float>? { guard let a, a.count == 3 else { return nil }; return SIMD3<Float>(a[0], a[1], a[2]) }
        return LMesh(id: h.id, kind: h.kind, bboxMin: mn, bboxMax: mx, muzzle: mz, sight: v3(h.sight), eject: v3(h.eject), grip: v3(h.grip),
                     arch: h.arch ?? "mag", parts: parts)
    }
}

/// Builds and caches RealityKit meshes/materials from baked models.
enum ModelLibrary {
    private static var meshCache: [String: (LMesh, [MeshResource])] = [:]
    private static var texCache: [String: TextureResource] = [:]

    static let weaponIDs = ["w_ar", "w_p9", "w_smg", "w_shotgun", "w_magnum", "w_ak", "w_sniper", "w_launcher"]
    /// Round-4 drones and boss (CC0 models by tevy.dev): quad-rotor recon drone, spherical sentry, bipedal combat mech.
    static let droneIDs = ["d_quad", "d_orb", "d_mech"]
    /// Gloved first-person arms posed for each weapon (CC0 rig, see Credits).
    static var handIDs: [String] { weaponIDs.map { "hands_" + $0 } }

    /// Strong iPhones load 2048 colour/normal maps for the equipped weapon only ("ar", "p9", ...); nil = 1024 everywhere.
    static var hiResWeapon: String?

    /// Texture name to load: the `_2k` variant when the equipped weapon gets the high tier and the file exists.
    static func tiered(_ name: String) -> String {
        guard let w = hiResWeapon, name.hasPrefix("wt_\(w)_"), name.hasSuffix("_albedo") || name.hasSuffix("_normal") else { return name }
        let hi = name + "_2k"
        return Bundle.main.url(forResource: hi, withExtension: "jpg") != nil ? hi : name
    }

    static func mesh(_ name: String) -> (LMesh, [MeshResource])? {
        if let c = meshCache[name] { return c }
        guard let m = try? LMesh.load(name) else { return nil }
        return build(name, m)
    }

    @discardableResult
    private static func build(_ name: String, _ m: LMesh) -> (LMesh, [MeshResource])? {
        if let c = meshCache[name] { return c }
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
        guard let u = Bundle.main.url(forResource: name, withExtension: "png") ?? Bundle.main.url(forResource: name, withExtension: "jpg"),
              let t = try? TextureResource.load(contentsOf: u, withName: name, options: TextureResource.CreateOptions(semantic: .color, mipmapsMode: .allocateAndGenerateAll)) else { return nil }
        texCache[name] = t
        return t
    }

    /// PBR map with the right colour handling (normal maps and roughness/metal/AO are not sRGB colour).
    static func map(_ name: String, semantic: TextureResource.Semantic) -> TextureResource? {
        let key = name + "#map"
        if let t = texCache[key] { return t }
        guard let u = Bundle.main.url(forResource: name, withExtension: "png") ?? Bundle.main.url(forResource: name, withExtension: "jpg") else { return nil }
        let opts = TextureResource.CreateOptions(semantic: semantic, mipmapsMode: .allocateAndGenerateAll)
        let t: TextureResource?
        if WeaponTextureBudget25.isLowRes(name, lowRes: lowResWeapons), let img = scaledImage(u, maxPixel: WeaponTextureBudget25.lowResPixels) {
            t = try? TextureResource.generate(from: img, options: opts)
        } else {
            t = try? TextureResource.load(contentsOf: u, withName: name, options: opts)
        }
        guard let t else { return nil }
        texCache[key] = t
        return t
    }

    /// Build 25 (audit I6): weapons you may get mid-match but are not holding (Weapon ladder steps, floor pickups)
    /// load their maps at 512 px instead of 1024, which is about a quarter of the memory. Set before loading.
    static var lowResWeapons: Set<String> = []

    /// A down-scaled copy of an image file (ImageIO thumbnail, never larger than the file).
    private static func scaledImage(_ url: URL, maxPixel: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                  kCGImageSourceThumbnailMaxPixelSize: maxPixel,
                                  kCGImageSourceCreateThumbnailWithTransform: false,
                                  kCGImageSourceShouldCacheImmediately: true]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, o as CFDictionary)
    }

    /// Build 25: leaving a match frees every cached weapon map that is not one of the two equipped weapons, and the
    /// low-res list is cleared.
    static func leaveMatch(keepingModels models: [String]) {
        let keep = Set(models.map { m in "wt_" + (m.hasPrefix("w_") ? String(m.dropFirst(2)) : m) + "_" })
        trimTextures(keeping: keep)
        lowResWeapons = []
    }

    /// Drop cached GPU textures that are not in use (called when leaving a match).
    static func trimTextures(keeping: Set<String> = []) {
        texCache = texCache.filter { k, _ in !k.hasPrefix("wt_") || keeping.contains(where: { k.hasPrefix($0) }) }
    }

    static func material(_ m: LMesh.Material, skin: WeaponSkin? = nil, shader: Bool = true) -> RealityKit.Material {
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
        if let tn = m.texture, let t = ModelLibrary.map(tiered(tn), semantic: .color) { tex = MaterialParameters.Texture(t) }
        let textured = tex != nil && m.normalMap != nil
        if textured, let s = skin, let tint = s.tint, !isGlass {
            // photo-real weapon: keep every map, wash the paint toward the finish colour
            let k: Float = s.metallic > 0.8 ? 0.85 : 0.6
            r = 1 - k + k * Float((tint >> 16) & 0xFF) / 255 * 1.25
            g = 1 - k + k * Float((tint >> 8) & 0xFF) / 255 * 1.25
            b = 1 - k + k * Float(tint & 0xFF) / 255 * 1.25
            metal = 1; rough = s.roughness < 0.25 ? 0.7 : 1
        } else if textured {
            // the maps carry the values; without a map the material's own value is used (gloves, drones)
            r = 1; g = 1; b = 1
            metal = m.metalMap != nil ? 1 : m.metallic
            rough = m.roughMap != nil ? 1 : m.roughness
        }
        pbr.baseColor = PhysicallyBasedMaterial.BaseColor(tint: UIColor(red: CGFloat(min(1, r)), green: CGFloat(min(1, g)), blue: CGFloat(min(1, b)), alpha: 1),
                                                          texture: tex)
        if textured, let mn = m.metalMap, let t = ModelLibrary.map(mn, semantic: .raw) {
            pbr.metallic = PhysicallyBasedMaterial.Metallic(scale: metal, texture: MaterialParameters.Texture(t))
        } else {
            pbr.metallic = .init(floatLiteral: metal)
        }
        if textured, let rn = m.roughMap, let t = ModelLibrary.map(rn, semantic: .raw) {
            pbr.roughness = PhysicallyBasedMaterial.Roughness(scale: rough, texture: MaterialParameters.Texture(t))
        } else {
            pbr.roughness = .init(floatLiteral: rough)
        }
        if let nn = m.normalMap, let t = ModelLibrary.map(tiered(nn), semantic: .normal) {
            pbr.normal = PhysicallyBasedMaterial.Normal(texture: MaterialParameters.Texture(t))
        }
        if let an = m.aoMap, let t = ModelLibrary.map(an, semantic: .raw) {
            pbr.ambientOcclusion = PhysicallyBasedMaterial.AmbientOcclusion(texture: MaterialParameters.Texture(t))
        }
        if isGlass {
            // build 25: optic glass is a faint clear tint with no reflections. At 0.55 opacity with a metallic
            // finish it mirrored the room's environment map, which read as a small magnified picture inside the
            // red-dot sight, offset from where the shot goes (owner, Sniper duel).
            pbr.baseColor = PhysicallyBasedMaterial.BaseColor(tint: UIColor(white: 0.1, alpha: 1))
            pbr.metallic = .init(floatLiteral: 0)
            pbr.roughness = .init(floatLiteral: 1)
            pbr.specular = .init(floatLiteral: 0)
            pbr.blending = .transparent(opacity: .init(scale: 0.08))
        }
        if let e = m.emissive, e.count == 3 {
            pbr.emissiveColor = .init(color: UIColor(red: CGFloat(e[0]), green: CGFloat(e[1]), blue: CGFloat(e[2]), alpha: 1))
            pbr.emissiveIntensity = 1.5
        } else if let s = skin, let glow = s.glow, (m.name ?? "").lowercased().contains("light") || (m.name ?? "").lowercased().contains("metal") {
            pbr.emissiveColor = .init(color: UIColor(hex: glow))
            pbr.emissiveIntensity = 0.6
        }
        pbr.faceCulling = .none
        // build 9: patterned skins on photo-real weapon parts (not glass)
        // build 11: in a match the simple PBR finish (tint) is used; the shader pattern is for the menus only
        if shader, textured, !isGlass, let s = skin, let custom = SkinMaterial.make(s, from: pbr) { return custom }
        return pbr
    }

    /// A model as an entity tree: one child entity per moving part ("slide", "magazine", "pump", ...) placed at the
    /// part's pivot, holding that part's meshes. Visible rounds sit in an "ammo" child of their magazine/cylinder.
    static func entity(_ name: String, skin: WeaponSkin? = nil, shader: Bool = true) -> (Entity, LMesh)? {
        // build 27: a gear key with no model file of its own (w_tempest, w_blade ...) borrows its base model's size data
        guard let built = mesh(name) ?? GearCatalog.design(name)?.base.flatMap({ mesh($0) }) else { return nil }
        // build 25: weapons are always shown as the original sci-fi gear (never the realistic models), in every
        // menu, pedestal, hologram and preview; the model file only supplies its size / muzzle / grip
        if name.hasPrefix("w_"), let g = ArenaGearFactory.build(model: name, skin: skin) {
            if let d = GearCatalog.design(name), d.muzzle != nil {
                // build 26 arsenal v3 is in its own metre frame: fit it into the old model's box (same length and
                // centre) so every pedestal, hologram and preview that sizes by the old box keeps working
                let m = built.0
                let (gmin, gmax) = Viewmodel26.bounds(d)
                let k = max(0.05, m.bboxMax.z - m.bboxMin.z) / max(0.01, gmax.z - gmin.z)
                g.0.scale = SIMD3<Float>(repeating: k)
                g.0.position = (m.bboxMin + m.bboxMax) / 2 - (gmin + gmax) / 2 * k
                let wrap = Entity()
                wrap.name = name
                wrap.addChild(g.0)
                return (wrap, m)
            }
            g.0.name = name
            return (g.0, built.0)
        }
        let m = built.0, res = built.1
        SkinMaterial.invLength = 1 / max(0.05, max(m.bboxMax.z - m.bboxMin.z, max(m.bboxMax.x - m.bboxMin.x, m.bboxMax.y - m.bboxMin.y)))
        let root = Entity()
        root.name = name
        var groups: [String: Entity] = [:]
        // build 14: drones and bosses share one set of materials per model (built on the first spawn, usually the
        // loading screen), so a new wave never builds fresh PBR materials mid-fight. Weapons keep their own (skins,
        // texture tiers).
        // build 32: so do the gloved arms (one material set per weapon, built once per match)
        let shareMats = skin == nil && (name.hasPrefix("d_") || name.hasPrefix("hg_"))
        var mats: [RealityKit.Material]
        if shareMats, let cached = sharedMats[name], cached.count == m.parts.count {
            mats = cached
        } else {
            mats = m.parts.map { material($0.material, skin: skin, shader: shader) }
            if shareMats { sharedMats[name] = mats }
        }
        for (i, p) in m.parts.enumerated() {
            let role = p.role
            let holder: Entity
            if let g = groups[role] {
                holder = g
            } else {
                let g = Entity()
                g.name = role
                g.position = p.pivot
                root.addChild(g)
                groups[role] = g
                holder = g
            }
            let e = ModelEntity(mesh: res[i], materials: [mats[i]])
            e.name = p.isAmmo ? "ammo" : p.name
            holder.addChild(e)
        }
        return (root, m)
    }

    /// Shared drone / boss materials by model name (see `entity`).
    private static var sharedMats: [String: [RealityKit.Material]] = [:]

    /// Builds every mesh once (call when a match screen opens so the first shot never hitches).
    static func preload(_ names: [String]) { for n in names { _ = mesh(n) } }

    static let fxTextures = ["fx_flash", "fx_glow", "fx_fire", "fx_smoke", "fx_ring", "fx_floor", "fx_mflame0",
                                  "dec_scorch", "boss_wing"]   // build 34: portal textures removed with the gate

    /// Picks the texture tier for this match: the primary weapon gets 2048 maps on A17 Pro / A18 / A19 iPhones.
    static func chooseTier(primaryModel: String) {
        let key = primaryModel.hasPrefix("w_") ? String(primaryModel.dropFirst(2)) : primaryModel
        let want: String? = DeviceTier.high && GameConfig.caps.hiRes ? key : nil
        if want != hiResWeapon {
            // drop cached weapon maps so the tier switch takes effect (they reload on the loading screen)
            texCache = texCache.filter { k, _ in !k.hasPrefix("wt_") }
            hiResWeapon = want
        }
    }

    /// Loading screen: parses the model files on a background thread, then builds meshes, textures (with mipmaps)
    /// and the held weapons' materials on the main thread in small steps, so nothing is loaded during play.
    static func gearFor(model: String, gear: String?) -> String { (gear?.isEmpty == false ? gear : nil) ?? model }
    static func preloadAsync(_ names: [String], weapons: [(model: String, skin: WeaponSkin?, gear: String?)], done: @escaping () -> Void) {
        // build 30: the old round-4 arms are only loaded for a weapon that has no v3 design (none today).
        // Build 32: every v3 gear has its own gloved arms (hg_<gear>, ~0.25 MB, shared glove maps + a 256 px AO map),
        // parsed off the main thread with the match and warmed on the loading screen, never mid-match.
        let oldHands: [String] = weapons.filter { GearCatalog.design(gearFor(model: $0.model, gear: $0.gear))?.muzzle == nil }
            .map { "hands_" + $0.model }.filter { LMesh.url($0) != nil }
        let gearKeys: Set<String> = Set(weapons.map { gearFor(model: $0.model, gear: $0.gear) })
        let arms32: [String] = gearKeys.map { Hands32.model($0) }.filter { LMesh.url($0) != nil }.sorted()
        let hands: [String] = oldHands + arms32
        let need = Array(Set(names + weapons.map { $0.model } + hands)).filter { meshCache[$0] == nil }
        DispatchQueue.global(qos: .userInitiated).async {
            var parsed: [(String, LMesh)] = []
            for n in need { if let m = try? LMesh.load(n) { parsed.append((n, m)) } }
            var steps: [() -> Void] = parsed.map { item in { _ = build(item.0, item.1) } }
            steps.append { FX.warm() }
            steps.append { for t in fxTextures { _ = texture(t) } }
            // build 29: warm each weapon's OWN gear design (build 28 warmed the shared base model, e.g. w_ar for the bow)
            for w in weapons { steps.append { _ = entity(gearFor(model: w.model, gear: w.gear), skin: w.skin, shader: false) } }   // build 11: match look
            for h in hands { steps.append { _ = entity(h) } }
            steps.append { Perf30.handsLoaded(count: hands.count) }
            for d in droneIDs where names.contains(d) { steps.append { _ = entity(d) } }
            let all = steps
            DispatchQueue.main.async { run(all[...], done) }
        }
    }

    private static func run(_ steps: ArraySlice<() -> Void>, _ done: @escaping () -> Void) {
        guard let first = steps.first else { done(); return }
        first()
        DispatchQueue.main.async { run(steps.dropFirst(), done) }
    }
}


/// Device class for texture quality. High = A17 Pro and newer iPhones (iPhone 15 Pro / Pro Max, all iPhone 16 and
/// 17 models including 16e and 17 Pro Max) with at least ~7 GB of memory; everything else keeps 1024 maps.
enum DeviceTier {
    static let identifier: String = {
        var s = utsname()
        uname(&s)
        return withUnsafeBytes(of: &s.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }()

    static func isHigh(identifier id: String, memory: UInt64) -> Bool {
        guard id.hasPrefix("iPhone") else { return false }
        let digits = id.dropFirst("iPhone".count).split(separator: ",").first.map(String.init) ?? ""
        guard let major = Int(digits) else { return false }
        return major >= 16 && memory >= 7_000_000_000
    }

    static func allowsHiRes(_ t: ProcessInfo.ThermalState) -> Bool { t == .nominal }

    static var high: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        // 2048 maps only while the phone is cool; at .fair or warmer the next weapon load uses 1024 again
        guard allowsHiRes(ProcessInfo.processInfo.thermalState) else { return false }
        return isHigh(identifier: identifier, memory: ProcessInfo.processInfo.physicalMemory)
        #endif
    }
}
