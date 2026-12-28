import Foundation
import simd

// Build 10: pure rules for the room-aware features (all unit-tested, no ARKit / RealityKit here).
// - spawn distance + small-space detection from horizontal room probes
// - portal placement only on a real wall (build 15: 3 m preferred, 2.5 m floor)
// - line of sight through the LiDAR room grid (drone cover + player cover)
// - treasure hunt placement / scanner
// - ghost replay record + playback
// - Iraqi Arabic voice command parsing
// - bidi-safe numbers in Arabic HUD strings

// MARK: - Spawn distance

enum SpawnRules {
    /// Build 15 (owner: "the ones you kill are very close"): nothing that attacks appears closer than 3.5 m
    /// (horizontal). A small room (see `RoomArena.isSmall`) allows 2.5 m.
    static let minDistance: Float = 3.5
    /// Spawn distance in a small room.
    static let smallRoomDistance: Float = 2.5
    /// Hard floor: drones never close in under this; they strafe / back off instead (also the floor in small rooms).
    static let holdMin: Float = 2.5
    /// Preferred engagement band drones hold and pace in.
    static let preferredMin: Float = 3.0
    static let preferredMax: Float = 5.0
    /// Bosses stay at least this far (3 m in a small room).
    static let bossMin: Float = 4.0
    static let bossMinSmall: Float = 3.0
    /// The portal opens on a wall at least this far when the room has one (2.5 m only in a small room).
    static let portalPreferred: Float = 3.0
    /// Keep spawns this far in front of the nearest real surface.
    static let wallMargin: Float = 0.4
    /// Free space a room needs in its most open direction to be playable (small-room spawn + margin, ~3 m).
    static let minFree: Float = smallRoomDistance + wallMargin

    /// Horizontal distance between two points.
    static func flatDistance(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        simd_length(SIMD2<Float>(a.x - b.x, a.z - b.z))
    }

    /// Pushes `p` out (horizontally, away from the player) until it is at least `minimum` away. Height is kept.
    static func pushOut(_ p: SIMD3<Float>, from player: SIMD3<Float>, fallbackDir: SIMD3<Float> = SIMD3<Float>(0, 0, -1),
                        minimum: Float = minDistance) -> SIMD3<Float> {
        let d = flatDistance(p, player)
        if d >= minimum { return p }
        var dir = SIMD2<Float>(p.x - player.x, p.z - player.z)
        if simd_length(dir) < 0.01 { dir = SIMD2<Float>(fallbackDir.x, fallbackDir.z) }
        if simd_length(dir) < 0.01 { dir = SIMD2<Float>(0, -1) }
        dir = simd_normalize(dir) * minimum
        return SIMD3<Float>(player.x + dir.x, p.y, player.z + dir.y)
    }

    /// Never closer than the hard floor (2.5 m).
    static func isSafe(_ p: SIMD3<Float>, player: SIMD3<Float>) -> Bool { flatDistance(p, player) >= holdMin - 0.001 }

    /// Wanted distance for a new drone: inside the preferred band, starting at the room's spawn minimum.
    static func wantedRadius(small: Bool, unit: Float) -> Float {
        let lo = small ? smallRoomDistance : minDistance
        let u = max(0, min(1, unit))
        return lo + (preferredMax - lo) * u
    }
}

// MARK: - Room probes -> open space

/// One horizontal probe from the player: how far the first real surface is (nil = nothing within range).
struct RoomProbe: Equatable {
    var angle: Float            // world yaw: direction (cos a, 0, sin a)
    var distance: Float?        // to the first surface, metres
    var isWall: Bool = false    // the surface it hit is an upright wall (not glass / furniture)
    var normalY: Float = 0
}

/// The room around the player, from N horizontal probes.
struct RoomArena: Equatable {
    static let range: Float = 6.0   // build 15: 6 m so drones can hold 3-5 m away
    var probes: [RoomProbe]

    /// Free distance per probe (nothing hit = full range).
    func free(_ i: Int) -> Float { min(Self.range, probes[i].distance ?? Self.range) }

    /// Free distance smoothed with the neighbours (a doorway one probe wide is not "open").
    func openness(_ i: Int) -> Float {
        let n = probes.count
        guard n > 2 else { return free(i) }
        return min(free(i), max(free((i + n - 1) % n), free((i + 1) % n)))
    }

