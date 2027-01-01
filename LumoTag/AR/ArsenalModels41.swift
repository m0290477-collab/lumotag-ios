import Foundation
import RealityKit
import UIKit

// MARK: - Build 41 arsenal models (owner item 15b: "each sci-fi laser, distinct silhouette")

extension Models {
    /// A weapon's 3D model: its base set, plus the new weapons' own procedural add-on parts (barrels, coils, pods...).
    static func weaponEntity(_ w: Weapon, skin: Skin?) -> (Entity, LMesh)? {
        guard let built = entity("w_" + w.model, skin: skin) else { return nil }
        ArsenalModels41.decorate(built.0, base: Tiers.base(w.id), mesh: built.1, beam: w.beam)
        return built
    }
}

enum ArsenalModels41 {
    static func hex(_ c: SIMD3<Float>) -> UInt32 {
        let r = UInt32(max(0, min(255, c.x * 255))), g = UInt32(max(0, min(255, c.y * 255))), b = UInt32(max(0, min(255, c.z * 255)))
        return r << 16 | g << 8 | b
    }

    /// Adds the add-on parts of a new weapon in the model's own space (the barrel runs grip -> muzzle).
    static func decorate(_ root: Entity, base: String, mesh m: LMesh, beam: SIMD3<Float>) {
        guard Arsenal41.newIDs.contains(base) else { return }
        let ext = m.bboxMax - m.bboxMin
        let L = max(0.05, max(ext.x, max(ext.y, ext.z)))
        var d = m.muzzle - m.grip
        if simd_length(d) < 0.001 { d = [0, 0, -1] }
        d = simd_normalize(d)
        var right = simd_cross(d, SIMD3<Float>(0, 1, 0))
        if simd_length(right) < 0.01 { right = [1, 0, 0] }
        right = simd_normalize(right)
        let up = simd_normalize(simd_cross(right, d))
        // boxes are made along Z; this turns them along the barrel
        let q = simd_quatf(from: SIMD3<Float>(0, 0, -1), to: d)
        let glowHex = hex(beam)
        let dark = Models41.metal(0x22262B, rough: 0.4)
        let steel = Models41.metal(0x8A949C, rough: 0.3)
        let glow = Models41.glow(glowHex)
        let mz = m.muzzle
        let holder = Entity()
        holder.name = "addon41"
        root.addChild(holder)
        func at(_ along: Float, _ r: Float, _ u: Float) -> SIMD3<Float> { mz + d * (along * L) + right * (r * L) + up * (u * L) }
        switch base {
        case "minigun":
            // six barrels in a ring around the muzzle, a front collar and a glowing core ring
            for k in 0..<6 {
                let a = Float(k) / 6 * 2 * Float.pi
                Models41.part(holder, Models41.box(0.02 * L, 0.02 * L, 0.3 * L, r: 0.006 * L), steel, at(0.02, cos(a) * 0.045, sin(a) * 0.045), rot: q)
            }
            Models41.part(holder, Models41.box(0.13 * L, 0.13 * L, 0.03 * L, r: 0.02 * L), dark, at(0.13, 0, 0), rot: q)
            Models41.part(holder, Models41.box(0.11 * L, 0.11 * L, 0.012 * L, r: 0.02 * L), glow, at(-0.08, 0, 0), rot: q)
        case "scatter":
            // four flared petals around a wide glowing emitter
            for k in 0..<4 {
                let a = Float(k) / 4 * 2 * Float.pi + Float.pi / 4
                let tilt = simd_quatf(angle: 0.45, axis: simd_normalize(right * -sin(a) + up * cos(a)))
                Models41.part(holder, Models41.box(0.05 * L, 0.012 * L, 0.12 * L, r: 0.004 * L), dark, at(0.04, cos(a) * 0.06, sin(a) * 0.06), rot: tilt * q)
            }
            Models41.part(holder, Models41.box(0.1 * L, 0.1 * L, 0.014 * L, r: 0.04 * L), glow, at(0.02, 0, 0), rot: q)
        case "charge":
            // three glowing square coils along the barrel
            for k in 0..<3 {
                let z = -0.05 - Float(k) * 0.08
                let s: Float = 0.11 - Float(k) * 0.012
                Models41.part(holder, Models41.box(s * L, 0.012 * L, 0.012 * L), glow, at(z, 0, s * 0.5), rot: q)
                Models41.part(holder, Models41.box(s * L, 0.012 * L, 0.012 * L), glow, at(z, 0, -s * 0.5), rot: q)
                Models41.part(holder, Models41.box(0.012 * L, s * L, 0.012 * L), glow, at(z, s * 0.5, 0), rot: q)
                Models41.part(holder, Models41.box(0.012 * L, s * L, 0.012 * L), glow, at(z, -s * 0.5, 0), rot: q)
            }
        case "stream":
            // three prongs reaching past the muzzle, a photon ball between them
            for k in 0..<3 {
                let a = Float(k) / 3 * 2 * Float.pi + Float.pi / 2
                Models41.part(holder, Models41.box(0.016 * L, 0.016 * L, 0.16 * L, r: 0.005 * L), steel, at(0.06, cos(a) * 0.04, sin(a) * 0.04), rot: q)
            }
            Models41.part(holder, Models41.ball(0.028 * L), glow, at(0.1, 0, 0))
        case "orb":
            // a big glowing orb chamber on top of the body
            Models41.part(holder, Models41.box(0.12 * L, 0.08 * L, 0.16 * L, r: 0.02 * L), dark, at(-0.35, 0, 0.09), rot: q)
            Models41.part(holder, Models41.ball(0.055 * L), glow, at(-0.35, 0, 0.16))
            Models41.part(holder, Models41.box(0.12 * L, 0.12 * L, 0.03 * L, r: 0.04 * L), dark, at(0.02, 0, 0), rot: q)
        case "homing":
            // a four-tube missile pod above the barrel, glowing tips
            Models41.part(holder, Models41.box(0.12 * L, 0.09 * L, 0.2 * L, r: 0.015 * L), dark, at(-0.2, 0, 0.1), rot: q)
            for k in 0..<4 {
                let r: Float = k % 2 == 0 ? -0.028 : 0.028
                let u: Float = k < 2 ? 0.078 : 0.122
                Models41.part(holder, Models41.ball(0.016 * L), glow, at(-0.1, r, u))
            }
        default:
            break
        }
    }
}
