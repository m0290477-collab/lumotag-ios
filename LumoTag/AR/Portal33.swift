import RealityKit
import SwiftUI
import UIKit

// Build 33 (owner 2026-12-30: "a Babylonian gate opens in the real room", concept A restyled in obsidian & gold).
// When a match starts, an obsidian Ishtar-style gate stands on the real floor about 2 m ahead: two pillars and an
// arch with real depth (polished black stone, engraved gold cuneiform and rosettes, gold trim), a short opening
// sequence (~2.6 s, skippable) - a gold sigil draws on the floor, the gate rises, the two doors swing open and warm
// light spills onto the floor with gold motes - and then the drones come out through the doorway.
// Cost: 9 entities, 3 meshes and 3 materials built once on the loading screen and reused for every match; per frame
// only transforms change (alpha steps come from the cached sprite materials). No lights left on, no post-processing.

/// Opening sequence timing (pure; unit-tested).
enum PortalIntro33 {
    static let duration: Double = 2.6
    /// Enemies may come through once the doors are open this far into the sequence.
    static let spawnFrom: Double = 1.9

    static func smooth(_ x: Double) -> Double { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }
    static func easeOutCubic(_ x: Double) -> Double { let t = min(1, max(0, x)); return 1 - pow(1 - t, 3) }

    /// Floor sigil: draws in over the first half second, then stays faint.
    static func sigil(_ t: Double) -> (scale: Float, alpha: Float) {
        let k = smooth(t / 0.5)
        let a = t < 0.5 ? k : max(0.35, 1 - (t - 0.5) / 1.5 * 0.65)
        return (Float(0.35 + 0.65 * k), Float(a))
    }
    /// The gate rises from the floor (vertical scale of the stone).
    static func rise(_ t: Double) -> Float { Float(max(0.02, easeOutCubic((t - 0.25) / 1.1))) }
    /// The doors swing open (0 closed ... 1 fully open, ~100 degrees).
    static func doors(_ t: Double) -> Float { Float(smooth((t - 1.1) / 0.8)) }
    /// Warm light spilling out of the doorway onto the floor.
    static func spill(_ t: Double) -> Float { Float(smooth((t - 1.2) / 0.7)) }
    static func canSpawn(_ t: Double) -> Bool { t >= spawnFrom }
    static func done(_ t: Double) -> Bool { t >= duration }

    /// Where the gate stands: ~2 m straight ahead on the floor, closer only when a real wall is nearer (never inside
    /// it), never closer than 1.4 m. `wall` = distance to the first real surface straight ahead (nil = open room).
    static let ahead: Float = 2.0
    static func distance(wall: Float?) -> Float {
        guard let w = wall else { return ahead }
        return max(1.4, min(ahead, w - 0.6))
    }
    /// Floor height under the gate: the detected floor plane, or ~1.4 m under the phone when no plane is found yet.
    static func floorY(detected: Float?, cameraY: Float) -> Float { detected ?? (cameraY - 1.4) }
}

/// Gate dimensions in metres (gate frame: floor at y = 0, front faces +z).
enum PortalGate33 {
    static let innerR: Float = 0.42          // half the doorway width
    static let outerR: Float = 0.72          // outer edge of the pillars / arch
    static let spring: Float = 1.25          // height where the arch starts
    static let depth: Float = 0.34
    static var top: Float { spring + outerR }
    /// Centre of the doorway (where enemies come out), gate frame.
    static var doorCenter: SIMD3<Float> { SIMD3<Float>(0, spring * 0.62, 0.02) }
}

/// The gate. Same name and calls as the build-8/16 portal so the match code keeps working.
final class PortalFX {
    let root = Entity()
    private let rise = Entity()           // everything that grows out of the floor
    private let stone: ModelEntity
    private let trim: ModelEntity
    private let interior: ModelEntity
    private let vortex: ModelEntity
    private let glow: ModelEntity
    private let doorL = Entity(), doorR = Entity()
    private let sigil: ModelEntity
    private let spill: ModelEntity

    private var t: Double = -1
    private var closedAt: Double?
    private var flare: Float = 0
    private var sparkT: Float = 0
    private var burstDone = false
    private var boss = false
    private var shown: [ObjectIdentifier: Float] = [:]
    private(set) var radius: Float = 0.62
    private let color = UIColor(hex: 0xE2B04A)
    private static let bossColor = UIColor(hex: 0xFF5A3D)
    private static let gold = UIColor(hex: 0xD4AF5A)

