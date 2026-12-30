import Foundation

/// Build 19: five daily challenges (easy, easy, medium, medium, hard) and three weekly ones (medium, hard, elite).
/// Progress is the change in the player's real stats since the day / ISO week started (local time; a snapshot is
/// taken the first time the period is seen), so nothing can be counted twice. Rewards are paid once, on Claim.
struct DailyChallenge: Identifiable, Equatable {
    enum Kind: String, CaseIterable { case drones, wave, boss, hits, matches, modeWin, accuracy, score }
    let id: String
    let kind: Kind
    let goal: Int
    let reward: Int
    var tier: ChallengeTier = .easy
    var weekly = false
    /// Weekly elite challenges also give a cache.
    var cache = 0

    var title: String {
        let ar = L.lang == .ar
        let when = weekly ? (ar ? " هالأسبوع" : L.tr(" this week")) : ""
        switch kind {
        case .drones: return ar ? "طفّي \(goal) درون\(when)" : L.trf("Clear {0} drones{1}", "\(goal)", "\(when)")
        case .wave: return ar ? "وصل الموجة \(goal) بالأمواج" : L.trf("Reach wave {0} in Waves", "\(goal)")
        case .boss: return ar ? "اهزم \(goal) زعيم\(when)" : L.trf("Beat {0} boss{1}{2}", "\(goal)", "\(goal > 1 ? "es" : "")", "\(when)")
        case .hits: return ar ? "صيب \(goal) إصابة\(when)" : L.trf("Land {0} hits{1}", "\(goal)", "\(when)")
        case .matches: return ar ? "العب \(goal) مباراة جماعية أو أونلاين\(when)" : L.trf("Play {0} party or online match{1}{2}", "\(goal)", "\(goal > 1 ? "es" : "")", "\(when)")
        case .modeWin: return ar ? "افز \(goal) مرة بنمط فردي خاص (النواة، الوقت، الزعماء)" : L.trf("Win a special solo mode {0}× (Core, Time, Rush)", "\(goal)")
        case .accuracy:
            let n = weekly ? ChallengeRules.weeklyAccuracyShots : ChallengeRules.dailyAccuracyShots
            return ar ? "دقة \(goal)٪ أو أكثر (على الأقل \(n) طلقة)" : L.trf("Hit {0}% or better (at least {1} shots)", "\(goal)", "\(n)")
        case .score: return ar ? "سجّل \(goal) نقطة بجولة أمواج وحدة" : L.trf("Score {0} in one Waves run", "\(goal)")
        }
    }
    /// Shown next to the bar: "92/150", "58%/62%".
    func progressText(_ p: Int) -> String { kind == .accuracy ? "\(p)%/\(goal)%" : "\(p)/\(goal)" }

    /// Progress from the stats now vs. the snapshot at the start of the period.
    func progress(now s: Stats, base b: Stats, modeWinsNow: Int, modeWinsBase: Int, bestWave: Int = 0, bestScore: Int = 0) -> Int {
        let p: Int
        switch kind {
        case .drones: p = s.drones - b.drones
        case .wave: p = bestWave
        case .boss: p = s.bosses - b.bosses
        case .hits: p = s.hitsCounted - b.hitsCounted
        case .matches: p = s.matches - b.matches
        case .modeWin: p = modeWinsNow - modeWinsBase
        case .accuracy:
            let fired = s.beamsFired - b.beamsFired, landed = s.beamsLanded - b.beamsLanded
            let need = weekly ? ChallengeRules.weeklyAccuracyShots : ChallengeRules.dailyAccuracyShots
            p = fired >= need ? Int((Double(landed) / Double(max(1, fired)) * 100).rounded(.down)) : 0
        case .score: p = bestScore
        }
        return max(0, min(goal, p))
    }

    /// Goals and Sparks per tier (easy, medium, hard, elite).
    static func table(_ k: Kind) -> (goals: [Int], rewards: [Int]) {
        switch k {
        case .drones: return ([40, 90, 160, 0], [70, 140, 260, 0])
        case .wave: return ([6, 10, 15, 0], [70, 150, 280, 0])
        case .boss: return ([1, 2, 4, 0], [80, 160, 300, 0])
        case .hits: return ([150, 350, 700, 0], [60, 140, 260, 0])
        case .matches: return ([1, 2, 4, 0], [80, 150, 280, 0])
        case .modeWin: return ([1, 2, 3, 0], [90, 170, 300, 0])
        case .accuracy: return ([50, 62, 75, 0], [70, 150, 280, 0])
        case .score: return ([3000, 7000, 14000, 0], [70, 150, 280, 0])
        }
    }
    static func weeklyTable(_ k: Kind) -> (goals: [Int], rewards: [Int]) {
        switch k {
        case .drones: return ([0, 400, 800, 1500], [0, 400, 700, 1100])
        case .wave: return ([0, 14, 18, 24], [0, 400, 700, 1100])
        case .boss: return ([0, 6, 12, 20], [0, 400, 700, 1100])
        case .hits: return ([0, 1500, 3000, 6000], [0, 400, 700, 1100])
        case .matches: return ([0, 5, 10, 20], [0, 400, 700, 1100])
        case .modeWin: return ([0, 4, 8, 12], [0, 400, 700, 1100])
        case .accuracy: return ([0, 60, 68, 78], [0, 400, 700, 1100])
        case .score: return ([0, 10000, 18000, 30000], [0, 400, 700, 1100])
        }
    }

