import ARKit
import Metal
import CoreImage
import RealityKit
import UIKit

// Build 8: shots leave marks on the real room and, after repeated hits, a piece of it seems to break off.
//
// How the illusion works (nothing real is ever changed, recorded or uploaded):
// - LiDAR iPhones: ARKit rebuilds the room as a mesh with a class per face (wall, floor, ceiling, table, seat,
//   window, door). RealityKit gets that mesh as collision only, so each shot is ray-cast against the real room.
// - Other iPhones: the shot is ray-cast against the planes ARKit estimates (floor / walls).
// - Where the ray lands, a pooled decal (bullet hole, cracked plaster, glass spider-web, scorch) is laid flat on
//   the surface, a few millimetres in front of it, with dust / chunks / shards / splinters from the effect pools.
// - Five hits inside half a metre make a "break": a small tile is cut from the current camera picture at that spot
//   (low resolution, on the iPhone, kept only in GPU memory for a few seconds), shown as a slab that tears out and
//   falls to the floor, and a dark hole decal is left where it was. It looks like the real object broke.
// All entities, meshes, materials and textures are created on the loading screen; a shot only re-uses them.

/// What a shot hit, from ARKit's mesh class, the surface direction and the height above the floor.
enum SurfaceKind: Int, CaseIterable {
    case wall, glass, wood, fabric, floor, ceiling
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
        case .window?: return .glass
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
        // build 10: no more "TV" guess. Glass only when ARKit's mesh says window; every other upright surface
        // (unclassified, or no LiDAR) gets wall / plaster damage.
        return .wall
    }
}

enum DecalKind: Int, CaseIterable {
    case hole, crack, web, scorch, breakHole
    var texture: String {
        switch self {
        case .hole: return "dec_hole"
        case .crack: return "dec_crack"
        case .web: return "dec_web"
        case .scorch: return "dec_scorch"
        case .breakHole: return "dec_break"
        }
    }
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

/// Counts hits near the same spot; reports a break when `count` hits land within `radius` inside `window` seconds.
struct ShatterTracker {
    let count: Int
    let radius: Float
    let window: Double
    private(set) var hits: [(p: SIMD3<Float>, t: Double)] = []

    init(count: Int = 5, radius: Float = 0.5, window: Double = 6) {
        self.count = count; self.radius = radius; self.window = window
        hits.reserveCapacity(32)
    }

    /// Records a hit; true when this hit completes a break (those hits are then used up).
    mutating func register(_ p: SIMD3<Float>, now: Double) -> Bool {
        hits.removeAll { now - $0.t > window }
        if hits.count >= 30 { hits.removeFirst() }
        hits.append((p, now))
        var near = 0
        for h in hits where simd_distance(h.p, p) < radius { near += 1 }
        guard near >= count else { return false }
        hits.removeAll { simd_distance($0.p, p) < radius }
        return true
    }
}

/// Which effects a surface gets (pure; unit-tested).
struct SurfaceFX: Equatable {
    var decals: [DecalKind]
    var chunks: Int
    var chunkColor: UInt32
    var dust: Bool
    var sparks: Bool
    var shards: Bool

    static func of(_ k: SurfaceKind) -> SurfaceFX {
        switch k {
        case .wall: return SurfaceFX(decals: [.hole, .crack], chunks: 4, chunkColor: 0xD9D4CB, dust: true, sparks: false, shards: false)
        case .glass: return SurfaceFX(decals: [.web, .hole], chunks: 6, chunkColor: 0xBFE6FF, dust: false, sparks: false, shards: true)
        case .wood: return SurfaceFX(decals: [.hole, .scorch], chunks: 5, chunkColor: 0x8A5A32, dust: false, sparks: false, shards: false)
        case .fabric: return SurfaceFX(decals: [.scorch], chunks: 3, chunkColor: 0xCFC6B8, dust: true, sparks: false, shards: false)
        case .floor: return SurfaceFX(decals: [.scorch], chunks: 2, chunkColor: 0x7A7672, dust: false, sparks: true, shards: false)
        case .ceiling: return SurfaceFX(decals: [.hole], chunks: 2, chunkColor: 0xE8E4DC, dust: true, sparks: false, shards: false)
        }
    }