    /// Seconds into the opening sequence (-1 = closed).
    var introTime: Double { t }
    var introRunning: Bool { t >= 0 && !PortalIntro33.done(t) && closedAt == nil }
    var isOpen: Bool { t >= 0 }
    var canSpawn: Bool { t >= 0 && closedAt == nil && PortalIntro33.canSpawn(t) }
    private var sizeK: Float { root.scale.x }
    /// Centre of the doorway in the content root (where enemies come out).
    var center: SIMD3<Float> { root.position + root.orientation.act(PortalGate33.doorCenter * max(0.001, sizeK)) }
    var normal: SIMD3<Float> { root.orientation.act(SIMD3<Float>(0, 0, 1)) }

    init(color: UIColor = UIColor(hex: 0xE2B04A), color2: UIColor = UIColor(hex: 0x8A6A2E)) {
        let meshes = PortalMesh33.build()
        stone = ModelEntity(mesh: meshes.stone, materials: [PortalLook33.stone])
        trim = ModelEntity(mesh: meshes.trim, materials: [PortalLook33.trim])
        interior = ModelEntity(mesh: meshes.opening, materials: [PortalLook33.interior])
        interior.position.z = -0.05
        let oc = PortalGate33.doorCenter
        func quad(_ tex: String, _ c: UIColor, _ a: Float, _ w: Float, _ h: Float, _ p: SIMD3<Float>) -> ModelEntity {
            let m = ModelEntity(mesh: FX.unitPlane, materials: [])
            if let tt = ModelLibrary.texture(tex) { m.model?.materials = [FX.sprite(tt, color: c, alpha: a)] }
            m.scale = SIMD3<Float>(w, h, 1)
            m.position = p
            return m
        }
        vortex = quad("portal_vortex", UIColor(hex: 0xC9963E), 0.0, 0.95, 0.95, SIMD3<Float>(0, oc.y + 0.1, -0.035))
        glow = quad("fx_glow", color, 0.0, 1.2, 1.5, SIMD3<Float>(0, oc.y + 0.1, -0.03))
        // floor pieces (do not grow with the stone)
        sigil = ModelEntity(mesh: FX.planeXZ(), materials: [])
        if let tt = ModelLibrary.texture("fx_ring") { sigil.model?.materials = [FX.sprite(tt, color: PortalFX.gold, alpha: 0)] }
        sigil.scale = SIMD3<Float>(1.9, 1, 1.9)
        sigil.position = SIMD3<Float>(0, 0.006, 0.12)
        spill = ModelEntity(mesh: FX.planeXZ(), materials: [])
        if let tt = ModelLibrary.texture("fx_glow") { spill.model?.materials = [FX.sprite(tt, color: color, alpha: 0)] }
        spill.scale = SIMD3<Float>(1.5, 1, 1.9)
        spill.position = SIMD3<Float>(0, 0.008, 0.85)
        // doors: each leaf hinges on its outer edge
        for (door, side) in [(doorL, Float(-1)), (doorR, Float(1))] {
            let leaf = ModelEntity(mesh: side < 0 ? meshes.leafL : meshes.leafR, materials: [PortalLook33.stone, PortalLook33.trim])
            door.addChild(leaf)
            door.position = SIMD3<Float>(side * PortalGate33.innerR, 0, 0.0)
        }
        for e in [interior, vortex, glow, stone, trim] { rise.addChild(e) }
        rise.addChild(doorL); rise.addChild(doorR)
        root.addChild(rise); root.addChild(sigil); root.addChild(spill)
        root.isEnabled = false
        // every fade step this gate uses, made now so nothing is created while it plays
        for (tex, c) in [("portal_vortex", UIColor(hex: 0xC9963E)), ("fx_glow", color), ("fx_glow", Self.bossColor), ("fx_ring", PortalFX.gold)] {
            guard let tt = ModelLibrary.texture(tex) else { continue }
            for i in 0...24 { _ = FX.sprite(tt, color: c, alpha: Float(i) / 24) }
        }
    }

