import Foundation
import SwiftUI

/// Build 39 (owner 15:37 PST, "the most important": levels and XP must be very hard, "لفلات جباره"):
/// levels 1...500 + prestige, 20 level bands (25 levels each) with their own name, colour and emblem, a steep XP curve
/// (level 100 takes thousands of matches), low XP per match, diminishing returns for spam runs, nothing from tester tools,
/// and drones that get tougher as the player levels up. Pure and unit-tested (V39Tests simulates the curve).
enum Progression {
    static let maxLevel = 500
    static let bandSize = 25

    /// XP needed to go from `level` to `level + 1` (level 1...499).
    static func need(_ level: Int) -> Int { needTable[max(1, min(maxLevel - 1, level))] }

    /// b47 (Grok equations 2027-01-02): the early curve is steeper (x1.7 to level 30, x1.35 to level 50).
    /// Grok's value is a floor, but a level never needs less than the one before it + 1, so the drop back to x1.0
    /// after level 50 becomes a short plateau and the curve stays strictly increasing.
    static func grokNeed(_ level: Int) -> Int {
        let l = Double(level)
        let base = 250 + 18 * pow(l, 1.5)
        let early: Double = level <= 30 ? 1.7 : (level <= 50 ? 1.35 : 1.0)
        return Int((base * early).rounded())
    }

    /// index = level (1...499); index 0 unused.
    static let needTable: [Int] = {
        var out = [0]
        var prev = 0
        for l in 1..<maxLevel { let v = max(grokNeed(l), prev + 1); out.append(v); prev = v }
        return out
    }()

    /// Total XP from level 1 to the start of `level`.
    static let cumulative: [Int] = {
        var out = [0, 0]          // index = level; level 1 starts at 0
        var sum = 0
        for l in 1..<maxLevel { sum += need(l); out.append(sum) }
        return out
    }()

    static func xpToReach(_ level: Int) -> Int { cumulative[max(1, min(maxLevel, level))] }

