import ARKit
import Metal
import RealityKit
import UIKit

// Build 8 room damage, cut right down in build 11 (owner: lighter, no glass breaking).
// A shot that hits the real room leaves one small scorch mark from a pooled set (12 max, fading after ~20 s) and a
// short glow. No holes, cracks, glass, debris, dust or camera cut-outs. Nothing real is changed, recorded or uploaded.
// The LiDAR classification grid below is only built when an optional room feature (cover / treasure) asks for it.

/// What a shot hit, from ARKit's mesh class, the surface direction and the height above the floor.
enum SurfaceKind: Int, CaseIterable {
    case wall, wood, fabric, floor, ceiling
}

/// ARKit mesh classes (raw values of `ARMeshClassification`), mirrored so the mapping is testable anywhere.
enum MeshClass: Int {
    case unclassified = 0, wall, floor, ceiling, table, seat, window, door
}

enum SurfaceClassifier {
    /// Pure mapping from the mesh class (nil = no LiDAR mesh), the surface normal and height above the floor.
    static func kind(_ c: MeshClass?, normal n: SIMD3<Float>, aboveFloor h: Float?) -> SurfaceKind {
        switch c {
        case .wall?: return .wall
        case .floor?: return .floor
        case .ceiling?: return .ceiling
        case .table?: return .wood
        case .seat?: return .fabric
        case .window?: return .wall      // build 11: no glass breaking at all; windows are just walls
        case .door?: return .wood
        case .unclassified?, nil:
            break
        }
        if n.y > 0.7 {
            // a level surface well above the floor is furniture (table / shelf)
            if let h, h > 0.3 { return .wood }
            return .floor
        }
        if n.y < -0.7 { return .ceiling }
        // build 11: every upright surface is a wall (no glass, no TV guess).
        return .wall
    }
}

enum DecalKind: Int, CaseIterable {
    /// Build 11: a small, light scorch mark. Build 20: solo (virtual drones only) leaves a bullet-hole mark with a
    /// dust puff instead; party / online (real people) keeps the scorch.
    case scorch, hole
    var texture: String { self == .hole ? "dec_hole" : "dec_scorch" }
}

/// Fixed ring of decal slots: at most `cap` live, the oldest is recycled when full, each fades out after `life`.
/// Pure bookkeeping (unit-tested); RoomDamage maps slot indices to pooled entities.
struct DecalRing {
    struct Slot { var born: Double; var live: Bool }
    let cap: Int
    let life: Double
    let fade: Double
    private(set) var slots: [Slot]
    private var order: [Int] = []          // live slot indices, oldest first

    init(cap: Int, life: Double = 20, fade: Double = 3) {
        self.cap = cap
        self.life = life
        self.fade = fade
        slots = Array(repeating: Slot(born: 0, live: false), count: cap)
        order.reserveCapacity(cap)
    }

    var liveCount: Int { order.count }

    /// A slot for a new decal (a free one, or the oldest live one). Returns (index, recycled).
    mutating func place(now: Double, limit: Int? = nil) -> (index: Int, recycled: Bool) {
        let lim = max(1, min(cap, limit ?? cap))
        if order.count >= lim {
            let i = order.removeFirst()
            slots[i] = Slot(born: now, live: true)
            order.append(i)
            return (i, true)
        }
        let i = slots.firstIndex { !$0.live } ?? 0
        slots[i] = Slot(born: now, live: true)
        order.append(i)
        return (i, false)
    }

    /// 1 = fully visible, 0 = gone.
    func alpha(_ i: Int, now: Double) -> Float {
        let s = slots[i]
        guard s.live else { return 0 }
        let age = now - s.born
        if age >= life { return 0 }
        if age <= life - fade { return 1 }
        return Float((life - age) / fade)
    }

    /// Frees expired slots and returns how many expired (no allocation: the caller reads `slots`).
    @discardableResult
    mutating func expire(now: Double) -> Int {
        var n = 0
        while let first = order.first, now - slots[first].born >= life {
            order.removeFirst()
            slots[first].live = false
            n += 1
        }
        return n
    }
}

