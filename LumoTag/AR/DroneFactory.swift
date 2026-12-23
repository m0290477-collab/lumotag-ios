import RealityKit
import UIKit

/// Builds the original drone and boss models from simple shapes: dark metal shells, glowing cores and bead halos.
enum DroneFactory {
    struct Parts {
        let root: Entity
        let spinner: Entity?     // rotates every frame
        let eye: ModelEntity     // weak point (core)
        let flashTargets: [ModelEntity]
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

    static func drone(_ kind: DroneKind) -> Parts {
        let c = UIColor(hex: kind.hex)
        let r = kind.radius
        let root = Entity()
        var flash: [ModelEntity] = []
        let eye = ModelEntity(mesh: .generateSphere(radius: r * 0.42), materials: [FX.glow(c)])
        let pupil = ModelEntity(mesh: .generateSphere(radius: r * 0.2), materials: [FX.glow(.white)])
        var spinner: Entity? = nil

        switch kind {
        case .mote:
            let body = ModelEntity(mesh: .generateSphere(radius: r * 0.85), materials: [FX.metal()])
            root.addChild(body); flash.append(body)
            let ring = beadRing(radius: r * 1.35, count: 14, bead: r * 0.09, color: c)
            root.addChild(ring); spinner = ring
            eye.position = [0, 0, -r * 0.62]
        case .dart:
            let body = ModelEntity(mesh: .generateBox(width: r * 0.7, height: r * 0.45, depth: r * 2.2, cornerRadius: r * 0.2), materials: [FX.metal()])
            root.addChild(body); flash.append(body)
            for s: Float in [-1, 1] {
                let fin = ModelEntity(mesh: .generateBox(width: r * 1.8, height: r * 0.06, depth: r * 0.7, cornerRadius: r * 0.02), materials: [FX.glow(c, alpha: 0.85)])
                fin.position = [s * r * 1.1, 0, r * 0.35]
                root.addChild(fin)
            }
            eye.position = [0, 0, -r * 1.05]
        case .bastion:
            let body = ModelEntity(mesh: .generateSphere(radius: r * 0.8), materials: [FX.metal(UIColor(hex: 0x23263A))])
            root.addChild(body); flash.append(body)
            let plate = ModelEntity(mesh: .generateBox(width: r * 1.9, height: r * 1.5, depth: r * 0.08, cornerRadius: r * 0.03), materials: [FX.glow(c, alpha: 0.32)])
            plate.position = [0, 0, -r * 1.05]
            root.addChild(plate)
            let ring = beadRing(radius: r * 1.1, count: 18, bead: r * 0.06, color: c)
            ring.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            let holder = Entity(); holder.addChild(ring)
            root.addChild(holder); spinner = holder
            eye.position = [0, r * 0.45, -r * 0.7]
        case .stinger:
            let body = ModelEntity(mesh: .generateSphere(radius: r * 0.75), materials: [FX.metal()])
            root.addChild(body); flash.append(body)
            let spikes = Entity()
            for i in 0..<3 {
                let a = Float(i) / 3 * .pi * 2
                let s = ModelEntity(mesh: .generateBox(width: r * 0.16, height: r * 0.16, depth: r * 1.5, cornerRadius: r * 0.05), materials: [FX.glow(c, alpha: 0.9)])
                s.position = [cos(a) * r * 0.9, sin(a) * r * 0.9, r * 0.2]
                s.look(at: [cos(a) * r * 3, sin(a) * r * 3, r * 0.2], from: s.position, relativeTo: nil)
                spikes.addChild(s)
            }
            root.addChild(spikes); spinner = spikes
            eye.position = [0, 0, -r * 0.55]
        case .seeker:
            let body = ModelEntity(mesh: .generateBox(size: r * 1.25, cornerRadius: r * 0.18), materials: [FX.metal(UIColor(hex: 0x2A2016))])
            body.orientation = simd_quatf(angle: .pi / 4, axis: simd_normalize(SIMD3<Float>(1, 1, 0)))
            let holder = Entity(); holder.addChild(body)
            root.addChild(holder); flash.append(body); spinner = holder
            let halo = ModelEntity(mesh: .generateSphere(radius: r * 1.15), materials: [FX.glow(c, alpha: 0.18)])
            root.addChild(halo)
            eye.position = [0, 0, -r * 0.8]
        }
        pupil.position = eye.position + SIMD3<Float>(0, 0, -r * 0.3)
        root.addChild(eye)
        root.addChild(pupil)
        return Parts(root: root, spinner: spinner, eye: eye, flashTargets: flash)
    }

