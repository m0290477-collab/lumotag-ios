import CoreImage
import ImageIO
import Metal
import RealityKit
import UIKit

/// Build 47: PBR suits, skies and craft (was Realism42 + Realism43).

// MARK: - ===== from Realism42.swift =====

// MARK: - Build 42 realism (owner 2027-01-01 00:15-00:42 PST: "really realistic, movie level")
//
// Player suits: full armoured operators made in Blender from the CC0 Blender Studio human base mesh (armour plates
// generated on the body's own surface, panel grooves, bevels, light seams, rigged and posed holding the rifle),
// exported as LMSH with one part per material role. Materials are physically based: each role gets the suit's colour,
// metalness and roughness over shared tileable detail maps (normal, roughness, grain) from CC0 Poly Haven scans.
// Galaxy Play: nebula sky spheres rendered from our own procedural nebula (also the image-based lighting), PBR rock
// asteroids, the Shedu interceptor, the Etemen ziggurat station with turning rings, tunnel segments with a moving
// plasma wall, crystals, engine glow, speed streaks and a bloom + colour grade pass on capable phones.

enum Realism42 {
    struct Palette: Equatable {
        let armor: UInt32, armor2: UInt32, under: UInt32, glow: UInt32, cloth: UInt32, visor: UInt32
        let metal: Float, rough: Float, worn: Bool
    }
    /// Suit id -> palette (matches b42/roster42.json used to build the models and the card portraits).
    static let palettes: [String: Palette] = [
        "suit.default": Palette(armor: 0x4A545C, armor2: 0x2A3036, under: 0x14181C, glow: 0x45E6D6, cloth: 0x14181C, visor: 0x0A0E12, metal: 0.5, rough: 0.4, worn: false),
        "suit.1": Palette(armor: 0x2F4A66, armor2: 0x1E2A38, under: 0x101820, glow: 0x6FD3FF, cloth: 0x101820, visor: 0x0A0E12, metal: 0.3, rough: 0.35, worn: false),
        "suit.2": Palette(armor: 0x8A949C, armor2: 0x3A3E44, under: 0x2A2E33, glow: 0xFFB43C, cloth: 0x2A2E33, visor: 0x0A0E12, metal: 0.8, rough: 0.38, worn: true),
        "suit.3": Palette(armor: 0x3A4A2A, armor2: 0x6A5E48, under: 0x141A10, glow: 0x8CFF9A, cloth: 0x141A10, visor: 0x0A0E12, metal: 0.2, rough: 0.6, worn: true),
        "suit.4": Palette(armor: 0x5A2A6A, armor2: 0x2A1430, under: 0x1A0E20, glow: 0xFF6FCF, cloth: 0x1A0E20, visor: 0x0A0E12, metal: 0.5, rough: 0.25, worn: false),
        "suit.5": Palette(armor: 0x5A1512, armor2: 0x3A3836, under: 0x141210, glow: 0xFF6A1A, cloth: 0x141210, visor: 0x1A0A05, metal: 0.7, rough: 0.42, worn: true),
        "suit.6": Palette(armor: 0x1C1E24, armor2: 0x2A2440, under: 0x0C0C10, glow: 0xA86BFF, cloth: 0x1A1624, visor: 0x0A0E12, metal: 0.4, rough: 0.4, worn: false),
        "suit.7": Palette(armor: 0x0A3A4A, armor2: 0xB8923A, under: 0x061A20, glow: 0x45E6D6, cloth: 0x061A20, visor: 0x0A0E12, metal: 0.85, rough: 0.3, worn: false),
        "suit.8": Palette(armor: 0x1B3A9A, armor2: 0xD4A84A, under: 0x0A1430, glow: 0xFFD45A, cloth: 0x0A1430, visor: 0x0A0E12, metal: 0.8, rough: 0.28, worn: false),
        "suit.9": Palette(armor: 0x1A1D22, armor2: 0x2A2F36, under: 0x0E1014, glow: 0x27E8FF, cloth: 0x0E1014, visor: 0x0A0E12, metal: 0.35, rough: 0.32, worn: false),
        "suit.10": Palette(armor: 0xC8B894, armor2: 0x7A4A2E, under: 0x1A2030, glow: 0x3F9EFF, cloth: 0x1A2030, visor: 0x0A0E12, metal: 0.2, rough: 0.3, worn: false),
        "suit.11": Palette(armor: 0x2A2E33, armor2: 0x4A1418, under: 0x0E0F12, glow: 0xFF2E3B, cloth: 0x0E0F12, visor: 0x0A0E12, metal: 0.75, rough: 0.45, worn: true),
        "suit.12": Palette(armor: 0xC9A040, armor2: 0x1E3C8C, under: 0x101830, glow: 0x4FB8FF, cloth: 0x101830, visor: 0x0A0E12, metal: 1.0, rough: 0.22, worn: false),
        "suit.13": Palette(armor: 0x0A3A4A, armor2: 0x7AB8C0, under: 0x041A20, glow: 0x45E6D6, cloth: 0x041A20, visor: 0x0A0E12, metal: 0.6, rough: 0.3, worn: false),
        "suit.14": Palette(armor: 0x2A0A3A, armor2: 0x3A1A4A, under: 0x10041A, glow: 0xC04BFF, cloth: 0x1A0824, visor: 0x0A0E12, metal: 0.4, rough: 0.35, worn: false),
        "suit.15": Palette(armor: 0xE8D8B0, armor2: 0xC89A4A, under: 0x2A1020, glow: 0xFF4F7A, cloth: 0x2A1020, visor: 0x0A0E12, metal: 0.7, rough: 0.25, worn: false),
        "suit.16": Palette(armor: 0x101418, armor2: 0x1E2A22, under: 0x060808, glow: 0x5BFF6A, cloth: 0x060808, visor: 0x0A0E12, metal: 0.6, rough: 0.3, worn: false),
    ]
    static let suitIDs: [String] = ["suit.default"] + (1...16).map { "suit.\($0)" }