    /// Build 33: stands the gate on the floor at `p` (content root, floor height), its front facing `normal`
    /// (horizontal, toward the player), and starts the opening sequence. `size` scales the whole gate (1 = 1.97 m).
    func open(at p: SIMD3<Float>, normal n0: SIMD3<Float>, radius r: Float = 0.62) {
        var n = n0; n.y = 0
        if simd_length(n) < 0.01 { n = SIMD3<Float>(0, 0, 1) }
        n = simd_normalize(n)
        radius = r
        root.position = p
        root.orientation = RoomDamage.align(n)
        let k = max(0.75, min(1.1, r / 0.62))
        root.scale = SIMD3<Float>(repeating: k)
        root.isEnabled = true
        t = 0
        closedAt = nil
        flare = 0
        burstDone = false
        boss = false
        apply(0)
        SFX.shared.play(.portal, volume: 0.9)
    }

    /// Skip the opening sequence: the gate is up and open at once.
    func skipIntro() { if t >= 0 && t < PortalIntro33.duration && closedAt == nil { t = PortalIntro33.duration; apply(t) } }

    func close() { if t >= 0 && closedAt == nil { closedAt = max(t, PortalIntro33.duration) ; if t < PortalIntro33.duration { t = PortalIntro33.duration } } }

    /// A drone came through: brief gold flare in the doorway.
    func pulse() { flare = min(1.4, flare + 0.6) }

    /// A new wave: the doorway flares; boss waves glow red-gold until the next wave.
    func wave(boss b: Bool) {
        boss = b
        flare = 1.4
    }

    private func setAlpha(_ e: ModelEntity, _ tex: String, _ c: UIColor, _ a: Float) {
        let s = FX.alphaStep(a)
        let key = ObjectIdentifier(e)
        if shown[key] == s, e.model?.materials.isEmpty == false { return }
        guard let tt = ModelLibrary.texture(tex) else { return }
        shown[key] = s
        e.model?.materials = [FX.sprite(tt, color: c, alpha: s)]
    }

    /// Pose of every part at sequence time `tt` (no materials are made: alpha steps come from the cache).
    private func apply(_ tt: Double) {
        let sg = PortalIntro33.sigil(tt)
        sigil.scale = SIMD3<Float>(1.9 * sg.scale, 1, 1.9 * sg.scale)
        setAlpha(sigil, "fx_ring", PortalFX.gold, sg.alpha * 0.85)
        let up = PortalIntro33.rise(tt)
        rise.scale = SIMD3<Float>(1, up, 1)
        let d = PortalIntro33.doors(tt)
        // the leaves swing outward, toward the player, like real gate doors
        doorL.orientation = simd_quatf(angle: -d * 1.75, axis: [0, 1, 0])
        doorR.orientation = simd_quatf(angle: d * 1.75, axis: [0, 1, 0])
        let sp = PortalIntro33.spill(tt)
        setAlpha(spill, "fx_glow", boss ? Self.bossColor : color, sp * 0.55)
        setAlpha(vortex, "portal_vortex", UIColor(hex: 0xC9963E), sp * 0.85)
    }

    /// Per frame. `arena` is used for the pooled motes.
    func update(dt: Float, arena: ArenaCore) {
        guard t >= 0 else { return }
        t += Double(dt)
        if let c = closedAt {
            // closing: the gate sinks back into the floor
            let k = min(1, (t - c) / PortalTimeline.closeTime)
            rise.scale = SIMD3<Float>(1, Float(max(0.02, 1 - k * k)), 1)
            setAlpha(spill, "fx_glow", color, Float(0.55 * (1 - k)))
            setAlpha(sigil, "fx_ring", PortalFX.gold, Float(0.3 * (1 - k)))
            if k >= 1 { root.isEnabled = false; t = -1; closedAt = nil }
            return
        }
        let k = sizeK
        if t <= PortalIntro33.duration + 0.05 { apply(min(t, PortalIntro33.duration)) }
        flare = max(0, flare - dt * 1.5)
        let tt = Float(t)
        vortex.orientation = simd_quatf(angle: -tt * 1.6, axis: [0, 0, 1])
        let breathe: Float = 1 + 0.04 * sin(tt * 3.0) + flare * 0.06
        vortex.scale = SIMD3<Float>(0.95 * breathe, 0.95 * breathe, 1)
        let open = PortalIntro33.spill(t)
        setAlpha(glow, "fx_glow", boss ? Self.bossColor : color, open * min(1, flare * 0.6 + (boss ? 0.4 : 0.18)))
        // the moment the doors part: a burst of gold motes and one short warm light (pooled; skipped when busy)
        if !burstDone && t >= 1.3 {
            burstDone = true
            let c = root.convert(position: PortalGate33.doorCenter, to: arena.root)
            arena.lightFlash(at: c + normal * 0.3, color: color, intensity: 45000, radius: 3, life: 0.6)
            if arena.perf.level >= 1 {
                for i in 0..<(arena.perf.level >= 2 ? 14 : 7) {
                    let a = Float(i) / 7 * .pi
                    let v = normal * Float.random(in: 0.5...1.1) + SIMD3<Float>(cos(a) * 0.4, Float.random(in: 0.3...0.9), 0)
                    arena.sprite("fx_flash", at: c, size: 0.035 * k, color: color, alpha: 0.95, life: 0.9, grow: 0.5, velocity: v)
                }
            }
        }
        // slow gold dust drifting up out of the doorway once it is open (none when the phone is busy)
        sparkT -= dt
        if open > 0.5, sparkT <= 0, arena.perf.level >= 1 {
            sparkT = arena.perf.level >= 2 ? 0.16 : 0.34
            let local = SIMD3<Float>(Float.random(in: -0.3...0.3), Float.random(in: 0.1...1.4), 0.05)
            let p = root.convert(position: local, to: arena.root)
            arena.sprite("fx_flash", at: p, size: 0.025 * k, color: boss ? Self.bossColor : color, alpha: 0.8, life: 1.1, grow: 0.3,
                         velocity: normal * 0.25 + SIMD3<Float>(0, 0.18, 0))
        }
    }
}

