import RealityKit
import UIKit

/// Builds drones and bosses from baked CC0 PBR models (tevy.dev: quad-rotor recon drone, spherical sentry drone,
/// bipedal combat mech) with spinning rotors, emissive lights, a glowing weak point, hit flash and break-apart wrecks.
enum DroneFactory {
    /// Decorative always-on lights (boss engines, defend core, power-ups): only at full effects level (build 7).
    static var dynamicLights = true
    /// Every model solo can spawn (drones and bosses), loaded on the loading screen.
    static let soloModels = ModelLibrary.droneIDs

    struct Parts {
        let root: Entity
        var spinner: Entity?     // rotates every frame
        let eye: ModelEntity     // weak point (core)
        let flashTargets: [ModelEntity]
        var body: Entity? = nil
        var hitGlow: Entity? = nil
        var engines: Entity? = nil
        var radius: Float = 0.15
        /// Rotor hubs that spin every frame (quad drones).
        var rotors: [Entity] = []
        /// Pieces that break off when it is destroyed (rotors, gimbal, arms); the hull is added last.
        var pieces: [Entity] = []
        /// Walks on the floor instead of flying (mech bosses). `halfHeight` = metres from feet to centre.
        var grounded = false
        var halfHeight: Float = 0
        /// Build 29: the visible model box in root space (hit test = what you see).
        var boxMin = SIMD3<Float>(-0.15, -0.15, -0.15)
        var boxMax = SIMD3<Float>(0.15, 0.15, 0.15)
    }

    private static func beadRing(radius: Float, count: Int, bead: Float, color: UIColor, alpha: CGFloat = 1) -> Entity {
        let ring = Entity()
        let mat = FX.glow(color, alpha: alpha)
        for i in 0..<count {
            let a = Float(i) / Float(count) * .pi * 2
            let b = ModelEntity(mesh: FX.sphere(bead), materials: [mat])
            b.position = SIMD3<Float>(cos(a) * radius, 0, sin(a) * radius)
            ring.addChild(b)
        }
        return ring
    }

    /// Which baked model plays each drone, and its size (largest horizontal extent) in metres.
    static func look(_ kind: DroneKind) -> (model: String, size: Float) {
        switch kind {
        case .mote: return ("d_quad", 0.5)
        case .dart: return ("d_quad", 0.36)
        case .bastion: return ("d_orb", 0.46)
        case .stinger: return ("d_quad", 0.44)
        case .seeker: return ("d_orb", 0.3)
        }
    }

    static func look(_ boss: BossKind) -> (model: String, size: Float) {
        switch boss {
        case .prismCore: return ("d_mech", 1.25)
        case .twinComets: return ("d_quad", 1.25)
        case .orbitMother: return ("d_orb", 1.05)
        case .eclipse: return ("d_mech", 1.45)
        case .glacierEye: return ("d_orb", 1.2)
        }
    }

