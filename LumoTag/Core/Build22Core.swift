import Foundation
import simd

// Build 22: the Try-it range rules (pure, unit-tested). Auto-aim locks one drone, leads it (aims where it will be
// when the round arrives, the drones' motion is known exactly), fires only as many rounds as the drone still needs,
// and every round that lands damages it; three hits destroy it and it comes back a moment later somewhere else.

struct TryStats: Equatable {
    var shots = 0
    var hits = 0
    var kills = 0
    var accuracy: Int { shots == 0 ? 0 : Int((Double(hits) / Double(shots) * 100).rounded()) }
}

struct RangeSim {
    struct Drone {
        var base: SIMD3<Float>
        var phase: Double
        var hp: Int
        var downUntil: Double = 0
        /// Bumps on every respawn, so a round fired at the old one cannot hit the new one.
        var life = 0
        func up(_ t: Double) -> Bool { t >= downUntil }
    }

    struct Round {
        let arrive: Double
        let target: Int
        let life: Int
        let point: SIMD3<Float>
    }

    enum Event: Equatable {
        /// A round left the muzzle toward `point` (the lead point) at drone `target`.
        case shot(target: Int, point: SIMD3<Float>)
        /// A round landed on drone `target` at `point`; `kill` when it destroyed it.
        case hit(target: Int, point: SIMD3<Float>, kill: Bool)
        /// A round arrived but the drone was gone / not there (should not happen with lead aim).
        case miss(target: Int)
        /// Drone `target` is back at a new spot.
        case respawn(target: Int, at: SIMD3<Float>)
    }

    static let hpPerDrone = 3
    static let shotGap = 0.12
    static let lockPause = 0.38
    static let respawnDelay = 1.5
    /// Hit radius around a drone's centre (metres).
    static let radius: Float = 0.17
    /// Spots the drones fly at (camera at the origin, looking down -z).
    static let spots: [SIMD3<Float>] = [[-0.8, -0.12, -2.5], [0.1, 0.22, -3.0], [0.9, -0.28, -2.3], [-0.35, 0.3, -2.8], [0.55, 0.05, -2.7], [-0.95, 0.1, -3.1]]

    var drones: [Drone]
    var clock: Double = 0
    var stats = TryStats()
    var lock: Int? = nil
    var rounds: [Round] = []
    var nextShot: Double = 0.45
    var auto = true
    private var spawnCursor = 3

    init() {
        drones = (0..<3).map { i in Drone(base: Self.spots[i], phase: Double(i) * 2.1, hp: Self.hpPerDrone) }
    }

    /// Where drone `i` is at time `t` (slow figure-of-eight hover around its base).
    func position(_ i: Int, at t: Double) -> SIMD3<Float> {
        let d = drones[i]
        return d.base + SIMD3<Float>(Float(sin(t * 0.8 + d.phase)) * 0.22, Float(sin(t * 1.3 + d.phase)) * 0.07, 0)
    }

    /// Rounds already flying at drone `i` (its current life).
    func inFlight(_ i: Int) -> Int { rounds.filter { $0.target == i && $0.life == drones[i].life }.count }

    /// Lead point: where the drone will be when a round fired now arrives. `flight` gives seconds to reach a point.
    func lead(_ i: Int, flight: (SIMD3<Float>) -> Double) -> (point: SIMD3<Float>, arrive: Double) {
        var t = clock + flight(position(i, at: clock))
        for _ in 0..<3 { t = clock + flight(position(i, at: t)) }
        return (position(i, at: t), t)
    }

    /// The drone to lock next: the live one closest to the aim direction `fwd` (from the origin) that still needs hits.
    func pickTarget(fwd: SIMD3<Float>) -> Int? {
        var best: Int?
        var bestDot: Float = -2
        for i in drones.indices where drones[i].up(clock) && drones[i].hp - inFlight(i) > 0 {
            let k = simd_dot(simd_normalize(position(i, at: clock)), simd_normalize(fwd))
            if k > bestDot { bestDot = k; best = i }
        }
        return best
    }

    /// Fire one round at drone `i` now (manual or auto). Returns the shot event.
    mutating func fire(at i: Int, flight: (SIMD3<Float>) -> Double) -> Event? {
        guard drones.indices.contains(i), drones[i].up(clock) else { return nil }
        let l = lead(i, flight: flight)
        rounds.append(Round(arrive: l.arrive, target: i, life: drones[i].life, point: l.point))
        stats.shots += 1
        return .shot(target: i, point: l.point)
    }

    /// Advance by `dt`. `fwd` is where the camera points (for picking the next lock).
    mutating func step(_ dt: Double, fwd: SIMD3<Float>, flight: (SIMD3<Float>) -> Double) -> [Event] {
        clock += dt
        var out: [Event] = []
        // respawns
        for i in drones.indices where drones[i].downUntil > 0 && clock >= drones[i].downUntil && drones[i].hp <= 0 {
            drones[i].hp = Self.hpPerDrone
            drones[i].life += 1
            drones[i].base = Self.spots[spawnCursor % Self.spots.count]
            drones[i].phase += 1.3
            spawnCursor += 1
            out.append(.respawn(target: i, at: position(i, at: clock)))
        }
        // rounds that arrived
        let due = rounds.filter { $0.arrive <= clock }
        rounds.removeAll { $0.arrive <= clock }
        for r in due {
            let alive = drones[r.target].life == r.life && drones[r.target].hp > 0
            let actual = position(r.target, at: r.arrive)
            if alive && simd_distance(actual, r.point) <= Self.radius {
                stats.hits += 1
                drones[r.target].hp -= 1
                let kill = drones[r.target].hp <= 0
                if kill {
                    stats.kills += 1
                    drones[r.target].downUntil = clock + Self.respawnDelay
                    if lock == r.target { lock = nil }
                }
                out.append(.hit(target: r.target, point: actual, kill: kill))
            } else {
                out.append(.miss(target: r.target))
            }
        }
        guard auto else { return out }
        // keep the lock while that drone still needs rounds, otherwise pick the next one
        if let l = lock, !(drones[l].up(clock) && drones[l].hp - inFlight(l) > 0) { lock = nil; nextShot = max(nextShot, clock + Self.lockPause) }
        if lock == nil { lock = pickTarget(fwd: fwd) }
        if let l = lock, clock >= nextShot, let e = fire(at: l, flight: flight) {
            out.append(e)
            nextShot = clock + Self.shotGap
        }
        return out
    }
}

/// Shortest-turn camera aim (yaw about +y, pitch about +x) that looks from `from` at `to`.
enum AimMath {
    static func yawPitch(from a: SIMD3<Float>, to b: SIMD3<Float>) -> (yaw: Float, pitch: Float) {
        let d = b - a
        let yaw = atan2(-d.x, -d.z)
        let pitch = atan2(d.y, (d.x * d.x + d.z * d.z).squareRoot())
        return (yaw, pitch)
    }

    /// Forward vector for a yaw / pitch (matches ArenaCore's camera orientation).
    static func forward(yaw: Float, pitch: Float) -> SIMD3<Float> {
        let q = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: pitch, axis: [1, 0, 0])
        return q.act([0, 0, -1])
    }

    /// Moves `cur` toward `target` angle by at most rate·dt (handles the ±π wrap).
    static func approach(_ cur: Float, _ target: Float, rate: Float, dt: Float) -> Float {
        var d = target - cur
        while d > .pi { d -= 2 * .pi }
        while d < -.pi { d += 2 * .pi }
        let step = max(-rate * dt, min(rate * dt, d * min(1, dt * 9)))
        return cur + step
    }
}
