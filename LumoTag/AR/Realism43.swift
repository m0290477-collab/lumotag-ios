import RealityKit
import UIKit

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
