import Foundation
import RealityKit
import UIKit

/// Build 37 effects, all pooled (audit: b36 allocated up to ~45 new entities per kill). Every entity is made once,
/// parked disabled under the world anchor and reused; materials are cached per colour. Budgets come from the
/// quality tier and Settings > Graphics > Effects density.
final class FX37 {
    enum Kind: Int, CaseIterable { case spark, chunk, core, glow, flash, ring, smoke, decal, shield }
    private struct Live {
        let e: ModelEntity
        let kind: Kind
        var vel: SIMD3<Float>
        var life: Float
        let maxLife: Float
        let gravity: Bool
        let grow: Float
        let base: SIMD3<Float>
    }
    private let world: Entity
    private var free: [Kind: [ModelEntity]] = [:]
    private var made: [Kind: Int] = [:]
    private var live: [Live] = []
    private var decals: [Live] = []
    private var mats: [String: RealityKit.Material] = [:]

    init(world: Entity) {
        self.world = world
        for k in Kind.allCases { free[k] = []; made[k] = 0 }
    }

    private lazy var meshes: [Kind: MeshResource] = [
        .spark: .generateBox(size: 0.012),
        .chunk: .generateBox(size: [0.05, 0.02, 0.035], cornerRadius: 0.004),
        .core: .generateBox(size: [1, 1, 1]),
        .glow: .generateBox(size: [1, 1, 1]),
        .flash: .generateSphere(radius: 0.12),
        .ring: .generateSphere(radius: 0.5),
        .smoke: .generateSphere(radius: 0.1),
        .decal: .generatePlane(width: 0.055, depth: 0.055, cornerRadius: 0.0275),
        .shield: .generateSphere(radius: 0.5),
    ]
    /// How many of a kind may exist at most.
    private func cap(_ k: Kind) -> Int {
        switch k {
        case .spark: return 120
        case .chunk: return 40
        case .core, .glow: return 24
        case .flash, .ring, .shield: return 8
        case .smoke: return 16
        case .decal: return 10
        }
    }

    func prewarm() {
        let n: [Kind: Int] = [.spark: 40, .chunk: 12, .core: 6, .glow: 6, .flash: 3, .ring: 2, .smoke: 4, .decal: 6, .shield: 2]
        for (k, c) in n { for _ in 0..<c { if let e = make(k) { e.isEnabled = false; free[k]?.append(e) } } }
    }

    private func make(_ k: Kind) -> ModelEntity? {
        guard (made[k] ?? 0) < cap(k), let mesh = meshes[k] else { return nil }
        made[k, default: 0] += 1
        let e = ModelEntity(mesh: mesh, materials: [unlit([1, 1, 1], 1)])
        world.addChild(e)
        return e
    }

    private func take(_ k: Kind) -> ModelEntity? {
        if var list = free[k], let e = list.popLast() { free[k] = list; e.isEnabled = true; return e }
        // pool full: recycle the oldest live one of this kind
        if let i = live.firstIndex(where: { $0.kind == k }), (made[k] ?? 0) >= cap(k) {
            let e = live[i].e
            live.remove(at: i)
            return e
        }
        return make(k)
    }

    private func give(_ e: ModelEntity, _ k: Kind) {
        e.isEnabled = false
        free[k, default: []].append(e)
    }