// MARK: - Meshes (built once)

private struct MeshBuild33 {
    var p: [SIMD3<Float>] = [], n: [SIMD3<Float>] = [], uv: [SIMD2<Float>] = [], idx: [UInt32] = []
    /// Quad a-b-c-d (any order around the face); flipped if needed so it faces `normal`.
    mutating func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, normal nn: SIMD3<Float>,
                       uv r: SIMD4<Float>) {
        let base = UInt32(p.count)
        p += [a, b, c, d]; n += [nn, nn, nn, nn]
        uv += [SIMD2<Float>(r.x, r.y), SIMD2<Float>(r.z, r.y), SIMD2<Float>(r.z, r.w), SIMD2<Float>(r.x, r.w)]
        if simd_dot(simd_cross(b - a, c - a), nn) >= 0 { idx += [base, base + 1, base + 2, base, base + 2, base + 3] }
        else { idx += [base, base + 2, base + 1, base, base + 3, base + 2] }
    }
    mutating func tri(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, normal nn: SIMD3<Float>, uvs: [SIMD2<Float>]) {
        let base = UInt32(p.count)
        p += [a, b, c]; n += [nn, nn, nn]; uv += uvs
        if simd_dot(simd_cross(b - a, c - a), nn) >= 0 { idx += [base, base + 1, base + 2] } else { idx += [base, base + 2, base + 1] }
    }
    /// Axis-aligned box; the front (+z) face gets `front` UVs, the others `plain`.
    mutating func box(min lo: SIMD3<Float>, max hi: SIMD3<Float>, front: SIMD4<Float>, plain: SIMD4<Float>) {
        let (x0, y0, z0, x1, y1, z1) = (lo.x, lo.y, lo.z, hi.x, hi.y, hi.z)
        quad([x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1], normal: [0, 0, 1], uv: front)
        quad([x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0], normal: [0, 0, -1], uv: plain)
        quad([x1, y0, z1], [x1, y0, z0], [x1, y1, z0], [x1, y1, z1], normal: [1, 0, 0], uv: plain)
        quad([x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0], normal: [-1, 0, 0], uv: plain)
        quad([x0, y1, z1], [x1, y1, z1], [x1, y1, z0], [x0, y1, z0], normal: [0, 1, 0], uv: plain)
        quad([x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1], normal: [0, -1, 0], uv: plain)
    }
    /// Half-ring band (the arch) from angle pi to 0 around (0, cy), radii r0...r1, depth z0...z1.
    /// `repeats`: how many times the front texture region runs along the band (keeps the rosettes round, not stretched).
    mutating func arch(cy: Float, r0: Float, r1: Float, z0: Float, z1: Float, segs: Int, front: SIMD4<Float>, plain: SIMD4<Float>, repeats: Int = 1) {
        let per = max(1, segs / max(1, repeats))
        for i in 0..<segs {
            let a0 = Float.pi * (1 - Float(i) / Float(segs)), a1 = Float.pi * (1 - Float(i + 1) / Float(segs))
            let c0 = SIMD2<Float>(cos(a0), sin(a0)), c1 = SIMD2<Float>(cos(a1), sin(a1))
            func P(_ c: SIMD2<Float>, _ r: Float, _ z: Float) -> SIMD3<Float> { SIMD3<Float>(c.x * r, cy + c.y * r, z) }
            let j = i % per
            let u0 = front.x + (front.z - front.x) * Float(j) / Float(per), u1 = front.x + (front.z - front.x) * Float(j + 1) / Float(per)
            // front face: v runs from the inner to the outer radius
            quad(P(c0, r0, z1), P(c1, r0, z1), P(c1, r1, z1), P(c0, r1, z1), normal: [0, 0, 1], uv: SIMD4(u0, front.y, u1, front.w))
            quad(P(c0, r1, z0), P(c1, r1, z0), P(c1, r0, z0), P(c0, r0, z0), normal: [0, 0, -1], uv: plain)
            let mid = (c0 + c1) / 2
            quad(P(c0, r1, z1), P(c1, r1, z1), P(c1, r1, z0), P(c0, r1, z0), normal: simd_normalize(SIMD3<Float>(mid.x, mid.y, 0)), uv: plain)
            quad(P(c0, r0, z0), P(c1, r0, z0), P(c1, r0, z1), P(c0, r0, z1), normal: simd_normalize(SIMD3<Float>(-mid.x, -mid.y, 0)), uv: plain)
        }
    }
    func mesh(_ name: String) -> MeshResource? {
        var d = MeshDescriptor(name: name)
        d.positions = MeshBuffers.Positions(p)
        d.normals = MeshBuffers.Normals(n)
        d.textureCoordinates = MeshBuffers.TextureCoordinates(uv)
        d.primitives = .triangles(idx)
        return try? MeshResource.generate(from: [d])
    }
}

