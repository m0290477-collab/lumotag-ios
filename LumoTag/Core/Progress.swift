import Foundation
import SwiftUI

struct Settings: Codable, Equatable {
    var lang: Lang = .ar
    var sound = true
    var haptics = true
    var lefty = false
    var safetyAccepted = false
}

struct Stats: Codable, Equatable {
    var matches = 0
    var wins = 0
    var tags = 0
    var beamsFired = 0
    var beamsLanded = 0
    var drones = 0
    var bosses = 0
    var bestWave = 0
    var bestScore = 0
    var practiceBest = 0
}

enum CacheReward: Equatable {
    case sparks(Int), color(String), xp(Int)
}

struct Profile: Codable, Equatable {
    var playerID = UUID().uuidString
    var name = ""
    var xp = 0
    var sparks = 0
    var caches = 0
    var colorID = "cyan"
    var ownedColors: [String] = Array(BeamColor.starter).sorted()
    var blasterID = "spark"
    var tunes: [String: Int] = [:]
    var cores: [PowerCore] = [.coolant, .mend]
    var streak = 0
    var lastClaimDay: String? = nil
    var achievements: [String] = []
    var stats = Stats()
    var settings = Settings()
}

enum Progression {
    /// XP needed to go from `level` to `level+1`.
    static func cost(for level: Int) -> Int { 200 + (level - 1) * 120 }

    static func level(for xp: Int) -> (level: Int, into: Int, needed: Int) {
        var lvl = 1, left = max(0, xp)
        while left >= cost(for: lvl) && lvl < 60 { left -= cost(for: lvl); lvl += 1 }
        return (lvl, left, cost(for: lvl))
    }

    /// 7-day streak table: (sparks, xp, cache, color)
    static let daily: [(sparks: Int, xp: Int, cache: Int)] = [
        (40, 50, 0), (60, 60, 0), (80, 80, 0), (100, 100, 1), (120, 120, 0), (150, 150, 0), (200, 250, 1),
    ]

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

struct Achievement: Identifiable {
    let id: String, en: String, ar: String, symbol: String
    let test: (Profile) -> Bool
    var name: String { L.lang == .ar ? ar : en }
    static let all: [Achievement] = [
        Achievement(id: "first_match", en: "First party match", ar: "أول مباراة جماعية", symbol: "person.3.fill") { $0.stats.matches >= 1 },
        Achievement(id: "first_win", en: "First win", ar: "أول فوز", symbol: "trophy.fill") { $0.stats.wins >= 1 },
        Achievement(id: "tags_25", en: "25 tags", ar: "٢٥ لمسة", symbol: "scope") { $0.stats.tags >= 25 },
        Achievement(id: "wave_5", en: "Reach wave 5", ar: "وصلت الموجة ٥", symbol: "water.waves") { $0.stats.bestWave >= 5 },
        Achievement(id: "wave_15", en: "Reach wave 15", ar: "وصلت الموجة ١٥", symbol: "tornado") { $0.stats.bestWave >= 15 },
        Achievement(id: "boss_1", en: "Beat a boss", ar: "هزمت زعيم", symbol: "crown.fill") { $0.stats.bosses >= 1 },
        Achievement(id: "drones_100", en: "Clear 100 drones", ar: "طفّيت ١٠٠ درون", symbol: "circle.hexagongrid.fill") { $0.stats.drones >= 100 },
        Achievement(id: "streak_7", en: "7-day streak", ar: "سبع أيام ورا بعض", symbol: "flame.fill") { $0.streak >= 7 },
        Achievement(id: "level_10", en: "Level 10", ar: "المستوى ١٠", symbol: "star.circle.fill") { Progression.level(for: $0.xp).level >= 10 },
        Achievement(id: "sharp", en: "70% accuracy (100+ beams)", ar: "دقة ٧٠٪ (١٠٠+ شعاع)", symbol: "target") {
            $0.stats.beamsFired >= 100 && Double($0.stats.beamsLanded) / Double($0.stats.beamsFired) >= 0.7
        },
    ]
}

/// Persistent player profile (UserDefaults, on device only).
final class ProfileStore: ObservableObject {
    @Published var profile: Profile { didSet { save() } }
    private let key: String
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, key: String = "lumotag.profile.v1") {
        self.defaults = defaults
        self.key = key
        if let d = defaults.data(forKey: key), let p = try? JSONDecoder().decode(Profile.self, from: d) {
            profile = p
        } else {
            var p = Profile()
            p.name = Self.defaultName()
            profile = p
        }
        L.lang = profile.settings.lang
    }

    static func defaultName() -> String {
        let names = ["Nova", "Orbit", "Comet", "Pixel", "Vega", "Lumen", "Echo", "Quasar"]
        return names.randomElement()! + "\(Int.random(in: 10...99))"
    }

    private func save() {
        if let d = try? JSONEncoder().encode(profile) { defaults.set(d, forKey: key) }
        L.lang = profile.settings.lang
    }

    var level: Int { Progression.level(for: profile.xp).level }
    var blaster: Blaster { Blaster.by(profile.blasterID) }
    func tune(_ id: String) -> Int { profile.tunes[id, default: 0] }

    func isUnlocked(_ b: Blaster) -> Bool { level >= b.unlockLevel }
    func isUnlocked(_ c: PowerCore) -> Bool { level >= c.unlockLevel }

    func setLang(_ l: Lang) { profile.settings.lang = l }

    // MARK: loadout
    func equip(_ b: Blaster) { if isUnlocked(b) { profile.blasterID = b.id } }