/// Which effects a surface gets (pure; unit-tested).
struct SurfaceFX: Equatable {
    var decals: [DecalKind]
    var sound: SFX.Sound

    /// Build 11: every surface gets the same small scorch mark and no debris, dust, shards or breaks.
    static func of(_ k: SurfaceKind) -> SurfaceFX {
        switch k {
        case .wood, .fabric: return SurfaceFX(decals: [.scorch], sound: .hitWood)
        default: return SurfaceFX(decals: [.scorch], sound: .hitWall)
        }
    }
}

struct RoomHit {
    var position: SIMD3<Float>      // world
    var normal: SIMD3<Float>        // world, towards the shooter
    var distance: Float
    var kind: SurfaceKind
}

final class RoomDamage {
    unowned let core: ArenaCore
    /// LiDAR room mesh is running (else plane raycasts).
    private(set) var meshActive = false
    /// Build 28 (owner: marks must be clearly visible): bigger energy-burn marks, up to 24, each fading after ~14 s.
    static let decalCap = 24
    private var decals = DecalRing(cap: RoomDamage.decalCap, life: 14, fade: 3)
    private var decalEntities: [ModelEntity] = []
    private var decalKind: [DecalKind] = []
    private var decalAlpha: [Float] = []
    /// Build 28: each mark's texture (weapon style), its glow colour and how hot it still is (0...6 steps).
    private var decalTex: [String] = []
    private var decalTint: [UIColor] = []
    private var decalHeat: [Int] = []
    /// The equipped weapon's mark style (texture) and glow colour; set by the solo game when the weapon changes.
    var style28 = "dec_burn_round"
    var tint28: UIColor?
    private var lastSound: Double = -1

    private let work = DispatchQueue(label: "lumotag.room", qos: .utility)

    // classification grid (LiDAR): 0.2 m cells -> mesh class, rebuilt off the main thread
    private var grid: [Int64: UInt8] = [:]
    private var perAnchor: [UUID: [Int64: UInt8]] = [:]
    private var pendingAnchors: [UUID: ARMeshAnchor] = [:]
    private var lastGrid: Double = -10
    private var gridBusy = false
    static let cell: Float = 0.2

    /// Test / diagnostics: objects ever created (must stay flat during play).
    private(set) var built = 0

    init(core: ArenaCore) { self.core = core }

    /// Loading screen: every decal quad, its fade materials and the cut-out slabs are built here.
    func prewarm() {
        guard decalEntities.isEmpty else { return }
        for k in DecalKind.allCases {
            guard let t = ModelLibrary.texture(k.texture) else { continue }
            for i in 0...12 { _ = FX.sprite(t, color: .white, alpha: Float(i) / 12) }
        }
        for name in DecalStyle28.textures { _ = ModelLibrary.texture(name) }
        for _ in 0..<decals.cap {
            let m = ModelEntity(mesh: FX.unitPlane, materials: [])
            m.isEnabled = false
            core.root.addChild(m)
            decalEntities.append(m)
            decalKind.append(.scorch)
            decalAlpha.append(0)
            decalTex.append("dec_burn_round")
            decalTint.append(.white)
            decalHeat.append(0)
            built += 1
        }
    }

    func setMeshActive(_ on: Bool) { meshActive = on; if !on { grid.removeAll(keepingCapacity: true) } }

    // MARK: - Raycast