    var bestIndex: Int {
        guard !probes.isEmpty else { return 0 }
        return probes.indices.max { openness($0) < openness($1) } ?? 0
    }
    var bestFree: Float { probes.isEmpty ? Self.range : openness(bestIndex) }
    var bestAngle: Float { probes.isEmpty ? 0 : probes[bestIndex].angle }

    /// Share of directions blocked within 1.2 m (inside a car cab most of them are).
    var crowded: Float {
        guard !probes.isEmpty else { return 0 }
        return Float(probes.indices.filter { free($0) < 1.2 }.count) / Float(probes.count)
    }

    /// Build 15: a small room (nothing scanned = not small): the most open direction has less than the 3.5 m
    /// spawn distance + margin, so spawns drop to 2.5 m and bosses to 3 m.
    var isSmall: Bool {
        guard probes.contains(where: { $0.distance != nil }) else { return false }
        return bestFree < SpawnRules.minDistance + SpawnRules.wallMargin
    }
    /// Spawn distance for this room: 3.5 m, or 2.5 m in a small room.
    var spawnMin: Float { isSmall ? SpawnRules.smallRoomDistance : SpawnRules.minDistance }
    /// Boss distance for this room: 4 m, or 3 m (never under 2.5 m) in a small room.
    var bossMin: Float {
        guard isSmall else { return SpawnRules.bossMin }
        return max(SpawnRules.holdMin, min(SpawnRules.bossMinSmall, bestFree - SpawnRules.wallMargin))
    }

    /// Too small to play safely: nowhere with ~3 m free (2.5 m spawn + margin), or boxed in on most sides.
    var tooSmall: Bool {
        guard probes.contains(where: { $0.distance != nil }) else { return false }   // nothing scanned yet: unknown
        return bestFree < SpawnRules.minFree || crowded >= 0.5
    }

    /// Free distance in an arbitrary direction (nearest probe).
    func free(atAngle a: Float) -> Float {
        guard !probes.isEmpty else { return Self.range }
        let i = probes.indices.min { angleGap(probes[$0].angle, a) < angleGap(probes[$1].angle, a) } ?? 0
        return min(free(i), openness(i) + 0.5)
    }

    /// The open direction nearest to `preferred` (angles where at least the spawn distance + margin is free;
    /// failing that, the small-room 2.5 m + margin).
    func openAngle(near preferred: Float) -> Float? {
        var ok = probes.indices.filter { free($0) >= spawnMin + SpawnRules.wallMargin }
        if ok.isEmpty { ok = probes.indices.filter { free($0) >= SpawnRules.smallRoomDistance + SpawnRules.wallMargin } }
        guard !ok.isEmpty else { return nil }
        let i = ok.min { angleGap(probes[$0].angle, preferred) < angleGap(probes[$1].angle, preferred) }!
        return probes[i].angle
    }

    /// Spawn / orbit radius for a direction: wanted radius clamped to stay in front of real surfaces, never under
    /// `floor` (default: this room's spawn distance, 3.5 m or 2.5 m in a small room).
    func radius(atAngle a: Float, wanted: Float, floor: Float? = nil) -> Float {
        let room = free(atAngle: a) - SpawnRules.wallMargin
        return max(floor ?? spawnMin, min(wanted, room))
    }

    /// Room-built boss: the most open part of the room (of the near-best directions, the one closest to where you
    /// face), its centre distance and the radius of the arc it paces on the far side (always ≥ 2 m from you).
    func bossLayout(facing: Float) -> (angle: Float, center: Float, orbit: Float) {
        let f = bestFree
        var angle = bestAngle
        if !probes.isEmpty {
            let near = probes.indices.filter { openness($0) >= f - 0.3 }
            if let i = near.min(by: { angleGap(probes[$0].angle, facing) < angleGap(probes[$1].angle, facing) }) { angle = probes[i].angle }
        }
        // build 15: at least 4 m away (3 m in a small room)
        let lo = bossMin
        let center = max(lo, min(lo + 1.0, f - 1.0))
        let orbit = max(0.4, min(1.2, (f - SpawnRules.wallMargin) - center))
        return (angle, center, orbit)
    }

