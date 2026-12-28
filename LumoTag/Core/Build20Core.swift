import Foundation

// Build 20: Challenges & Ranks upgrade: one free daily reroll, a daily challenge streak with milestone rewards,
// what each rank gives (Sparks, a title, its medal frame on your card, and the weapons / finishes that open in its
// level range), and the rank-up celebration that shows once.

enum StreakRules {
    /// Reward paid on the day the streak reaches `day` (repeats every 7 days): 3rd day Sparks, 7th day Sparks + cache.
    static func reward(day: Int) -> (sparks: Int, cache: Int)? {
        guard day > 0 else { return nil }
        let r = ((day - 1) % 7) + 1
        if r == 3 { return (150, 0) }
        if r == 7 { return (400, 1) }
        return nil
    }
    /// Next milestone day from the current streak (for "2 days to the chest").
    static func nextMilestone(after day: Int) -> Int {
        var d = day + 1
        while reward(day: d) == nil { d += 1 }
        return d
    }
    /// Day keys are "yyyy-MM-dd" (local). True when `b` is the calendar day after `a`.
    static func isNextDay(_ a: String, _ b: String, calendar: Calendar = .current) -> Bool {
        guard let da = date(a, calendar), let db = date(b, calendar),
              let n = calendar.date(byAdding: .day, value: 1, to: da) else { return false }
        return calendar.isDate(n, inSameDayAs: db)
    }
    static func date(_ k: String, _ calendar: Calendar) -> Date? {
        let p = k.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
    }
}

/// What a rank gives, line by line.
struct RankReward: Hashable {
    enum Kind: String { case sparks, title, frame, weapon, finish }
    let kind: Kind
    let text: String
}

extension RankStep {
    /// The player title this rank unlocks (same name as the rank).
    var titleID: String { "rank_\(id)" }

    /// Everything reaching this rank gives (Sparks once, the rank title, its medal frame on your card, and what opens
    /// at the levels from the previous rank up to this one).
    var rewards: [RankReward] {
        let ar = L.lang == .ar
        var out: [RankReward] = []
        if reward > 0 { out.append(RankReward(kind: .sparks, text: ar ? "\(reward) شرارة" : L.trf("{0} Sparks", "\(reward)"))) }
        out.append(RankReward(kind: .title, text: (ar ? "لقب: " : L.tr("Title: ")) + name))
        out.append(RankReward(kind: .frame, text: ar ? "إطار \(tierName) على بطاقتك" : L.trf("{0} medal frame on your card", "\(tierName)")))
        let prev = RankStep.ladder.last { $0.level < level }?.level ?? 0
        for b in Blaster.all where b.unlockLevel > prev && b.unlockLevel <= level && b.unlockLevel > 1 {
            out.append(RankReward(kind: .weapon, text: (ar ? "سلاح: " : L.tr("Weapon: ")) + b.name))
        }
        for s in WeaponSkin.all where s.product == nil && s.unlockLevel > prev && s.unlockLevel <= level && s.unlockLevel > 1 {
            out.append(RankReward(kind: .finish, text: (ar ? "طلاء: " : L.tr("Finish: ")) + s.name))
        }
        return out
    }

    /// Bronze (1-3), silver (4-6), gold (7-9), lapis (10-11), legendary king (12).
    var tier: Int { id <= 2 ? 0 : (id <= 5 ? 1 : (id <= 8 ? 2 : (id <= 10 ? 3 : 4))) }
    var tierName: String {
        let ar = L.lang == .ar
        switch tier {
        case 0: return ar ? "برونزي" : L.tr("Bronze")
        case 1: return ar ? "فضي" : L.tr("Silver")
        case 2: return ar ? "ذهبي" : L.tr("Gold")
        case 3: return ar ? "لازوردي" : L.tr("Lapis")
        default: return ar ? "ملكي" : L.tr("Royal")
        }
    }
}

extension ProfileStore {
    // MARK: reroll

    /// The day's challenges after the free reroll (if one was used today).
    func dailyWithReroll(day: String, base: [DailyChallenge]) -> [DailyChallenge] {
        guard let r = profile.reroll else { return base }
        let p = r.split(separator: "|").map(String.init)
        guard p.count == 3, p[0] == day, let to = DailyChallenge.Kind(rawValue: p[2]) else { return base }
        return base.map { c in
            guard c.kind.rawValue == p[1] else { return c }
            let tb = DailyChallenge.table(to)
            return DailyChallenge(id: "\(day)-\(to.rawValue)-r", kind: to, goal: tb.goals[c.tier.rawValue], reward: tb.rewards[c.tier.rawValue], tier: c.tier)
        }
    }