    static func boss(_ kind: BossKind) -> Parts {
        let c = UIColor(hex: kind.hex)
        let r: Float = 0.34
        let root = Entity()
        let body = ModelEntity(mesh: .generateSphere(radius: r * 0.8), materials: [FX.metal(UIColor(hex: 0x141626))])
        root.addChild(body)
        let shell = ModelEntity(mesh: .generateSphere(radius: r), materials: [FX.glow(c, alpha: 0.16)])
        root.addChild(shell)
        let spin = Entity()
        let r1 = beadRing(radius: r * 1.5, count: 28, bead: 0.016, color: c)
        let r2 = beadRing(radius: r * 1.8, count: 34, bead: 0.012, color: .white, alpha: 0.85)
        r2.orientation = simd_quatf(angle: .pi / 2.6, axis: [1, 0, 0])
        spin.addChild(r1); spin.addChild(r2)
        switch kind {
        case .twinComets:
            for s: Float in [-1, 1] {
                let m = ModelEntity(mesh: .generateSphere(radius: r * 0.38), materials: [FX.glow(c)])
                m.position = [s * r * 2.2, 0, 0]
                spin.addChild(m)
            }
        case .orbitMother:
            for i in 0..<4 {
                let a = Float(i) / 4 * .pi * 2
                let m = ModelEntity(mesh: .generateSphere(radius: r * 0.2), materials: [FX.metal()])
                m.position = [cos(a) * r * 2.3, sin(a) * r * 0.4, sin(a) * r * 2.3]
                let g = ModelEntity(mesh: .generateSphere(radius: r * 0.1), materials: [FX.glow(c)])
                g.position = m.position + SIMD3<Float>(0, 0, -r * 0.18)
                spin.addChild(m); spin.addChild(g)
            }
        case .eclipse:
            let disc = ModelEntity(mesh: .generateSphere(radius: r * 1.7), materials: [FX.glow(c, alpha: 0.25)])
            disc.scale = [1, 0.03, 1]
            spin.addChild(disc)
        case .glacierEye:
            for i in 0..<6 {
                let a = Float(i) / 6 * .pi * 2
                let shard = ModelEntity(mesh: .generateBox(width: 0.03, height: r * 1.1, depth: 0.03), materials: [FX.glow(.white, alpha: 0.85)])
                shard.position = [cos(a) * r * 1.3, 0, sin(a) * r * 1.3]
                spin.addChild(shard)
            }
        case .prismCore:
            for i in 0..<3 {
                let p = ModelEntity(mesh: .generateBox(size: r * 0.5, cornerRadius: 0.01), materials: [FX.glow(c, alpha: 0.6)])
                let a = Float(i) / 3 * .pi * 2
                p.position = [cos(a) * r * 1.9, 0.05, sin(a) * r * 1.9]
                p.orientation = simd_quatf(angle: .pi / 4, axis: [0, 1, 0])
                spin.addChild(p)
            }
        }
        root.addChild(spin)
        let eye = ModelEntity(mesh: .generateSphere(radius: r * 0.36), materials: [FX.glow(c)])
        eye.position = [0, 0, -r * 0.78]
        let pupil = ModelEntity(mesh: .generateSphere(radius: r * 0.17), materials: [FX.glow(.white)])
        pupil.position = [0, 0, -r * 1.0]
        root.addChild(eye); root.addChild(pupil)
        return Parts(root: root, spinner: spin, eye: eye, flashTargets: [body])
    }

    static func orb(color: UIColor) -> Entity {
        let e = Entity()
        e.addChild(ModelEntity(mesh: .generateSphere(radius: 0.045), materials: [FX.glow(.white)]))
        e.addChild(ModelEntity(mesh: .generateSphere(radius: 0.075), materials: [FX.glow(color, alpha: 0.5)]))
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
        e.addChild(ModelEntity(mesh: .generateSphere(radius: 0.035), materials: [FX.metal()]))
        let r = beadRing(radius: 0.06, count: 10, bead: 0.008, color: UIColor(hex: 0x4DFFB0))
        e.addChild(r)
        return e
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