    /// The wall the portal opens on: a real upright wall 3-6 m away (2.5 m only in a small room), as close to
    /// `facing` as possible (±70°).
    func portalWall(facing: Float) -> Int? {
        let minD = isSmall ? SpawnRules.smallRoomDistance : SpawnRules.portalPreferred
        let c = probes.indices.filter { i in
            let p = probes[i]
            guard let d = p.distance, p.isWall, abs(p.normalY) < 0.4 else { return false }
            return d >= minD && d <= Self.range && angleGap(p.angle, facing) <= 70 * .pi / 180
        }
        return c.min { angleGap(probes[$0].angle, facing) < angleGap(probes[$1].angle, facing) }
    }

    static func angles(count n: Int, start: Float = 0) -> [Float] { (0..<n).map { start + Float($0) * 2 * .pi / Float(n) } }
}

func angleGap(_ a: Float, _ b: Float) -> Float {
    var d = fmodf(a - b, 2 * .pi)
    if d > .pi { d -= 2 * .pi }
    if d < -.pi { d += 2 * .pi }
    return abs(d)
}

// MARK: - Portal rule

enum PortalRules {
    /// Only a real wall (not glass, not furniture), upright, at least 2.5 m away (the hard floor; the probes
    /// already prefer 3 m).
    static func allowed(distance: Float?, kindIsWall: Bool, normalY: Float) -> Bool {
        guard let d = distance else { return false }
        return kindIsWall && d >= SpawnRules.holdMin && abs(normalY) < 0.4
    }
}

// MARK: - Line of sight through the LiDAR room grid

/// Cells of the room grid (RoomDamage.key) -> ARKit mesh class. Floor (2) and ceiling (3) never block.
struct RoomGrid {
    var cells: [Int64: UInt8]
    let cell: Float

    init(cells: [Int64: UInt8], cell: Float = 0.2) { self.cells = cells; self.cell = cell }

    static func key(_ p: SIMD3<Float>, cell: Float = 0.2) -> Int64 {
        let x = Int64((p.x / cell).rounded(.down)) & 0x1FFFFF
        let y = Int64((p.y / cell).rounded(.down)) & 0x1FFFFF
        let z = Int64((p.z / cell).rounded(.down)) & 0x1FFFFF
        return (x << 42) | (y << 21) | z
    }

    /// Centre of a cell from its key (21-bit two's complement per axis).
    static func center(_ k: Int64, cell: Float = 0.2) -> SIMD3<Float> {
        func ext(_ v: Int64) -> Int64 { v >= 0x100000 ? v - 0x200000 : v }
        let x = ext((k >> 42) & 0x1FFFFF), y = ext((k >> 21) & 0x1FFFFF), z = ext(k & 0x1FFFFF)
        return SIMD3<Float>((Float(x) + 0.5) * cell, (Float(y) + 0.5) * cell, (Float(z) + 0.5) * cell)
    }

    static func solid(_ c: UInt8) -> Bool { c != 2 && c != 3 }

    func solid(at p: SIMD3<Float>) -> Bool {
        guard let c = cells[Self.key(p, cell: cell)] else { return false }
        return Self.solid(c)
    }

    /// Distance from `a` to the first solid cell on the way to `b` (nil = clear line). The first and last
    /// `skip` metres are ignored (the drone's own body, the player's hands / phone).
    func firstBlock(from a: SIMD3<Float>, to b: SIMD3<Float>, skip: Float = 0.3) -> Float? {
        let v = b - a
        let len = simd_length(v)
        guard len > skip * 2 else { return nil }
        let dir = v / len
        let step = cell * 0.5
        var t = skip
        while t <= len - skip {
            if solid(at: a + dir * t) { return t }
            t += step
        }
        return nil
    }

    func clear(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Bool { firstBlock(from: a, to: b) == nil }

    var isEmpty: Bool { cells.isEmpty }
}

/// Where a drone hides and peeks (pure geometry).
enum CoverMath {
    /// A spot just behind `obstacle` as seen from the player (same height as the obstacle point).
    static func hideSpot(player p: SIMD3<Float>, obstacle o: SIMD3<Float>, depth: Float = 0.45) -> SIMD3<Float> {
        var d = SIMD3<Float>(o.x - p.x, 0, o.z - p.z)
        if simd_length(d) < 0.01 { d = SIMD3<Float>(0, 0, -1) }
        return o + simd_normalize(d) * depth
    }

