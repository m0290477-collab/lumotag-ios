import RealityKit
import UIKit

/// Build 8: 3D weapon attachments made from shared primitive meshes with PBR materials (original models, built once
/// per weapon on the loading screen / Armory). Placed on the weapon's own sockets (sight, muzzle, magazine part).
enum AttachmentFactory {
    private static let metal: PhysicallyBasedMaterial = {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(hex: 0x1C1E22))
        m.metallic = .init(floatLiteral: 0.85)
        m.roughness = .init(floatLiteral: 0.38)
        return m
    }()
    private static let rubber: PhysicallyBasedMaterial = {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(hex: 0x121314))
        m.metallic = .init(floatLiteral: 0)
        m.roughness = .init(floatLiteral: 0.9)
        return m
    }()
    private static let glass: PhysicallyBasedMaterial = {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(hex: 0x2A6B8F))
        m.metallic = .init(floatLiteral: 0.9)
        m.roughness = .init(floatLiteral: 0.05)
        m.blending = .transparent(opacity: .init(floatLiteral: 0.35))
        return m
    }()

    private static func box(_ w: Float, _ h: Float, _ d: Float, _ mat: Material, corner: Float = 0, at p: SIMD3<Float>) -> ModelEntity {
        let e = ModelEntity(mesh: FX.box(w, h, d, corner: corner), materials: [mat])
        e.position = p
        return e
    }

    /// Height of the optic's line of sight above the weapon's sight point (for aiming down sights).
    static func opticRise(_ a: Attachment) -> Float {
        switch a {
        case .redDot: return 0.024
        case .holo: return 0.03
        case .scope4x: return 0.036
        default: return 0
        }
    }

    /// Builds the fittings for `atts` in the weapon's model space. Returns the entity group (child of the weapon).
    static func build(_ atts: [Attachment], mesh m: LMesh) -> Entity {
        let g = Entity()
        g.name = "attachments"
        let len = m.bboxMax.z - m.bboxMin.z
        let sight = m.sight ?? SIMD3<Float>(0, m.bboxMax.y, m.bboxMax.z * 0.3)
        // optics sit on the top rail, a little behind the middle of the gun
        let railZ = max(m.bboxMin.z * 0.25, min(sight.z, m.bboxMax.z * 0.15))
        let top = sight.y
        for a in atts {
            switch a {
            case .redDot:
                g.addChild(box(0.022, 0.008, 0.04, metal, corner: 0.002, at: [0, top + 0.004, railZ]))
                let hood = Entity()
                hood.position = [0, top + 0.024, railZ - 0.004]
                hood.addChild(box(0.004, 0.026, 0.034, metal, at: [-0.012, 0, 0]))
                hood.addChild(box(0.004, 0.026, 0.034, metal, at: [0.012, 0, 0]))
                hood.addChild(box(0.028, 0.004, 0.034, metal, at: [0, 0.013, 0]))
                hood.addChild(box(0.02, 0.02, 0.001, glass, at: [0, 0, -0.012]))
                if let t = ModelLibrary.texture("fx_glow") {
                    let dot = ModelEntity(mesh: FX.unitPlane, materials: [FX.sprite(t, color: UIColor(hex: 0xFF2D2D), alpha: 1)])
                    dot.scale = [0.006, 0.006, 1]
                    dot.position = [0, 0, -0.011]
                    hood.addChild(dot)
                }
                g.addChild(hood)
            case .holo:
                let h = Entity()
                h.position = [0, top, railZ]
                h.addChild(box(0.03, 0.01, 0.06, metal, corner: 0.003, at: [0, 0.005, 0]))
                h.addChild(box(0.004, 0.034, 0.012, metal, at: [-0.017, 0.027, -0.022]))
                h.addChild(box(0.004, 0.034, 0.012, metal, at: [0.017, 0.027, -0.022]))
                h.addChild(box(0.038, 0.005, 0.012, metal, at: [0, 0.046, -0.022]))
                h.addChild(box(0.03, 0.03, 0.001, glass, at: [0, 0.028, -0.02]))
                if let t = ModelLibrary.texture("fx_ring") {
                    let ring = ModelEntity(mesh: FX.unitPlane, materials: [FX.sprite(t, color: UIColor(hex: 0xFF3B3B), alpha: 1)])
                    ring.scale = [0.016, 0.016, 1]
                    ring.position = [0, 0.03, -0.019]
                    h.addChild(ring)
                }
                g.addChild(h)
            case .scope4x:
                let s = Entity()
                s.position = [0, top + 0.036, railZ + 0.01]
                s.addChild(box(0.03, 0.03, 0.17, metal, corner: 0.014, at: .zero))
                s.addChild(box(0.04, 0.04, 0.045, metal, corner: 0.019, at: [0, 0, -0.085]))
                s.addChild(box(0.036, 0.036, 0.035, metal, corner: 0.017, at: [0, 0, 0.08]))
                s.addChild(box(0.016, 0.014, 0.022, metal, at: [0, 0.02, 0]))   // turret
                s.addChild(box(0.034, 0.034, 0.001, glass, at: [0, 0, -0.108]))
                s.addChild(box(0.03, 0.03, 0.001, glass, at: [0, 0, 0.098]))
                s.addChild(box(0.012, 0.026, 0.012, metal, at: [0, -0.026, -0.04]))
                s.addChild(box(0.012, 0.026, 0.012, metal, at: [0, -0.026, 0.045]))
                g.addChild(s)
            case .suppressor:
                let l = max(0.09, min(0.16, len * 0.17))
                g.addChild(box(0.03, 0.03, l, metal, corner: 0.0145, at: [m.muzzle.x, m.muzzle.y, m.muzzle.z - l / 2 + 0.004]))
                g.addChild(box(0.032, 0.032, 0.012, rubber, corner: 0.015, at: [m.muzzle.x, m.muzzle.y, m.muzzle.z - 0.006]))
            case .extMag:
                break   // the weapon's own magazine part is lengthened (WeaponRig)
            case .grip:
                let z = m.muzzle.z * 0.5
                let y = m.muzzle.y - 0.035
                g.addChild(box(0.022, 0.012, 0.03, metal, at: [0, y, z]))
                g.addChild(box(0.02, 0.07, 0.024, rubber, corner: 0.008, at: [0, y - 0.04, z + 0.004]))
            case .laser:
                let z = m.muzzle.z * 0.6
                let y = m.muzzle.y - 0.012
                g.addChild(box(0.016, 0.014, 0.04, metal, corner: 0.003, at: [0.022, y, z]))
                let beam = ModelEntity(mesh: FX.unitBox, materials: [FX.glow(UIColor(hex: 0xFF2D2D), alpha: 0.45)])
                beam.name = "laserBeam"
                beam.scale = [0.0016, 0.0016, 6]
                beam.position = [0.022, y, z - 3.02]
                g.addChild(beam)
            }
        }
        return g
    }
}