    /// Shared build: the PBR model + a glowing weak point at its sensor, rotor blur discs, nav-light glow, hit flash.
    private static func craft(model: String, size: Float, color c: UIColor, coreScale: Float, boss: Bool = false) -> Parts {
        // build 27: enemies 1.3× bigger; build 29: drones and robots 1.7× (bosses keep 1.3×). Hits follow the box.
        let size = size * (boss ? HitBox29.bossScale : HitBox29.droneScale)
        let root = Entity()
        let body = Entity()
        body.name = "body"
        var bmin = SIMD3<Float>(-0.5, -0.1, -0.5), bmax = SIMD3<Float>(0.5, 0.1, 0.5)
        var eyePoint = SIMD3<Float>(0, 0, -0.4)
        var rotors: [Entity] = []
        var pieces: [Entity] = []
        var hull: Entity?
        if let built = ModelLibrary.entity(model) {
            built.0.scale = SIMD3<Float>(repeating: size)
            body.addChild(built.0)
            hull = built.0
            bmin = built.1.bboxMin * size; bmax = built.1.bboxMax * size
            eyePoint = built.1.muzzle * size
            for ch in built.0.children {
                if ch.name.hasPrefix("rotor") {
                    rotors.append(ch)
                    // motion-blur disc over the spinning blades
                    let blur = ModelEntity(mesh: FX.planeXZ(), materials: [FX.glow(UIColor(white: 0.85, alpha: 1), alpha: 0.10)])
                    blur.scale = SIMD3<Float>(0.36, 1, 0.36)
                    blur.position = [0, 0.012, 0]
                    ch.addChild(blur)
                    pieces.append(ch)
                } else if ch.name == "gimbal" || ch.name.hasPrefix("arm") {
                    pieces.append(ch)
                }
            }
        } else {
            let fallback = ModelEntity(mesh: FX.sphere(size * 0.3), materials: [FX.metal()])
            body.addChild(fallback)
            hull = fallback
        }
        root.addChild(body)
        let r = size * coreScale
        // weak point: a soft glow on the sensor / lens (the model's own emissive eye stays visible inside it)
        // build 21: the weak point is a small crisp lens light (the big soft glow read as a pink blob under the drone)
        let eye = ModelEntity(mesh: FX.sphere(r * 0.45), materials: [FX.glow(c, alpha: 0.8)])
        eye.position = eyePoint
        let pupil = ModelEntity(mesh: FX.sphere(r * 0.22), materials: [FX.glow(.white, alpha: 0.95)])
        pupil.position = eyePoint + SIMD3<Float>(0, 0, -r * 0.4)
        root.addChild(eye); root.addChild(pupil)
        // engines: a faint downwash glow under the hull (pulses with the thrust)
        let engines = Entity()
        engines.name = "engines"
        // build 21: no coloured downwash disc under the hull any more (it was the pink blob the owner saw)
        root.addChild(engines)
        if size > 1 {
            let glow = PointLight()
            glow.name = "dynLight"
            glow.isEnabled = dynamicLights
            glow.light.color = c
            glow.light.intensity = 12000
            glow.light.attenuationRadius = 2.0
            glow.position = [0, bmin.y * 0.6, 0]
            engines.addChild(glow)
        }
        // hit flash: a thin bright shell fitted to the hull
        let hit = ModelEntity(mesh: FX.sphere(0.5), materials: [FX.glow(.white, alpha: 0.32)])
        hit.scale = SIMD3<Float>(bmax.x - bmin.x, bmax.y - bmin.y, bmax.z - bmin.z) * 1.05
        hit.position = (bmin + bmax) / 2
        hit.isEnabled = false
        root.addChild(hit)
        if let hull { pieces.append(hull) }
        var p = Parts(root: root, spinner: nil, eye: eye, flashTargets: [], body: body, hitGlow: hit, engines: engines,
                      radius: max(0.12, (bmax.x - bmin.x + bmax.z - bmin.z) * 0.25))
        p.rotors = rotors
        p.pieces = pieces
        p.boxMin = simd_min(bmin, eyePoint - SIMD3<Float>(repeating: r * 0.5))
        p.boxMax = simd_max(bmax, eyePoint + SIMD3<Float>(repeating: r * 0.5))
        if model == "d_mech" {
            p.grounded = true
            p.halfHeight = -bmin.y
        }
        return p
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
        var p = craft(model: l.model, size: l.size, color: c, coreScale: 0.07, boss: true)
        let spin = Entity()
        if p.grounded {
            lamassu(&p, size: l.size)
            // a light ring on the floor around the walker's feet (spins flat)
            spin.position = [0, -p.halfHeight + 0.01, 0]
            spin.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
            let flat = Entity()
            flat.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            flat.addChild(beadRing(radius: l.size * 0.55, count: 36, bead: 0.011, color: c))
            spin.addChild(flat)
        } else {
            let r1 = beadRing(radius: l.size * 0.62, count: 30, bead: 0.012, color: c)
            let r2 = beadRing(radius: l.size * 0.7, count: 36, bead: 0.009, color: .white, alpha: 0.85)
            r2.orientation = simd_quatf(angle: .pi / 2.6, axis: [1, 0, 0])
            spin.addChild(r1); spin.addChild(r2)
        }
        p.root.addChild(spin)
        p.spinner = spin
        return p
    }