    func toggleCore(_ c: PowerCore) {
        guard isUnlocked(c) else { return }
        if let i = profile.cores.firstIndex(of: c) { profile.cores.remove(at: i) }
        else {
            if profile.cores.count >= 2 { profile.cores.removeFirst() }
            profile.cores.append(c)
        }
    }

    @discardableResult
    func tuneUp(_ b: Blaster) -> Bool {
        let cur = tune(b.id)
        guard cur < 3, isUnlocked(b) else { return false }
        let cost = Blaster.tuneCost(next: cur + 1)
        guard profile.sparks >= cost else { return false }
        profile.sparks -= cost
        profile.tunes[b.id] = cur + 1
        return true
    }

    func selectColor(_ id: String) { if profile.ownedColors.contains(id) { profile.colorID = id } }

    // MARK: daily
    func canClaim(today: Date = Date()) -> Bool { profile.lastClaimDay != Progression.dayKey(today) }

    /// Day index (0-6) that the next claim pays.
    func nextDayIndex(today: Date = Date()) -> Int {
        guard let last = profile.lastClaimDay else { return 0 }
        let yesterday = Progression.dayKey(Calendar.current.date(byAdding: .day, value: -1, to: today) ?? today)
        if last == Progression.dayKey(today) { return max(0, (profile.streak - 1) % 7) }
        return last == yesterday ? profile.streak % 7 : 0
    }

    @discardableResult
    func claimDaily(today: Date = Date()) -> (sparks: Int, xp: Int, cache: Int)? {
        guard canClaim(today: today) else { return nil }
        let idx = nextDayIndex(today: today)
        let r = Progression.daily[idx]
        var p = profile
        let yesterday = Progression.dayKey(Calendar.current.date(byAdding: .day, value: -1, to: today) ?? today)
        p.streak = p.lastClaimDay == yesterday ? p.streak + 1 : 1
        p.lastClaimDay = Progression.dayKey(today)
        p.sparks += r.sparks
        p.xp += r.xp
        p.caches += r.cache
        profile = p
        checkAchievements()
        return r
    }

    // MARK: caches (earned only, odds shown in the UI)
    func openCache<G: RandomNumberGenerator>(using g: inout G) -> CacheReward? {
        guard profile.caches > 0 else { return nil }
        var p = profile
        p.caches -= 1
        let roll = Int.random(in: 0..<100, using: &g)
        let missing = BeamColor.all.map(\.id).filter { !p.ownedColors.contains($0) }
        let reward: CacheReward
        if roll < 60 || (roll < 85 && missing.isEmpty) {
            reward = .sparks(Int.random(in: 60...180, using: &g))
        } else if roll < 85 {
            reward = .color(missing.randomElement(using: &g)!)
        } else {
            reward = .xp(150)
        }
        switch reward {
        case .sparks(let s): p.sparks += s
        case .color(let c): p.ownedColors.append(c)
        case .xp(let x): p.xp += x
        }
        profile = p
        return reward
    }

    func openCache() -> CacheReward? { var g = SystemRandomNumberGenerator(); return openCache(using: &g) }

    // MARK: results
    struct Award: Equatable { var xp: Int; var sparks: Int; var caches: Int }

    @discardableResult
    func recordMatch(tags: Int, won: Bool, fired: Int, landed: Int) -> Award {
        let a = Award(xp: 60 + tags * 25 + (won ? 120 : 0), sparks: 20 + tags * 6 + (won ? 50 : 0), caches: won ? 1 : 0)
        var p = profile
        p.stats.matches += 1
        p.stats.wins += won ? 1 : 0
        p.stats.tags += tags
        p.stats.beamsFired += fired
        p.stats.beamsLanded += landed
        p.xp += a.xp; p.sparks += a.sparks; p.caches += a.caches
        profile = p
        checkAchievements()
        return a
    }

    @discardableResult
    func recordSolo(wave: Int, score: Int, drones: Int, bosses: Int, fired: Int, landed: Int) -> Award {
        let a = Award(xp: 20 + wave * 18 + bosses * 60, sparks: 10 + score / 40, caches: bosses)
        var p = profile
        p.stats.drones += drones
        p.stats.bosses += bosses
        p.stats.bestWave = max(p.stats.bestWave, wave)
        p.stats.bestScore = max(p.stats.bestScore, score)
        p.stats.beamsFired += fired
        p.stats.beamsLanded += landed
        p.xp += a.xp; p.sparks += a.sparks; p.caches += a.caches
        profile = p
        checkAchievements()
        return a
    }

    @discardableResult
    func recordPractice(rings: Int) -> Award {
        let a = Award(xp: min(rings * 4, 80), sparks: min(rings, 30), caches: 0)
        var p = profile
        p.stats.practiceBest = max(p.stats.practiceBest, rings)
        p.xp += a.xp; p.sparks += a.sparks
        profile = p
        checkAchievements()
        return a
    }

    func checkAchievements() {
        let got = Achievement.all.filter { $0.test(profile) && !profile.achievements.contains($0.id) }.map(\.id)
        if !got.isEmpty { profile.achievements.append(contentsOf: got) }
    }

    func reset() {
        let keep = profile.settings
        var p = Profile()
        p.name = profile.name
        p.playerID = profile.playerID
        p.settings = keep
        profile = p
    }

    func card(team: Int = 0, arSession: String? = nil, isHost: Bool = false) -> PlayerCard {
        PlayerCard(id: profile.playerID, name: profile.name.isEmpty ? "Player" : profile.name, colorID: profile.colorID,
                   blasterID: profile.blasterID, tune: tune(profile.blasterID), cores: profile.cores, team: team,
                   arSession: arSession, isHost: isHost)
    }
}