    /// Side-step (left / right of the line from the player) plus a small rise, to look past the cover.
    static func peekSpot(hide h: SIMD3<Float>, player p: SIMD3<Float>, side: Float, reach: Float = 0.6, rise: Float = 0.12) -> SIMD3<Float> {
        var d = SIMD3<Float>(h.x - p.x, 0, h.z - p.z)
        if simd_length(d) < 0.01 { d = SIMD3<Float>(0, 0, -1) }
        let r = simd_normalize(simd_cross(simd_normalize(d), SIMD3<Float>(0, 1, 0)))
        return h + r * reach * side + SIMD3<Float>(0, rise, 0)
    }

    /// Candidate obstacle cells a drone can use: furniture-height solid cells, a sensible distance from the player.
    static func candidates(_ g: RoomGrid, player p: SIMD3<Float>, floorY: Float?, limit: Int = 300) -> [SIMD3<Float>] {
        let fy = floorY ?? (p.y - 1.4)
        var out: [SIMD3<Float>] = []
        out.reserveCapacity(limit)
        for (k, c) in g.cells where c == 0 || c == 4 || c == 5 || c == 7 || c == 1 {
            let q = RoomGrid.center(k, cell: g.cell)
            let h = q.y - fy
            guard h > 0.3, h < 1.4 else { continue }
            let d = SpawnRules.flatDistance(q, p)
            guard d > 2.2, d < 5.5 else { continue }   // build 15: cover ≥ 2.5 m away
            out.append(q)
            if out.count >= limit { break }
        }
        return out
    }

    /// Best hiding plan for a drone at `drone`: an obstacle near it whose hide spot is out of the player's sight,
    /// at least 2.5 m from the player, plus a peek spot that does see the player. nil = no usable cover.
    static func plan(drone: SIMD3<Float>, player: SIMD3<Float>, grid g: RoomGrid, candidates: [SIMD3<Float>]) -> (hide: SIMD3<Float>, peek: SIMD3<Float>)? {
        var best: (Float, SIMD3<Float>, SIMD3<Float>)? = nil
        for o in candidates {
            let dd = simd_distance(o, drone)
            guard dd < 2.2 else { continue }
            var hide = hideSpot(player: player, obstacle: o)
            hide.y = max(hide.y, o.y - 0.1)
            guard SpawnRules.isSafe(hide, player: player), !g.solid(at: hide) else { continue }
            guard !g.clear(player, hide) else { continue }          // must actually be hidden
            var peek: SIMD3<Float>? = nil
            for s: Float in [1, -1] {
                let pk = peekSpot(hide: hide, player: player, side: s)
                if !g.solid(at: pk) && g.clear(player, pk) { peek = pk; break }
            }
            if peek == nil {
                let up = hide + SIMD3<Float>(0, 0.45, 0)
                if !g.solid(at: up) && g.clear(player, up) { peek = up }
            }
            guard let pk = peek else { continue }
            if dd < (best?.0 ?? .infinity) { best = (dd, hide, pk) }
        }
        return best.map { ($0.1, $0.2) }
    }
}

/// "محمي" (covered) indicator with a little hysteresis so it does not flicker.
struct CoverState {
    private(set) var covered = false
    private var streak = 0
    /// `blocked` = every drone that can shoot has no line of sight this check; `threats` = how many could shoot.
    mutating func update(threats: Int, blocked: Int) -> Bool {
        let now = threats > 0 && blocked == threats
        if now == covered { streak = 0; return covered }
        streak += 1
        if streak >= 2 { covered = now; streak = 0 }
        return covered
    }
}

// MARK: - Treasure hunt

enum TreasureRules {
    static let count = 6
    static let duration: Double = 180
    static let pulseCooldown: Double = 3.0
    static let revealRadius: Float = 2.6
    static let revealTime: Double = 5.0
    static let collectRadius: Float = 0.6
    static let points = 500

