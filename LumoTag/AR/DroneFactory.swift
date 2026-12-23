import RealityKit
import UIKit

/// Builds drones and bosses from baked CC0 spaceship models (Quaternius) plus glowing cores, engines and halos.
enum DroneFactory {
    struct Parts {
        let root: Entity
        var spinner: Entity?     // rotates every frame
        let eye: ModelEntity     // weak point (core)
        let flashTargets: [ModelEntity]
        var body: Entity? = nil
        var hitGlow: Entity? = nil
        var engines: Entity? = nil
        var radius: Float = 0.15
    }

    private static func beadRing(radius: Float, count: Int, bead: Float, color: UIColor, alpha: CGFloat = 1) -> Entity {
        let ring = Entity()
        let mat = FX.glow(color, alpha: alpha)
        for i in 0..<count {
            let a = Float(i) / Float(count) * .pi * 2
            let b = ModelEntity(mesh: .generateSphere(radius: bead), materials: [mat])
            b.position = SIMD3<Float>(cos(a) * radius, 0, sin(a) * radius)
            ring.addChild(b)
        }
        return ring
    }

    /// Which baked ship model plays each drone, and its wingspan in metres.
    static func look(_ kind: DroneKind) -> (model: String, size: Float) {
        switch kind {
        case .mote: return ("ship_bob", 0.42)
        case .dart: return ("ship_striker", 0.34)
        case .bastion: return ("ship_pancake", 0.62)
        case .stinger: return ("ship_dispatcher", 0.40)
        case .seeker: return ("ship_zenith", 0.36)
        }
    }

    static func look(_ boss: BossKind) -> (model: String, size: Float) {
        switch boss {
        case .prismCore: return ("ship_imperial", 1.15)
        case .twinComets: return ("ship_spitfire", 1.3)
        case .orbitMother: return ("ship_executioner", 1.4)
        case .eclipse: return ("ship_insurgent", 1.25)
        case .glacierEye: return ("ship_omen", 1.4)
        }
    }

    /// Shared build: a textured ship + glowing weak-point core + engine glows + hit flash shell.
    private static func craft(model: String, size: Float, color c: UIColor, coreScale: Float) -> Parts {
        let root = Entity()
        let body = Entity()
        body.name = "body"
        var bmin = SIMD3<Float>(-0.5, -0.1, -0.5), bmax = SIMD3<Float>(0.5, 0.1, 0.5)
        if let built = ModelLibrary.entity(model) {
            built.0.scale = SIMD3<Float>(repeating: size)
            body.addChild(built.0)
            bmin = built.1.bboxMin * size; bmax = built.1.bboxMax * size
        } else {
            let fallback = ModelEntity(mesh: .generateSphere(radius: size * 0.3), materials: [FX.metal()])
            body.addChild(fallback)
        }
        root.addChild(body)
        let r = size * coreScale
        let eye = ModelEntity(mesh: .generateSphere(radius: r), materials: [FX.glow(c)])
        eye.position = [0, bmin.y * 0.4, bmin.z * 0.45]
        let pupil = ModelEntity(mesh: .generateSphere(radius: r * 0.5), materials: [FX.glow(.white)])
        pupil.position = eye.position + SIMD3<Float>(0, 0, -r * 0.6)
        root.addChild(eye); root.addChild(pupil)
        // engines: glow sprites at the back
        let engines = Entity()
        engines.name = "engines"
        for x: Float in [-0.18, 0.18] {
            let g = ModelEntity(mesh: .generateSphere(radius: size * 0.05), materials: [FX.glow(.white, alpha: 0.95)])
            let h = ModelEntity(mesh: .generateSphere(radius: size * 0.09), materials: [FX.glow(c, alpha: 0.4)])
            g.position = [x * (bmax.x - bmin.x), 0, bmax.z * 0.9]
            h.position = g.position
            engines.addChild(g); engines.addChild(h)
        }
        root.addChild(engines)
        // engine glow casts real light (lights the floor and the drone's own hull in AR)
        if size > 1 {
            let glow = PointLight()
            glow.light.color = c
            glow.light.intensity = 14000
            glow.light.attenuationRadius = 2.2
            glow.position = [0, 0, bmax.z * 0.9]
            engines.addChild(glow)
        }
        let hit = ModelEntity(mesh: .generateSphere(radius: size * 0.42), materials: [FX.glow(.white, alpha: 0.45)])
        hit.scale = [1, 0.45, 1]
        hit.isEnabled = false
        root.addChild(hit)
        return Parts(root: root, spinner: nil, eye: eye, flashTargets: [], body: body, hitGlow: hit, engines: engines,
                     radius: max(0.12, (bmax.x - bmin.x + bmax.z - bmin.z) * 0.25))
    }

    static func drone(_ kind: DroneKind) -> Parts {
        let l = look(kind)
        var p = craft(model: l.model, size: l.size, color: UIColor(hex: kind.hex), coreScale: 0.075)
        if kind == .bastion {
            // light shield ring in front
            let ring = beadRing(radius: l.size * 0.45, count: 18, bead: 0.008, color: UIColor(hex: kind.hex))
            ring.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            ring.position = [0, 0, -l.size * 0.45]
            let holder = Entity(); holder.addChild(ring)
            p.root.addChild(holder)
            p.spinner = holder
        }
        return p
    }