    static func key(_ suitID: String) -> String { suitID.replacingOccurrences(of: ".", with: "_") }
    /// 3D model resource (LMSH) of a suit.
    static func modelName(_ suitID: String) -> String { "suit42_" + key(suitID) }
    /// Cinematic portrait (Cycles render of the same model, transparent background) for cards and 2D screens.
    static func cardName(_ suitID: String) -> String { "suit42c_" + key(suitID) }
    static func palette(_ suitID: String?) -> Palette { palettes[suitID ?? "suit.default"] ?? palettes["suit.default"]! }
    /// Rarity glow pulse for the legendary and mythic suits (owner: choosing should be a hard decision).
    static func pulses(_ suitID: String) -> Bool { ["suit.7", "suit.8", "suit.11", "suit.12", "suit.14", "suit.15", "suit.16"].contains(suitID) }

    static func ui(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    // MARK: textures

    // Build 46 (audit H7): the texture cache has a byte budget (least recently used maps go first), suit roughness /
    // metal maps load at 1024, and on 4 GB phones (iPhone SE 3) every suit map loads at 1024 and skies at 2048.
    private static var texCache: [String: TextureResource] = [:]
    private static var texOrder: [String] = []
    private static var texBytes: [String: Int] = [:]
    static var lowMemory: Bool { ProcessInfo.processInfo.physicalMemory <= 4_600_000_000 }
    static var texBudget: Int { lowMemory ? 120_000_000 : 220_000_000 }
    static var cachedBytes: Int { texBytes.values.reduce(0, +) }
    static var cachedCount: Int { texCache.count }
    /// Estimated GPU bytes of a texture with its mip chain (RGBA8).
    static func bytes(_ t: TextureResource) -> Int { t.width * t.height * 4 * 4 / 3 }
    /// Longest side a map may load at (0 = as shipped).
    static func maxSide(_ name: String, _ semantic: TextureResource.Semantic) -> Int {
        guard name.hasPrefix("suit43_") else { return lowMemory ? 1_024 : 0 }
        if semantic == .raw { return 1_024 }
        return lowMemory || Quality.shared.tier == .saver ? 1_024 : 0
    }

    static func loadTexture(_ u: URL, name: String, semantic: TextureResource.Semantic, maxSide: Int) -> TextureResource? {
        let opts = TextureResource.CreateOptions(semantic: semantic, mipmapsMode: .allocateAndGenerateAll)
        if maxSide > 0, let src = CGImageSourceCreateWithURL(u as CFURL, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
           let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int, max(w, h) > maxSide {
            let thumb: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxSide,
                                          kCGImageSourceCreateThumbnailWithTransform: false, kCGImageSourceShouldCacheImmediately: true]
            if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, thumb as CFDictionary),
               let t = try? TextureResource.generate(from: cg, withName: name, options: opts) { return t }
        }
        return try? TextureResource.load(contentsOf: u, withName: name, options: opts)
    }

