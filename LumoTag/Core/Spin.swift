import Foundation

/// Daily Spin: one free spin per UTC day. The prize is granted (and saved) the moment the wheel is spun,
/// so closing the app during the reveal never loses it; COLLECT only plays the reveal out.
enum SpinPrize: Equatable {
    case sparks(Int)
    case xp(Int)
    case skin
    case chest(Int)

    var icon: String {
        switch self {
        case .sparks, .chest: return "crystal"
        case .xp: return "star"
        case .skin: return "skin"
        }
    }
}

struct SpinOutcome: Equatable {
    let segment: Int
    /// What the player actually got (a skin prize turns into Sparks when every skin is owned).
    let sparks: Int
    let xp: Int
    let skinKey: String?
    let chest: Bool
}

enum SpinWheel {
    static let segments: [SpinPrize] = [.sparks(10), .skin, .sparks(5), .xp(80), .sparks(25), .chest(60), .sparks(15), .xp(160)]   // b43 economy: was 100/50/300/1,000/150 Sparks
    static let weights: [Double] = [20, 8, 25, 15, 10, 2, 15, 5]
    static var count: Int { segments.count }
    static var oddsLine: String {
        let total = weights.reduce(0, +)
        let parts = segments.indices.map { i in label(segments[i]) + " " + OddsTable.pct(weights[i], total: total) }
        return T("Odds: ", "الاحتمالات: ") + parts.joined(separator: " · ")
    }
    /// Shown in the odds table (build 37: odds on screen).
    static func label(_ p: SpinPrize) -> String {
        switch p {
        case .sparks(let n): return n.grouped + " " + T("Sparks", "شرارة")
        case .xp(let n): return "\(n) XP"
        case .skin: return T("Weapon skin", "شكل سلاح")
        case .chest(let n): return T("Chest", "صندوق") + " (\(n.grouped))"
        }
    }
    static var slice: Double { 360.0 / Double(count) }

    /// Build 37: the day is the UTC day (changing the phone clock / time zone gives no extra spins).
    static func dayKey(_ d: Date, calendar: Calendar = StoreRotation.utc) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func available(_ p: Profile, now: Date = TrustedClock.now()) -> Bool { p.lastSpinDay != dayKey(now) }

    /// Weighted pick with a value in 0..<1.
    static func pick(_ u: Double) -> Int {
        let total = weights.reduce(0, +)
        var x = max(0, min(u, 0.999_999)) * total
        for (i, w) in weights.enumerated() {
            if x < w { return i }
            x -= w
        }
        return count - 1
    }

    /// Centre of segment i, in degrees clockwise from the top pointer (wheel at rest).
    static func center(_ i: Int) -> Double { Double(i) * slice + slice / 2 }

    /// Total clockwise rotation (degrees) that ends with segment `i` under the top pointer, starting from `from`.
    /// `jitter` (-1...1) moves the stop inside the segment but never closer than 20 % of a slice to its edge.
    static func rotation(toLand i: Int, from: Double, turns: Int = 5, jitter: Double = 0) -> Double {
        let target = (360 - center(i)).truncatingRemainder(dividingBy: 360) + jitter * slice * 0.3
        let base = from - from.truncatingRemainder(dividingBy: 360)
        var r = base + Double(turns) * 360 + target
        if r < from + 360 * Double(turns) { r += 360 }
        return r
    }

    /// The segment under the top pointer for a wheel turned `rotation` degrees clockwise.
    static func segment(atRotation rotation: Double) -> Int {
        var a = (360 - rotation.truncatingRemainder(dividingBy: 360)).truncatingRemainder(dividingBy: 360)
        if a < 0 { a += 360 }
        return min(count - 1, Int(a / slice))
    }

    /// Spins (if today's spin is still free), grants the prize into the store and returns what was won.
    static func spin(_ store: ProfileStore, now: Date = TrustedClock.now(), random u: Double = Double.random(in: 0..<1),
                     skinRandom: Double = Double.random(in: 0..<1)) -> SpinOutcome? {
        guard available(store.profile, now: now) else { return nil }
        let i = pick(u)
        var sparks = 0, xp = 0
        var skinKey: String?
        var chest = false
        switch segments[i] {
        case .sparks(let n): sparks = n
        case .xp(let n): xp = n
        case .chest(let n): sparks = n; chest = true
        case .skin:
            let p = store.profile
            let options = p.ownedWeapons.flatMap { w in Catalog.skins.filter { !p.owns(skin: $0.id, of: w) }.map { Catalog.skinKey(w, $0.id) } }
            if options.isEmpty { sparks = 25 } else { skinKey = options[min(options.count - 1, Int(skinRandom * Double(options.count)))] }
        }
        let day = dayKey(now)
        store.update { p in
            p.addSparks(sparks, "spin")
            p.addBonusXP(xp)   // b46 (audit L1)
            if let k = skinKey, !p.ownedSkins.contains(k) { p.ownedSkins.append(k) }
            p.lastSpinDay = day
        }
        return SpinOutcome(segment: i, sparks: sparks, xp: xp, skinKey: skinKey, chest: chest)
    }
}

/// Local bests and Game Center bests are merged so a new phone shows your real records, and a record set while
/// signed out reaches the leaderboard later.
enum BestsSync {
    /// The better of a local and a remote value (nil = none).
    static func merge(local: Int?, remote: Int?, lowerIsBetter: Bool) -> Int? {
        switch (local, remote) {
        case (nil, nil): return nil
        case (let l?, nil): return l
        case (nil, let r?): return r
        case (let l?, let r?): return lowerIsBetter ? min(l, r) : max(l, r)
        }
    }
    /// True when the local best beats what Game Center has (so it should be submitted).
    static func shouldSubmit(local: Int?, remote: Int?, lowerIsBetter: Bool) -> Bool {
        guard let l = local, l > 0 else { return false }
        guard let r = remote else { return true }
        return lowerIsBetter ? l < r : l > r
    }
}