    /// First real surface along a shot (world space), or nil.
    func raycast(origin o: SIMD3<Float>, dir d: SIMD3<Float>, maxDist: Float = 12) -> RoomHit? {
        guard core.isAR else { return nil }
        let floorY = core.floorY
        if meshActive {
            let hits = core.view.scene.raycast(origin: o, direction: d, length: maxDist, query: .nearest, mask: .sceneUnderstanding, relativeTo: nil)
            if let h = hits.first, h.distance > 0.15 {
                var n = simd_normalize(h.normal)
                if simd_dot(n, d) > 0 { n = -n }
                let cls = classAt(h.position)
                let k = SurfaceClassifier.kind(cls, normal: n, aboveFloor: floorY.map { h.position.y - $0 })
                return RoomHit(position: h.position, normal: n, distance: h.distance, kind: k)
            }
            return nil
        }
        let q = ARRaycastQuery(origin: o, direction: d, allowing: .estimatedPlane, alignment: .any)
        guard let r = core.view.session.raycast(q).first else { return nil }
        let m = r.worldTransform
        let p = SIMD3<Float>(m.columns.3.x, m.columns.3.y, m.columns.3.z)
        let dist = simd_distance(p, o)
        guard dist > 0.15, dist < maxDist else { return nil }
        var n = simd_normalize(SIMD3<Float>(m.columns.1.x, m.columns.1.y, m.columns.1.z))
        if simd_dot(n, d) > 0 { n = -n }
        let k = SurfaceClassifier.kind(nil, normal: n, aboveFloor: floorY.map { p.y - $0 })
        return RoomHit(position: p, normal: n, distance: dist, kind: k)
    }

    // MARK: - Impact

    /// Build 11: one small, light scorch mark + a short glow where a shot hit the room. No debris, dust, glass,
    /// breaks or camera cut-outs (`heavy` is kept for callers and ignored).
    func impact(_ hit: RoomHit, color: UIColor, heavy: Bool = false) {
        let now = core.time
        let p = core.root.convert(position: hit.position, from: nil)
        let n = simd_normalize(core.root.convert(direction: hit.normal, from: nil))
        let fx = SurfaceFX.of(hit.kind)
        let level = core.perf.level
        let limit = min(Self.decalCap, level == 0 ? 10 : (level == 1 ? 16 : GameConfig.caps.maxDecals))
        // build 28: a clearly visible energy burn in the weapon's own style and colour, laid flat on the surface
        // (its glowing rim cools to a dark char over ~2.5 s), plus sparks, a glow, a smoke wisp and a light flicker
        let tint = tint28 ?? color
        let size = DecalStyle28.size(style28, floor: hit.kind == .floor) * (heavy ? 1.6 : 1)
        placeBurn(style28, at: p + n * 0.004, normal: n, size: size, spin: Float.random(in: 0...(2 * .pi)), tint: tint, now: now, limit: limit)
        core.surfaceHit(at: p, normal: n, color: tint)
        if now - lastSound > 0.12 {
            lastSound = now
            let d = simd_distance(hit.position, core.pose().pos)
            SFX.shared.play(fx.sound, volume: 0.55 * ShotLook.distanceVolume(d))
        }
    }

    private func placeBurn(_ tex: String, at p: SIMD3<Float>, normal n: SIMD3<Float>, size: Float, spin: Float, tint: UIColor, now: Double, limit: Int) {
        guard !decalEntities.isEmpty, let t = ModelLibrary.texture(tex) else { return }
        let (i, _) = decals.place(now: now, limit: limit)
        let e = decalEntities[i]
        decalKind[i] = .scorch
        decalTex[i] = tex
        decalTint[i] = tint
        decalHeat[i] = DecalStyle28.heatSteps
        decalAlpha[i] = 1
        e.model?.materials = [FX.sprite(t, color: DecalStyle28.color(tint, heat: 1), alpha: 1)]
        e.position = p
        e.orientation = Self.align(n) * simd_quatf(angle: spin, axis: [0, 0, 1])
        e.scale = SIMD3<Float>(size, size, 1)
        e.isEnabled = true
    }

    private func placeDecal(_ k: DecalKind, at p: SIMD3<Float>, normal n: SIMD3<Float>, size: Float, spin: Float, now: Double, limit: Int) {
        guard !decalEntities.isEmpty, let t = ModelLibrary.texture(k.texture) else { return }
        let (i, _) = decals.place(now: now, limit: limit)
        let e = decalEntities[i]
        decalKind[i] = k
        decalTex[i] = k.texture
        decalTint[i] = .white
        decalHeat[i] = 0
        decalAlpha[i] = 1
        e.model?.materials = [FX.sprite(t, color: .white, alpha: 1)]
        e.position = p
        // plane faces +z: turn +z onto the surface normal, then a random roll around it
        e.orientation = Self.align(n) * simd_quatf(angle: spin, axis: [0, 0, 1])
        e.scale = SIMD3<Float>(size, size, 1)
        e.isEnabled = true
    }