    private static func remember(_ k: String, _ t: TextureResource) {
        texCache[k] = t
        texBytes[k] = bytes(t)
        texOrder.removeAll { $0 == k }
        texOrder.append(k)
        trim(to: texBudget, keep: k)
    }

    /// Drops least recently used maps until the cache fits `budget` (materials still using a map keep it alive).
    static func trim(to budget: Int, keep: String? = nil) {
        while cachedBytes > budget, let first = texOrder.first(where: { $0 != keep }) {
            texOrder.removeAll { $0 == first }
            texCache[first] = nil
            texBytes[first] = nil
        }
    }

    static func tex(_ name: String, _ semantic: TextureResource.Semantic) -> MaterialParameters.Texture? {
        let k = name + "#\(semantic)"
        if let t = texCache[k] {
            texOrder.removeAll { $0 == k }
            texOrder.append(k)
            return MaterialParameters.Texture(t)
        }
        guard let u = Bundle.main.url(forResource: name, withExtension: "jpg"),
              let t = loadTexture(u, name: name, semantic: semantic, maxSide: maxSide(name, semantic))
        else { return nil }
        remember(k, t)
        return MaterialParameters.Texture(t)
    }

    /// Leaving Home / Armory / Galaxy: suit materials and half the cache go (build 46, audit H7).
    static func screenExit() {
        Realism43.purge()
        trim(to: texBudget / 2)
        skyCache.removeAll()
    }

