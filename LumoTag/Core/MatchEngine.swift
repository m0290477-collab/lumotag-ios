import Foundation

/// Live state of one player during a party match. The host owns the truth and broadcasts snapshots.
struct MatchPlayer: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var colorID: String
    var team: Int
    var shield: Int
    var tags: Int = 0
    var timesTagged: Int = 0
    var isOut: Bool = false
    var recoverAt: Double? = nil
    var guardUntil: Double = 0
    var beamsFired: Int = 0
    var beamsLanded: Int = 0
}

enum HitOutcome: Equatable {
    case ignored(String)
    case hit(remaining: Int)
    case tagged
}

struct MatchSnapshot: Codable, Equatable {
    var players: [MatchPlayer]
    var teamScores: [Int]
    var elapsed: Double
    var over: Bool
    var winners: [String]       // player ids (FFA) or all members of the winning team
    var winningTeam: Int?       // teams only
    var feed: [String]          // last few "A tagged B" lines as "shooterID>targetID"
}

/// Pure, deterministic match rules. No timers or networking here; callers pass `now`.
struct MatchEngine {
    private(set) var rules: MatchRules
    private(set) var players: [MatchPlayer]
    private(set) var teamScores: [Int] = [0, 0]
    private(set) var startedAt: Double
    private(set) var now: Double
    private(set) var over = false
    private(set) var winners: [String] = []
    private(set) var winningTeam: Int? = nil
    private(set) var feed: [String] = []
    private var lastHitFrom: [String: Double] = [:]   // anti-spam: shooter -> time

    init(rules: MatchRules, cards: [PlayerCard], now: Double) {
        self.rules = rules
        self.startedAt = now
        self.now = now
        self.players = cards.map {
            MatchPlayer(id: $0.id, name: $0.name, colorID: $0.colorID, team: rules.mode == .teams ? $0.team : 0,
                        shield: rules.startShield)
        }
    }

    var elapsed: Double { now - startedAt }
    var remaining: Double { max(0, Double(rules.timeLimit) - elapsed) }

    func player(_ id: String) -> MatchPlayer? { players.first { $0.id == id } }
    private func index(_ id: String) -> Int? { players.firstIndex { $0.id == id } }

    /// Maximum damage a single beam may claim, in weapon points (protects against bad/modified messages).
    static let maxBeamDamage = 80
    /// Build 18: most HP one beam can take in a 500 HP squad (a launcher rocket; 3 rockets = out).
    static let squadBeamCap = 190
    /// Minimum seconds between two counted hits from one shooter.
    static let minHitGap = 0.08

    mutating func registerShot(from shooter: String) {
        guard let i = index(shooter) else { return }
        players[i].beamsFired += 1
    }

    @discardableResult
    mutating func applyHit(from shooter: String, to target: String, damage: Int, at time: Double) -> HitOutcome {
        advance(to: time)
        guard !over else { return .ignored("over") }
        guard shooter != target else { return .ignored("self") }
        guard let si = index(shooter), let ti = index(target) else { return .ignored("unknown") }
        if players[si].isOut || players[si].recoverAt != nil { return .ignored("shooter-down") }
        if players[ti].isOut || players[ti].recoverAt != nil { return .ignored("target-down") }
        if rules.mode == .teams && players[si].team == players[ti].team { return .ignored("friendly") }
        // build 18: the gap is per shooter AND target, so one grenade can tag two rivals standing together
        let pair = shooter + ">" + target
        if let last = lastHitFrom[pair], time - last < Self.minHitGap { return .ignored("too-fast") }
        if time < players[ti].guardUntil { return .ignored("guarded") }
        lastHitFrom[pair] = time
        let scale = rules.damageScale
        var dmg = max(1, min(damage, Self.maxBeamDamage)) * scale
        if scale > 1 { dmg = min(dmg, Self.squadBeamCap) }
        players[si].beamsLanded += 1
        players[ti].shield = max(0, players[ti].shield - dmg)
        guard players[ti].shield == 0 else { return .hit(remaining: players[ti].shield) }

        players[si].tags += 1
        players[ti].timesTagged += 1
        feed.append("\(shooter)>\(target)")
        if feed.count > 5 { feed.removeFirst(feed.count - 5) }
        switch rules.mode {
        case .ffa:
            players[ti].isOut = true
        case .teams:
            teamScores[players[si].team] += 1
            if rules.respawn { players[ti].recoverAt = time + rules.recoverSeconds } else { players[ti].isOut = true }
        }
        checkEnd()
        return .tagged
    }

