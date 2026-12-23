import Foundation

/// Build 9: three daily challenges with real Sparks rewards. Progress is the change in the player's real stats since
/// the day started (a snapshot is taken the first time the day is seen), so nothing can be counted twice.
struct DailyChallenge: Identifiable, Equatable {
    enum Kind: String, CaseIterable { case drones, wave, boss, hits, matches, modeWin }
    let id: String
    let kind: Kind
    let goal: Int
    let reward: Int

    var title: String {
        let ar = L.lang == .ar
        switch kind {
        case .drones: return ar ? "طفّي \(goal) درون" : "Clear \(goal) drones"
        case .wave: return ar ? "وصل الموجة \(goal) بالأمواج" : "Reach wave \(goal) in Waves"
        case .boss: return ar ? "اهزم \(goal) زعيم" : "Beat \(goal) boss\(goal > 1 ? "es" : "")"
        case .hits: return ar ? "صيب \(goal) إصابة" : "Land \(goal) hits"
        case .matches: return ar ? "العب \(goal) مباراة جماعية أو أونلاين" : "Play \(goal) party or online match\(goal > 1 ? "es" : "")"
        case .modeWin: return ar ? "افز بنمط فردي خاص (النواة، الوقت، الزعماء)" : "Win a special solo mode (Core, Time, Rush)"
        }
    }

    /// Progress from the stats now vs. the snapshot at the start of the day.
    func progress(now s: Stats, base b: Stats, modeWinsNow: Int, modeWinsBase: Int, todayBestWave: Int = 0) -> Int {
        let p: Int
        switch kind {
        case .drones: p = s.drones - b.drones
        case .wave: p = todayBestWave
        case .boss: p = s.bosses - b.bosses
        case .hits: p = s.hitsCounted - b.hitsCounted
        case .matches: p = s.matches - b.matches
        case .modeWin: p = modeWinsNow - modeWinsBase
        }
        return max(0, min(goal, p))
    }

    /// The day's three challenges (same for everyone on that date, different kinds).
    static func forDay(_ day: String) -> [DailyChallenge] {
        var h: UInt64 = 1469598103934665603
        for b in day.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        var g = SeededRandom(seed: h)
        let kinds = Kind.allCases.shuffled(using: &g).prefix(3)
        return kinds.map { k in
            switch k {
            case .drones: let n = [25, 40, 60].randomElement(using: &g) ?? 40; return DailyChallenge(id: "\(day)-d", kind: k, goal: n, reward: n * 3)
            case .wave: let n = [5, 7, 10].randomElement(using: &g) ?? 5; return DailyChallenge(id: "\(day)-w", kind: k, goal: n, reward: n * 20)
            case .boss: return DailyChallenge(id: "\(day)-b", kind: k, goal: 1, reward: 150)
            case .hits: let n = [80, 150, 250].randomElement(using: &g) ?? 150; return DailyChallenge(id: "\(day)-h", kind: k, goal: n, reward: n)
            case .matches: return DailyChallenge(id: "\(day)-m", kind: k, goal: 1, reward: 120)
            case .modeWin: return DailyChallenge(id: "\(day)-x", kind: k, goal: 1, reward: 180)
            }
        }
    }
}

extension ProfileStore {
    /// Rolls the daily snapshot over when the day changed. Call on Home appear.
    func refreshDaily(today: Date = Date()) {
        let day = Progression.dayKey(today)
        guard profile.dailyDay != day else { return }
        var p = profile
        p.dailyDay = day
        p.dailyBase = p.stats
        p.dailyClaimed = []
        // remember how many special-mode wins there were (kept as a hidden counter in modeWins)
        p.modeWins["_dailyBaseWins"] = p.modeWins.filter { !$0.key.hasPrefix("_") }.values.reduce(0, +)
        profile = p
    }

    var dailyChallenges: [DailyChallenge] { DailyChallenge.forDay(profile.dailyDay ?? Progression.dayKey(Date())) }

    func dailyProgress(_ c: DailyChallenge) -> Int {
        let winsNow = profile.modeWins.filter { !$0.key.hasPrefix("_") }.values.reduce(0, +)
        return c.progress(now: profile.stats, base: profile.dailyBase, modeWinsNow: winsNow, modeWinsBase: profile.modeWins["_dailyBaseWins"] ?? winsNow,
                          todayBestWave: profile.runs.filter { $0.modeKind == .waves && Progression.dayKey($0.date) == profile.dailyDay }.map(\.wave).max() ?? 0)
    }

    /// Pays the reward once when the goal is met.
    @discardableResult
    func claimDaily(_ c: DailyChallenge) -> Bool {
        guard dailyProgress(c) >= c.goal, !profile.dailyClaimed.contains(c.id) else { return false }
        var p = profile
        p.dailyClaimed.append(c.id)
        p.sparks += c.reward
        profile = p
        return true
    }
}