    /// A physically based surface: colour over a grain map, roughness map, normal map.
    static func pbr(_ color: UInt32, metal: Float, rough: Float, set: String?, normal: String?, clearcoat: Float = 0, detail: Bool = true) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial()
        let full = detail && Quality.shared.tier != .saver
        if full, let s = set, let g = tex("tex42_\(s)_g", .color) {
            m.baseColor = .init(tint: ui(color), texture: g)
        } else {
            m.baseColor = .init(tint: ui(color))
        }
        m.metallic = .init(floatLiteral: metal)
        if full, let s = set, let r = tex("tex42_\(s)_r", .raw) {
            m.roughness = PhysicallyBasedMaterial.Roughness(scale: min(1, rough * 1.9), texture: r)
        } else {
            m.roughness = .init(floatLiteral: rough)
        }
        if full, let n = normal, let t = tex("tex42_\(n)_n", .normal) { m.normal = PhysicallyBasedMaterial.Normal(texture: t) }
        if clearcoat > 0 { m.clearcoat = .init(floatLiteral: clearcoat); m.clearcoatRoughness = .init(scale: 0.15) }
        return m
    }

    static func emissive(_ hex: UInt32, _ intensity: Float) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: ui(hex))
        m.emissiveColor = .init(color: ui(hex))
        m.emissiveIntensity = intensity
        m.roughness = .init(floatLiteral: 0.3)
        m.metallic = .init(floatLiteral: 0)
        return m
    }

    static func suitMaterial(role: String, _ p: Palette) -> RealityKit.Material {
        let metalSet = p.worn ? "rust" : "metal"
        switch role {
        case "armor": return pbr(p.armor, metal: p.metal, rough: p.rough, set: metalSet, normal: metalSet, clearcoat: p.metal < 0.5 ? 0.4 : 0)
        case "armor2": return pbr(p.armor2, metal: max(0.3, p.metal), rough: p.rough + 0.05, set: metalSet, normal: metalSet)
        case "under": return pbr(p.under, metal: 0.05, rough: 0.62, set: nil, normal: "fabric")
        case "glove": return pbr(p.under, metal: 0.05, rough: 0.45, set: nil, normal: "leather")
        case "cloth": return pbr(p.cloth, metal: 0, rough: 0.85, set: nil, normal: "suede")
        case "glow": return emissive(p.glow, 2.6)
        case "visor":
            var m = pbr(p.visor, metal: 0.9, rough: 0.05, set: nil, normal: nil, clearcoat: 1)
            m.emissiveColor = .init(color: ui(p.glow))
            m.emissiveIntensity = 0.12
            return m
        default: return pbr(p.armor, metal: p.metal, rough: p.rough, set: nil, normal: nil)
        }
    }

    // MARK: meshes (all parts keep their UVs)

    private static var meshCache: [String: (LMesh, [MeshResource])] = [:]
    static func meshes(_ name: String) -> (LMesh, [MeshResource])? {
        if let c = meshCache[name] { return c }
        guard let m = try? LMesh.load(name) else { return nil }
        var res: [MeshResource] = []
        for p in m.parts {
            var d = MeshDescriptor(name: p.name)
            d.positions = MeshBuffers.Positions(p.positions)
            d.normals = MeshBuffers.Normals(p.normals)
            if p.uvs.count == p.positions.count { d.textureCoordinates = MeshBuffers.TextureCoordinates(p.uvs) }
            d.primitives = .triangles(p.indices)
            guard let r = try? MeshResource.generate(from: [d]) else { return nil }
            res.append(r)
        }
        meshCache[name] = (m, res)
        return (m, res)
    }

    static func purge() { meshCache.removeAll(); texCache.removeAll(); texOrder.removeAll(); texBytes.removeAll(); skyCache.removeAll() }

    /// A model as an entity tree; parts with a pivot sit under an entity named after their piece ("ring0", "core").
    static func model(_ name: String, material: (String) -> RealityKit.Material) -> (Entity, LMesh)? {
        guard let built = meshes(name) else { return nil }
        let m = built.0
        let root = Entity()
        root.name = name
        var pieces: [String: Entity] = [:]
        var mats: [String: RealityKit.Material] = [:]
        for (i, p) in m.parts.enumerated() {
            let mat = mats[p.role] ?? material(p.role)
            mats[p.role] = mat
            let e = ModelEntity(mesh: built.1[i], materials: [mat])
            e.name = p.role
            if let piece = p.piece {
                let holder: Entity
                if let h = pieces[piece] {
                    holder = h
                } else {
                    holder = Entity()
                    holder.name = piece
                    holder.position = p.pivot
                    root.addChild(holder)
                    pieces[piece] = holder
                }
                holder.addChild(e)
            } else {
                root.addChild(e)
            }
        }
        return (root, m)
    }

    /// The realistic operator for a suit (faces +Z, feet at y = 0, about 1.7 m), or nil when its model is missing.
    static func suit(_ suitID: String) -> (Entity, LMesh)? {
        let p = palette(suitID)
        guard let built = model(modelName(suitID), material: { suitMaterial(role: $0, p) }) else { return nil }
        built.0.name = "body"
        return built
    }

    // MARK: Galaxy Play models

    static func galaxyMaterial(_ role: String, glow: UInt32 = 0x6FD3FF) -> RealityKit.Material {
        switch role {
        case "hull": return pbr(0x8C949E, metal: 0.82, rough: 0.34, set: "metal", normal: "metal")
        case "trim": return pbr(0xC9A040, metal: 1, rough: 0.24, set: "metal", normal: "metal")
        case "dark": return pbr(0x262B31, metal: 0.6, rough: 0.45, set: "metal", normal: "metal")
        case "glass":
            var m = pbr(0x0A1620, metal: 0.9, rough: 0.05, set: nil, normal: nil, clearcoat: 1)
            m.emissiveColor = .init(color: ui(glow)); m.emissiveIntensity = 0.25
            return m
        case "glow": return emissive(glow, 4.5)
        case "core": return emissive(0xFF3B2E, 6.0)
        case "rock": return rock(0)
        case "crystal":
            var m = PhysicallyBasedMaterial()
            m.baseColor = .init(tint: ui(0x9FE8FF)); m.metallic = .init(floatLiteral: 0.2); m.roughness = .init(floatLiteral: 0.05)
            m.emissiveColor = .init(color: ui(0x45E6D6)); m.emissiveIntensity = 0.9
            m.blending = .transparent(opacity: .init(floatLiteral: 0.7))
            return m
        case "plasma": return plasma(0x5AF0FF, offset: 0)
        default: return pbr(0x8C949E, metal: 0.8, rough: 0.35, set: nil, normal: nil)
        }
    }

    static func rock(_ variant: Int) -> RealityKit.Material {
        var m = PhysicallyBasedMaterial()
        let s = variant % 2 == 0 ? "rock" : "rock2"
        let tint: UInt32 = [0xB8AEA4, 0x9A9490, 0xC0A890, 0x8A8480][variant % 4]
        if let a = tex("tex42_\(s)_a", .color) { m.baseColor = .init(tint: ui(tint), texture: a) } else { m.baseColor = .init(tint: ui(0x5A5048)) }
        if Quality.shared.tier != .saver, let n = tex("tex42_\(s)_n", .normal) { m.normal = .init(texture: n) }
        if let r = tex("tex42_\(s)_r", .raw) { m.roughness = .init(scale: 1, texture: r) } else { m.roughness = .init(floatLiteral: 0.9) }
        m.metallic = .init(floatLiteral: 0)
        return m
    }

    /// The tunnel's plasma wall: a glowing, half see-through sheet whose pattern flows along the tunnel.
    static func plasma(_ hex: UInt32, offset: Float) -> RealityKit.Material {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: .black)
        if let t = tex("tex42_plasma", .color) { m.emissiveColor = .init(color: ui(hex), texture: t) } else { m.emissiveColor = .init(color: ui(hex)) }
        m.emissiveIntensity = 2.6
        m.blending = .transparent(opacity: .init(floatLiteral: 0.55))
        m.textureCoordinateTransform = .init(offset: SIMD2<Float>(0, offset), scale: SIMD2<Float>(1, 1), rotation: 0)
        return m
    }

    static func ship(glow: UInt32) -> Entity? {
        model("ship42", material: { galaxyMaterial($0, glow: glow) })?.0
    }

    static func station() -> Entity? {
        model("station42", material: { galaxyMaterial($0, glow: 0xFFB070) })?.0
    }

    static func asteroid(seed: Int) -> (Entity, Float)? {
        let v = abs(seed) % 4
        guard let built = model("ast42_\(v)", material: { _ in Realism42.rock(abs(seed / 4) % 4) }) else { return nil }
        let r = 0.55 + Float(abs(seed * 37) % 100) / 100 * 1.15
        let stone = built.0
        stone.scale = SIMD3<Float>(repeating: r)
        stone.orientation = simd_quatf(angle: Float(seed % 11), axis: simd_normalize(SIMD3<Float>(0.3, 1, Float(seed % 5) * 0.2)))
        let holder = Entity()
        holder.addChild(stone)
        return (holder, r * 0.95)
    }

    // MARK: sky + image-based light

    /// Which nebula each Galaxy Play mode flies through (Survival alternates by day).
    static func skyName(_ mode: GameMode, day: Int = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0) -> String {
        switch mode {
        case .astro: return day % 2 == 0 ? "sky42_astro" : "sky42_nebula"
        case .nebula: return "sky42_nebula"
        case .station: return "sky42_station"
        case .tunnel: return "sky42_tunnel"
        case .trial: return "sky42_trial"
        default: return "sky42_route"
        }
    }

    private static var skyCache: [String: TextureResource] = [:]
    /// A big sphere seen from inside, textured with the nebula panorama (unlit: it is the light source).
    static func skySphere(_ name: String, radius: Float = 190) -> ModelEntity? {
        let tex: TextureResource
        if let t = skyCache[name] { tex = t } else {
            guard let u = Bundle.main.url(forResource: name, withExtension: "jpg"),
                  let t = loadTexture(u, name: name, semantic: .color, maxSide: lowMemory ? 2_048 : 0)
            else { return nil }
            // b46: one sky at a time (a 4096 x 2048 sky is ~45 MB with mips)
            skyCache.removeAll()
            skyCache[name] = t; tex = t
        }
        let seg = 48, rings = 24
        var pos: [SIMD3<Float>] = [], uv: [SIMD2<Float>] = [], idx: [UInt32] = []
        for j in 0...rings {
            let v = Float(j) / Float(rings)
            let th = v * .pi
            for i in 0...seg {
                let u = Float(i) / Float(seg)
                let ph = u * 2 * .pi
                pos.append(SIMD3<Float>(-sin(th) * sin(ph), cos(th), -sin(th) * cos(ph)) * radius)
                uv.append(SIMD2<Float>(u, 1 - v))
            }
        }
        let w = UInt32(seg + 1)
        for j in 0..<UInt32(rings) {
            for i in 0..<UInt32(seg) {
                let a = j * w + i, b = a + w
                idx += [a, a + 1, b, a + 1, b + 1, b, a, b, a + 1, a + 1, b, b + 1]   // both windings: visible from inside whatever the culling
            }
        }
        var d = MeshDescriptor(name: "sky")
        d.positions = MeshBuffers.Positions(pos)
        d.textureCoordinates = MeshBuffers.TextureCoordinates(uv)
        d.primitives = .triangles(idx)
        guard let mesh = try? MeshResource.generate(from: [d]) else { return nil }
        var m = UnlitMaterial()
        m.color = .init(tint: .white, texture: MaterialParameters.Texture(tex))
        let e = ModelEntity(mesh: mesh, materials: [m])
        e.name = "sky"
        return e
    }

    private static var envCache: [String: EnvironmentResource] = [:]
    /// Image-based lighting from a panorama (the nebula for Galaxy Play, a studio for the Home operator).
    /// iOS 18+: built in the background and applied when ready; iOS 17 keeps RealityKit's default light.
    static func applyEnvironment(_ name: String, to v: ARView, exponent: Float) {
        if let e = envCache[name] {
            v.environment.lighting.resource = e
            v.environment.lighting.intensityExponent = exponent
            return
        }
        guard #available(iOS 18.0, *),
              let u = Bundle.main.url(forResource: name, withExtension: "jpg"),
              let img = UIImage(contentsOfFile: u.path)?.cgImage else { return }
        Task { @MainActor [weak v] in
            guard let env = try? await EnvironmentResource(equirectangular: img, withName: name) else { return }
            envCache[name] = env
            v?.environment.lighting.resource = env
            v?.environment.lighting.intensityExponent = exponent
        }
    }

    // MARK: bloom + colour grade (Galaxy Play, balanced and high tiers)

    final class PostFX {
        var ci: CIContext?
        var strength: Float = 0.7
        func install(on v: ARView) {
            v.renderCallbacks.prepareWithDevice = { [weak self] device in self?.ci = CIContext(mtlDevice: device) }
            v.renderCallbacks.postProcess = { [weak self] ctx in
                guard let self, let ci = self.ci, let src = CIImage(mtlTexture: ctx.sourceColorTexture) else {
                    // pass-through so the frame is never blank
                    if let blit = ctx.commandBuffer.makeBlitCommandEncoder() {
                        blit.copy(from: ctx.sourceColorTexture, to: ctx.targetColorTexture)
                        blit.endEncoding()
                    }
                    return
                }
                let s = self.strength
                let bloom = src.applyingFilter("CIBloom", parameters: [kCIInputRadiusKey: 9.0 * Double(s + 0.5), kCIInputIntensityKey: Double(0.55 * s)])
                    .cropped(to: src.extent)
                let graded = bloom.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.12, kCIInputContrastKey: 1.06, kCIInputBrightnessKey: 0.0])
                    .applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: 0.55, kCIInputRadiusKey: 1.6])
                    .cropped(to: src.extent)
                let dst = CIRenderDestination(mtlTexture: ctx.targetColorTexture, commandBuffer: ctx.commandBuffer)
                dst.isFlipped = false
                _ = try? ci.startTask(toRender: graded, to: dst)
            }
        }
    }
}