    /// Build 9: the walking boss becomes a Lamassu-inspired winged guardian (original stylisation): gold + lapis
    /// finish on the existing mech and two feathered wing plates on its shoulders. Built once at load time.
    private static func lamassu(_ p: inout Parts, size: Float) {
        func gild(_ e: Entity) {
            if let m = e as? ModelEntity, var mats = m.model?.materials {
                for i in mats.indices {
                    if var pbr = mats[i] as? PhysicallyBasedMaterial {
                        pbr.baseColor.tint = i % 3 == 2 ? UIColor(hex: 0x2A4FC0) : UIColor(hex: 0xE8B85A)
                        pbr.metallic = .init(floatLiteral: 0.95)
                        pbr.roughness = .init(floatLiteral: 0.32)
                        mats[i] = pbr
                    }
                }
                m.model?.materials = mats
            }
            for c in e.children { gild(c) }
        }
        if let b = p.body { gild(b) }
        guard let tex = ModelLibrary.texture("boss_wing") else { return }
        var wingMat = PhysicallyBasedMaterial()
        wingMat.baseColor = .init(tint: .white, texture: MaterialParameters.Texture(tex))
        wingMat.metallic = .init(floatLiteral: 0.8)
        wingMat.roughness = .init(floatLiteral: 0.35)
        wingMat.blending = .transparent(opacity: .init(floatLiteral: 1))
        wingMat.opacityThreshold = 0.5
        wingMat.faceCulling = .none
        let h = p.halfHeight > 0 ? p.halfHeight : size * 0.5
        for side: Float in [-1, 1] {
            let w = ModelEntity(mesh: .generatePlane(width: size * 0.62, height: size * 0.42), materials: [wingMat])
            w.name = "wing"
            w.position = [side * size * 0.3, h * 0.55, size * 0.12]
            w.orientation = simd_quatf(angle: side * 0.55, axis: [0, 1, 0]) * simd_quatf(angle: -0.25, axis: [1, 0, 0])
            p.body?.addChild(w)
        }
    }

    /// Defend the Core: a light core on a metal plinth (stands on the real floor). Child "spin" turns slowly.
    static func defenceCore() -> Entity {
        let e = Entity()
        e.name = "defenceCore"
        // build 24: no dark metal block under the crystal (on camera it read as a black cube blocking the view);
        // a thin light disc on the floor instead, and the crystal floats lower
        let base = ModelEntity(mesh: FX.box(0.36, 0.012, 0.36, corner: 0.006), materials: [FX.glow(UIColor(hex: 0x3DF5FF), alpha: 0.28)])
        base.position.y = 0.006
        e.addChild(base)
        let spin = Entity()
        spin.name = "spin"
        spin.position.y = 0.34
        let crystal = ModelEntity(mesh: FX.box(0.15, 0.15, 0.15, corner: 0.012), materials: [coreMaterial(frac: 1)])
        crystal.name = "crystal"
        crystal.orientation = simd_quatf(angle: .pi / 4, axis: [1, 0, 0]) * simd_quatf(angle: .pi / 4, axis: [0, 0, 1])
        spin.addChild(crystal)
        spin.addChild(ModelEntity(mesh: FX.sphere(0.16), materials: [FX.glow(UIColor(hex: 0x3DF5FF), alpha: 0.18)]))
        let ring = beadRing(radius: 0.24, count: 20, bead: 0.01, color: UIColor(hex: 0x3DF5FF))
        spin.addChild(ring)
        e.addChild(spin)
        e.addChild(beadRing(radius: 0.34, count: 28, bead: 0.008, color: UIColor(hex: 0x3DF5FF), alpha: 0.8))
        let l = PointLight()
        l.name = "dynLight"
        l.isEnabled = dynamicLights
        l.light.color = UIColor(hex: 0x3DF5FF)
        l.light.intensity = 9000
        l.light.attenuationRadius = 1.6
        l.position.y = 0.5
        e.addChild(l)
        return e
    }