enum PortalMesh33 {
    struct Meshes { let stone: MeshResource; let trim: MeshResource; let opening: MeshResource; let leafL: MeshResource; let leafR: MeshResource }
    // texture regions (u0, v0, u1, v1): pillar front panel, arch band, plain stone
    static let uvPillar = SIMD4<Float>(0.0, 0.0, 0.5, 1.0)
    static let uvArch = SIMD4<Float>(0.5, 0.5, 1.0, 1.0)
    static let uvPlain = SIMD4<Float>(0.55, 0.05, 0.95, 0.45)

    static func build() -> Meshes {
        let g = PortalGate33.self
        let zf = g.depth / 2, zb = -g.depth / 2
        var s = MeshBuild33()
        // plinth, two pillars, arch, lintel with five merlons
        s.box(min: [-g.outerR - 0.1, 0, zb - 0.06], max: [g.outerR + 0.1, 0.06, zf + 0.08], front: uvPlain, plain: uvPlain)
        for side: Float in [-1, 1] {
            let x0 = side < 0 ? -g.outerR : g.innerR, x1 = side < 0 ? -g.innerR : g.outerR
            s.box(min: [x0, 0.06, zb], max: [x1, g.spring, zf], front: uvPillar, plain: uvPlain)
        }
        s.arch(cy: g.spring, r0: g.innerR, r1: g.outerR, z0: zb, z1: zf, segs: 18, front: uvArch, plain: uvPlain, repeats: 6)
        // corner fill above the arch so the gate reads as a block with an arched doorway (two spandrels)
        for side: Float in [-1, 1] {
            let xa = side * g.outerR, ya = g.spring
            let top = g.spring + g.outerR
            s.tri([xa, ya, zf - 0.003], [xa, top, zf - 0.003], [side * 0.08, top, zf - 0.003], normal: [0, 0, 1], uvs: [SIMD2<Float>(0.6, 0.1), SIMD2<Float>(0.6, 0.4), SIMD2<Float>(0.9, 0.4)])
        }
        s.box(min: [-g.outerR - 0.06, g.top - 0.02, zb - 0.02], max: [g.outerR + 0.06, g.top + 0.12, zf + 0.02], front: uvPlain, plain: uvPlain)
        for i in 0..<5 {
            let x = -g.outerR + 0.06 + Float(i) * (2 * g.outerR - 0.12) / 4
            s.box(min: [x - 0.07, g.top + 0.12, zb], max: [x + 0.07, g.top + 0.26, zf], front: uvPlain, plain: uvPlain)
        }
        // gold trim: frame lines on the pillar fronts, the arch rims, the plinth edge and the lintel edge
        var t = MeshBuild33()
        let e: Float = 0.018, zt = zf + 0.004
        let u = SIMD4<Float>(0, 0, 1, 1)
        for side: Float in [-1, 1] {
            for x in [side * g.innerR, side * g.outerR] {
                t.box(min: [x - e, 0.06, zt - 0.006], max: [x + e, g.spring, zt + 0.006], front: u, plain: u)
            }
        }
        t.arch(cy: g.spring, r0: g.innerR - e, r1: g.innerR + e, z0: zt - 0.006, z1: zt + 0.006, segs: 18, front: u, plain: u)
        t.arch(cy: g.spring, r0: g.outerR - e, r1: g.outerR + e, z0: zt - 0.006, z1: zt + 0.006, segs: 18, front: u, plain: u)
        t.box(min: [-g.outerR - 0.1, 0.05, zf + 0.07], max: [g.outerR + 0.1, 0.075, zf + 0.09], front: u, plain: u)
        t.box(min: [-g.outerR - 0.06, g.top + 0.01, zf + 0.015], max: [g.outerR + 0.06, g.top + 0.035, zf + 0.03], front: u, plain: u)
        // the doorway shape (rectangle up to the spring line + half disc), for the dark interior
        var o = MeshBuild33()
        let r = g.innerR
        o.quad([-r, 0.06, 0], [r, 0.06, 0], [r, g.spring, 0], [-r, g.spring, 0], normal: [0, 0, 1], uv: SIMD4(0, 0, 1, 0.75))
        for i in 0..<18 {
            let a0 = Float.pi * Float(i) / 18, a1 = Float.pi * Float(i + 1) / 18
            o.tri([0, g.spring, 0], [cos(a0) * r, g.spring + sin(a0) * r, 0], [cos(a1) * r, g.spring + sin(a1) * r, 0], normal: [0, 0, 1],
                  uvs: [SIMD2<Float>(0.5, 0.75), SIMD2<Float>(0.5 + cos(a0) * 0.5, 0.75 + sin(a0) * 0.25), SIMD2<Float>(0.5 + cos(a1) * 0.5, 0.75 + sin(a1) * 0.25)])
        }
        return Meshes(stone: s.mesh("gate33_stone") ?? FX.unitPlane, trim: t.mesh("gate33_trim") ?? FX.unitPlane,
                   opening: o.mesh("gate33_opening") ?? FX.unitPlane, leafL: leaf(-1), leafR: leaf(1))
    }