    static func boss(_ kind: BossKind) -> Parts {
        let l = look(kind)
        let c = UIColor(hex: kind.hex)
        var p = craft(model: l.model, size: l.size, color: c, coreScale: 0.07)
        let spin = Entity()
        let r1 = beadRing(radius: l.size * 0.62, count: 30, bead: 0.012, color: c)
        let r2 = beadRing(radius: l.size * 0.7, count: 36, bead: 0.009, color: .white, alpha: 0.85)
        r2.orientation = simd_quatf(angle: .pi / 2.6, axis: [1, 0, 0])
        spin.addChild(r1); spin.addChild(r2)
        p.root.addChild(spin)
        p.spinner = spin
        return p
    }

    static func orb(color: UIColor) -> Entity {
        let e = Entity()
        e.addChild(ModelEntity(mesh: .generateSphere(radius: 0.045), materials: [FX.glow(.white)]))
        e.addChild(ModelEntity(mesh: .generateSphere(radius: 0.075), materials: [FX.glow(color, alpha: 0.5)]))
        return e
    }

    /// A collectable power-up: glowing core in a spinning cage of light, colour-coded by type, with its own light.
    static func powerUp(_ kind: PowerUp) -> Entity {
        let c = UIColor(hex: kind.hex)
        let e = Entity()
        var shell = PhysicallyBasedMaterial()
        shell.baseColor = .init(tint: UIColor(white: 0.12, alpha: 1))
        shell.metallic = .init(floatLiteral: 1)
        shell.roughness = .init(floatLiteral: 0.22)
        shell.emissiveColor = .init(color: c)
        shell.emissiveIntensity = 0.6
        let core = ModelEntity(mesh: .generateBox(size: 0.07, cornerRadius: 0.018), materials: [shell])
        core.orientation = simd_quatf(angle: .pi / 4, axis: simd_normalize(SIMD3<Float>(1, 1, 0)))
        e.addChild(core)
        e.addChild(ModelEntity(mesh: .generateSphere(radius: 0.03), materials: [FX.glow(.white)]))
        e.addChild(ModelEntity(mesh: .generateSphere(radius: 0.085), materials: [FX.glow(c, alpha: 0.28)]))
        let r1 = beadRing(radius: 0.11, count: 16, bead: 0.008, color: c)
        let r2 = beadRing(radius: 0.11, count: 16, bead: 0.008, color: .white, alpha: 0.8)
        r2.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        e.addChild(r1); e.addChild(r2)
        let l = PointLight()
        l.light.color = c
        l.light.intensity = 6000
        l.light.attenuationRadius = 0.8
        e.addChild(l)
        return e
    }

    static func ring(color: UIColor) -> Entity {
        let e = Entity()
        let r = beadRing(radius: 0.22, count: 24, bead: 0.018, color: color)
        r.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        e.addChild(r)
        let center = ModelEntity(mesh: .generateSphere(radius: 0.05), materials: [FX.glow(.white, alpha: 0.9)])
        e.addChild(center)
        return e
    }

    static func buddy() -> Entity {
        let e = Entity()
        if let built = ModelLibrary.entity("ship_challenger") {
            built.0.scale = SIMD3<Float>(repeating: 0.2)
            e.addChild(built.0)
        } else {
            e.addChild(ModelEntity(mesh: .generateSphere(radius: 0.035), materials: [FX.metal()]))
        }
        let r = beadRing(radius: 0.08, count: 10, bead: 0.006, color: UIColor(hex: 0x4DFFB0))
        e.addChild(r)
        return e
    }

    /// A small rotating hologram of a player's weapon, shown over their beacon.
    static func weaponHologram(_ b: Blaster, skin: WeaponSkin?) -> Entity? {
        guard let built = ModelLibrary.entity(b.model, skin: skin) else { return nil }
        let holder = Entity()
        holder.name = "holo"
        let len = max(0.01, built.1.bboxMax.z - built.1.bboxMin.z)
        built.0.scale = SIMD3<Float>(repeating: 0.22 / len)
        holder.addChild(built.0)
        return holder
    }

    /// A glowing beacon that floats over a linked phone or a detected badge.
    static func beacon(color: UIColor, name: String) -> (root: Entity, ring: Entity, label: ModelEntity) {
        let root = Entity()
        let ring = beadRing(radius: 0.16, count: 22, bead: 0.012, color: color)
        let holder = Entity(); holder.addChild(ring)
        holder.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        root.addChild(holder)
        let halo = ModelEntity(mesh: .generateSphere(radius: 0.09), materials: [FX.glow(color, alpha: 0.22)])
        root.addChild(halo)
        let label = ModelEntity(mesh: .generateText(name, extrusionDepth: 0.002, font: .systemFont(ofSize: 0.05, weight: .heavy), containerFrame: .zero, alignment: .center, lineBreakMode: .byTruncatingTail),
                                materials: [FX.glow(.white)])
        let b = label.visualBounds(relativeTo: nil)
        label.position = [-(b.extents.x / 2), 0.2, 0]
        let labelHolder = Entity(); labelHolder.name = "label"; labelHolder.addChild(label)
        root.addChild(labelHolder)
        return (root, holder, label)
    }
}