    /// True while today's free reroll is unused.
    var canReroll: Bool {
        guard let r = profile.reroll else { return true }
        return !r.hasPrefix((profile.dailyDay ?? Progression.dayKey(Date())) + "|")
    }

    /// Swaps one unfinished, unclaimed daily challenge for another kind (same tier). Once a day, free.
    @discardableResult
    func reroll(_ c: DailyChallenge) -> Bool {
        guard !c.weekly, canReroll, !isClaimed(c), dailyProgress(c) < c.goal else { return false }
        let day = profile.dailyDay ?? Progression.dayKey(Date())
        let used = Set(dailyChallenges.map(\.kind))
        var h: UInt64 = 1469598103934665603
        for b in ("reroll-" + day + c.kind.rawValue).utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        var g = SeededRandom(seed: h)
        guard let to = DailyChallenge.Kind.allCases.filter({ !used.contains($0) }).randomElement(using: &g) else { return false }
        profile.reroll = "\(day)|\(c.kind.rawValue)|\(to.rawValue)"
        return true
    }

    // MARK: streak

    /// The streak shown now: 0 when the last claimed day is older than yesterday (it broke).
    func streakNow(today: String? = nil) -> Int {
        let t = today ?? Progression.dayKey(Date())
        guard let last = profile.chStreakDay else { return 0 }
        if last == t || StreakRules.isNextDay(last, t) { return profile.chStreak }
        return 0
    }
    /// True when today already counts for the streak.
    func streakCountedToday(today: String? = nil) -> Bool { profile.chStreakDay == (today ?? Progression.dayKey(Date())) }

    /// Counts today for the streak on the first daily claim and pays a milestone reward. Returns what was paid.
    @discardableResult
    func bumpStreak(today: String) -> (sparks: Int, cache: Int)? {
        guard profile.chStreakDay != today else { return nil }
        var p = profile
        if let last = p.chStreakDay, StreakRules.isNextDay(last, today) { p.chStreak += 1 } else { p.chStreak = 1 }
        p.chStreakDay = today
        p.modeWins["_bestStreak"] = max(p.modeWins["_bestStreak"] ?? 0, p.chStreak)
        let r = StreakRules.reward(day: p.chStreak)
        if let r { p.sparks += r.sparks; p.caches += r.cache }
        profile = p
        return r
    }

    /// Claim with everything build 20 adds: pays the reward once, counts the streak on a daily claim.
    /// Returns nil when nothing was paid (not done, or already claimed).
    @discardableResult
    func claimChallenge(_ c: DailyChallenge, today: String? = nil) -> (sparks: Int, cache: Int, streak: (sparks: Int, cache: Int)?)? {
        guard claimDaily(c) else { return nil }
        var bonus: (sparks: Int, cache: Int)? = nil
        if !c.weekly { bonus = bumpStreak(today: today ?? profile.dailyDay ?? Progression.dayKey(Date())) }
        return (c.reward, c.cache, bonus)
    }

    // MARK: rank-up celebration

    /// The rank to celebrate (reached but never celebrated), or nil. Old saves start at their current rank.
    func rankToCelebrate() -> RankStep? {
        let cur = RankStep.current(level: Progression.level(for: profile.xp).level)
        if profile.rankSeen < 0 { profile.rankSeen = cur.id; return nil }
        return cur.id > profile.rankSeen ? cur : nil
    }
    func markRankSeen(_ r: RankStep) { if profile.rankSeen < r.id { profile.rankSeen = r.id } }
}

/// Weekly summary numbers.
enum WeeklySummary {
    static func done(_ store: ProfileStore) -> Int { store.weeklyChallenges.filter { store.dailyProgress($0) >= $0.goal }.count }
    static func sparksLeft(_ store: ProfileStore) -> Int {
        (store.dailyChallenges + store.weeklyChallenges).filter { !store.isClaimed($0) }.reduce(0) { $0 + $1.reward }
    }
}

// MARK: - Live store: today's picks (deterministic per day + player, personalised, never owned)

enum LiveOps {
    static let picksCount = 6
    static let minOff = 10, maxOff = 40

    /// Kind key used for personalisation ("finish", "tracer", "effect", "charm", "frame", "background", "avatar").
    static func kindKey(_ it: StoreItem) -> String {
        switch it.kind {
        case .finish: return "finish"
        case .tracer: return "tracer"
        case .effect, .proEffect: return "effect"
        case .charm: return "charm"
        case .proSet: return "set"
        case .look(let l): return l.kind.rawValue
        }
    }