    /// One door leaf (half the doorway, arched top), built from its hinge (x = 0) toward the middle, 4 cm thick,
    /// stone with two gold studs bands. Two parts: stone (part 0) and gold (part 1).
    private static func leaf(_ side: Float) -> MeshResource {
        let g = PortalGate33.self
        let w = g.innerR - 0.01, th: Float = 0.04
        var s = MeshBuild33()
        // hinge at x = 0, the leaf reaches toward the centre: for the left door (side -1) toward +x
        let dir: Float = side < 0 ? 1 : -1
        func X(_ k: Float) -> Float { dir * k * w }
        s.box(min: [min(X(0), X(1)), 0.07, -th], max: [max(X(0), X(1)), g.spring, 0], front: uvPillar, plain: uvPlain)
        // quarter-disc top
        let dz = SIMD3<Float>(0, 0, th)
        let cx = X(1)   // the arch centre is at the middle of the doorway, i.e. the free edge of the leaf
        for i in 0..<9 {
            let a0 = Float.pi / 2 * Float(i) / 9, a1 = Float.pi / 2 * Float(i + 1) / 9
            let p0 = SIMD3<Float>(cx - dir * cos(a0) * w, g.spring + sin(a0) * w, 0)
            let p1 = SIMD3<Float>(cx - dir * cos(a1) * w, g.spring + sin(a1) * w, 0)
            s.tri([cx, g.spring, 0], p0, p1, normal: [0, 0, 1], uvs: [SIMD2<Float>(0.6, 0.1), SIMD2<Float>(0.6, 0.4), SIMD2<Float>(0.9, 0.4)])
            s.tri(SIMD3<Float>(cx, g.spring, -th), p0 - dz, p1 - dz, normal: [0, 0, -1], uvs: [SIMD2<Float>(0.6, 0.1), SIMD2<Float>(0.6, 0.4), SIMD2<Float>(0.9, 0.4)])
            let nn = simd_normalize(SIMD3<Float>(-dir * cos((a0 + a1) / 2), sin((a0 + a1) / 2), 0))
            s.quad(p0, p1, p1 - dz, p0 - dz, normal: nn, uv: uvPlain)
        }
        var gd = MeshBuild33()
        let u = SIMD4<Float>(0, 0, 1, 1)
        for y in [Float(0.35), 0.8] {
            gd.box(min: [min(X(0.06), X(0.94)), y, 0.0], max: [max(X(0.06), X(0.94)), y + 0.03, 0.012], front: u, plain: u)
        }
        gd.box(min: [min(X(0.93), X(0.99)), 0.07, 0.0], max: [max(X(0.93), X(0.99)), g.spring, 0.012], front: u, plain: u)
        var d0 = MeshDescriptor(name: "gate33_leaf_s"), d1 = MeshDescriptor(name: "gate33_leaf_g")
        d0.positions = MeshBuffers.Positions(s.p); d0.normals = MeshBuffers.Normals(s.n); d0.textureCoordinates = MeshBuffers.TextureCoordinates(s.uv)
        d0.primitives = .triangles(s.idx); d0.materials = .allFaces(0)
        d1.positions = MeshBuffers.Positions(gd.p); d1.normals = MeshBuffers.Normals(gd.n); d1.textureCoordinates = MeshBuffers.TextureCoordinates(gd.uv)
        d1.primitives = .triangles(gd.idx); d1.materials = .allFaces(1)
        return (try? MeshResource.generate(from: [d0, d1])) ?? FX.unitPlane
    }
}