// MARK: - ===== from Realism43.swift =====

// MARK: - Build 43 realism
//
// Suits: each operator now carries ONE baked PBR atlas (Blender/Cycles bake of the sculpted armour: Babylonian filigree
// engraving, lion / shedu / star relief medallions, edge wear, ambient occlusion; tangent normal map, roughness and
// metallic maps). The in-game RealityKit suit shows the same detail as the card portrait.
// Galaxy Play: six player ships, seven enemy craft, five bosses with weak points and the first-person cockpit, all our own
// Blender hard-surface models with PBR metal. The same craft are the realistic AR drones / robots in Camera Play.

enum Realism43 {
    // MARK: suits

    static func suitModel(_ suitID: String) -> String { "suit43_" + Realism42.key(suitID) }
    static func atlas(_ suitID: String, _ map: String) -> String { "suit43_" + Realism42.key(suitID) + "_" + map }

    private static var suitMats: [String: PhysicallyBasedMaterial] = [:]
    /// Build 46 (audit H7): at most 3 suits' materials (and so their maps) stay alive.
    private static var suitOrder: [String] = []
    /// The suit's baked atlas material (albedo with AO, normal, roughness, metallic).
    static func suitSkin(_ suitID: String) -> PhysicallyBasedMaterial {
        if let m = suitMats[suitID] { return m }
        var m = PhysicallyBasedMaterial()
        let full = Quality.shared.tier != .saver
        if let a = Realism42.tex(atlas(suitID, "a"), .color) { m.baseColor = .init(tint: .white, texture: a) }
        else { m.baseColor = .init(tint: Realism42.ui(Realism42.palette(suitID).armor)) }
        if full, let n = Realism42.tex(atlas(suitID, "n"), .normal) { m.normal = .init(texture: n) }
        if let r = Realism42.tex(atlas(suitID, "r"), .raw) { m.roughness = .init(scale: 1, texture: r) } else { m.roughness = .init(floatLiteral: 0.4) }
        if let mt = Realism42.tex(atlas(suitID, "m"), .raw) { m.metallic = .init(scale: 1, texture: mt) } else { m.metallic = .init(floatLiteral: 0.5) }
        m.clearcoat = .init(floatLiteral: 0.15)
        m.clearcoatRoughness = .init(scale: 0.2)
        suitMats[suitID] = m
        suitOrder.removeAll { $0 == suitID }
        suitOrder.append(suitID)
        while suitOrder.count > 3 { suitMats[suitOrder.removeFirst()] = nil }
        return m
    }