    /// Every Sparks item that can be discounted (Pro items are never discounted here).
    static func pool() -> [StoreItem] {
        var p: [StoreItem] = Array(StoreCatalog.finishes.dropFirst())
        p += StoreCatalog.tracers.filter { if case .tracer(let c) = $0.kind { return !BeamColor.starter.contains(c.id) && !c.isPro }; return false }
        p += Array(StoreCatalog.effects.dropFirst())
        p += StoreCatalog.charms
        for k in LookKind.allCases { p += StoreCatalog.looks(k).filter { !$0.isPro } }
        return p
    }

    /// Discount in percent for an item on a day (10-40, steps of 5).
    static func discount(_ id: String, day: String, player: String) -> Int {
        var h: UInt64 = 1469598103934665603
        for b in ("off-" + day + player + id).utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        let steps = (maxOff - minOff) / 5 + 1
        return minOff + Int(h % UInt64(steps)) * 5
    }

    static func dealPrice(_ it: StoreItem, off: Int) -> Int {
        let base = StoreCatalog.basePrice(it)
        return max(1, Int((Double(base) * Double(100 - off) / 100).rounded()))
    }

    /// Six picks for the day: weighted toward the kinds this player looks at and equips, never owned or Pro items.
    static func picks(day: String, store: ProfileStore) -> [Offer] {
        let player = store.profile.playerID
        var h: UInt64 = 1469598103934665603
        for b in ("picks-" + day + player).utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        var g = SeededRandom(seed: h)
        // build 21: only items the player can buy now (never level-locked or waiting on a goal: those showed a
        // discount that could not be used)
        let open = pool().filter { it in OfferRule.buyableNow(store.state(of: it)) && StoreCatalog.basePrice(it) > 0 }
        // weight = 1 + how often the player opened that kind in the Store (capped) + 2 for kinds they have equipped
        func weight(_ it: StoreItem) -> Int {
            let k = kindKey(it)
            return 1 + min(6, store.profile.modeWins["_view_" + k] ?? 0) + (equippedKinds(store).contains(k) ? 2 : 0)
        }
        var bag = open
        var out: [Offer] = []
        while out.count < picksCount, !bag.isEmpty {
            let total = bag.reduce(0) { $0 + weight($1) }
            var r = Int(g.next() % UInt64(max(1, total)))
            var idx = 0
            for (i, it) in bag.enumerated() { r -= weight(it); if r < 0 { idx = i; break } }
            let it = bag.remove(at: idx)
            // build 21: no two names that read alike on one shelf ("Lapis" tracer next to "Lapis Tile")
            if out.contains(where: { OfferRule.nameClash($0.item.name, it.name) }) { continue }
            let off = discount(it.id, day: day, player: player)
            out.append(Offer(item: it, deal: dealPrice(it, off: off)))
        }
        return out
    }

    static func equippedKinds(_ store: ProfileStore) -> Set<String> {
        var s: Set<String> = []
        if store.profile.charmID != nil { s.insert("charm") }
        if store.profile.tagEffect != "spark" { s.insert("effect") }
        if !BeamColor.starter.contains(store.profile.colorID) { s.insert("tracer") }
        if store.profile.frameID != nil { s.insert("frame") }
        if store.profile.bgID != nil { s.insert("background") }
        if store.profile.avatarID != nil { s.insert("avatar") }
        return s
    }

    /// Remembers that the player opened an item of this kind (personalises tomorrow's picks).
    static func noteViewed(_ it: StoreItem, store: ProfileStore) {
        let k = "_view_" + kindKey(it)
        store.profile.modeWins[k] = min(50, (store.profile.modeWins[k] ?? 0) + 1)
    }

    /// Optional remote catalogue (build 21+): OFF. When turned on it may only read an HTTPS JSON of Sparks items from
    /// this one host, never paid items; nothing is fetched in build 20.
    static let remoteCatalogEnabled = false
    static let remoteCatalogHost = "irqus.com"
}

// MARK: - Clock guard (daily wheel / challenges / picks)

/// Turning the iPhone's date back must not give a second free spin or reopen a finished day. The highest day ever
/// seen is kept; while today is earlier than that, the wheel stays closed and the daily snapshot does not roll.
enum ClockGuard {
    static func dayNumber(_ key: String) -> Int {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return 0 }
        return p[0] * 372 + p[1] * 31 + p[2]   // monotonic for "yyyy-MM-dd" keys (not a real day count)
    }
    static func rolledBack(today: String, maxSeen: Int) -> Bool { dayNumber(today) < maxSeen }
}

extension ProfileStore {
    var maxSeenDay: Int { profile.modeWins["_maxDay"] ?? 0 }
    /// Records today (only forward). Returns false when the clock was turned back.
    @discardableResult
    func noteDay(_ today: String) -> Bool {
        let n = ClockGuard.dayNumber(today)
        if n < maxSeenDay { return false }
        if n > maxSeenDay { profile.modeWins["_maxDay"] = n }
        return true
    }
}
