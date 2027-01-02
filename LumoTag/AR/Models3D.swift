import Foundation
import RealityKit
import UIKit

/// Build 47: the operator / enemy / arsenal 3D models (was Models41 + ArsenalModels41).

// MARK: - ===== from Models41.swift =====

/// Build 41 procedural low-poly models (our own, no external assets): the new enemy kinds, the Galaxy Play ship,
/// asteroids, homing missiles and the player's 3D operator body. Meshes and materials are made once and shared.
enum Models41 {
    // MARK: shared meshes / materials

    private static var meshCache: [String: MeshResource] = [:]
    private static var matCache: [String: RealityKit.Material] = [:]

    static func box(_ x: Float, _ y: Float, _ z: Float, r: Float = 0) -> MeshResource {
        let k = String(format: "b%.3f,%.3f,%.3f,%.3f", x, y, z, r)
        if let m = meshCache[k] { return m }
        let m = MeshResource.generateBox(size: [x, y, z], cornerRadius: max(0, min(r, min(x, min(y, z)) * 0.45)))
        meshCache[k] = m
        return m
    }
    static func ball(_ r: Float) -> MeshResource {
        let k = String(format: "s%.3f", r)
        if let m = meshCache[k] { return m }
        let m = MeshResource.generateSphere(radius: r)
        meshCache[k] = m
        return m
    }
    static func ui(_ hex: UInt32, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
    }
    static func metal(_ hex: UInt32, rough: Float = 0.35, metallic: Bool = true) -> RealityKit.Material {
        let k = "m\(hex).\(rough).\(metallic)"
        if let m = matCache[k] { return m }
        let m = SimpleMaterial(color: ui(hex), roughness: .init(floatLiteral: rough), isMetallic: metallic)
        matCache[k] = m
        return m
    }
    static func glow(_ hex: UInt32, _ opacity: Float = 1) -> RealityKit.Material {
        let k = "g\(hex).\(opacity)"
        if let m = matCache[k] { return m }
        var m = UnlitMaterial(color: ui(hex))
        if opacity < 1 { m.blending = .transparent(opacity: .init(floatLiteral: opacity)) }
        matCache[k] = m
        return m
    }
    @discardableResult
    static func part(_ parent: Entity, _ mesh: MeshResource, _ mat: RealityKit.Material, _ pos: SIMD3<Float>,
                     rot: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0]), name: String = "") -> ModelEntity {
        let e = ModelEntity(mesh: mesh, materials: [mat])
        e.position = pos
        e.orientation = rot
        if !name.isEmpty { e.name = name }
        parent.addChild(e)
        return e
    }
    static func rotX(_ a: Float) -> simd_quatf { simd_quatf(angle: a, axis: [1, 0, 0]) }
    static func rotY(_ a: Float) -> simd_quatf { simd_quatf(angle: a, axis: [0, 1, 0]) }
    static func rotZ(_ a: Float) -> simd_quatf { simd_quatf(angle: a, axis: [0, 0, 1]) }

    // MARK: enemies (about the scout drone's size before the arena's draw scale; face +Z)

    /// A new enemy kind; nil for .drone (the arena keeps its own scout model). Returns the root and its hit radius.
    static func foe(_ f: Foe41) -> (Entity, Float)? {
        let root = Entity()
        root.name = "foe." + f.rawValue
        let dark = metal(0x1A1E22, rough: 0.4)
        let plate = metal(0x5A646C, rough: 0.3)
        let eye = glow(f.tint)
        switch f {
        case .drone:
            return nil
        case .dart:
            // a slim arrowhead with two fins and a hot tail
            part(root, box(0.08, 0.05, 0.34, r: 0.02), plate, [0, 0, 0])
            part(root, box(0.26, 0.012, 0.12, r: 0.004), dark, [0, 0, -0.06])
            part(root, box(0.012, 0.1, 0.1, r: 0.004), dark, [0, 0.05, -0.1])
            part(root, ball(0.03), eye, [0, 0.015, 0.15])
            part(root, ball(0.035), glow(0xFFB43C), [0, 0, -0.18])
            return (root, 0.17)
        case .walker:
            // armoured body on two legs, shoulder missile pod
            part(root, box(0.34, 0.22, 0.26, r: 0.04), plate, [0, 0.12, 0])
            part(root, box(0.2, 0.08, 0.06, r: 0.02), eye, [0, 0.14, 0.14])
            part(root, box(0.12, 0.1, 0.18, r: 0.02), dark, [0.22, 0.2, 0], name: "pod")
            for s: Float in [-1, 1] {
                part(root, box(0.07, 0.22, 0.08, r: 0.02), dark, [0.11 * s, -0.08, 0.02], name: s < 0 ? "legL" : "legR")
                part(root, box(0.1, 0.04, 0.16, r: 0.015), dark, [0.11 * s, -0.2, 0.04])
            }
            return (root, 0.26)
        case .turret:
            // floating ring with a twin-barrel head
            part(root, box(0.36, 0.05, 0.36, r: 0.18), dark, [0, -0.06, 0])
            part(root, box(0.2, 0.14, 0.2, r: 0.05), plate, [0, 0.03, 0], name: "head")
            for s: Float in [-1, 1] { part(root, box(0.03, 0.03, 0.2, r: 0.01), dark, [0.05 * s, 0.04, 0.16]) }
            part(root, ball(0.035), eye, [0, 0.08, 0.1])
            part(root, box(0.3, 0.012, 0.3, r: 0.15), glow(f.tint, 0.6), [0, -0.1, 0])
            return (root, 0.22)
        case .kamikaze:
            // spiky red core that flashes before it hits
            part(root, ball(0.1), metal(0x3A0A0A, rough: 0.5), [0, 0, 0])
            part(root, ball(0.07), eye, [0, 0, 0.04], name: "core")
            for i in 0..<6 {
                let a = Float(i) * .pi / 3
                part(root, box(0.03, 0.03, 0.12, r: 0.01), dark, [cos(a) * 0.1, sin(a) * 0.1, 0], rot: rotZ(a) * rotY(.pi / 2))
            }
            return (root, 0.15)
        case .shield:
            // a drone body inside a see-through shield bubble; the glowing core is the weak point
            part(root, box(0.22, 0.1, 0.22, r: 0.05), plate, [0, 0, 0])
            part(root, ball(0.045), eye, [0, 0, 0.1], name: "core")
            part(root, ball(0.26), glow(0x6FB8FF, 0.22), [0, 0, 0], name: "shield")
            return (root, 0.26)
        case .missile:
            part(root, box(0.05, 0.05, 0.22, r: 0.02), metal(0xDDE6F0, rough: 0.3), [0, 0, 0])
            part(root, ball(0.028), eye, [0, 0, 0.11])
            part(root, box(0.12, 0.01, 0.05, r: 0.003), dark, [0, 0, -0.09])
            part(root, ball(0.03), glow(0xFFB43C, 0.9), [0, 0, -0.13])
            return (root, 0.12)
        }
    }

    // MARK: Galaxy Play

    /// The player's ship (faces -Z, about 1.2 m long), tinted by the equipped weapon's beam.
    static func ship(beam: SIMD3<Float>) -> Entity {
        let root = Entity()
        let hull = metal(0xC9D2DA, rough: 0.25)
        let dark = metal(0x20262C, rough: 0.4)
        let hex = (UInt32(max(0, min(1, beam.x)) * 255) << 16) | (UInt32(max(0, min(1, beam.y)) * 255) << 8) | UInt32(max(0, min(1, beam.z)) * 255)
        let g = glow(hex)
        part(root, box(0.22, 0.14, 1.0, r: 0.06), hull, [0, 0, 0])
        part(root, box(0.16, 0.1, 0.3, r: 0.05), glow(0x9FE8FF, 0.75), [0, 0.08, -0.18])
        for s: Float in [-1, 1] {
            part(root, box(0.55, 0.03, 0.34, r: 0.012), hull, [0.32 * s, -0.02, 0.12], rot: rotZ(0.12 * s))
            part(root, box(0.06, 0.06, 0.4, r: 0.02), dark, [0.58 * s, 0.02, 0.05])
            part(root, box(0.04, 0.04, 0.06, r: 0.01), g, [0.58 * s, 0.02, -0.18])
            part(root, ball(0.06), g, [0.12 * s, 0, 0.52])
        }
        part(root, box(0.03, 0.18, 0.2, r: 0.01), dark, [0, 0.12, 0.38])
        return root
    }

    /// A low-poly rock: a rounded box stretched and turned by the seed.
    static func asteroid(seed: Int) -> (Entity, Float) {
        let root = Entity()
        let r = 0.5 + Float(abs(seed * 37) % 100) / 100 * 1.1
        let shades: [UInt32] = [0x5A5048, 0x4A4640, 0x6A5A4A, 0x3E3A36]
        let m = metal(shades[abs(seed) % shades.count], rough: 0.95, metallic: false)
        let core = part(root, box(r * 1.6, r * 1.3, r * 1.45, r: r * 0.45), m, [0, 0, 0])
        core.orientation = rotY(Float(seed % 7)) * rotX(Float(seed % 5) * 0.6)
        part(root, box(r * 0.8, r * 0.7, r * 0.8, r: r * 0.3), m, [r * 0.5, r * 0.35, 0], rot: rotZ(0.7))
        return (root, r * 0.95)
    }

    /// A gold gate ring for the Time Trial (radius 1.6 m): 12 glowing segments.
    static func gate() -> Entity {
        let root = Entity()
        let g = glow(0xFFC94A)
        for i in 0..<12 {
            let a = Float(i) / 12 * 2 * .pi
            part(root, box(0.85, 0.12, 0.12, r: 0.03), g, [cos(a) * 1.6, sin(a) * 1.6, 0], rot: rotZ(a + .pi / 2))
        }
        return root
    }

    /// The Boss Station / raider: big ring with a red core (the core is named "core").
    static func station(raider: Bool) -> Entity {
        let root = Entity()
        let hull = metal(raider ? 0x3A1A4A : 0x2A2E33, rough: 0.35)
        let trim = metal(raider ? 0xFF6FCF : 0xFF5A4E, rough: 0.3)
        if raider {
            part(root, box(1.2, 0.5, 3.2, r: 0.2), hull, [0, 0, 0])
            for s: Float in [-1, 1] { part(root, box(2.2, 0.12, 1.2, r: 0.05), hull, [1.3 * s, 0, 0.4], rot: rotZ(0.15 * s)) }
            part(root, ball(0.35), glow(0xFF6FCF), [0, 0.1, 1.5], name: "core")
            part(root, box(0.6, 0.3, 0.4, r: 0.1), trim, [0, 0.35, -0.6])
            return root
        }
        for i in 0..<10 {
            let a = Float(i) / 10 * 2 * .pi
            part(root, box(2.2, 0.9, 1.2, r: 0.2), hull, [cos(a) * 4.2, sin(a) * 4.2, 0], rot: rotZ(a + .pi / 2))
            part(root, box(0.5, 0.5, 0.5, r: 0.1), trim, [cos(a) * 4.2, sin(a) * 4.2, 0.7])
        }
        part(root, ball(1.4), metal(0x14171A, rough: 0.5), [0, 0, 0])
        part(root, ball(0.8), glow(0xFF3B2E), [0, 0, 0.8], name: "core")
        return root
    }

    // MARK: player operator body (about 1.8 m tall, feet at y = 0, faces +Z)

    static func operatorBody(_ s: SuitSpec) -> Entity {
        let root = Entity()
        root.name = "body"
        let armor = metal(s.armor, rough: 0.3)
        let under = metal(s.under, rough: 0.6, metallic: false)
        let g = glow(s.glow)
        // proportions per build
        var shoulder: Float = 0.46, hip: Float = 0.3, chest: Float = 0.26, legW: Float = 0.13, height: Float = 1.0
        switch s.build {
        case .male: shoulder = 0.52; hip = 0.32; chest = 0.3
        case .female: shoulder = 0.42; hip = 0.34; chest = 0.24; legW = 0.12
        case .robot: shoulder = 0.5; hip = 0.3; chest = 0.3; legW = 0.14
        case .heavy: shoulder = 0.62; hip = 0.4; chest = 0.36; legW = 0.17; height = 1.02
        case .scout: shoulder = 0.42; hip = 0.28; chest = 0.22; legW = 0.11; height = 1.03
        case .neutral: break
        }
        let h = height
        // legs
        for side: Float in [-1, 1] {
            let x = side * hip * 0.3
            part(root, box(legW, 0.44 * h, legW * 1.1, r: legW * 0.3), under, [x, 0.66 * h, 0])
            part(root, box(legW * 1.15, 0.42 * h, legW * 1.2, r: legW * 0.3), armor, [x, 0.24 * h, 0.01])
            part(root, box(legW * 1.2, 0.08, legW * 2.0, r: 0.03), under, [x, 0.04, 0.05])
            part(root, box(legW * 0.5, 0.05, 0.01), g, [x, 0.32 * h, legW * 0.62])
        }
        // pelvis + torso
        part(root, box(hip, 0.16, 0.2, r: 0.05), under, [0, 0.92 * h, 0])
        part(root, box(shoulder * 0.86, 0.42 * h, chest, r: 0.07), armor, [0, 1.18 * h, 0])
        part(root, box(shoulder * 0.5, 0.05, 0.012), g, [0, 1.26 * h, chest / 2 + 0.004])
        part(root, box(0.05, 0.16 * h, 0.012), g, [0, 1.1 * h, chest / 2 + 0.004])
        if s.build == .heavy || s.build == .robot {
            part(root, box(shoulder * 0.7, 0.2, 0.16, r: 0.05), metal(s.under, rough: 0.4), [0, 1.22 * h, -chest / 2 - 0.07])
        }
        // shoulders + upper arms (the forearms and hands are placed by `pose` around the weapon)
        for side: Float in [-1, 1] {
            part(root, box(0.16, 0.12, 0.2, r: 0.05), armor, [side * shoulder * 0.5, 1.36 * h, 0])
            part(root, box(0.1, 0.3 * h, 0.11, r: 0.04), under, [side * shoulder * 0.52, 1.18 * h, 0.03], rot: rotX(-0.35), name: side < 0 ? "armL" : "armR")
        }
        // neck + helmet
        part(root, box(0.1, 0.08, 0.1, r: 0.03), under, [0, 1.45 * h, 0])
        let head = Entity()
        head.name = "head"
        head.position = [0, 1.58 * h, 0]
        root.addChild(head)
        switch s.helmet {
        case .visor:
            part(head, box(0.24, 0.26, 0.26, r: 0.09), armor, [0, 0, 0])
            part(head, box(0.2, 0.07, 0.02, r: 0.02), g, [0, 0.01, 0.13])
        case .dome:
            part(head, ball(0.14), armor, [0, 0, 0])
            part(head, ball(0.1), glow(s.glow, 0.7), [0, 0.0, 0.06])
        case .crest:
            part(head, box(0.22, 0.25, 0.25, r: 0.08), armor, [0, 0, 0])
            part(head, box(0.04, 0.14, 0.26, r: 0.02), g, [0, 0.15, -0.02])
            part(head, box(0.18, 0.05, 0.02, r: 0.02), g, [0, 0.0, 0.125])
        case .mono:
            part(head, box(0.26, 0.22, 0.24, r: 0.04), armor, [0, 0, 0])
            part(head, ball(0.045), g, [0, 0.01, 0.12])
            part(head, box(0.02, 0.12, 0.02), metal(s.under), [0.1, 0.16, 0])
        case .horned:
            part(head, box(0.24, 0.26, 0.26, r: 0.09), armor, [0, 0, 0])
            part(head, box(0.2, 0.06, 0.02, r: 0.02), g, [0, 0.01, 0.13])
            for side: Float in [-1, 1] { part(head, box(0.04, 0.16, 0.04, r: 0.015), g, [side * 0.12, 0.14, -0.02], rot: rotZ(-0.5 * side)) }
        case .hood:
            part(head, box(0.3, 0.3, 0.3, r: 0.12), under, [0, 0.01, -0.02])
            part(head, box(0.18, 0.08, 0.02, r: 0.03), g, [0, 0, 0.125])
        }
        return root
    }

    /// Forearm + hand blocks at a world-space point of the body (used for the grip and the support hand).
    static func hand(_ parent: Entity, at p: SIMD3<Float>, spec s: SuitSpec) {
        part(parent, box(0.08, 0.08, 0.1, r: 0.03), metal(s.under, rough: 0.6, metallic: false), p)
        part(parent, box(0.09, 0.05, 0.2, r: 0.03), metal(s.armor, rough: 0.3), p + SIMD3<Float>(0, 0.02, -0.1))
    }
}

// MARK: - ===== from ArsenalModels41.swift =====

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