    /// Picks `count` spots: spread out (≥ 0.9 m apart), 1-6 m from the player, deterministic for a seed.
    static func choose(_ cands: [SIMD3<Float>], player p: SIMD3<Float>, count n: Int = count, seed: UInt64) -> [SIMD3<Float>] {
        var rng = SplitMix(seed: seed)
        var pool = cands.filter { let d = SpawnRules.flatDistance($0, p); return d >= 1.0 && d <= 6 }
        // shuffle deterministically
        if pool.count > 1 {
            for i in stride(from: pool.count - 1, to: 0, by: -1) {
                let j = Int(rng.next() % UInt64(i + 1))
                pool.swapAt(i, j)
            }
        }
        var out: [SIMD3<Float>] = []
        // spread them out; if the room is too cramped for 0.9 m, accept closer spacing rather than fewer artifacts
        for sep: Float in [0.9, 0.6, 0.35] where out.count < n {
            for c in pool where out.count < n {
                if out.allSatisfy({ simd_distance($0, c) >= sep }) { out.append(c) }
            }
        }
        return out
    }

    /// Fallback spots on the floor (no LiDAR / nothing scanned): a ring in the open directions.
    static func floorRing(player p: SIMD3<Float>, floorY: Float, arena: RoomArena?, seed: UInt64) -> [SIMD3<Float>] {
        var rng = SplitMix(seed: seed)
        var out: [SIMD3<Float>] = []
        for i in 0..<(count * 6) {
            let a = Float(i) * 2.39996 + Float(rng.next() % 1000) / 1000
            let wanted = 1.4 + Float(rng.next() % 1000) / 1000 * 2.2
            let r = arena.map { max(1.2, min(wanted, $0.free(atAngle: a) - 0.5)) } ?? wanted
            out.append(SIMD3<Float>(p.x + cos(a) * r, floorY + 0.06, p.z + sin(a) * r))
        }
        return choose(out, player: p, seed: seed &+ 1)
    }

    /// Scanner ping interval for the nearest hidden artifact (closer = faster).
    static func pingInterval(_ d: Float?) -> Double {
        guard let d else { return 2.0 }
        return Double(max(0.35, min(1.6, d * 0.4)))
    }

