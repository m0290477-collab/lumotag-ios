import Foundation

struct MatchResult: Equatable {
    let mode: GameMode
    let score: Int
    let shots: Int
    let hits: Int
    let kills: Int
    let wave: Int
    let seconds: Double
    let victory: Bool
    let sparks: Int
    let xp: Int
    /// False when the run was left early (no best / leaderboard).
    let ranked: Bool
    var accuracy: Int { shots == 0 ? 0 : Int((Double(hits) / Double(shots) * 100).rounded()) }
    /// The number that ranks this run (score, or Boss Rush clear time in centiseconds; nil = not rankable).
    var rankValue: Int? {
        if mode == .bossRush { return victory ? Int((seconds * 100).rounded()) : nil }
        return score
    }
}

/// Pure match rules (no AR, unit-tested). The AR arena asks it what to spawn and tells it what happened.
final class MatchLogic {
    enum Enemy: Equatable { case scout, boss(level: Int) }

    let mode: GameMode
    private(set) var weapon: Weapon
    /// Weapon switch in progress (no firing while the new gun comes up).
    private(set) var switchLeft: Double = 0
    static let switchTime: Double = 0.45
    private(set) var score = 0
    private(set) var health = 100
    private(set) var ammo: Int
    private(set) var shots = 0
    private(set) var hits = 0
    private(set) var kills = 0
    private(set) var wave = 1
    private(set) var elapsed: Double = 0
    private(set) var over = false
    private(set) var victory = false
    private(set) var quit = false
    private(set) var reloadLeft: Double = 0
    private(set) var bossesDown = 0
    private var lastShot: Double = -10
    /// Seconds since the last shot (overheating guns cool down after a short pause).
    private var sinceShot: Double = 10
    private var coolAcc: Double = 0
    /// Enemies of the current wave not spawned yet.
    private(set) var queue: [Enemy] = []
    private(set) var alive = 0

    static let timeAttackLength: Double = 90
    /// Longest cell swap / overheat time of any weapon (every weapon's `reload` is at most this).
    static let reloadTime: Double = 1.1
    static let bossCount = 3

    init(mode: GameMode, weapon: Weapon) {
        self.mode = mode
        self.weapon = weapon
        ammo = weapon.magazine
        queue = Self.wave(1, mode: mode)
    }

    var timeLeft: Double? { mode == .timeAttack ? max(0, Self.timeAttackLength - elapsed) : nil }
    var reloading: Bool { reloadLeft > 0 }
    /// Overheating guns: locked while they cool down from empty.
    var overheated: Bool { weapon.overheats && reloadLeft > 0 }
    /// 0 (cold / full cell) ... 1 (hot / empty).
    var heat: Double { 1 - Double(ammo) / Double(max(1, weapon.magazine)) }

    /// Enemies of wave `n`.
    static func wave(_ n: Int, mode: GameMode) -> [Enemy] {
        switch mode {
        case .bossRush:
            guard n <= bossCount else { return [] }
            return [.boss(level: n), .scout, .scout]
        case .timeAttack:
            return Array(repeating: .scout, count: 6 + n * 2)
        default:
            var list: [Enemy] = Array(repeating: .scout, count: 2 + n)
            if n % 5 == 0 { list.append(.boss(level: n / 5)) }
            return list
        }
    }

    /// How many may fly at once.
    var maxAlive: Int {
        switch mode {
        case .timeAttack: return 4
        case .bossRush: return 3
        default: return min(2 + wave / 2, 5)
        }
    }

    static func health(of e: Enemy) -> Int {
        switch e {
        case .scout: return 100
        case .boss(let lv): return 900 + lv * 300
        }
    }
    static func points(for e: Enemy) -> Int {
        switch e {
        case .scout: return 100
        case .boss: return 1_000
        }
    }

    /// The next enemy to bring in, if there is room.
    func nextSpawn() -> Enemy? {
        guard !over, alive < maxAlive, !queue.isEmpty else { return nil }
        alive += 1
        return queue.removeFirst()
    }

    func canFire(now: Double) -> Bool { !over && !reloading && switchLeft <= 0 && ammo > 0 && now - lastShot >= weapon.interval }

    /// Swaps to another weapon (full cell; firing waits for the switch animation).
    func switchWeapon(_ w: Weapon) {
        guard !over, w.id != weapon.id else { return }
        weapon = w
        ammo = w.magazine
        reloadLeft = 0
        coolAcc = 0
        switchLeft = Self.switchTime
    }

    /// A shot left the barrel. Starts a reload when the magazine runs dry.
    func fired(now: Double) {
        guard canFire(now: now) else { return }
        lastShot = now
        sinceShot = 0
        shots += 1
        ammo -= 1
        if ammo == 0 { reloadLeft = weapon.reload }
    }

    func reload() {
        guard !reloading, ammo < weapon.magazine, !over else { return }
        // an overheating gun vents for the time its heat needs (a full vent = the overheat time)
        reloadLeft = weapon.overheats ? max(0.3, weapon.reload * heat) : weapon.reload
    }

    /// A shot hit something; returns the points earned (0 when the enemy survived).
    @discardableResult
    func hit(_ e: Enemy, killed: Bool) -> Int {
        guard !over else { return 0 }
        hits += 1
        guard killed else { return 0 }
        kills += 1
        alive = max(0, alive - 1)
        let p = Self.points(for: e)
        score += p
        if case .boss = e { bossesDown += 1 }
        checkWave()
        return p
    }

    private func checkWave() {
        guard alive == 0, queue.isEmpty else { return }
        if mode == .bossRush && bossesDown >= Self.bossCount {
            finish(victory: true)
            return
        }
        if mode == .waves { score += 50 * wave }
        wave += 1
        queue = Self.wave(wave, mode: mode)
        if queue.isEmpty { finish(victory: true) }
    }

    func damage(_ n: Int) {
        guard !over else { return }
        health = max(0, health - n)
        if health == 0 { finish(victory: false) }
    }

    func tick(_ dt: Double) {
        guard !over else { return }
        elapsed += dt
        sinceShot += dt
        if switchLeft > 0 { switchLeft = max(0, switchLeft - dt) }
        if reloadLeft > 0 {
            reloadLeft = max(0, reloadLeft - dt)
            if reloadLeft == 0 { ammo = weapon.magazine; coolAcc = 0 }
        } else if weapon.overheats && sinceShot > 0.35 && ammo < weapon.magazine {
            // passive cooling: a full gun in 1.6 s
            coolAcc += dt * Double(weapon.magazine) / 1.6
            let n = Int(coolAcc)
            if n > 0 { coolAcc -= Double(n); ammo = min(weapon.magazine, ammo + n) }
        }
        if mode == .timeAttack && elapsed >= Self.timeAttackLength { finish(victory: true) }
    }

    func leave() {
        guard !over else { return }
        quit = true
        finish(victory: false)
    }

    private func finish(victory v: Bool) {
        over = true
        victory = v
    }

    func result() -> MatchResult {
        let base = min(score / 25, 400)
        let sparks = quit ? 0 : base + (victory ? 50 : 0)
        let ranked = !quit && (mode != .bossRush || victory)
        return MatchResult(mode: mode, score: score, shots: shots, hits: hits, kills: kills, wave: wave, seconds: elapsed,
                           victory: victory, sparks: sparks, xp: quit ? 0 : score / 5 + kills * 5, ranked: ranked)
    }
}
