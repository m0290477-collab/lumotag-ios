import ARKit
import RealityKit
import UIKit

// Build 10: room probes, line of sight and the small entities the new features use (ghost, artifacts, shield).
// Everything here is built once per match (never per shot) and reads the room through RoomDamage's ray casts and
// LiDAR class grid.

extension ArenaCore {
    /// Horizontal probes around the player at chest height and ~45 cm lower (the nearer hit wins).
    /// LiDAR mesh when it is on, estimated planes otherwise. Preview stage (Simulator): no probes = open room.
    func probeRoom(_ p: Pose, count: Int = 12) -> RoomArena {
        guard isAR else { return RoomArena(probes: RoomArena.angles(count: count).map { RoomProbe(angle: $0, distance: nil) }) }
        return RoomArena(probes: RoomArena.angles(count: count).map { probe(at: $0, from: p) })
    }

    /// One horizontal probe (two ARKit ray casts, at eye height and 45 cm lower).
    func probe(at a: Float, from p: Pose) -> RoomProbe {
        let dir = SIMD3<Float>(cos(a), 0, sin(a))
        var best: RoomHit?
        for dy: Float in [0, -0.45] {
            if let h = room.raycast(origin: p.pos + SIMD3<Float>(0, dy, 0), dir: dir, maxDist: RoomArena.range),
               h.distance < (best?.distance ?? .infinity) { best = h }
        }
        if let h = best { return RoomProbe(angle: a, distance: h.distance, isWall: h.kind == .wall, normalY: h.normal.y) }
        return RoomProbe(angle: a, distance: nil)
    }
}

/// Build 16: the room measurement spread over frames. `probeRoom` ran 24 ARKit ray casts in one frame (at the
/// countdown and at every wave start), a visible hitch; this does one direction per frame (~12 frames).
final class RoomProbeJob {
    let pose: ArenaCore.Pose
    private let angles: [Float]
    private var probes: [RoomProbe] = []
    init(pose: ArenaCore.Pose, count: Int = 12) {
        self.pose = pose
        angles = RoomArena.angles(count: count)
    }
    var isDone: Bool { probes.count >= angles.count }

    /// Measures up to `n` more directions; returns the arena once every direction is done.
    @discardableResult
    func step(_ core: ArenaCore, _ n: Int = 1) -> RoomArena? {
        if !core.isAR { return RoomArena(probes: angles.map { RoomProbe(angle: $0, distance: nil) }) }
        var k = 0
        while k < n && probes.count < angles.count {
            probes.append(core.probe(at: angles[probes.count], from: pose))
            k += 1
        }
        return isDone ? RoomArena(probes: probes) : nil
    }

    /// Whatever is left, right now (used when the result is needed this frame).
    func finish(_ core: ArenaCore) -> RoomArena { step(core, angles.count) ?? RoomArena(probes: probes) }
}

extension ArenaCore {

    /// Distance from `a` to the first real surface between `a` and `b`, or nil when the line is clear.
    /// LiDAR: the class grid (cheap, any thread via `grid`). Otherwise one plane ray cast.
    func lineBlocked(from a: SIMD3<Float>, to b: SIMD3<Float>, grid: RoomGrid? = nil) -> Float? {
        guard isAR else { return nil }
        if room.meshActive {
            let g = grid ?? room.gridSnapshot
            return g.isEmpty ? nil : g.firstBlock(from: a, to: b)
        }
        let v = b - a
        let len = simd_length(v)
        guard len > 0.7 else { return nil }
        guard let h = room.raycast(origin: a, dir: v / len, maxDist: len) else { return nil }
        return h.distance < len - 0.35 && h.distance > 0.3 ? h.distance : nil
    }

    /// Treasure hunt: let real furniture hide virtual things (LiDAR only; heavier, so only in that mode).
    func setRoomOcclusion(_ on: Bool) {
        guard isAR, room.meshActive else { return }
        view.environment.sceneUnderstanding.options = on ? [.collision, .occlusion] : [.collision]
    }
}

enum Build10FX {
    /// A see-through gold figure for the ghost of your best run (head + body + a beam emitter).
    static func ghost() -> Entity {
        let root = Entity()
        let gold = FX.glow(UIColor(hex: 0xFFD98A), alpha: 0.32)
        let lapis = FX.glow(UIColor(hex: 0x3D6BFF), alpha: 0.28)
        let head = ModelEntity(mesh: FX.sphere(0.11), materials: [gold])
        let body = ModelEntity(mesh: FX.box(0.34, 0.55, 0.18, corner: 0.08), materials: [lapis])
        body.position = SIMD3<Float>(0, -0.45, 0)
        let visor = ModelEntity(mesh: FX.box(0.16, 0.035, 0.02, corner: 0.01), materials: [FX.glow(UIColor(hex: 0x2CE0C8), alpha: 0.8)])
        visor.position = SIMD3<Float>(0, 0.01, 0.1)
        let gun = ModelEntity(mesh: FX.box(0.05, 0.06, 0.3, corner: 0.01), materials: [gold])
        gun.position = SIMD3<Float>(0.14, -0.28, 0.16)
        for e in [head, body, visor, gun] { root.addChild(e) }
        root.name = "ghost"
        return root
    }

    /// A small Babylonian artifact (gold tablet on a lapis base) for the treasure hunt.
    static func artifact(_ i: Int) -> Entity {
        let root = Entity()
        let gold = PhysicallyBasedMaterial.gold()
        let base = ModelEntity(mesh: FX.box(0.16, 0.035, 0.12, corner: 0.01), materials: [FX.metal(UIColor(hex: 0x1D3A9E))])
        let tablet: ModelEntity
        switch i % 3 {
        case 0: tablet = ModelEntity(mesh: FX.box(0.1, 0.13, 0.025, corner: 0.012), materials: [gold])
        case 1: tablet = ModelEntity(mesh: FX.sphere(0.055), materials: [gold])
        default: tablet = ModelEntity(mesh: FX.box(0.06, 0.15, 0.06, corner: 0.02), materials: [gold])
        }
        tablet.position = SIMD3<Float>(0, 0.095, 0)
        let glow = ModelEntity(mesh: FX.sphere(0.16), materials: [FX.glow(UIColor(hex: 0xFFD98A), alpha: 0.18)])
        glow.position = tablet.position
        glow.name = "glow"
        root.addChild(base); root.addChild(tablet); root.addChild(glow)
        return root
    }

    /// Babylon Shield: a thin lapis bubble in front of the camera (lives on the camera rig).
    static func shield() -> Entity {
        let e = ModelEntity(mesh: FX.sphere(0.5), materials: [FX.glow(UIColor(hex: 0x3D6BFF), alpha: 0.12)])
        e.scale = SIMD3<Float>(1.4, 1, 0.25)
        e.position = SIMD3<Float>(0, 0, -0.45)
        e.isEnabled = false
        return e
    }
}

private extension PhysicallyBasedMaterial {
    static func gold() -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(hex: 0xE2B04A))
        m.metallic = .init(floatLiteral: 1)
        m.roughness = .init(floatLiteral: 0.3)
        m.emissiveColor = .init(color: UIColor(hex: 0x6B4A10))
        m.emissiveIntensity = 0.6
        return m
    }
}