    static func score(found: Int, timeLeft: Double) -> Int {
        found * points + (found >= count ? Int(max(0, timeLeft)) * 10 : 0)
    }
}

/// Tiny deterministic RNG (tests + seeded placement).
struct SplitMix {
    private var s: UInt64
    init(seed: UInt64) { s = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        s = s &+ 0x9E3779B97F4A7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

// MARK: - Ghost replay

/// One recorded run, in the run's own frame: origin = where you stood at GO, +z = where you faced.
struct GhostRun: Codable, Equatable {
    struct Sample: Codable, Equatable { var t: Float; var x: Float; var y: Float; var z: Float; var yaw: Float; var score: Int }
    struct Hit: Codable, Equatable { var t: Float; var x: Float; var y: Float; var z: Float }
    var version = 1
    var kind: String
    var score: Int
    var samples: [Sample] = []
    var hits: [Hit] = []
    var duration: Float { samples.last?.t ?? 0 }
}

/// Converts between world space and a run's local frame (origin + heading yaw).
struct GhostFrame {
    var origin: SIMD3<Float>
    var yaw: Float      // heading: atan2(fwd.x, fwd.z)

    init(origin: SIMD3<Float>, forward f: SIMD3<Float>) {
        self.origin = origin
        self.yaw = atan2(f.x, f.z)
    }

    func toLocal(_ p: SIMD3<Float>) -> SIMD3<Float> {
        let d = p - origin
        let c = cos(-yaw), s = sin(-yaw)
        return SIMD3<Float>(d.x * c + d.z * s, d.y, -d.x * s + d.z * c)
    }

    func toWorld(_ l: SIMD3<Float>) -> SIMD3<Float> {
        let c = cos(yaw), s = sin(yaw)
        return origin + SIMD3<Float>(l.x * c + l.z * s, l.y, -l.x * s + l.z * c)
    }
}

struct GhostRecorder {
    static let interval: Float = 0.2
    static let maxSamples = 3000            // 10 minutes
    static let maxHits = 2000
    private(set) var run: GhostRun
    private var last: Float = -1

    init(kind: String) { run = GhostRun(kind: kind, score: 0) }

    mutating func sample(t: Float, local p: SIMD3<Float>, yaw: Float, score: Int) {
        guard last < 0 || t - last >= Self.interval - 0.001, run.samples.count < Self.maxSamples else { return }
        last = t
        run.samples.append(.init(t: t, x: p.x, y: p.y, z: p.z, yaw: yaw, score: score))
    }

    mutating func hit(t: Float, local p: SIMD3<Float>) {
        guard run.hits.count < Self.maxHits else { return }
        run.hits.append(.init(t: t, x: p.x, y: p.y, z: p.z))
    }

    mutating func finish(score: Int) -> GhostRun { run.score = score; return run }
}

enum GhostPlayback {
    /// Interpolated pose + score at time t (clamped to the run).
    static func at(_ r: GhostRun, t: Float) -> (pos: SIMD3<Float>, yaw: Float, score: Int)? {
        let s = r.samples
        guard let first = s.first else { return nil }
        if t <= first.t { return (SIMD3(first.x, first.y, first.z), first.yaw, first.score) }
        guard let last = s.last else { return nil }
        if t >= last.t { return (SIMD3(last.x, last.y, last.z), last.yaw, last.score) }
        // binary search the sample just before t
        var lo = 0, hi = s.count - 1
        while hi - lo > 1 {
            let m = (lo + hi) / 2
            if s[m].t <= t { lo = m } else { hi = m }
        }
        let a = s[lo], b = s[hi]
        let k = (t - a.t) / max(0.0001, b.t - a.t)
        let pa = SIMD3<Float>(a.x, a.y, a.z), pb = SIMD3<Float>(b.x, b.y, b.z)
        var dy = b.yaw - a.yaw
        if dy > .pi { dy -= 2 * .pi }
        if dy < -.pi { dy += 2 * .pi }
        return (pa + (pb - pa) * k, a.yaw + dy * k, a.score)
    }

    /// Hits whose time falls in (from, to].
    static func hits(_ r: GhostRun, from: Float, to: Float) -> [GhostRun.Hit] {
        r.hits.filter { $0.t > from && $0.t <= to }
    }
}

/// Best run per mode, saved on this iPhone only (Application Support, never uploaded).
enum GhostStore {
    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("ghosts", isDirectory: true)
    }
    static func url(_ kind: String, in dir: URL? = nil) -> URL { (dir ?? folder).appendingPathComponent("ghost_\(kind).json") }

    static func load(_ kind: String, in dir: URL? = nil) -> GhostRun? {
        guard let d = try? Data(contentsOf: url(kind, in: dir)) else { return nil }
        return try? JSONDecoder().decode(GhostRun.self, from: d)
    }

    /// Saves `run` if it beats the stored best (or there is none). Returns true when saved.
    @discardableResult
    static func offer(_ run: GhostRun, in dir: URL? = nil) -> Bool {
        guard run.samples.count >= 10 else { return false }
        if let old = load(run.kind, in: dir), old.score >= run.score { return false }
        let d = dir ?? folder
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(run) else { return false }
        return (try? data.write(to: url(run.kind, in: dir), options: .atomic)) != nil
    }

    static func clear(in dir: URL? = nil) { try? FileManager.default.removeItem(at: dir ?? folder) }
}

// MARK: - Voice commands (Iraqi Arabic + English)

enum VoiceCommand: String, CaseIterable, Equatable {
    case reload, swap, shield, pause, resume, aim, scan

    var label: String {
        let ar = L.lang == .ar
        switch self {
        case .reload: return ar ? "ريلود" : L.tr("Reload")
        case .swap: return ar ? "بدّل" : L.tr("Swap")
        case .shield: return ar ? "درع" : L.tr("Shield")
        case .pause: return ar ? "وكف" : L.tr("Stop")
        case .resume: return ar ? "كمّل" : L.tr("Go on")
        case .aim: return ar ? "نيشان" : L.tr("Aim")
        case .scan: return ar ? "سكان" : L.tr("Scan")
        }
    }

    /// Words per command, already normalised (see `normalize`).
    static let words: [VoiceCommand: [String]] = [
        .reload: ["ريلود", "رلود", "ريلوود", "ريلود", "عبي", "تعبيه", "تعبئه", "reload", "reloud"],
        .swap: ["بدل", "بدلها", "غير", "سلاح", "switch", "swap"],
        .shield: ["درع", "الدرع", "shield"],
        .pause: ["وكف", "اوكف", "وقف", "اوقف", "استوب", "stop", "pause"],
        .resume: ["كمل", "يلا", "يله", "resume", "continue"],
        .aim: ["نيشان", "صوب", "aim"],
        .scan: ["سكان", "امسح", "نبض", "فحص", "scan"],
    ]