    /// Power core effects that change host state.
    mutating func applyCore(_ core: PowerCore, by id: String, at time: Double) {
        advance(to: time)
        guard let i = index(id), !players[i].isOut, players[i].recoverAt == nil else { return }
        switch core {
        case .aegis: players[i].guardUntil = time + 4
        case .mend: players[i].shield = min(rules.startShield, players[i].shield + 40 * rules.damageScale)
        default: break
        }
    }

    mutating func remove(_ id: String) {
        players.removeAll { $0.id == id }
        checkEnd()
    }

    mutating func advance(to time: Double) {
        guard time >= now else { return }
        now = time
        for i in players.indices {
            if let r = players[i].recoverAt, time >= r {
                players[i].recoverAt = nil
                players[i].shield = rules.startShield
                players[i].guardUntil = time + 1.5   // short spawn guard
            }
        }
        if !over && elapsed >= Double(rules.timeLimit) { finishByTime() }
    }

    private mutating func checkEnd() {
        guard !over else { return }
        switch rules.mode {
        case .ffa:
            let alive = players.filter { !$0.isOut }
            if players.count >= 2 && alive.count <= 1 {
                over = true
                winners = alive.map(\.id)
            } else if players.count < 2 {
                over = true
                winners = players.map(\.id)
            }
        case .teams:
            // build 18: team elimination: a team with nobody left standing loses
            if !rules.respawn, Set(players.map(\.team)).count >= 2 {
                let standing = Set(players.filter { !$0.isOut }.map(\.team))
                if standing.count <= 1 {
                    over = true
                    winningTeam = standing.first
                    winners = standing.first.map { t in players.filter { $0.team == t }.map(\.id) } ?? []
                    return
                }
            }
            if rules.respawn, let t = teamScores.firstIndex(where: { $0 >= rules.teamTarget }) {
                over = true
                winningTeam = t
                winners = players.filter { $0.team == t }.map(\.id)
            } else if Set(players.map(\.team)).count < 2 {
                over = true
                winningTeam = players.first?.team
                winners = players.map(\.id)
            }
        }
    }

    private mutating func finishByTime() {
        over = true
        switch rules.mode {
        case .ffa:
            // Most shield left among those still in; ties share the win.
            let alive = players.filter { !$0.isOut }
            let best = alive.map(\.shield).max() ?? 0
            winners = alive.filter { $0.shield == best }.map(\.id)
        case .teams where !rules.respawn:
            // most players still standing, then most HP left
            func strength(_ t: Int) -> (Int, Int) {
                let alive = players.filter { $0.team == t && !$0.isOut }
                return (alive.count, alive.reduce(0) { $0 + $1.shield })
            }
            let a = strength(0), b = strength(1)
            if a == b { winningTeam = nil; winners = [] }
            else {
                let t = (a.0, a.1) > (b.0, b.1) ? 0 : 1
                winningTeam = t
                winners = players.filter { $0.team == t }.map(\.id)
            }
        case .teams:
            if teamScores[0] == teamScores[1] {
                winningTeam = nil
                winners = []
            } else {
                let t = teamScores[0] > teamScores[1] ? 0 : 1
                winningTeam = t
                winners = players.filter { $0.team == t }.map(\.id)
            }
        }
    }

    /// Final placing: winners first, then by tags, then shield.
    func standings() -> [MatchPlayer] {
        players.sorted { a, b in
            let aw = winners.contains(a.id), bw = winners.contains(b.id)
            if aw != bw { return aw }
            if a.tags != b.tags { return a.tags > b.tags }
            if a.isOut != b.isOut { return !a.isOut }
            return a.shield > b.shield
        }
    }

    func snapshot() -> MatchSnapshot {
        MatchSnapshot(players: players, teamScores: teamScores, elapsed: elapsed, over: over,
                      winners: winners, winningTeam: winningTeam, feed: feed)
    }
}

/// Client-side heat model for a blaster (keeps the fire button honest).
struct HeatGauge: Equatable {
    var value: Double = 0
    var overheated = false
    var lastShot: Double = -10
    static let coolRate = 34.0      // per second
    static let coolDelay = 0.35
    static let resumeAt = 30.0

    mutating func update(now: Double, dt: Double) {
        if now - lastShot > Self.coolDelay { value = max(0, value - Self.coolRate * dt) }
        if overheated && value <= Self.resumeAt { overheated = false }
    }

    /// Returns true if the shot is allowed.
    mutating func shoot(heat: Double, now: Double) -> Bool {
        guard !overheated else { return false }
        value = min(100, value + heat)
        lastShot = now
        if value >= 100 { overheated = true }
        return true
    }

    mutating func vent() { value = 0; overheated = false }
}
