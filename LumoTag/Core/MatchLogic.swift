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
    // build 39 modes
    /// Drone toughness by the player's level (Progression.difficulty).
    var difficulty = Progression.difficulty(1)
    /// Zone Control: 0...100 (drones drain it, kills give some back).
    private(set) var zone: Double = 100
    /// Capture the Core: cores collected.
    private(set) var cores = 0
    static let coreGoal = 25
    /// Weapon Ladder: rung 0...7 (weapon index), kills on this rung.
    private(set) var rung = 0
    private(set) var rungKills = 0
    static let rungGoal = 3
    /// The ladder moved the player to a new weapon (the arena swaps the model and clears this).
    var ladderChanged = false
    /// VS Bots: the three rival bots' scores.
    private(set) var bots: [(name: String, score: Int)] = [("NOVA-7", 0), ("KRAKEN", 0), ("ZEPHYR", 0)]
    private var botAcc: [Double] = [0, 0, 0]
    private var botRate: [Double] = [0, 0, 0]
    static let sniperGoal = 15
    /// Longest cell swap / overheat time of any weapon (every weapon's `reload` is at most this).
    static let reloadTime: Double = 1.1
    static let bossCount = 3

    init(mode: GameMode, weapon: Weapon, level: Int = 1) {
        self.mode = mode
        let w = Self.forcedWeapon(mode) ?? weapon
        self.weapon = w
        ammo = w.magazine
        difficulty = Progression.difficulty(level)
        queue = Self.wave(1, mode: mode)
        // bots score like a player of about the same level (a little random each match)
        let base = 9.0 + Double(min(level, 200)) * 0.04
        botRate = [base * Double.random(in: 0.75...1.05), base * Double.random(in: 0.85...1.15), base * Double.random(in: 0.95...1.25)]
    }

    /// Modes that hand the player a weapon (Sniper Duel: the sniper; Weapon Ladder: the first rung).
    static func forcedWeapon(_ m: GameMode) -> Weapon? {
        switch m {
        case .sniperDuel: return Catalog.weapon("lance")
        case .ladder: return Catalog.weapon(ladder[0])
        default: return nil
        }
    }
    static let ladder = ["vex", "duals", "smg", "storm", "arc", "warden", "cannon", "lance"]

    /// Length of a timed mode (nil = no clock).
    static func length(_ m: GameMode) -> Double? {
        switch m {
        case .timeAttack: return timeAttackLength
        case .training, .vsBots, .zone: return 120
        case .ffa, .teams: return 180
        case .core: return 150
        case .sniperDuel: return 180
        default: return nil
        }
    }
    var timeLeft: Double? { Self.length(mode).map { max(0, $0 - elapsed) } }
    /// Drones fire back (not in the Training Range).
    var dronesShoot: Bool { mode != .training }
    /// Damage of one drone hit on the player.
    var hitDamage: Int { mode == .oneShot ? 34 : difficulty.damage }
    /// Seconds between a drone's shots (x difficulty).
    var fireFactor: Double { difficulty.fireEvery * (mode == .survival ? 0.85 : 1) }
    /// Short objective line for the HUD ("" = none).
    var objective: String {
        switch mode {
        case .zone: return T("ZONE ", "المنطقة ") + "\(Int(zone.rounded()))%"
        case .core: return T("CORES ", "النوى ") + "\(cores)/\(Self.coreGoal)"
        case .ladder: return T("LADDER ", "السلّم ") + "\(rung + 1)/\(Self.ladder.count) · \(rungKills)/\(Self.rungGoal)"
        case .sniperDuel: return T("KILLS ", "تدمير ") + "\(kills)/\(Self.sniperGoal)"
        case .vsBots:
            let place = 1 + bots.filter { $0.score > score }.count
            return T("PLACE ", "المركز ") + "\(place)/4"
        case .survival: return T("TIME ", "الوقت ") + String(format: "%d:%02d", Int(elapsed) / 60, Int(elapsed) % 60)
        case .training: return T("PRACTICE", "تدريب")
        case .oneShot: return T("ONE SHOT", "طلقة وحدة")
        default: return ""
        }
    }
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
        case .timeAttack, .training, .vsBots, .zone, .core, .sniperDuel, .ffa, .teams:
            return Array(repeating: .scout, count: 6 + n * 2)
        case .survival:
            var list: [Enemy] = Array(repeating: .scout, count: 4 + n * 2)
            if n % 4 == 0 { list.append(.boss(level: n / 4)) }
            return list
        case .ladder:
            return Array(repeating: .scout, count: 5 + n)
        default:
            var list: [Enemy] = Array(repeating: .scout, count: 2 + n)
            if n % 5 == 0 { list.append(.boss(level: n / 5)) }
            return list
        }
    }

    /// How many may fly at once.
    var maxAlive: Int {
        switch mode {
        case .timeAttack, .training, .vsBots, .core, .ffa, .teams: return 4
        case .bossRush: return 3
        case .survival: return min(3 + wave / 2, 7)
        case .sniperDuel: return 3
        default: return min(2 + wave / 2, 5)
        }
    }

    static func health(of e: Enemy) -> Int {
        switch e {
        case .scout: return 100
        case .boss(let lv): return 900 + lv * 300
        }
    }
    /// Health of a drone in this match (player level scales it; One Shot: one hit always destroys).
    func health(of e: Enemy) -> Int {
        if mode == .oneShot { return 1 }
        if mode == .training { return Self.health(of: e) }
        return Int((Double(Self.health(of: e)) * difficulty.health).rounded())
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
        switch mode {
        case .zone: zone = min(100, zone + 6)
        case .core:
            cores += 1
            if cores >= Self.coreGoal { finish(victory: true); return p }
        case .sniperDuel:
            if kills >= Self.sniperGoal { finish(victory: true); return p }
        case .ladder:
            rungKills += 1
            if rungKills >= Self.rungGoal {
                rungKills = 0
                rung += 1
                if rung >= Self.ladder.count { finish(victory: true); return p }
                let w = Catalog.weapon(Self.ladder[rung])
                weapon = w; ammo = w.magazine; reloadLeft = 0; coolAcc = 0; switchLeft = Self.switchTime
                ladderChanged = true
            }
        default: break
        }
        checkWave()
        return p
    }

    private func checkWave() {
        guard alive == 0, queue.isEmpty else { return }
        if mode == .bossRush && bossesDown >= Self.bossCount {
            finish(victory: true)
            return
        }
        if mode == .waves || mode == .survival { score += 50 * wave }
        wave += 1
        queue = Self.wave(wave, mode: mode)
        if queue.isEmpty { finish(victory: true) }
    }

    /// Build 41: an enemy left without being destroyed (a kamikaze drone that reached the player): it no longer
    /// counts as alive, so the wave can still end.
    func lost(_ e: Enemy) {
        guard !over else { return }
        alive = max(0, alive - 1)
        checkWave()
    }

    /// Build 41: extra points (a homing missile shot down, a shield broken).
    func bonus(_ p: Int) {
        guard !over, p > 0 else { return }
        score += p
    }

    /// Build 44 (owner: "almost impossible to beat"): what a drone hit really costs in Camera Play. Early waves hit
    /// softer (ramp 0.5 -> 1 over the first 6 waves), the chosen difficulty scales it, and after a hit you cannot be
    /// hit again for 0.8 s. Party modes (friends) keep the raw numbers so everyone plays by the same rules.
    private var lastHurt: Double = -10
    var arRamp: Double { min(1, 0.5 + 0.1 * Double(max(0, wave - 1))) }
    func hurtScaled(_ n: Int) {
        guard !over, mode != .training else { return }
        if mode.party || mode == .oneShot { damage(n); return }
        guard elapsed - lastHurt >= 0.8 else { return }
        lastHurt = elapsed
        let d = GameDifficulty.current
        damage(max(1, Int((Double(n) * d.arIncoming * arRamp).rounded())))
    }

    func damage(_ n: Int) {
        guard !over, mode != .training else { return }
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
        switch mode {
        case .zone:
            zone = max(0, zone - dt * Double(alive) * 1.1)
            if zone <= 0 { finish(victory: false); return }
        case .vsBots:
            for i in bots.indices {
                botAcc[i] += dt * botRate[i]
                if botAcc[i] >= 100 { botAcc[i] -= 100; bots[i].score += 100 }
            }
        default: break
        }
        if let len = Self.length(mode), elapsed >= len {
            switch mode {
            case .vsBots: finish(victory: bots.allSatisfy { $0.score < score })
            case .core: finish(victory: cores >= Self.coreGoal)
            case .sniperDuel: finish(victory: kills >= Self.sniperGoal)
            default: finish(victory: true)
            }
        }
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
        var sparks = Progression.runSparks(score: score, victory: victory, quit: quit)   // b43: tiny per run
        if mode == .training { sparks = 0 }
        let ranked = !quit && (mode != .bossRush || victory) && mode != .training
        let acc = shots == 0 ? 0 : hits * 100 / shots
        var xp = Progression.matchXP(kills: kills, wave: wave, seconds: elapsed, win: victory, quit: quit, accuracy: acc)
        if mode == .training { xp /= 4 }
        return MatchResult(mode: mode, score: score, shots: shots, hits: hits, kills: kills, wave: wave, seconds: elapsed,
                           victory: victory, sparks: sparks, xp: xp, ranked: ranked)
    }
}