    private static func seed(_ key: String) -> UInt64 {
        var h: UInt64 = 1469598103934665603
        for b in key.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return h
    }

    /// The day's five challenges (same for everyone on that date, all different kinds).
    static func forDay(_ day: String) -> [DailyChallenge] {
        var g = SeededRandom(seed: seed(day))
        let kinds = Challenge31.pickable.shuffled(using: &g).prefix(ChallengeRules.dailyTiers.count)
        return zip(kinds, ChallengeRules.dailyTiers).map { k, t in
            let tb = table(k)
            return DailyChallenge(id: "\(day)-\(k.rawValue)", kind: k, goal: tb.goals[t.rawValue], reward: tb.rewards[t.rawValue], tier: t)
        }
    }

    /// The week's three challenges.
    static func forWeek(_ week: String) -> [DailyChallenge] {
        var g = SeededRandom(seed: seed("week-" + week))
        let kinds = Challenge31.pickable.shuffled(using: &g).prefix(ChallengeRules.weeklyTiers.count)
        return zip(kinds, ChallengeRules.weeklyTiers).map { k, t in
            let tb = weeklyTable(k)
            return DailyChallenge(id: "\(week)-\(k.rawValue)", kind: k, goal: tb.goals[t.rawValue], reward: tb.rewards[t.rawValue], tier: t,
                                  weekly: true, cache: t == .elite ? 1 : 0)
        }
    }
}

extension ProfileStore {
    private var specialWins: Int { profile.modeWins.filter { !$0.key.hasPrefix("_") }.values.reduce(0, +) }

    /// Rolls the daily and weekly snapshots over when the day / week changed (local time). Call on Home appear.
    func refreshDaily(today: Date = Date()) {
        let day = Progression.dayKey(today)
        let week = ResetClock.weekKey(today)
        // build 20: a date turned back never reopens an earlier day's challenges
        guard noteDay(day) else { return }
        // build 21: the Keychain high-water mark survives deleting the save, so a turned-back clock is caught too
        if usesDeviceStore {
            let now = today.timeIntervalSince1970
            if ClockRule.rolledBack(now: now, highWater: SecureValues.clockHighWater()) { return }
            SecureValues.noteClock(now)
        }
        guard profile.dailyDay != day || profile.weekKey != week else { return }
        var p = profile
        if p.dailyDay != day {
            p.dailyDay = day
            p.dailyBase = p.stats
            p.dailyClaimed = []
            p.modeWins["_dailyBaseWins"] = specialWins
        }
        if p.weekKey != week {
            p.weekKey = week
            p.weekBase = p.stats
            p.weekClaimed = []
            p.modeWins["_weekBaseWins"] = specialWins
        }
        profile = p
    }

    var dailyChallenges: [DailyChallenge] {
        let day = profile.dailyDay ?? Progression.dayKey(Date())
        return dailyWithReroll(day: day, base: DailyChallenge.forDay(day))   // build 20: one free reroll a day
    }
    var weeklyChallenges: [DailyChallenge] { DailyChallenge.forWeek(profile.weekKey ?? ResetClock.weekKey(Date())) }

    func dailyProgress(_ c: DailyChallenge) -> Int {
        let wins = specialWins
        if c.weekly {
            let wk = profile.weekKey
            let runs = profile.runs.filter { $0.modeKind == .waves && ResetClock.weekKey($0.date) == wk }
            return c.progress(now: profile.stats, base: profile.weekBase, modeWinsNow: wins, modeWinsBase: profile.modeWins["_weekBaseWins"] ?? wins,
                              bestWave: runs.map(\.wave).max() ?? 0, bestScore: runs.map(\.score).max() ?? 0)
        }
        let runs = profile.runs.filter { $0.modeKind == .waves && Progression.dayKey($0.date) == profile.dailyDay }
        return c.progress(now: profile.stats, base: profile.dailyBase, modeWinsNow: wins, modeWinsBase: profile.modeWins["_dailyBaseWins"] ?? wins,
                          bestWave: runs.map(\.wave).max() ?? 0, bestScore: runs.map(\.score).max() ?? 0)
    }

    func isClaimed(_ c: DailyChallenge) -> Bool { c.weekly ? profile.weekClaimed.contains(c.id) : profile.dailyClaimed.contains(c.id) }
    /// Challenges finished and waiting for Claim (badge on the Home button).
    var claimableCount: Int { (dailyChallenges + weeklyChallenges).filter { dailyProgress($0) >= $0.goal && !isClaimed($0) }.count }

    /// Pays the reward once when the goal is met.
    @discardableResult
    func claimDaily(_ c: DailyChallenge) -> Bool {
        guard dailyProgress(c) >= c.goal, !isClaimed(c) else { return false }
        var p = profile
        if c.weekly { p.weekClaimed.append(c.id) } else { p.dailyClaimed.append(c.id) }
        p.sparks += c.reward
        p.caches += c.cache
        profile = p
        return true
    }
}