    /// The build-43 operator (faces +Z, feet at y = 0), or nil when its model is missing.
    static func suit(_ suitID: String) -> (Entity, LMesh)? {
        let p = Realism42.palette(suitID)
        guard let built = Realism42.model(suitModel(suitID), material: { role -> RealityKit.Material in
            switch role {
            case "skin": return suitSkin(suitID)
            default: return Realism42.suitMaterial(role: role, p)
            }
        }) else { return nil }
        built.0.name = "body"
        return built
    }

    // MARK: Galaxy craft

    static func craftMaterial(_ role: String, hull: UInt32, trim: UInt32 = 0xC9A040, glow: UInt32, core: UInt32 = 0xFF3B2E) -> RealityKit.Material {
        switch role {
        case "hull": return Realism42.pbr(hull, metal: 0.82, rough: 0.34, set: "metal", normal: "metal")
        case "trim": return Realism42.pbr(trim, metal: 1, rough: 0.24, set: "metal", normal: "metal")
        case "dark": return Realism42.pbr(0x262B31, metal: 0.6, rough: 0.45, set: "metal", normal: "metal")
        case "glass":
            var m = Realism42.pbr(0x0A1620, metal: 0.9, rough: 0.05, set: nil, normal: nil, clearcoat: 1)
            m.emissiveColor = .init(color: Realism42.ui(glow)); m.emissiveIntensity = 0.25
            return m
        case "glow": return Realism42.emissive(glow, 4.5)
        case "core": return Realism42.emissive(core, 6.0)
        default: return Realism42.pbr(hull, metal: 0.8, rough: 0.35, set: nil, normal: nil)
        }
    }