    /// Level for a total XP inside the current prestige (binary search on the cumulative table).
    static func level(_ xp: Int) -> Int {
        guard xp > 0 else { return 1 }
        var lo = 1, hi = maxLevel
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if cumulative[mid] <= xp { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    /// (XP into this level, XP this level needs). At the cap: (0, 0).
    static func into(_ xp: Int) -> (have: Int, need: Int) {
        let l = level(xp)
        guard l < maxLevel else { return (0, 0) }
        return (xp - cumulative[l], need(l))
    }

    static func progress(_ xp: Int) -> Double {
        let i = into(xp)
        return i.need == 0 ? 1 : Double(i.have) / Double(i.need)
    }

    // MARK: XP per match

    /// Base XP of one finished run (before the daily curve). Small on purpose: ~60-160 for a normal 3-5 minute run.
    /// Build 43 (owner 08:47 PST: +7 XP for a real run is too low): XP is the main run reward now (Sparks are 0-5 a run),
    /// about 60-200 for a normal run, so the first levels come in a few runs; spam runs under 30 s still pay a fifth.
    static func matchXP(kills: Int, wave: Int, seconds: Double, win: Bool, quit: Bool, accuracy: Int) -> Int {
        guard !quit else { return 0 }
        var xp = 20 + min(kills, 80) * 4 + min(wave, 30) * 5 + (win ? 40 : 0) + (accuracy >= 60 ? 15 : 0)
        if seconds < 30 { xp /= 3 } else if seconds < 60 { xp = xp * 8 / 10 }   // b44: short runs were cut to a fifth
        // b44 (owner: "+0 XP after 7 kills"): real play always pays something
        if kills > 0 || seconds >= 20 { xp = max(xp, 12 + min(kills, 40) * 3) }
        // b47 (Grok equations): 68 % of build 46, capped at 240
        return max(0, min(runXPCap, Int(Double(xp) * 0.68)))
    }
    static let runXPCap = 240
    /// Build 46 (audit: median weapon in 1-2 weeks at 30 min a day): a run pays 0-15 Sparks (the daily curve of
    /// `dailyFactor` applies in `record`), a first win each UTC day adds `firstWinSparks`. Weapons cost 0.3x build 45.
    static func runSparks(score: Int, victory: Bool, quit: Bool) -> Int {
        guard !quit else { return 0 }
        return min(15, max(score >= 200 ? 2 : 0, score / 250 + (victory ? 3 : 0)))
    }
    static let firstWinSparks = 60

    /// Diminishing returns by how many runs already paid XP today (UTC): 1-8 full, 9-16 half, 17-30 quarter, then 5 %.
    static func dailyFactor(_ runsToday: Int) -> Double {
        switch runsToday {
        case ..<8: return 1
        case 8..<16: return 0.5
        case 16..<30: return 0.25
        default: return 0.2   // b44: was 5 %, which showed as +0 XP
        }
    }

    static func dayKey(_ d: Date) -> String { "D\(Int(floor(d.timeIntervalSince1970 / 86_400)))" }

    // MARK: Bands

    struct Band: Equatable {
        let index: Int
        let nameEN: String
        let nameAR: String
        let c1: UInt32
        let c2: UInt32
        let symbol: String
        var name: String { T(nameEN, nameAR) }
        var color: Color { Color(hex: c1) }
        var color2: Color { Color(hex: c2) }
        var first: Int { index * Progression.bandSize + 1 }
        var last: Int { (index + 1) * Progression.bandSize }
        var gradient: LinearGradient { LinearGradient(colors: [color, color2], startPoint: .topLeading, endPoint: .bottomTrailing) }
    }

    static let bands: [Band] = [
        Band(index: 0, nameEN: "RECRUIT", nameAR: "مجند", c1: 0x9FB3BF, c2: 0x56646E, symbol: "circle.hexagongrid.fill"),
        Band(index: 1, nameEN: "CADET", nameAR: "طالب", c1: 0x7FD07A, c2: 0x2F7A3A, symbol: "chevron.up"),
        Band(index: 2, nameEN: "PRIVATE", nameAR: "جندي", c1: 0x5EC8A8, c2: 0x1E6B5A, symbol: "chevron.up.2"),
        Band(index: 3, nameEN: "CORPORAL", nameAR: "عريف", c1: 0x3FD8E0, c2: 0x13707A, symbol: "chevron.up.circle.fill"),
        Band(index: 4, nameEN: "SERGEANT", nameAR: "رقيب", c1: 0x4FA8FF, c2: 0x1B4E9A, symbol: "shield.fill"),
        Band(index: 5, nameEN: "LIEUTENANT", nameAR: "ملازم", c1: 0x6C7CFF, c2: 0x2A2E9A, symbol: "shield.lefthalf.filled"),
        Band(index: 6, nameEN: "CAPTAIN", nameAR: "نقيب", c1: 0x9A6CFF, c2: 0x47269A, symbol: "star.fill"),
        Band(index: 7, nameEN: "MAJOR", nameAR: "رائد", c1: 0xB77CFF, c2: 0x5E2A9A, symbol: "star.circle.fill"),
        Band(index: 8, nameEN: "COLONEL", nameAR: "عقيد", c1: 0xE07CFF, c2: 0x7A2A8A, symbol: "star.square.fill"),
        Band(index: 9, nameEN: "COMMANDER", nameAR: "قائد", c1: 0xFF6FC8, c2: 0x8A2060, symbol: "seal.fill"),
        Band(index: 10, nameEN: "VANGUARD", nameAR: "طليعة", c1: 0xFF5A7A, c2: 0x8A1A30, symbol: "bolt.shield.fill"),
        Band(index: 11, nameEN: "SENTINEL", nameAR: "حارس", c1: 0xFF7A4A, c2: 0x8A3010, symbol: "flame.fill"),
        Band(index: 12, nameEN: "WARDEN", nameAR: "آمر", c1: 0xFFA03C, c2: 0x8A4A08, symbol: "crown.fill"),
        Band(index: 13, nameEN: "CHAMPION", nameAR: "بطل", c1: 0xFFC94A, c2: 0x8A6410, symbol: "trophy.fill"),
        Band(index: 14, nameEN: "HERO", nameAR: "مغوار", c1: 0xFFE27A, c2: 0xA07A10, symbol: "laurel.leading"),
        Band(index: 15, nameEN: "TITAN", nameAR: "عملاق", c1: 0xE8F0FF, c2: 0x6A7A9A, symbol: "diamond.fill"),
        Band(index: 16, nameEN: "LEGEND", nameAR: "أسطورة", c1: 0x7FFFE0, c2: 0x10806A, symbol: "sparkles"),
        Band(index: 17, nameEN: "MYTHIC", nameAR: "خرافي", c1: 0xFF4F7A, c2: 0x3A0A40, symbol: "moon.stars.fill"),
        Band(index: 18, nameEN: "IMMORTAL", nameAR: "خالد", c1: 0xFFFFFF, c2: 0xFF3C3C, symbol: "infinity"),
        Band(index: 19, nameEN: "BABYLON", nameAR: "بابل", c1: 0xFFD45A, c2: 0x1B3A9A, symbol: "building.columns.fill"),
    ]

    static func band(_ level: Int) -> Band { bands[max(0, min(bands.count - 1, (max(1, level) - 1) / bandSize))] }

    /// Drone toughness by player level: health x1 ... x2.2, shots every x1 ... x0.6, hit damage 8 ... 16.
    struct Difficulty: Equatable {
        let health: Double
        let fireEvery: Double
        let damage: Int
        let speed: Float
    }
    static func difficulty(_ level: Int) -> Difficulty {
        let l = Double(max(1, min(maxLevel, level)))
        let k = min(1, log(l) / log(Double(maxLevel)))       // 0 at level 1, 1 at level 500
        return Difficulty(health: 1 + 1.2 * k, fireEvery: 1 - 0.4 * k, damage: 8 + Int((8 * k).rounded()), speed: Float(1 + 0.5 * k))
    }

    /// League tiers a player may hold at a level (owner: "GOLD III at level 1 with 0 wins"): Bronze until level 10,
    /// Silver until 25, Gold until 50, Platinum until 100, Diamond until 150; Master 200+, Legend 300+.
    static func maxLeagueTier(_ level: Int) -> Int {
        switch level {
        case ..<10: return 2
        case 10..<25: return 5
        case 25..<50: return 8
        case 50..<100: return 11
        case 100..<200: return 14
        case 200..<300: return 15
        default: return 16
        }
    }
}

extension MatchResult {
    /// Build 39: what counts as a win per mode (shown in Profile: "Wins").
    var isWin: Bool {
        switch mode {
        case .waves, .survival: return wave >= 6
        case .timeAttack: return score >= 3_000
        case .training: return false
        default: return victory
        }
    }
}

extension Profile {
    var level: Int { Progression.level(xp) }
    var levelProgress: Double { Progression.progress(xp) }
    var band: Progression.Band { Progression.band(level) }
    /// Shown league tier: capped by level so it is earned (build 39).
    var leagueTier: Int { min(League.tier(league.lp), Progression.maxLeagueTier(level)) }
    var wins: Int { x.winsTotal }

    /// Adds XP with the build-39 daily curve. Returns the XP actually given.
    @discardableResult
    mutating func gainXP(_ base: Int, now: Date = TrustedClock.now()) -> Int {
        guard base > 0 else { return 0 }
        let day = Progression.dayKey(now)
        if x.xpDay != day { x.xpDay = day; x.xpRuns = 0 }
        let got = Int((Double(base) * Progression.dailyFactor(x.xpRuns)).rounded())
        x.xpRuns += 1
        xp = min(xp + got, Progression.xpToReach(Progression.maxLevel))
        x.lifetimeXP += got
        return got
    }

    var canPrestige: Bool { level >= Progression.maxLevel }
    mutating func doPrestige() {
        guard canPrestige else { return }
        x.prestige += 1
        xp = 0
    }
}