    func unlit(_ c: SIMD3<Float>, _ opacity: Float) -> RealityKit.Material {
        let key = String(format: "%.2f,%.2f,%.2f,%.2f", c.x, c.y, c.z, opacity)
        if let m = mats[key] { return m }
        var m = UnlitMaterial(color: UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1))
        if opacity < 1 { m.blending = .transparent(opacity: .init(floatLiteral: opacity)) }
        mats[key] = m
        return m
    }
    private lazy var metal: RealityKit.Material = SimpleMaterial(color: UIColor(white: 0.16, alpha: 1), roughness: 0.4, isMetallic: true)

    private func spawn(_ k: Kind, at p: SIMD3<Float>, mat: RealityKit.Material, vel: SIMD3<Float> = .zero, life: Float, gravity: Bool = false,
                       grow: Float = 0, scale: SIMD3<Float> = [1, 1, 1], orient: simd_quatf? = nil) {
        guard let e = take(k) else { return }
        e.model?.materials = [mat]
        e.position = p
        e.scale = scale
        e.orientation = orient ?? simd_quatf(angle: Float.random(in: 0...6.28), axis: simd_normalize(SIMD3<Float>(Float.random(in: -1...1), 1, Float.random(in: -1...1))))
        live.append(Live(e: e, kind: k, vel: vel, life: life, maxLife: life, gravity: gravity, grow: grow, base: scale))
    }

    // MARK: effects

    func sparks(at p: SIMD3<Float>, count: Int, color: SIMD3<Float>) {
        let m = unlit(color, 1)
        for _ in 0..<max(0, count) {
            let v = simd_normalize(SIMD3<Float>(Float.random(in: -1...1), Float.random(in: -0.3...1), Float.random(in: -1...1))) * Float.random(in: 0.8...2.4)
            spawn(.spark, at: p, mat: m, vel: v, life: Float.random(in: 0.25...0.45), gravity: true)
        }
    }

    /// Bright core + glow sleeve (+ zig-zag for the arc gun), tapered as it fades.
    /// Build 39: tier weapons draw thicker, longer-lasting beams (Tiers.fxScale).
    var beamScale: Float = 1
    /// Build 40 laser trail (store cosmetic): the colour of the outer glow sleeve (nil = the beam colour).
    var trailColor: SIMD3<Float>?
    func beam(from a: SIMD3<Float>, to b: SIMD3<Float>, color c: SIMD3<Float>, style: BeamStyle) {
        let d = b - a
        let len = simd_length(d)
        guard len > 0.01 else { return }
        var width: Float, life: Float
        switch style {
        case .rail: width = 0.012; life = 0.16
        case .pulse: width = 0.02; life = 0.07
        case .cannon: width = 0.05; life = 0.14
        case .heavy: width = 0.03; life = 0.1
        case .rapid: width = 0.012; life = 0.06
        default: width = 0.018; life = 0.08
        }
        width *= beamScale
        life *= min(1.5, 0.8 + beamScale * 0.2)
        let coreC = c * 0.35 + SIMD3<Float>(repeating: 0.65)
        if style == .arc {
            // lightning: 5 jittered segments
            var prev = a
            for i in 1...5 {
                var q = a + d * (Float(i) / 5)
                if i < 5 { q += SIMD3<Float>(Float.random(in: -0.06...0.06), Float.random(in: -0.06...0.06), Float.random(in: -0.06...0.06)) }
                segment(prev, q, coreC, c, width * 0.6, life)
                prev = q
            }
            return
        }
        segment(a, b, coreC, c, width, life)
    }

    private func segment(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ core: SIMD3<Float>, _ glow: SIMD3<Float>, _ w: Float, _ life: Float) {
        let d = b - a
        let len = simd_length(d)
        guard len > 0.005 else { return }
        let q = simd_quatf(from: [0, 0, 1], to: d / len)
        spawn(.core, at: (a + b) / 2, mat: unlit(core, 1), life: life, scale: [w * 0.35, w * 0.35, len], orient: q)
        spawn(.glow, at: (a + b) / 2, mat: unlit(trailColor ?? glow, 0.45), life: life * (trailColor == nil ? 1 : 1.35), scale: [w * 1.6, w * 1.6, len], orient: q)
    }

    func explode(at p: SIMD3<Float>, big: Bool, color: SIMD3<Float>, budget: Int) {
        spawn(.flash, at: p, mat: unlit(color * 0.5 + SIMD3<Float>(0.5, 0.35, 0.15), 0.9), life: 0.18, grow: big ? 9 : 5)
        spawn(.ring, at: p, mat: unlit(color, 0.55), life: 0.35, grow: big ? 6 : 3.5, scale: [0.1, 0.01, 0.1], orient: simd_quatf(angle: Float.random(in: -0.3...0.3), axis: [1, 0, 0]))
        sparks(at: p, count: budget * (big ? 2 : 1), color: color)
        // the drone breaks into real pieces
        for _ in 0..<(big ? 9 : 5) {
            let v = simd_normalize(SIMD3<Float>(Float.random(in: -1...1), Float.random(in: 0...1), Float.random(in: -1...1))) * Float.random(in: 0.6...1.8)
            spawn(.chunk, at: p, mat: metal, vel: v, life: Float.random(in: 0.7...1.1), gravity: true)
        }
        for _ in 0..<(big ? 4 : 2) {
            spawn(.smoke, at: p + SIMD3<Float>(Float.random(in: -0.1...0.1), 0, Float.random(in: -0.1...0.1)), mat: unlit([0.25, 0.25, 0.27], 0.35),
                  vel: [0, 0.25, 0], life: 0.9, grow: 3)
        }
    }

    /// Hex-shield ripple on a boss hit (a quick transparent pulse around it).
    func shield(at p: SIMD3<Float>, radius: Float, color: SIMD3<Float>) {
        spawn(.shield, at: p, mat: unlit(color, 0.22), life: 0.22, grow: 0, scale: SIMD3<Float>(repeating: radius * 2.2))
    }

    /// Scorch mark on a real surface (max 20, fade after 15 s).
    func scorch(at p: SIMD3<Float>, normal n: SIMD3<Float>, color: SIMD3<Float>) {
        if decals.count >= 10, let old = decals.first { give(old.e, .decal); decals.removeFirst() }
        guard let e = take(.decal) else { return }
        e.model?.materials = [unlit(color * 0.35 + SIMD3<Float>(repeating: 0.05), 0.45)]
        e.orientation = simd_quatf(from: [0, 1, 0], to: simd_normalize(n)) * simd_quatf(angle: Float.random(in: 0...6.28), axis: [0, 1, 0])
        e.position = p + simd_normalize(n) * 0.003
        let s = Float.random(in: 0.7...1.2)
        e.scale = SIMD3<Float>(repeating: s)
        decals.append(Live(e: e, kind: .decal, vel: .zero, life: 8, maxLife: 8, gravity: false, grow: 0, base: SIMD3<Float>(repeating: s)))
        sparks(at: p, count: 4, color: color)
    }

    func update(_ dt: Float) {
        var i = 0
        while i < live.count {
            live[i].life -= dt
            if live[i].life <= 0 { give(live[i].e, live[i].kind); live.remove(at: i); continue }
            var b = live[i]
            if b.gravity { b.vel.y -= 4.5 * dt }
            if b.vel != .zero { b.e.position += b.vel * dt }
            let k = b.life / b.maxLife
            switch b.kind {
            case .core, .glow:
                let flick: Float = b.kind == .glow ? 1 + 0.18 * sin(b.life * 220) : 1
                b.e.scale = SIMD3<Float>(b.base.x * k * flick, b.base.y * k * flick, b.base.z)
            case .flash, .smoke:
                b.e.scale = SIMD3<Float>(repeating: 0.3 + (1 - k) * b.grow * 0.2)
            case .ring:
                let r = 0.1 + (1 - k) * b.grow * 0.1
                b.e.scale = SIMD3<Float>(r, 0.012, r)
            case .shield:
                b.e.scale = b.base * (1 + (1 - k) * 0.15)
            case .spark, .chunk:
                b.e.scale = SIMD3<Float>(repeating: max(0.2, k))
            case .decal:
                break
            }
            live[i] = b
            i += 1
        }
        var j = 0
        while j < decals.count {
            decals[j].life -= dt
            if decals[j].life <= 0 { give(decals[j].e, .decal); decals.remove(at: j); continue }
            if decals[j].life < 1 { decals[j].e.scale = decals[j].base * max(0.05, decals[j].life) }
            j += 1
        }
    }

    func clear() {
        for l in live { give(l.e, l.kind) }
        for d in decals { give(d.e, .decal) }
        live.removeAll()
        decals.removeAll()
    }
}
