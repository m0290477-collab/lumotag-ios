import Foundation
import RealityKit
import UIKit

/// Build 35: every weapon looks like the owner's d1 mockup: polished black obsidian lacquer with polished gold trim and
/// warm gold light (owner 2026-12-30: "weapons should look like the weapons in the pictures", "nothing virtual").
/// Smooth physically based finishes (no seam / wear maps), low roughness and a clear coat, so ARKit's environment
/// texture of the real room reflects in the body. The offline renderer (gear/gearmesh.py mats35) mirrors these numbers
/// for the Armory / Home stage pictures. Team colours in play-with-friends keep the old per-team materials.
enum Obsidian35 {
    static let on = true
    /// Polished gold (linear-ish sRGB 1.0, 0.77, 0.34) and the warm gold light of energy parts.
    static let gold = UIColor(red: 1.0, green: 0.77, blue: 0.34, alpha: 1)
    static let light = UIColor(red: 1.0, green: 0.68, blue: 0.2, alpha: 1)
    static let goldRoughness: Float = 0.2

    /// Black lacquer per design material: brightness, roughness, metallic (same table as gearmesh.mats35).
    struct Lacquer { let v: CGFloat; let rough: Float; let metal: Float }
    static let lacquer: [String: Lacquer] = [
        "shell": Lacquer(v: 0.035, rough: 0.14, metal: 0.2),
        "pearl": Lacquer(v: 0.035, rough: 0.12, metal: 0.2),
        "panel": Lacquer(v: 0.07, rough: 0.3, metal: 0.5),
        "graphite": Lacquer(v: 0.05, rough: 0.22, metal: 0.4),
        "dark": Lacquer(v: 0.025, rough: 0.2, metal: 0.2),
        "paint": Lacquer(v: 0.04, rough: 0.16, metal: 0.2),
        "lapis": Lacquer(v: 0.03, rough: 0.15, metal: 0.2),
        "dome": Lacquer(v: 0.02, rough: 0.06, metal: 0.2),
    ]
    /// Design materials that become polished gold.
    static let goldKeys: Set<String> = ["gold", "trim", "steel"]

    static func lacquerMaterial(_ l: Lacquer) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(red: l.v, green: l.v, blue: min(1, l.v * 1.06), alpha: 1))
        m.metallic = .init(floatLiteral: l.metal)
        m.roughness = .init(floatLiteral: l.rough)
        m.clearcoat = .init(floatLiteral: 1)
        m.clearcoatRoughness = .init(scale: 0.04)
        return m
    }

    static func goldMaterial(rough: Float = goldRoughness) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: gold)
        m.metallic = .init(floatLiteral: 1)
        m.roughness = .init(floatLiteral: rough)
        return m
    }

    /// The full material set for a weapon: energy parts from the shared builder in gold light (or the finish's own
    /// glow), every hard surface black lacquer or polished gold.
    static func materials(glow: UIColor? = nil) -> [String: RealityKit.Material] {
        var mats = ArenaGearFactory.materials(glow ?? light)
        for (k, l) in lacquer { mats[k] = lacquerMaterial(l) }
        for k in goldKeys { mats[k] = goldMaterial(rough: k == "steel" ? 0.26 : goldRoughness) }
        mats["tip"] = UnlitMaterial(color: glow ?? light)
        return mats
    }
}

/// Build 35: the gear's key light follows the real room (ARKit light estimate), so the weapon is never brighter or
/// bluer than the room around it.
enum RoomLight35 {
    /// ARKit reports ~1000 lumen for a well-lit room.
    static func intensity(base: Float, ambient: Float) -> Float {
        base * max(0.3, min(1.4, ambient / 1000))
    }
    /// Colour of a light at `kelvin` (warm 2700 K lamps .. cool 6500 K daylight), as RGB 0...1.
    static func color(kelvin: Float) -> (r: Float, g: Float, b: Float) {
        let t = max(0, min(1, (kelvin - 2700) / 3800))
        return (1, 0.80 + 0.17 * t, 0.62 + 0.36 * t)
    }
}

/// Build 35: soft contact shadow under drones and robots on the real floor: dark and tight near the floor, lighter and
/// wider as it rises (a real soft shadow), gone above 3 m.
enum ContactShadow35 {
    static func alpha(height h: Float) -> Float {
        guard h > -0.15, h < 3 else { return 0 }
        let k = max(0, min(1, h / 2.5))
        return 0.62 - 0.44 * k
    }
    static func scale(height h: Float, size: Float) -> Float {
        size * (0.85 + max(0, h) * 0.3)
    }
}