    var sound: SFX.Sound {
        if shards { return .hitGlass }
        if chunkColor == 0x8A5A32 || chunkColor == 0xCFC6B8 { return .hitWood }
        return .hitWall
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
    private var decals = DecalRing(cap: 40)
    private var decalEntities: [ModelEntity] = []
    private var decalKind: [DecalKind] = []
    private var decalAlpha: [Float] = []
    private var shatter = ShatterTracker()
    private var lastSound: Double = -1

    // break cut-outs (camera-textured slabs)
    private struct Cutout { let e: ModelEntity; let tex: TextureResource; var v: SIMD3<Float>; var spin: SIMD3<Float>; var life: Float; var busy: Bool }
    private var cutouts: [Cutout] = []
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false, .cacheIntermediates: false])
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
        for _ in 0..<decals.cap {
            let m = ModelEntity(mesh: FX.unitPlane, materials: [])
            m.isEnabled = false
            core.root.addChild(m)
            decalEntities.append(m)
            decalKind.append(.hole)
            decalAlpha.append(0)
            built += 1
        }
        for _ in 0..<3 {
            guard let cg = Self.placeholder(), let tex = try? TextureResource.generate(from: cg, options: .init(semantic: .color)) else { continue }
            var mat = UnlitMaterial()
            mat.color = .init(tint: .white, texture: .init(tex))
            let e = ModelEntity(mesh: FX.unitBox, materials: [mat])
            e.isEnabled = false
            core.root.addChild(e)
            cutouts.append(Cutout(e: e, tex: tex, v: .zero, spin: .zero, life: 0, busy: false))
            built += 1
        }
    }

    private static func placeholder() -> CGImage? {
        let s = 64
        guard let ctx = CGContext(data: nil, width: s, height: s, bitsPerComponent: 8, bytesPerRow: s * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(UIColor(white: 0.55, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))
        return ctx.makeImage()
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

    /// Marks + particles where a shot hit the room. `heavy` (launcher) always breaks.
    func impact(_ hit: RoomHit, color: UIColor, heavy: Bool = false) {
        let caps = GameConfig.caps
        let now = core.time
        let p = core.root.convert(position: hit.position, from: nil)
        let n = simd_normalize(core.root.convert(direction: hit.normal, from: nil))
        let fx = SurfaceFX.of(hit.kind)
        let level = core.perf.level
        let limit = level == 0 ? min(caps.maxDecals, 14) : (level == 1 ? min(caps.maxDecals, 26) : caps.maxDecals)
        let spinA = Float.random(in: 0...(2 * .pi))
        for (i, dk) in fx.decals.enumerated() {
            let size: Float
            switch dk {
            case .hole: size = 0.045
            case .crack: size = Float.random(in: 0.13...0.19)
            case .web: size = Float.random(in: 0.2...0.28)
            case .scorch: size = hit.kind == .floor ? 0.14 : 0.08
            case .breakHole: size = 0.32
            }
            placeDecal(dk, at: p + n * (0.003 + 0.0015 * Float(i)), normal: n, size: size, spin: spinA + Float(i), now: now, limit: limit)
        }
        // particles (pooled; scaled by the quality preset and the thermal level)
        let k = caps.effects
        let chunkN = max(0, Int((Float(fx.chunks) * k * (level == 0 ? 0.4 : (level == 1 ? 0.7 : 1))).rounded()))
        if chunkN > 0 {
            core.chunks(at: p + n * 0.01, normal: n, color: UIColor(hex: fx.chunkColor), count: chunkN,
                        size: fx.shards ? 0.03 : 0.018, flat: fx.shards, glass: fx.shards)
        }
        if fx.dust && level >= 1 {
            core.sprite("fx_smoke", at: p + n * 0.03, size: 0.09, color: UIColor(hex: fx.chunkColor), alpha: 0.55, life: 0.9, grow: 3,
                        velocity: n * 0.25 + (hit.kind == .ceiling ? SIMD3<Float>(0, -0.35, 0) : .zero))
        }
        if fx.sparks { core.burst(at: p + n * 0.01, color: UIColor(hex: 0xFFB547), count: 6, speed: 1.1, size: 0.007) }
        if fx.shards && level >= 1 { core.sprite("fx_flash", at: p + n * 0.01, size: 0.1, color: UIColor(hex: 0xDDF4FF), alpha: 0.8, life: 0.1, grow: 1.4) }
        core.sprite("fx_glow", at: p + n * 0.01, size: 0.08, color: color, alpha: 0.8, life: 0.12, grow: 1.5)
        if now - lastSound > 0.09 {
            lastSound = now
            SFX.shared.play(fx.sound, volume: 0.55)
        }
        if heavy || shatter.register(hit.position, now: now) {
            breakPiece(at: p, normal: n, world: hit.position, kind: hit.kind, color: color)
        }
    }

    private func placeDecal(_ k: DecalKind, at p: SIMD3<Float>, normal n: SIMD3<Float>, size: Float, spin: Float, now: Double, limit: Int) {
        guard !decalEntities.isEmpty, let t = ModelLibrary.texture(k.texture) else { return }
        let (i, _) = decals.place(now: now, limit: limit)
        let e = decalEntities[i]
        decalKind[i] = k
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

    // MARK: - Break (camera-textured piece)

    private func breakPiece(at p: SIMD3<Float>, normal n: SIMD3<Float>, world: SIMD3<Float>, kind: SurfaceKind, color: UIColor) {
        let level = core.perf.level
        placeDecal(.breakHole, at: p + n * 0.006, normal: n, size: kind == .glass ? 0.36 : 0.3, spin: Float.random(in: 0...6.28), now: core.time,
                   limit: GameConfig.caps.maxDecals)
        if kind == .glass { placeDecal(.web, at: p + n * 0.0075, normal: n, size: 0.5, spin: 0, now: core.time, limit: GameConfig.caps.maxDecals) }
        core.chunks(at: p + n * 0.02, normal: n, color: UIColor(hex: SurfaceFX.of(kind).chunkColor), count: level >= 2 ? 12 : 6,
                    size: kind == .glass ? 0.04 : 0.03, flat: kind == .glass, glass: kind == .glass, speed: 1.6)
        core.sprite("fx_smoke", at: p + n * 0.05, size: 0.25, color: UIColor(hex: SurfaceFX.of(kind).chunkColor), alpha: 0.6, life: 1.4, grow: 3,
                    velocity: n * 0.3)
        SFX.shared.play(kind == .glass ? .breakGlass : .breakWall, volume: 0.9)
        Haptics.shared.heavy()
        // cut-outs only at full level and when the preset allows (no camera work when the phone is warm)
        guard GameConfig.caps.cutouts, level >= 2, !core.perf.isHot,
              let slot = cutouts.firstIndex(where: { !$0.busy }),
              let frame = core.view.session.currentFrame else { return }
        cutouts[slot].busy = true
        let pose = core.pose()
        // texture up = camera up projected on the surface
        var up = pose.up - n * simd_dot(pose.up, n)
        if simd_length(up) < 0.1 { up = pose.fwd - n * simd_dot(pose.fwd, n) }
        up = simd_normalize(up)
        let half: Float = kind == .glass ? 0.16 : 0.13
        let right = simd_normalize(simd_cross(up, n))
        let cam = frame.camera
        let res = cam.imageResolution
        func px(_ w: SIMD3<Float>) -> CGPoint { cam.projectPoint(w, orientation: .landscapeRight, viewportSize: res) }
        let wRight = simd_normalize(core.root.convert(direction: right, to: nil))
        let wUp = simd_normalize(core.root.convert(direction: up, to: nil))
        let c0 = px(world), cr = px(world + wRight * half), cu = px(world + wUp * half)
        let rx = hypot(cr.x - c0.x, cr.y - c0.y), ry = hypot(cu.x - c0.x, cu.y - c0.y)
        let r = max(8, min(res.width * 0.25, max(rx, ry)))
        let rect = CGRect(x: c0.x - r, y: res.height - c0.y - r, width: r * 2, height: r * 2)   // CI origin is bottom-left
        guard rect.minX > 0, rect.minY > 0, rect.maxX < res.width, rect.maxY < res.height else { cutouts[slot].busy = false; return }
        // the camera image is in sensor orientation (landscape right); turn it to the screen's up direction
        let flip = core.view.window?.windowScene?.interfaceOrientation == .landscapeLeft
        let angle = atan2(Float(cu.y - c0.y), Float(cu.x - c0.x))   // image direction of "up" (y down in pixels)
        let img = CIImage(cvPixelBuffer: frame.capturedImage)
        let ctx = ciContext
        let tex = cutouts[slot].tex
        work.async { [weak self] in
            var patch = img.cropped(to: rect)
            // rotate so the surface's "up" points to the top of the texture
            let rot = CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: CGFloat(-(angle + .pi / 2)) + (flip ? .pi : 0))
                .translatedBy(x: -rect.midX, y: -rect.midY)
            patch = patch.transformed(by: rot).cropped(to: rect.insetBy(dx: r * 0.29, dy: r * 0.29))
            let s = 96 / max(1, patch.extent.width)
            patch = patch.transformed(by: CGAffineTransform(scaleX: s, y: s))
            let cg = ctx.createCGImage(patch, from: patch.extent)
            DispatchQueue.main.async {
                guard let self else { return }
                if let cg { try? tex.replace(withImage: cg, options: .init(semantic: .color)) }
                self.launchCutout(slot, at: p + n * 0.012, normal: n, up: up, size: half * 1.3)
            }
        }
    }

    private func launchCutout(_ i: Int, at p: SIMD3<Float>, normal n: SIMD3<Float>, up: SIMD3<Float>, size: Float) {
        guard i < cutouts.count else { return }
        var c = cutouts[i]
        let x = simd_normalize(simd_cross(up, n))
        c.e.orientation = simd_quatf(simd_float3x3(columns: (x, up, n)))
        c.e.position = p
        c.e.scale = SIMD3<Float>(size, size, 0.018)
        c.e.isEnabled = true
        c.v = n * Float.random(in: 0.7...1.1) + SIMD3<Float>(0, 0.4, 0)
        c.spin = simd_normalize(x * Float.random(in: 0.6...1) + up * Float.random(in: -0.3...0.3)) * Float.random(in: 3...6)
        c.life = 3.2
        cutouts[i] = c
    }

    // MARK: - Per frame

    func update(dt: Float) {
        let now = core.time
        // decal fades (material swap only on a visible step) and expiry
        decals.expire(now: now)
        for i in decalEntities.indices where decalAlpha[i] > 0 {
            let a = FX.alphaStep(decals.alpha(i, now: now), steps: 12)
            if a <= 0 {
                decalAlpha[i] = 0
                decalEntities[i].isEnabled = false
            } else if abs(a - decalAlpha[i]) > 0.001, let t = ModelLibrary.texture(decalKind[i].texture) {
                decalAlpha[i] = a
                decalEntities[i].model?.materials = [FX.sprite(t, color: .white, alpha: a)]
            }
        }
        // falling cut-outs (kinematic: gravity, tumble, bounce on the real floor)
        for i in cutouts.indices where cutouts[i].busy && cutouts[i].life > 0 {
            var c = cutouts[i]
            c.life -= dt
            c.v.y -= 3.8 * dt
            var np = c.e.position + c.v * dt
            if let fy = core.floorY, np.y < fy + 0.012 {
                np.y = fy + 0.012
                c.v.y = abs(c.v.y) * 0.25
                c.v.x *= 0.55; c.v.z *= 0.55
                c.spin *= 0.4
            }
            c.e.position = np
            let sl = simd_length(c.spin)
            if sl > 0.01 { c.e.orientation = c.e.orientation * simd_quatf(angle: sl * dt, axis: c.spin / sl) }
            if c.life < 0.5 { c.e.scale = SIMD3<Float>(c.e.scale.x * 0.92, c.e.scale.y * 0.92, c.e.scale.z) }
            if c.life <= 0 { c.e.isEnabled = false; c.busy = false }
            cutouts[i] = c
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