    static func ship(_ s: Ship43, hull: UInt32? = nil, glow: UInt32? = nil) -> Entity? {
        let h = hull ?? s.hullHex, g = glow ?? s.glowHex
        return Realism42.model(s.model, material: { craftMaterial($0, hull: h, trim: s.trimHex, glow: g) })?.0
    }

    /// An enemy craft; the aegis bubble is see-through.
    static func foe(_ f: Foe43) -> (Entity, LMesh)? {
        Realism42.model(f.model, material: { role -> RealityKit.Material in
            if role == "glass" && f == .aegis {
                // b44: the enemy shield bubble is red-tinted (blue reads as friendly / as the player's own shield)
                var m = PhysicallyBasedMaterial()
                m.baseColor = .init(tint: Realism42.ui(0xFF6A6A)); m.emissiveColor = .init(color: Realism42.ui(0xFF5A5A)); m.emissiveIntensity = 0.6
                m.roughness = .init(floatLiteral: 0.1); m.metallic = .init(floatLiteral: 0)
                m.blending = .transparent(opacity: .init(floatLiteral: 0.28))
                return m
            }
            // b44: lighter hull (a clear silhouette on the dark sky) and hostile red / orange glow on every enemy
            return craftMaterial(role, hull: 0x8E979F, glow: f.hostileTint, core: f.hostileTint)
        })
    }