// MARK: - Materials (built once)

enum PortalLook33 {
    /// Polished black stone with engraved gold cuneiform and rosettes (the gold also glows a little).
    static let stone: PhysicallyBasedMaterial = {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(hex: 0x0E0E10))
        m.roughness = .init(floatLiteral: 0.2)
        m.metallic = .init(floatLiteral: 0.0)
        if let tex = PortalTexture33.make() {
            m.baseColor = .init(tint: .white, texture: .init(tex.base))
            m.emissiveColor = .init(color: .white, texture: .init(tex.glow))
            m.emissiveIntensity = 0.9
        }
        return m
    }()
    /// Gold trim (metal, with a faint glow so it never goes dark when room reflections are off).
    static let trim: PhysicallyBasedMaterial = {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(hex: 0xD4AF5A))
        m.metallic = .init(floatLiteral: 1.0)
        m.roughness = .init(floatLiteral: 0.3)
        m.emissiveColor = .init(color: UIColor(hex: 0x8A6A2E))
        m.emissiveIntensity = 0.45
        return m
    }()
    /// The doorway: near-black depth with a warm glow in the middle.
    static let interior: UnlitMaterial = {
        var m = UnlitMaterial(color: UIColor(hex: 0x050403))
        if let t = PortalTexture33.interior() { m.color = .init(tint: .white, texture: .init(t)) }
        return m
    }()
}

/// The gate's textures, drawn once in code (no asset files): 512 x 512, regions as in PortalMesh33. Patterns are
/// symmetric top-to-bottom so they read right whichever way the texture's v axis runs.
enum PortalTexture33 {
    static let size = 512

    private static func ctx() -> CGContext? {
        CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
    private static func rgb(_ v: UInt32, _ a: CGFloat = 1) -> CGColor {
        CGColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: a)
    }