    private static func coreMaterial(frac: Float) -> PhysicallyBasedMaterial {
        let k = CGFloat(max(0, min(1, frac)))
        let c = UIColor(red: 1 - 0.76 * k, green: 0.29 + 0.67 * k, blue: 0.29 + 0.71 * k, alpha: 1)   // red -> cyan
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(white: 0.05, alpha: 1))
        m.emissiveColor = .init(color: c)
        m.emissiveIntensity = 2.2
        m.roughness = .init(floatLiteral: 0.1)
        return m
    }

    /// The core's crystal turns from cyan to red as it loses integrity.
    static func flashCore(_ e: Entity, frac: Float) {
        if let c = e.findEntity(named: "crystal") as? ModelEntity { c.model?.materials = [coreMaterial(frac: frac)] }
    }

    static func orb(color: UIColor) -> Entity {
        let e = Entity()
        e.addChild(ModelEntity(mesh: FX.sphere(0.045), materials: [FX.glow(.white)]))
        e.addChild(ModelEntity(mesh: FX.sphere(0.075), materials: [FX.glow(color, alpha: 0.5)]))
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
        let core = ModelEntity(mesh: FX.box(0.07, 0.07, 0.07, corner: 0.018), materials: [shell])
        core.orientation = simd_quatf(angle: .pi / 4, axis: simd_normalize(SIMD3<Float>(1, 1, 0)))
        e.addChild(core)
        e.addChild(ModelEntity(mesh: FX.sphere(0.03), materials: [FX.glow(.white)]))
        e.addChild(ModelEntity(mesh: FX.sphere(0.085), materials: [FX.glow(c, alpha: 0.28)]))
        let r1 = beadRing(radius: 0.11, count: 16, bead: 0.008, color: c)
        let r2 = beadRing(radius: 0.11, count: 16, bead: 0.008, color: .white, alpha: 0.8)
        r2.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        e.addChild(r1); e.addChild(r2)
        let l = PointLight()
        l.name = "dynLight"
        l.isEnabled = dynamicLights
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
        let center = ModelEntity(mesh: FX.sphere(0.05), materials: [FX.glow(.white, alpha: 0.9)])
        e.addChild(center)
        return e
    }

    static func buddy() -> Entity {
        let e = Entity()
        if let built = ModelLibrary.entity("d_orb") {
            built.0.scale = SIMD3<Float>(repeating: 0.14)
            e.addChild(built.0)
        } else {
            e.addChild(ModelEntity(mesh: FX.sphere(0.035), materials: [FX.metal()]))
        }
        let r = beadRing(radius: 0.08, count: 10, bead: 0.006, color: UIColor(hex: 0x4DFFB0))
        e.addChild(r)
        return e
    }

    /// A small rotating hologram of a player's weapon, shown over their beacon.
    static func weaponHologram(_ b: Blaster, skin: WeaponSkin?) -> Entity? {
        guard let built = ModelLibrary.entity(b.gearKey, skin: skin, shader: false) else { return nil }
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
        let halo = ModelEntity(mesh: FX.sphere(0.09), materials: [FX.glow(color, alpha: 0.22)])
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

// MARK: - Build 24: robot bots + floor pads

extension DroneFactory {
    /// A humanoid sci-fi robot (the walking mech model at person scale, clearly a machine). Enemies glow red,
    /// allies cyan, with a team ring on the floor around the feet. `size` = largest horizontal extent in metres.
    static func robot(ally: Bool, size: Float = Arena25.robotSize) -> Parts {   // build 25: 0.58 m (was 0.8)
        let c = UIColor(hex: ally ? 0x3DF5FF : 0xFF3B3B)
        var p = craft(model: "d_mech", size: size, color: c, coreScale: 0.09)
        let ring = beadRing(radius: size * 0.42, count: 22, bead: 0.008, color: c, alpha: 0.9)
        ring.position = [0, -p.halfHeight + 0.012, 0]
        p.root.addChild(ring)
        return p
    }

    /// A glowing pad on the floor (zone, base, weapon pickup).
    static func floorPad(color: UIColor, radius: Float) -> Entity {
        let e = Entity()
        e.addChild(beadRing(radius: radius, count: max(16, Int(radius * 40)), bead: 0.012, color: color))
        let inner = beadRing(radius: radius * 0.6, count: max(10, Int(radius * 24)), bead: 0.008, color: color, alpha: 0.6)
        inner.name = "spin"
        e.addChild(inner)
        if let t = ModelLibrary.texture("fx_floor") {
            let disc = ModelEntity(mesh: .generatePlane(width: radius * 2.2, depth: radius * 2.2), materials: [FX.sprite(t, color: color, alpha: 0.55)])
            disc.position.y = 0.002
            e.addChild(disc)
        }
        return e
    }
}