    static func boss(_ b: Boss43) -> Entity? {
        Realism42.model(b.model, material: { role -> RealityKit.Material in
            if role == "core" { return Realism42.emissive(0xFF3B2E, 6.5) }
            if b == .etemen { return Realism42.galaxyMaterial(role, glow: 0xFFB070) }
            return craftMaterial(role, hull: 0x7A828C, glow: 0xFF8A3C)
        })?.0
    }

    /// The first-person cockpit (camera at the origin looking -Z).
    static func cockpit(glow: UInt32) -> Entity? {
        Realism42.model("cockpit43", material: { role -> RealityKit.Material in
            switch role {
            case "glass":
                var m = PhysicallyBasedMaterial()
                m.baseColor = .init(tint: Realism42.ui(0x0A1620)); m.emissiveColor = .init(color: Realism42.ui(glow)); m.emissiveIntensity = 0.5
                m.roughness = .init(floatLiteral: 0.1); m.metallic = .init(floatLiteral: 0.5)
                return m
            default: return craftMaterial(role, hull: 0x3A4048, glow: glow)
            }
        })?.0
    }

    // MARK: Camera Play (AR): the same craft as realistic drones / robots

    /// The AR enemy model for a Camera Play enemy kind (same named pieces the arena animates: rotor0-3, core, shield,
    /// legL / legR, pod, head). Scaled to the size of the build-41 models. nil keeps the old model.
    static func arFoe(_ f: Foe41) -> (Entity, Float)? {
        let pick: (Foe43, Float)
        switch f {
        case .drone: pick = (.raider, 0.9)
        case .dart: pick = (.swift, 0.62)
        case .walker: pick = (.bulwark, 0.85)
        case .turret: pick = (.lancer, 0.62)
        case .kamikaze: pick = (.diver, 0.95)
        case .shield: pick = (.aegis, 0.95)
        case .missile:
            guard let m = Realism42.model("foe43_missile", material: { craftMaterial($0, hull: 0xDDE6F0, glow: 0xFFB43C, core: 0xFF5A3C) }) else { return nil }
            m.0.name = "foe.missile"
            return (m.0, 0.12)
        }
        guard let built = foe(pick.0) else { return nil }
        let holder = Entity()
        holder.name = "foe." + f.rawValue
        let inner = built.0
        inner.scale = SIMD3<Float>(repeating: pick.1)
        holder.addChild(inner)
        let ext = built.1.bboxMax - built.1.bboxMin
        let r = max(0.12, max(ext.x, max(ext.y, ext.z)) * 0.5 * pick.1)
        return (holder, r)
    }

    /// The AR scout drone (Camera Play's default enemy) and the boss.
    static func arScout(boss: Bool = false) -> (Entity, LMesh)? {
        guard let b = foe(boss ? .bulwark : .raider) else { return nil }
        b.0.scale = SIMD3<Float>(repeating: boss ? 1.6 : 0.9)
        let holder = Entity()
        holder.addChild(b.0)
        return (holder, b.1)
    }

    static func purge() { suitMats.removeAll(); suitOrder.removeAll() }
}