    /// Gold engraving drawn into `c` (lines only), used for both the base colour (dim) and the glow (bright).
    private static func engrave(_ c: CGContext, gold: CGColor, wide: CGFloat) {
        c.setStrokeColor(gold); c.setFillColor(gold)
        // pillar panel (x 0..256): double border, rosettes at both ends, cuneiform rows in the middle
        c.setLineWidth(wide * 1.6); c.stroke(CGRect(x: 14, y: 14, width: 228, height: 484))
        c.setLineWidth(wide); c.stroke(CGRect(x: 26, y: 26, width: 204, height: 460))
        func rosette(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
            for i in 0..<8 {
                let a = CGFloat(i) * .pi / 4
                c.strokeEllipse(in: CGRect(x: x + cos(a) * r * 0.55 - r * 0.32, y: y + sin(a) * r * 0.55 - r * 0.32, width: r * 0.64, height: r * 0.64))
            }
            c.fillEllipse(in: CGRect(x: x - r * 0.22, y: y - r * 0.22, width: r * 0.44, height: r * 0.44))
            c.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
        rosette(128, 76, 34); rosette(128, 436, 34)
        c.setLineWidth(wide); c.move(to: CGPoint(x: 40, y: 124)); c.addLine(to: CGPoint(x: 216, y: 124))
        c.move(to: CGPoint(x: 40, y: 388)); c.addLine(to: CGPoint(x: 216, y: 388)); c.strokePath()
        var g = SeededRandom(seed: 0xB33)
        var y: CGFloat = 146
        while y < 370 {
            var x: CGFloat = 46
            while x < 206 {
                // one cuneiform sign: 1-3 wedges (a short stroke with a triangular head)
                let n = 1 + Int(g.next() % 3)
                for k in 0..<n {
                    let vertical = g.next() % 2 == 0
                    let ox = x + CGFloat(k) * 7, oy = y
                    if vertical {
                        c.fill(CGRect(x: ox, y: oy, width: 5, height: 4)); c.fill(CGRect(x: ox + 1.5, y: oy + 4, width: 2, height: 10))
                    } else {
                        c.fill(CGRect(x: ox, y: oy + 3, width: 4, height: 5)); c.fill(CGRect(x: ox + 4, y: oy + 4.5, width: 9, height: 2))
                    }
                }
                x += CGFloat(n) * 7 + 9
            }
            y += 22
        }
        // arch band (x 256..512, y 256..512): border lines and a run of small rosettes
        c.setLineWidth(wide * 1.4)
        c.move(to: CGPoint(x: 256, y: 266)); c.addLine(to: CGPoint(x: 512, y: 266))
        c.move(to: CGPoint(x: 256, y: 502)); c.addLine(to: CGPoint(x: 512, y: 502)); c.strokePath()
        c.setLineWidth(wide)
        var x: CGFloat = 272
        while x < 508 { rosette(x, 384, 14); x += 34 }
    }

    static func make() -> (base: TextureResource, glow: TextureResource)? {
        guard let b = ctx(), let e = ctx() else { return nil }
        let full = CGRect(x: 0, y: 0, width: size, height: size)
        // base: black stone with faint veins
        b.setFillColor(rgb(0x0D0D0F)); b.fill(full)
        var g = SeededRandom(seed: 0x0B51D)
        b.setLineWidth(1)
        for _ in 0..<26 {
            b.setStrokeColor(rgb(0x2A2A30, 0.35))
            var p = CGPoint(x: CGFloat(g.next() % 512), y: CGFloat(g.next() % 512))
            b.move(to: p)
            for _ in 0..<6 {
                p.x += CGFloat(Int(g.next() % 80) - 40); p.y += CGFloat(Int(g.next() % 80) - 40)
                b.addLine(to: p)
            }
            b.strokePath()
        }
        engrave(b, gold: rgb(0x9C7A36), wide: 2.4)
        e.setFillColor(rgb(0x000000)); e.fill(full)
        engrave(e, gold: rgb(0xD4AF5A), wide: 2.4)
        guard let bi = b.makeImage(), let ei = e.makeImage(),
              let bt = try? TextureResource.generate(from: bi, options: .init(semantic: .color)),
              let et = try? TextureResource.generate(from: ei, options: .init(semantic: .color)) else { return nil }
        return (bt, et)
    }

    /// The doorway: a warm gold glow in the middle fading to near-black at the edges.
    static func interior() -> TextureResource? {
        let n = 128
        guard let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.setFillColor(rgb(0x040302)); c.fill(CGRect(x: 0, y: 0, width: n, height: n))
        let cs = CGColorSpaceCreateDeviceRGB()
        if let grad = CGGradient(colorsSpace: cs, colors: [rgb(0x7A5A22), rgb(0x2A1E0C), rgb(0x040302)] as CFArray, locations: [0, 0.45, 1]) {
            c.drawRadialGradient(grad, startCenter: CGPoint(x: n / 2, y: n * 2 / 5), startRadius: 0, endCenter: CGPoint(x: n / 2, y: n * 2 / 5),
                                 endRadius: CGFloat(n) * 0.62, options: [.drawsAfterEndLocation])
        }
        guard let i = c.makeImage() else { return nil }
        return try? TextureResource.generate(from: i, options: .init(semantic: .color))
    }
}