    static func align(_ n: SIMD3<Float>) -> simd_quatf {
        let z = SIMD3<Float>(0, 0, 1)
        let d = simd_dot(z, n)
        if d < -0.9999 { return simd_quatf(angle: .pi, axis: [0, 1, 0]) }
        return simd_quatf(from: z, to: simd_normalize(n))
    }

    // MARK: - Per frame

    func update(dt: Float) {
        let now = core.time
        // decal fades (material swap only on a visible step) and expiry
        decals.expire(now: now)
        for i in decalEntities.indices where decalAlpha[i] > 0 {
            let a = FX.alphaStep(decals.alpha(i, now: now), steps: 12)
            let heat = decalHeat[i] > 0 ? DecalStyle28.heat(age: now - decals.slots[i].born) : 0
            if a <= 0 {
                decalAlpha[i] = 0
                decalEntities[i].isEnabled = false
            } else if abs(a - decalAlpha[i]) > 0.001 || heat != decalHeat[i], let t = ModelLibrary.texture(decalTex[i]) {
                decalAlpha[i] = a
                decalHeat[i] = heat
                let c = decalTex[i].hasPrefix("dec_burn") ? DecalStyle28.color(decalTint[i], heat: Float(heat) / Float(DecalStyle28.heatSteps)) : UIColor.white
                decalEntities[i].model?.materials = [FX.sprite(t, color: c, alpha: a)]
            }
        }
    }

    // MARK: - LiDAR classification grid

    static func key(_ p: SIMD3<Float>) -> Int64 {
        let x = Int64((p.x / cell).rounded(.down)) & 0x1FFFFF
        let y = Int64((p.y / cell).rounded(.down)) & 0x1FFFFF
        let z = Int64((p.z / cell).rounded(.down)) & 0x1FFFFF
        return (x << 42) | (y << 21) | z
    }

    /// Mesh class near a world point (the cell itself, then its neighbours).
    func classAt(_ p: SIMD3<Float>) -> MeshClass? {
        if let v = grid[Self.key(p)] { return MeshClass(rawValue: Int(v)) }
        let c = Self.cell
        for o in [SIMD3<Float>(c, 0, 0), SIMD3<Float>(-c, 0, 0), SIMD3<Float>(0, c, 0), SIMD3<Float>(0, -c, 0), SIMD3<Float>(0, 0, c), SIMD3<Float>(0, 0, -c)] {
            if let v = grid[Self.key(p + o)] { return MeshClass(rawValue: Int(v)) }
        }
        return nil
    }

    /// ARKit mesh anchors changed (main thread). The grid is rebuilt off the main thread, at most every 1.5 s
    /// (4 s when the phone is warm; paused when hot).
    func meshAnchors(_ anchors: [ARAnchor], removed: Bool = false) {
        guard meshActive else { return }
        for a in anchors {
            guard let m = a as? ARMeshAnchor else { continue }
            if removed { perAnchor[m.identifier] = nil; pendingAnchors[m.identifier] = nil } else { pendingAnchors[m.identifier] = m }
        }
        let gap: Double = core.perf.isHot ? 1e9 : (core.perf.level >= 2 ? 1.5 : 4)
        guard !gridBusy, !pendingAnchors.isEmpty, core.time - lastGrid > gap else { return }
        lastGrid = core.time
        gridBusy = true
        let todo = Array(pendingAnchors.values)
        pendingAnchors.removeAll(keepingCapacity: true)
        work.async { [weak self] in
            var out: [(UUID, [Int64: UInt8])] = []
            for m in todo { out.append((m.identifier, Self.cells(of: m))) }
            DispatchQueue.main.async {
                guard let self else { return }
                for (id, c) in out { self.perAnchor[id] = c }
                // build 9: merge the per-anchor cells off the main thread (it grows with the room)
                let snapshot = self.perAnchor
                self.work.async { [weak self] in
                    var g: [Int64: UInt8] = [:]
                    g.reserveCapacity(snapshot.values.reduce(0) { $0 + $1.count })
                    for (_, c) in snapshot { g.merge(c) { a, b in max(a, b) } }
                    DispatchQueue.main.async {
                        guard let self else { return }
                        self.grid = g
                        self.gridBusy = false
                    }
                }
            }
        }
    }