    /// Arabic-tolerant normalisation: no diacritics / tatweel, one alef, ة->ه, ى->ي, گ->ك, ڤ->ف, lowercase.
    static func normalize(_ s: String) -> String {
        var out = ""
        for u in s.lowercased().unicodeScalars {
            switch u.value {
            case 0x064B...0x0652, 0x0670, 0x0640: continue
            case 0x0622, 0x0623, 0x0625, 0x0671: out.unicodeScalars.append("ا")
            case 0x0629: out.unicodeScalars.append("ه")
            case 0x0649: out.unicodeScalars.append("ي")
            case 0x06AF: out.unicodeScalars.append("ك")
            case 0x06A4: out.unicodeScalars.append("ف")
            case 0x0624: out.unicodeScalars.append("و")
            case 0x0626: out.unicodeScalars.append("ي")
            default: out.unicodeScalars.append(u)
            }
        }
        return out
    }

    /// One word (or short phrase) -> command. Leading "و"/"ال" are tolerated ("والدرع", "الريلود").
    static func parse(_ text: String) -> VoiceCommand? {
        let t = normalize(text).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard !t.isEmpty else { return nil }
        for token in t.split(whereSeparator: { $0 == " " || $0 == "،" || $0 == "," }).map(String.init) {
            var variants = [token]
            if token.hasPrefix("و") && token.count > 2 { variants.append(String(token.dropFirst())) }
            if token.hasPrefix("ال") && token.count > 3 { variants.append(String(token.dropFirst(2))) }
            for v in variants {
                for c in allCases where (words[c] ?? []).contains(v) { return c }
            }
        }
        return nil
    }

    /// Commands in a whole phrase, in order (each token at most once).
    static func parseAll(_ text: String) -> [VoiceCommand] {
        normalize(text).split(whereSeparator: { $0 == " " || $0 == "،" || $0 == "," }).compactMap { parse(String($0)) }
    }

    /// Strings handed to the recogniser as context (helps it hear the slang words).
    static var contextual: [String] { ["ريلود", "بدّل", "درع", "وكف", "كمّل", "نيشان", "سكان", "reload", "swap", "shield", "stop"] }
}

/// Babylon Shield (voice "درع" or the shield button): a short barrier against drone fire.
enum ShieldRules {
    static let duration: Double = 3.0
    static let cooldown: Double = 25.0
    static func ready(lastUsed: Double?, now: Double) -> Bool { lastUsed.map { now - $0 >= cooldown } ?? true }
    static func cooldownLeft(lastUsed: Double?, now: Double) -> Double { lastUsed.map { max(0, cooldown - (now - $0)) } ?? 0 }
}

// MARK: - Bidi-safe numbers

enum Bidi {
    /// Wraps a number (or "+100", "3/6", "1:20") in a left-to-right isolate so Arabic text never flips its sign/order.
    static func num(_ s: String) -> String { "\u{2066}" + s + "\u{2069}" }
    static func num(_ n: Int) -> String { num(String(n)) }
    /// Kill popup: "+100 كشّاف" (number isolated, then the drone name).
    static func killPopup(points: Int, name: String, mult: Int) -> String {
        let n = "+\(points)" + (mult > 1 ? " ×\(mult)" : "")
        return name.isEmpty ? num(n) : num(n) + " " + name
    }
}

// MARK: - First-person weapon framing

enum ViewmodelFit {
    /// Settings › HUD: weapon size (0.6...1.2, default 0.85) and weapon FOV / distance (0.9...1.4, default 1.15).
    static let defaultSize: Double = 0.85
    static let defaultReach: Double = 1.15
    /// Extra drop (metres) at hip so the gun sits lower on screen.
    static let lower: Float = 0.014

    /// Hip position for a hold, pushed out by `reach` and lowered.
    static func hip(_ base: SIMD3<Float>, reach: Float) -> SIMD3<Float> {
        SIMD3<Float>(base.x * reach, base.y * reach - lower, base.z * reach)
    }
    /// How big the weapon looks compared with build 9 (size / reach).
    static func apparent(size: Double, reach: Double) -> Double { size / max(0.5, reach) }
}