    /// One anchor's faces -> cell -> class (0 = mesh seen but unclassified; walls lose to more specific classes).
    private static func cells(of a: ARMeshAnchor) -> [Int64: UInt8] {
        let g = a.geometry
        guard let cls = g.classification else { return [:] }
        let faces = g.faces
        let verts = g.vertices
        guard faces.indexCountPerPrimitive == 3, faces.bytesPerIndex == 4 else { return [:] }
        let vb = verts.buffer.contents().advanced(by: verts.offset)
        let fb = faces.buffer.contents()
        let cb = cls.buffer.contents().advanced(by: cls.offset)
        let t = a.transform
        var out: [Int64: UInt8] = [:]
        let n = faces.count
        let step = n > 6000 ? 3 : 1
        var f = 0
        while f < n {
            let c = cb.advanced(by: f * cls.stride).assumingMemoryBound(to: UInt8.self).pointee
            do {
                let i0 = fb.advanced(by: (f * 3) * 4).assumingMemoryBound(to: UInt32.self).pointee
                let v = vb.advanced(by: Int(i0) * verts.stride).assumingMemoryBound(to: (Float, Float, Float).self).pointee
                let w = t * SIMD4<Float>(v.0, v.1, v.2, 1)
                let k = key(SIMD3<Float>(w.x, w.y, w.z))
                // wall (1) is the most common; any more specific class in the cell wins
                if let old = out[k] { if c != 0 && (old == 0 || old == 1 || (c != 1 && c > old)) { out[k] = c } } else { out[k] = c }
            }
            f += step
        }
        return out
    }

    /// Build 10: the classification grid as it is now (copy-on-write; safe to hand to a background queue).
    var gridSnapshot: RoomGrid { RoomGrid(cells: grid, cell: Self.cell) }

    /// Test hook: classification grid size.
    var gridCells: Int { grid.count }
    var liveDecals: Int { decals.liveCount }
}


/// Build 28: energy-burn mark styles per weapon kind (owner calls them bullet marks) and how they cool down.
enum DecalStyle28 {
    static let textures = ["dec_burn_round", "dec_burn_star", "dec_burn_slash", "dec_burn_ring"]
    static let heatSteps = 6
    static let coolSeconds = 2.5
    static func texture(for a: Archetype27) -> String {
        switch a {
        case .blade, .maul: return "dec_burn_slash"
        case .plasma, .gravity, .disc: return "dec_burn_ring"
        case .railgun, .stun, .bow, .smart: return "dec_burn_star"
        default: return "dec_burn_round"
        }
    }
    /// Metres across (big enough to read from a few metres away).
    static func size(_ tex: String, floor: Bool) -> Float {
        let base: Float = tex == "dec_burn_slash" ? 0.24 : (tex == "dec_burn_ring" ? 0.2 : 0.15)
        return base * (floor ? 1.25 : 1)
    }
    /// Heat step (6 = just hit, 0 = cold char) for an age in seconds.
    static func heat(age: Double) -> Int { max(0, Int((Double(heatSteps) * (1 - age / coolSeconds)).rounded(.up))) }
    /// Glow colour → warm char as it cools (the dark centre of the texture always stays dark).
    static func color(_ tint: UIColor, heat: Float) -> UIColor {
        let cold = UIColor(white: 0.32, alpha: 1)
        let hot = tint.blended(with: .white, 0.25)
        return cold.blended(with: hot, CGFloat(max(0, min(1, heat))))
    }
}
