import ARKit
import Foundation
import SwiftUI
import UIKit

/// Build 47 (owner: a lean project): builds 38-41 player features in one file: daily login, missions, tiers, season,
/// deals, mastery, achievements, weekly mode, photos, reports, device checks, suits, save vault.

// MARK: - ===== from Build38.swift =====

/// Build 38: country flags (UN member states only: a neutral list), free for every player to pick.
enum Flags38 {
    static let codes: [String] = "AF AL DZ AD AO AG AR AM AU AT AZ BS BH BD BB BY BE BZ BJ BT BO BA BW BR BN BG BF BI CV KH CM CA CF TD CL CN CO KM CG CD CR CI HR CU CY CZ DK DJ DM DO EC EG SV GQ ER EE SZ ET FJ FI FR GA GM GE DE GH GR GD GT GN GW GY HT HN HU IS IN ID IR IQ IE IL IT JM JP JO KZ KE KI KP KR KW KG LA LV LB LS LR LY LI LT LU MG MW MY MV ML MT MH MR MU MX FM MD MC MN ME MA MZ MM NA NR NP NL NZ NI NE NG MK NO OM PK PW PA PG PY PE PH PL PT QA RO RU RW KN LC VC WS SM ST SA SN RS SC SL SG SK SI SB SO ZA SS ES LK SD SR SE CH SY TJ TZ TH TL TG TO TT TN TR TM TV UG UA AE GB US UY UZ VU VE VN YE ZM ZW"
        .split(separator: " ").map(String.init)

    /// Regional-indicator emoji for an ISO code ("IQ" -> 🇮🇶).
    static func emoji(_ code: String) -> String {
        var s = ""
        for u in code.uppercased().unicodeScalars {
            if let r = UnicodeScalar(127_397 + u.value) { s.unicodeScalars.append(r) }
        }
        return s
    }

    /// Country name in the game's language (the phone's own region names; English when the system has none).
    static func name(_ code: String) -> String {
        let id: String
        switch L.current {
        case .system, .en: id = "en"
        default: id = L.current.rawValue
        }
        return Locale(identifier: id).localizedString(forRegionCode: code) ?? Locale(identifier: "en").localizedString(forRegionCode: code) ?? code
    }

    static func code(of flagID: String?) -> String? {
        guard let f = flagID, f.hasPrefix("flag."), f != "flag.default" else { return nil }
        return String(f.dropFirst(5))
    }
}

/// Build 38: a reward for opening the game each UTC day; a 7-day streak (missing a day starts again at day 1).
enum DailyLogin {
    static let rewards: [Int] = [10, 10, 15, 15, 20, 25, 60]   // b43 economy: was 150...1,200 (3,450 a week), now 155 a week

    static func due(_ p: Profile, now: Date = TrustedClock.now()) -> Bool { p.loginDay != SpinWheel.dayKey(now) }

    /// Day of the streak (0...6) the next claim pays.
    static func nextIndex(_ p: Profile, now: Date = TrustedClock.now()) -> Int {
        let yesterday = SpinWheel.dayKey(now.addingTimeInterval(-86_400))
        guard let last = p.loginDay, last == yesterday else { return 0 }
        return p.loginStreak % rewards.count
    }

    /// Pays today's reward once (pure on the profile; returns Sparks given, 0 when already claimed today).
    @discardableResult
    static func claim(_ p: inout Profile, now: Date = TrustedClock.now()) -> Int {
        guard due(p, now: now) else { return 0 }
        let i = nextIndex(p, now: now)
        let n = rewards[i]
        p.addSparks(n, "login")
        p.loginStreak = i + 1
        p.loginDay = SpinWheel.dayKey(now)
        return n
    }
}

/// Build 38: three daily missions (same for everyone on a UTC day), paid in Sparks + XP.
struct Mission: Identifiable, Equatable {
    let id: String
    let goal: Int
    let sparks: Int
    let xp: Int
    var title: String {
        switch id {
        case "kills": return T("Destroy \(goal) drones", "دمّر \(goal) درون")
        case "matches": return T("Play \(goal) matches", "العب \(goal) جولات")
        case "hits": return T("Land \(goal) hits", "صيب \(goal) إصابة")
        case "wave": return T("Reach wave \(goal) in Solo Waves", "وصل الموجة \(goal) بالموجات الفردية")
        case "score": return T("Score \(goal.grouped) in one match", "اجمع \(goal.grouped) نقطة بجولة وحدة")
        case "boss": return T("Take down \(goal) boss", "طيّح \(goal) زعيم")
        case "accuracy": return T("Finish a match with \(goal)% accuracy", "خلّص جولة بدقة \(goal)%")
        default: return T("Play Time Attack \(goal) times", "العب سباق الوقت \(goal) مرات")
        }
    }
}

enum Missions {
    static let pool: [Mission] = [
        // b46: Sparks doubled with the weapon-price cut (median weapon in ~12 days at 30 min a day)
        Mission(id: "kills", goal: 30, sparks: 30, xp: 120),
        Mission(id: "matches", goal: 3, sparks: 20, xp: 100),
        Mission(id: "hits", goal: 60, sparks: 20, xp: 100),
        Mission(id: "wave", goal: 6, sparks: 40, xp: 140),
        Mission(id: "score", goal: 2_500, sparks: 40, xp: 140),
        Mission(id: "boss", goal: 1, sparks: 50, xp: 160),
        Mission(id: "accuracy", goal: 70, sparks: 30, xp: 120),
        Mission(id: "timeattack", goal: 2, sparks: 20, xp: 100),
    ]
    static func mission(_ id: String) -> Mission? { pool.first { $0.id == id } }

    /// Today's three missions (seeded by the UTC day).
    static func today(_ d: Date = TrustedClock.now()) -> [String] {
        var g = StoreRotation.Seeded(s: UInt64(max(0, StoreRotation.dayIndex(d))) &* 92_821 &+ 5)
        var out: [String] = []
        var n = 0
        while out.count < 3 && n < 100 {
            n += 1
            let m = pool[min(pool.count - 1, Int(g.next() * Double(pool.count)))]
            if !out.contains(m.id) { out.append(m.id) }
        }
        return out
    }

    /// New day: new missions, progress back to zero.
    static func roll(_ p: inout Profile, now: Date = TrustedClock.now()) {
        let day = SpinWheel.dayKey(now)
        guard p.missionsDay != day else { return }
        p.missionsDay = day
        p.missions = today(now)
        p.missionProgress = [:]
        p.missionsClaimed = []
    }

    /// Counts a finished match toward today's missions.
    static func apply(_ r: MatchResult, to p: inout Profile, now: Date = TrustedClock.now()) {
        roll(&p, now: now)
        guard r.sparks > 0 || r.ranked else { return }   // a run left early counts for nothing
        for id in p.missions {
            guard let m = mission(id) else { continue }
            var v = p.missionProgress[id] ?? 0
            switch id {
            case "kills": v += r.kills
            case "matches": v += 1
            case "hits": v += r.hits
            case "wave": if r.mode == .waves { v = max(v, r.wave) }
            case "score": v = max(v, r.score)
            case "boss":
                if r.mode == .bossRush { v += r.victory ? 3 : max(0, r.wave - 1) } else if r.mode == .waves && r.wave > 5 { v += 1 }
            case "accuracy": if r.shots >= 10 { v = max(v, r.accuracy) }
            default: if r.mode == .timeAttack { v += 1 }
            }
            p.missionProgress[id] = min(v, m.goal)
        }
    }

    static func done(_ p: Profile, _ id: String) -> Bool { (p.missionProgress[id] ?? 0) >= (mission(id)?.goal ?? .max) }

    /// Pays a finished mission once.
    @discardableResult
    static func claim(_ p: inout Profile, _ id: String) -> Bool {
        guard let m = mission(id), p.missions.contains(id), done(p, id), !p.missionsClaimed.contains(id) else { return false }
        p.missionsClaimed.append(id)
        p.addSparks(m.sparks, "mission")
        p.addBonusXP(m.xp)   // b46 (audit L1): counts for lifetime XP too
        return true
    }

    static func unclaimed(_ p: Profile) -> Int { p.missions.filter { done(p, $0) && !p.missionsClaimed.contains($0) }.count }
}

extension ProfileStore {
    /// Settings > Account > Reset test balance & items (build 38, owner's TestFlight Sparks): Sparks to zero, every
    /// bought / won item removed (weapons back to the starter), records and settings kept.
    func resetTestEconomy() {
        allowDowngradeOnce = true
        update { p in
            let n = p.sparks
            p.addSparks(-n, "reset")
            p.ownedWeapons = ["vex"]
            p.ownedSkins = []
            p.equipped = "vex"
            p.skins = [:]
            p.cos = p.cos.filter { $0.hasPrefix("title.") || $0.hasPrefix("frame.league") }
            p.worn = p.worn.filter { $0.key == Cosmetic.Cat.title.rawValue || $0.key == Cosmetic.Cat.flag.rawValue }
            p.shards = 0
            p.pity = [:]
        }
    }

    /// Can this store item be bought right now (on sale today, level reached, not owned)?
    func canBuy(_ c: Cosmetic, now: Date = TrustedClock.now()) -> Bool {
        !profile.ownsCos(c.id) && StoreRotation.onSale(c, now) && profile.level >= c.unlockLevel
    }

    func claimLogin() -> Int {
        var n = 0
        update { n = DailyLogin.claim(&$0) }
        return n
    }

    func claimMission(_ id: String) -> Bool {
        var ok = false
        update { ok = Missions.claim(&$0, id) }
        return ok
    }

    func rollMissions() { update { Missions.roll(&$0) } }
}

// MARK: - ===== from Build39.swift =====

// MARK: - Build 39 save data

/// Everything build 39 adds to the save, in one tolerant container (older saves decode with defaults).
struct Extras39: Codable, Equatable {
    // progression (Progression39)
    var prestige = 0
    var xpDay = ""
    var xpRuns = 0
    var lifetimeXP = 0
    var lastXP = 0
    var seconds: Double = 0
    var winsTotal = 0
    var playerID = ""
    // account (Sign in with Apple + iCloud)
    var appleUser: String?
    var appleName: String?
    var savedAt: Double = 0
    // season pass
    var season = ""
    var seasonXP = 0
    var seasonPremium = false
    var seasonFree: [Int] = []
    var seasonPaid: [Int] = []
    var seasonMissions: [String: Int] = [:]
    var seasonBest = 0
    // store
    var specialsSeen: [String] = []
    var specialsGone: [String] = []
    var dealDay = ""
    var dealIDs: [String] = []
    var dealOff = 0
    var lookedAt: [String] = []
    var purchases: [Purchase39] = []
    // friends play
    var blocked: [String] = []
    var lastFriends: [String] = []

    init() {}
    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        prestige = c.v(.prestige, 0); xpDay = c.v(.xpDay, ""); xpRuns = c.v(.xpRuns, 0); lifetimeXP = c.v(.lifetimeXP, 0)
        lastXP = c.v(.lastXP, 0); seconds = c.v(.seconds, 0.0); winsTotal = c.v(.winsTotal, 0); playerID = c.v(.playerID, "")
        appleUser = (try? c.decodeIfPresent(String.self, forKey: .appleUser)) ?? nil
        appleName = (try? c.decodeIfPresent(String.self, forKey: .appleName)) ?? nil
        savedAt = c.v(.savedAt, 0.0)
        season = c.v(.season, ""); seasonXP = c.v(.seasonXP, 0); seasonPremium = c.v(.seasonPremium, false)
        seasonFree = c.v(.seasonFree, [Int]()); seasonPaid = c.v(.seasonPaid, [Int]()); seasonMissions = c.v(.seasonMissions, [String: Int]())
        seasonBest = c.v(.seasonBest, 0)
        specialsSeen = c.v(.specialsSeen, [String]()); specialsGone = c.v(.specialsGone, [String]())
        dealDay = c.v(.dealDay, ""); dealIDs = c.v(.dealIDs, [String]()); dealOff = c.v(.dealOff, 0); lookedAt = c.v(.lookedAt, [String]())
        purchases = c.v(.purchases, [Purchase39]()); blocked = c.v(.blocked, [String]()); lastFriends = c.v(.lastFriends, [String]())
        if playerID.isEmpty { playerID = Self.newPlayerID() }
    }

    /// 9-digit public player number (shown on the mini profile; not linked to the Apple ID).
    static func newPlayerID() -> String { String(Int.random(in: 100_000_000...999_999_999)) }
    var hours: Double { seconds / 3_600 }
}

/// One line of "My Items > History": what was bought, for how much, when.
struct Purchase39: Codable, Equatable, Identifiable {
    var id: String { item + "@\(date)" }
    var item: String
    var price: Int
    var currency: String     // "sparks" | "shards"
    var date: Double
    var name: String {
        if item.hasPrefix("weapon:") { return Catalog.weapon(String(item.dropFirst(7))).name }
        if item.hasPrefix("gship:") { return Ship43(rawValue: String(item.dropFirst(6)))?.title ?? item }
        if item.hasPrefix("pass:") { return T("Season premium pass", "تذكرة الموسم المميزة") }
        if item.hasPrefix("skin:") {
            let k = item.dropFirst(5).split(separator: ".").map(String.init)
            return Catalog.weapon(k.first ?? "vex").name + " · " + Catalog.skin(k.last ?? "factory").name
        }
        return Cosmetics.item(item)?.name ?? item
    }
}

extension Profile {
    mutating func logPurchase(_ item: String, _ price: Int, shards: Bool = false) {
        x.purchases.insert(Purchase39(item: item, price: price, currency: shards ? "shards" : "sparks", date: Date().timeIntervalSince1970), at: 0)
        if x.purchases.count > 300 { x.purchases = Array(x.purchases.prefix(300)) }
    }
    /// Everything the store must not offer again (owned or a one-time special that already appeared).
    var soldOut: Set<String> { Set(cos).union(x.specialsGone) }
}

// MARK: - Tiers (weapons)

/// Build 39 (owner 15:31-15:49 PST): every weapon comes in tiers Normal < Special < Pro < Legendary < Mythic. A tier
/// variant ("storm@3") is the same 8 models with its own finish, beam colour/thickness and clearly stronger stats
/// (~+13 % damage, ~10 % faster fire, +8 range, ~8 % faster reload per tier). These stats are kept in friends
/// multiplayer too (owner: a Legendary player should beat a Normal one).
enum Tiers {
    static let count = 5
    static func base(_ id: String) -> String { String(id.split(separator: "@").first ?? Substring(id)) }
    static func tier(_ id: String) -> Int {
        guard let s = id.split(separator: "@").last, id.contains("@"), let n = Int(s) else { return 0 }
        return max(0, min(count - 1, n))
    }
    static func variantID(_ base: String, _ tier: Int) -> String { tier <= 0 ? base : base + "@\(min(count - 1, tier))" }
    static func rarity(_ tier: Int) -> Rarity { Rarity.allCases[max(0, min(4, tier))] }
    static let suffixEN = ["", " SPECIAL", " PRO", " LEGENDARY", " MYTHIC"]
    static let suffixAR = ["", " خاص", " برو", " أسطوري", " خرافي"]
    /// Finish (existing renders) and beam colour per tier.
    static let skin = ["", "obsidian", "violet", "solar", "crimson"]
    static let beam: [SIMD3<Float>] = [[1, 1, 1], [0.31, 1.0, 0.45], [0.25, 0.62, 1.0], [1.0, 0.72, 0.18], [1.0, 0.25, 0.5]]
    /// Beam thickness and effect size multiplier.
    static func fxScale(_ tier: Int) -> Float { 1 + Float(max(0, tier)) * 0.28 }
    /// Player level a tier needs before it can be bought.
    static let unlock = [0, 5, 15, 30, 0]
    static let priceFactor: [Double] = [1, 2.0, 3.6, 6.5, 0]

    static func damageK(_ t: Int) -> Double { pow(1.13, Double(t)) }

    static func variant(_ id: String) -> Weapon {
        let b = Catalog.weapons.first { $0.id == base(id) } ?? Catalog.weapons[0]
        let t = tier(id)
        guard t > 0 else { return b }
        let price = t == 4 ? 0 : Int((Double(max(b.price, 700)) * priceFactor[t] / 100).rounded()) * 100   // b46: base prices x0.3, floor 700
        let mix = beam[t]
        let bc = SIMD3<Float>((b.beam.x + mix.x * 2) / 3, (b.beam.y + mix.y * 2) / 3, (b.beam.z + mix.z * 2) / 3)
        return Weapon(id: variantID(b.id, t), nameEN: b.nameEN + suffixEN[t], nameAR: b.nameAR + suffixAR[t], rarity: rarity(t),
                      damage: Int((Double(b.damage) * damageK(t)).rounded()), interval: b.interval * pow(0.9, Double(t)),
                      magazine: Int((Double(b.magazine) * pow(1.1, Double(t))).rounded()), reload: b.reload * pow(0.92, Double(t)),
                      overheats: b.overheats, range: min(100, b.range + 8 * t), price: price, defaultSkin: skin[t], sound: b.sound,
                      style: b.style, beam: bc, kick: b.kick, zoom: b.zoom, descEN: b.descEN, descAR: b.descAR)
    }
    /// Armory list: the 8 base weapons, each followed by the tier versions the player owns.
    static func armory(_ p: Profile) -> [Weapon] {
        Catalog.weapons.flatMap { w in [w] + (1..<count).map { variantID(w.id, $0) }.filter { p.owns(weapon: $0) }.map { variant($0) } }
    }
    /// Every weapon in every tier (base first).
    static var all: [Weapon] { Catalog.weapons.flatMap { w in (0..<count).map { variant(variantID(w.id, $0)) } } }
}

extension Weapon {
    var tierRarity: Rarity { tier > 0 ? Tiers.rarity(tier) : .common }
    var tierColor: Color { tierRarity.color }
    var unlockLevel: Int { Tiers.unlock[max(0, min(4, tier))] }
    var sellable: Bool { tier < 4 }
}

extension ProfileStore {
    /// Buys a tier weapon (Sparks), logging it. Mythic tiers are crate / season only.
    @discardableResult
    func buyTierWeapon(_ id: String, price: Int? = nil) -> Bool {
        let w = Catalog.weapon(id)
        let cost = price ?? w.price
        guard w.sellable, !profile.owns(weapon: id), cost > 0, profile.sparks >= cost, profile.level >= w.unlockLevel else { return false }
        update { $0.addSparks(-cost, "weapon"); $0.ownedWeapons.append(id); $0.logPurchase("weapon:" + id, cost) }
        return true
    }
}

// MARK: - Kill emblem

/// Build 39 (owner 15:36 PST): an animated badge on every kill whose design grows with the player's level band.
enum KillEmblem {
    struct Look: Equatable { let symbol: String; let rings: Int; let spikes: Bool; let band: Progression.Band }
    static func look(_ level: Int) -> Look {
        let b = Progression.band(level)
        return Look(symbol: b.symbol, rings: min(3, 1 + b.index / 5), spikes: b.index >= 10, band: b)
    }
}

// MARK: - Season pass

/// Build 39 (owner 15:35 PST): a full season: 50 levels, a free and a premium track (premium bought with Sparks,
/// no new IAP), a theme, season missions, exclusive rewards, a countdown and a local season ranking. Seasons follow
/// the league's 4-week blocks (UTC).
enum Season39 {
    static let levels = Season41.levels
    /// Build 41 (owner 20:37 PST: harder, fair): 1,000 XP a level, 8-week seasons.
    static let xpPerLevel = Season41.xpPerLevel

    struct Reward: Equatable { let sparks: Int; let shards: Int; let item: String? }

    /// Build 41: seasons are 8 weeks (Season41), no longer the league's 4-week blocks.
    static func key(_ d: Date = TrustedClock.now()) -> String { Season41.key(d) }
    static func ends(_ d: Date = TrustedClock.now()) -> Date { Season41.ends(d) }
    static let themes: [(String, String, UInt32, UInt32, String)] = [
        ("Ishtar Rising", "صعود عشتار", 0x1B3A9A, 0xFFD45A, "building.columns.fill"),
        ("Tigris Storm", "عاصفة دجلة", 0x0A3A4A, 0x45E6D6, "cloud.bolt.fill"),
        ("Lion of Babylon", "أسد بابل", 0x4A2A08, 0xFFB43C, "pawprint.fill"),
        ("Hanging Gardens", "الجنائن المعلقة", 0x0E3A22, 0x5BFF6A, "leaf.fill"),
    ]
    static func theme(_ d: Date = TrustedClock.now()) -> (name: String, c1: Color, c2: Color, symbol: String) {
        let t = themes[abs(Season41.number(d) - 1) % themes.count]
        return (T(t.0, t.1), Color(hex: t.2), Color(hex: t.3), t.4)
    }

    static func level(_ xp: Int) -> Int { min(levels, xp / xpPerLevel) }

    /// Build 41 (owner 20:37 PST: real items): the free track gives a body, banners, trails, effects, a charm, a
    /// card and a weapon; the premium track adds season-exclusive bodies, weapons, skins, beams and more. Every item
    /// draws its own art. Levels without an item pay Sparks / shards.
    static let freeItems: [Int: String] = [
        3: "banner.3", 6: "trail.2", 9: "hit.4", 10: "weapon:" + Tiers.variantID("vex", 1), 12: "suit.13", 15: "charm.5",
        18: "namecolor.4", 20: "kill.3", 25: "card.13", 28: "beam.7", 32: "banner.14", 35: "crosshair.3", 38: "emote.4",
        42: "trail.7", 45: "suit.12",
    ]
    static let premiumItems: [Int: String] = [
        1: "card.14", 3: "suit.14", 5: "skin:storm.solar", 7: "beam.14", 10: "banner.22", 12: "trail.9", 15: "weapon:" + Tiers.variantID("arc", 3),
        17: "kill.8", 20: "skin:lance.violet", 22: "hit.9", 25: "charm.12", 28: "namecolor.11", 30: "card.15", 33: "banner.27",
        35: "crosshair.7", 38: "victory.5", 40: "weapon:" + Tiers.variantID("lance", 3), 42: "muzzle.6", 45: "suit.15", 48: "trail.10",
    ]
    /// Build 43 (owner 2027-01-01 08:44 PST: "تفتح سيزن وتشبع كونزات"): items are the reward, not Sparks. The free track pays
    /// 300 Sparks in total (about one cheap store item) and the premium track 700; no shard filler. Every other level is a
    /// real item: the hand-picked ones above, two Galaxy Play ships, and the rest filled once from the store cosmetics
    /// (free: common / rare, premium: epic / legendary), never the same item twice on the season.
    static let freeSparks: [Int: Int] = [10: 150, 30: 150]
    static let premiumSparks: [Int: Int] = [8: 200, 24: 200, 44: 300]
    static let freeShip = 40, premiumShip = 27
    static let fillCats: [Cosmetic.Cat] = [.banner, .trail, .namecolor, .crosshair, .emote, .hit, .kill, .muzzle, .card, .charm, .beam,
                                           .frame, .avatar, .background, .title, .victory, .hud, .glove]
    static let tracks: (free: [Int: String], premium: [Int: String]) = {
        var used = Set(freeItems.values).union(premiumItems.values)
        func pool(_ rar: Set<Rarity>) -> [String] {
            var lists: [[String]] = fillCats.map { c in
                Cosmetics.all.filter { $0.cat == c && !Cosmetics.isDefault($0.id) && rar.contains($0.rarity) && ($0.source == .store || $0.source == .league) }.map { $0.id }
            }
            var out: [String] = []
            var more = true
            while more {
                more = false
                for i in lists.indices where !lists[i].isEmpty { out.append(lists[i].removeFirst()); more = true }
            }
            return out
        }
        var f = freeItems, pr = premiumItems
        f[freeShip] = "gship:" + Ship43.ninurta.rawValue
        pr[premiumShip] = "gship:" + Ship43.anzu.rawValue
        func fill(_ t: inout [Int: String], skip: [Int: Int], _ rar: Set<Rarity>) {
            var q = pool(rar).filter { !used.contains($0) }
            if q.count < 50 { q += pool(Set(Rarity.allCases).subtracting([.mythic])).filter { !used.contains($0) && !q.contains($0) } }
            for lv in 1..<levels where t[lv] == nil && skip[lv] == nil {
                guard !q.isEmpty else { break }
                let id = q.removeFirst(); t[lv] = id; used.insert(id)
            }
        }
        fill(&f, skip: freeSparks, [.common, .rare])
        fill(&pr, skip: premiumSparks, [.epic, .legendary])
        return (f, pr)
    }()
    static func free(_ lv: Int) -> Reward {
        if lv == 50 { return Reward(sparks: 0, shards: 0, item: "weapon:" + Tiers.variantID("storm", 2)) }
        if let n = freeSparks[lv] { return Reward(sparks: n, shards: 0, item: nil) }
        if let i = tracks.free[lv] { return Reward(sparks: 0, shards: 0, item: i) }
        return Reward(sparks: 0, shards: 40, item: nil)
    }
    /// Build 46: the premium track's level-50 reward (a Mythic look; never a weapon).
    static let premiumFinale: String = Cosmetics.all.first { $0.rarity == .mythic && $0.nameEN == "Ishtar Rainbow" }?.id
        ?? Cosmetics.all.first { $0.rarity == .mythic && $0.cat != .title && $0.cat != .suit }?.id ?? "suit.16"
    static func premium(_ lv: Int) -> Reward {
        // b46 (audit H8): the finale is a Mythic cosmetic, not the strongest weapon (that one is earned by play now)
        if lv == 50 { return Reward(sparks: 0, shards: 0, item: premiumFinale) }
        if let n = premiumSparks[lv] { return Reward(sparks: n, shards: 0, item: nil) }
        if let i = tracks.premium[lv] { return Reward(sparks: 0, shards: 0, item: i) }
        return Reward(sparks: 0, shards: 80, item: nil)
    }
    /// Sparks the whole track pays (free, premium): b42 was 4,200 free + 8,250 premium (plus 695 shards); b43 is 300 + 700.
    static var trackSparks: (free: Int, premium: Int) {
        ((1...levels).reduce(0) { $0 + free($1).sparks }, (1...levels).reduce(0) { $0 + premium($1).sparks })
    }

    struct SMission: Identifiable { let id: String; let en: String; let ar: String; let goal: Int; let xp: Int
        var title: String { T(en, ar) } }
    static let missions: [SMission] = [
        SMission(id: "s.kills", en: "Destroy 500 drones", ar: "دمّر ٥٠٠ درون", goal: 500, xp: 1_000),
        SMission(id: "s.wins", en: "Win 25 matches", ar: "افز بـ٢٥ جولة", goal: 25, xp: 1_000),
        SMission(id: "s.boss", en: "Take down 30 bosses", ar: "طيّح ٣٠ زعيم", goal: 30, xp: 1_000),
        SMission(id: "s.modes", en: "Play 40 challenge matches", ar: "العب ٤٠ جولة تحدي", goal: 40, xp: 1_000),
        SMission(id: "s.friends", en: "Play 10 matches with friends", ar: "العب ١٠ جولات ويا الأصدقاء", goal: 10, xp: 1_000),
    ]

    /// New season bookkeeping (pure).
    static func roll(_ p: inout Profile, now: Date = TrustedClock.now()) {
        let k = key(now)
        guard p.x.season != k else { return }
        // build 41: a save from the old 4-week seasons ("S743") keeps its progress and pass in the new 8-week season
        if p.x.season.hasPrefix("S") && k == "P1" { p.x.season = k; return }
        // b43 (audit C1): rewards a player reached are theirs forever: anything reached but not claimed is granted
        // before the track resets for the new season
        if p.x.season == "P1" { p.x46.s1Level = max(p.x46.s1Level, level(p.x.seasonXP)); if p.x.seasonPremium { p.x46.s1Owned = true } }
        if !p.x.season.isEmpty {
            let reached = level(p.x.seasonXP)
            if reached >= 1 {
                for lv in 1...reached {
                    if !p.x.seasonFree.contains(lv) { p.x.seasonFree.append(lv); grant(&p, free(lv)) }
                    if p.x.seasonPremium && !p.x.seasonPaid.contains(lv) { p.x.seasonPaid.append(lv); p.notePassReward(premium(lv)); grant(&p, premium(lv)) }
                }
            }
        }
        p.x.season = k; p.x.seasonXP = 0; p.x.seasonPremium = false; p.x.seasonFree = []; p.x.seasonPaid = []; p.x.seasonMissions = [:]
    }

    /// Match XP also fills the season pass (diminished XP only).
    static func addProgress(_ p: inout Profile, xp: Int, now: Date = TrustedClock.now()) {
        roll(&p, now: now)
        p.x.seasonXP += max(0, xp)
        p.x.seasonBest = max(p.x.seasonBest, p.x.seasonXP)
    }

    static func mission(_ p: inout Profile, _ id: String, _ n: Int) {
        guard n > 0, let m = missions.first(where: { $0.id == id }) else { return }
        let before = p.x.seasonMissions[id] ?? 0
        guard before < m.goal else { return }
        let after = min(m.goal, before + n)
        p.x.seasonMissions[id] = after
        if after >= m.goal { Season41.addMissionXP(&p, m.xp) }
    }

    static func apply(_ r: MatchResult, to p: inout Profile, friends: Bool = false) {
        roll(&p)
        mission(&p, "s.kills", r.kills)
        if r.isWin { mission(&p, "s.wins", 1) }
        if r.mode == .bossRush && r.victory { mission(&p, "s.boss", 3) }
        if r.mode.group == .challenge { mission(&p, "s.modes", 1) }
        if friends || r.mode.party { mission(&p, "s.friends", 1) }
    }

    static func grant(_ p: inout Profile, _ r: Reward) {
        if r.sparks > 0 { p.addSparks(r.sparks, "season") }
        if r.shards > 0 { p.shards += r.shards }
        if let i = r.item {
            if Crates.owns(p, i) { p.shards += Crates.duplicateSparks(Crates.rarity(of: i)) } else { Crates.grant(&p, i) }
        }
    }

    /// Claims one level on one track. False when locked or already claimed.
    @discardableResult
    static func claim(_ p: inout Profile, level lv: Int, premium: Bool) -> Bool {
        roll(&p)
        guard lv >= 1, lv <= levels, level(p.x.seasonXP) >= lv else { return false }
        if premium {
            guard p.x.seasonPremium, !p.x.seasonPaid.contains(lv) else { return false }
            p.x.seasonPaid.append(lv); p.notePassReward(Self.premium(lv)); grant(&p, Self.premium(lv))
        } else {
            guard !p.x.seasonFree.contains(lv) else { return false }
            p.x.seasonFree.append(lv); grant(&p, free(lv))
        }
        return true
    }

    /// Local season ranking: the player among 49 seeded rivals of the same season (same for everyone that season).
    /// Build 40 (owner: remove made-up players): the player's own season XP and the XP each goal needs (pass level 10 /
    /// 25 / 40 / 50). No invented names.
    static func ranking(_ p: Profile, now: Date = TrustedClock.now()) -> [(name: String, xp: Int, me: Bool)] {
        var rows: [(name: String, xp: Int, me: Bool)] = [10, 25, 40, 50].map { l in
            (name: T("Goal: pass level \(l)", "الهدف: مستوى \(l)"), xp: l * xpPerLevel, me: false)
        }
        rows.append((name: p.name, xp: p.x.seasonXP, me: true))
        return rows.sorted { $0.xp > $1.xp }
    }
}

extension ProfileStore {
    @discardableResult
    func claimSeason(_ lv: Int, premium: Bool) -> Bool {
        var ok = false
        update { ok = Season39.claim(&$0, level: lv, premium: premium) }
        return ok
    }
}

// MARK: - Smart deals (on device)

/// Build 39 (owner 15:35 PST, the store "AI"): an on-device deal engine. Every UTC day it picks personal discounts on
/// Sparks prices from items the player does not own, leaning toward categories they looked at; a limited-time special
/// offer with a countdown; one-time specials that appear once and never return. No server; IAP prices never change.
enum Deals39 {
    struct Deal: Identifiable, Equatable {
        let id: String
        let off: Int
        let ends: Date
        let special: Bool
        var item: Cosmetic? { Cosmetics.item(id) }
    }

    /// Specials: only sold through the deals engine, once per player.
    static let specials: [String] = ["background.11", "frame.8", "emote.11", "glove.7", "beam.13", "charm.12", "avatar.19", "hit.10"]

    static func seed(_ p: Profile, _ d: Date) -> StoreRotation.Seeded {
        let h = p.x.playerID.unicodeScalars.reduce(UInt64(1_469_598_103)) { ($0 ^ UInt64($1.value)) &* 1_099_511_628_211 }
        return StoreRotation.Seeded(s: h &+ UInt64(max(0, StoreRotation.dayIndex(d))) &* 2_246_822_519)
    }

    /// Today's personal deals (3 items, 15-45 % off) for this player.
    static func today(_ p: Profile, now: Date = TrustedClock.now()) -> [Deal] {
        var g = seed(p, now)
        let liked = Set(p.x.lookedAt.compactMap { Cosmetics.item($0)?.cat })
        let gone = p.soldOut
        var pool = Cosmetics.all.filter { $0.sellable && !gone.contains($0.id) && !specials.contains($0.id) && p.level >= $0.unlockLevel }
        if !liked.isEmpty {
            let fav = pool.filter { liked.contains($0.cat) }
            if fav.count >= 3 { pool = fav + pool.filter { !liked.contains($0.cat) }.prefix(fav.count / 2) }
        }
        var out: [Deal] = []
        var n = 0
        let end = StoreRotation.nextReset(now)
        while out.count < min(3, pool.count) && n < 200 {
            n += 1
            let c = pool[min(pool.count - 1, Int(g.next() * Double(pool.count)))]
            if !out.contains(where: { $0.id == c.id }) { out.append(Deal(id: c.id, off: 15 + Int(g.next() * 7) * 5, ends: end, special: false)) }
        }
        return out
    }

    /// The one-time special of today (08:00-20:00 UTC window), if any is left. A special that was shown once never
    /// comes back after its window (Extras39.specialsSeen keeps "id|end").
    static func special(_ p: Profile, now: Date = TrustedClock.now()) -> Deal? {
        let seenEnded = Set(p.x.specialsSeen.compactMap { e -> String? in
            let k = e.split(separator: "|").map(String.init)
            guard k.count == 2, let end = Double(k[1]) else { return nil }
            return now.timeIntervalSince1970 >= end ? k[0] : nil
        })
        let left = specials.filter { !p.x.specialsGone.contains($0) && !seenEnded.contains($0) && !p.cos.contains($0) }
        guard !left.isEmpty else { return nil }
        var g = seed(p, now)
        _ = g.next()
        guard g.next() < 0.6 else { return nil }   // not every day
        let id = left[min(left.count - 1, Int(g.next() * Double(left.count)))]
        let start = Double(StoreRotation.dayIndex(now)) * 86_400 + 8 * 3_600
        let ends = Date(timeIntervalSince1970: start + 12 * 3_600)
        guard now.timeIntervalSince1970 >= start, now < ends else { return nil }
        // the same special already shown in an earlier window does not come back
        if p.x.specialsSeen.contains(where: { $0.hasPrefix(id + "|") && !$0.hasSuffix("|\(Int(ends.timeIntervalSince1970))") }) { return nil }
        return Deal(id: id, off: 0, ends: ends, special: true)
    }

    /// Records the special on show; every special whose window has ended is gone for good.
    static func markSeen(_ p: inout Profile, now: Date = TrustedClock.now()) {
        if let s = special(p, now: now) {
            let key = s.id + "|\(Int(s.ends.timeIntervalSince1970))"
            if !p.x.specialsSeen.contains(key) { p.x.specialsSeen.append(key) }
        }
        for e in p.x.specialsSeen {
            let k = e.split(separator: "|").map(String.init)
            guard k.count == 2, let end = Double(k[1]), now.timeIntervalSince1970 >= end, !p.x.specialsGone.contains(k[0]) else { continue }
            p.x.specialsGone.append(k[0])
        }
    }

    static func price(_ d: Deal) -> Int {
        guard let c = d.item else { return 0 }
        if d.special { return Int(Double(max(c.rarity.price, 900)) * 1.2 / 10) * 10 }
        return StoreRotation.price(c, discount: d.off)
    }

}

extension ProfileStore {
    @discardableResult
    func buyDeal(_ d: Deals39.Deal, now: Date = TrustedClock.now()) -> Bool {
        guard let c = d.item, !profile.ownsCos(c.id), now < d.ends else { return false }
        let cost = Deals39.price(d)
        guard cost > 0, profile.sparks >= cost else { return false }
        update { p in
            p.addSparks(-cost, "cosmetic")
            p.cos.append(c.id)
            p.logPurchase(c.id, cost)
            if d.special && !p.x.specialsGone.contains(c.id) { p.x.specialsGone.append(c.id) }
        }
        return true
    }
    func noteLooked(_ id: String) {
        guard !profile.x.lookedAt.contains(id) else { return }
        update { p in p.x.lookedAt.insert(id, at: 0); if p.x.lookedAt.count > 30 { p.x.lookedAt = Array(p.x.lookedAt.prefix(30)) } }
    }
    func block(_ playerID: String) {
        guard !playerID.isEmpty, !profile.x.blocked.contains(playerID) else { return }
        update { $0.x.blocked.append(playerID) }
    }
    func unblock(_ playerID: String) { update { $0.x.blocked.removeAll { $0 == playerID } } }
}

// MARK: - ===== from Build40.swift =====

// MARK: - Build 40 (owner 2026-12-31 17:23 PST "اي" + "بكيفك")

extension Int {
    /// Build 40 (owner IMG_0348-0357: "$14....", "27,00 0"): a short form that never wraps or truncates.
    /// 950 -> "950", 8,100 -> "8,100", 27,000 -> "27K", 27,500 -> "27.5K", 180,000 -> "180K", 1,250,000 -> "1.2M".
    var compact: String {
        let n = abs(self)
        let sign = self < 0 ? "-" : ""
        if n < 10_000 { return sign + n.grouped }
        if n < 100_000 {
            let tenths = n / 100
            return sign + (tenths % 10 == 0 ? "\(tenths / 10)K" : "\(tenths / 10).\(tenths % 10)K")
        }
        if n < 1_000_000 { return sign + "\(n / 1_000)K" }
        let tenths = n / 100_000
        return sign + (tenths % 10 == 0 || tenths >= 100 ? "\(tenths / 10)M" : "\(tenths / 10).\(tenths % 10)M")
    }
}

/// Everything build 40 adds to the save (one tolerant container; older saves decode with defaults).
struct Extras40: Codable, Equatable {
    /// Up to 3 achievement ids pinned on the profile card.
    var pins: [String] = []
    /// Own photo as avatar (the picture itself is a file in Application Support, never in the save or iCloud).
    var hasPhoto = false
    var usePhoto = false
    /// Players whose photo this player hid / reported (Apple 1.2).
    var hiddenPhotos: [String] = []
    var reported: [String] = []
    /// Per-weapon mastery (base weapon id -> drones destroyed / matches) and the last mastery level already rewarded.
    var weaponKills: [String: Int] = [:]
    var weaponMatches: [String: Int] = [:]
    var masteryPaid: [String: Int] = [:]
    /// Per-mode stats: last 12 scores (newest last) and plays.
    var modeScores: [String: [Int]] = [:]
    var modePlays: [String: Int] = [:]
    /// Victory pose shown on the results podium (cosmetic id of the .victory category).
    var achievementsSeen: [String] = []
    /// The stable same-room code (owner IMG_0359: code changed every time).
    var roomCode = ""
    /// Set once the build-40 play-time repair ran.
    var timeFixed = false

    init() {}
    enum CodingKeys: String, CodingKey {
        case pins, hasPhoto, usePhoto, hiddenPhotos, reported, weaponKills, weaponMatches, masteryPaid, modeScores, modePlays
        case achievementsSeen, roomCode, timeFixed
    }
    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        pins = c.v(.pins, [String]()); hasPhoto = c.v(.hasPhoto, false); usePhoto = c.v(.usePhoto, false)
        hiddenPhotos = c.v(.hiddenPhotos, [String]()); reported = c.v(.reported, [String]())
        weaponKills = c.v(.weaponKills, [String: Int]()); weaponMatches = c.v(.weaponMatches, [String: Int]())
        masteryPaid = c.v(.masteryPaid, [String: Int]())
        modeScores = c.v(.modeScores, [String: [Int]]()); modePlays = c.v(.modePlays, [String: Int]())
        achievementsSeen = c.v(.achievementsSeen, [String]()); roomCode = c.v(.roomCode, ""); timeFixed = c.v(.timeFixed, false)
    }
}

extension Profile {
    /// How much progress a save holds (only ever grows while playing). Used so an empty or older copy never
    /// replaces a richer one (build 40 bug A1: Home showed LV 1 / 0 Sparks after a richer save had been on screen).
    var progressWeight: Int {
        matches * 20 + x.lifetimeXP / 50 + sparkLog.count + cos.count * 3 + ownedWeapons.count * 5 + ownedSkins.count * 3 + x.purchases.count * 2
    }
    /// A save that has never been played (fresh install / reset).
    var looksFresh: Bool { matches == 0 && x.lifetimeXP == 0 && cos.isEmpty && ownedWeapons.count <= 1 && sparkLog.count <= 1 }

    /// Played time as "12m" / "1h 20m" / "26h" (build 40 bug A9: it read 0.0 hours).
    var playTimeText: String { Self.timeText(x.seconds) }
    static func timeText(_ s: Double) -> String {
        let t = Int(max(0, s.isFinite ? s : 0))
        let h = t / 3_600, m = (t % 3_600) / 60
        if h == 0 { return m == 0 && t > 0 ? "<1m" : "\(m)m" }
        if h >= 24 { return "\(h)h" }
        return "\(h)h \(m)m"
    }

    func mastery(_ weapon: String) -> Int { Mastery40.level(x40.weaponKills[Tiers.base(weapon)] ?? 0) }
    /// The weapon with the most drones destroyed (or the equipped one).
    var favouriteWeapon: String {
        x40.weaponKills.max { $0.value < $1.value }.map { $0.key } ?? equippedWeapon.id
    }
    /// Own photo is shown instead of the drawn avatar.
    var showsPhoto: Bool { x40.hasPhoto && x40.usePhoto }
}

// MARK: - Weapon mastery

enum Mastery40 {
    /// Drones destroyed with a weapon to reach mastery levels 1...10.
    static let kills = [10, 30, 60, 100, 160, 240, 350, 500, 700, 1_000]
    static func level(_ k: Int) -> Int { kills.filter { k >= $0 }.count }
    static func next(_ k: Int) -> Int? { kills.first { k < $0 } }
    /// Build 46 (audit H6): mastery pays XP (was 40 x level Shards = 2,200 Sparks a weapon, the biggest hidden faucet).
    static func reward(_ level: Int) -> Int { 60 * level }
    /// Mastery level 10 with a weapon whose Legendary version is owned earns its Mythic version (earned only, never sold).
    static let mythicLevel = 10
    /// Grants the Mythic version when mastery 10 is reached with the Legendary version owned.
    static func checkMythic(_ p: inout Profile, _ base: String) {
        let myth = Tiers.variantID(base, 4)
        guard level(p.x40.weaponKills[base] ?? 0) >= mythicLevel, p.ownedWeapons.contains(Tiers.variantID(base, 3)),
              !p.ownedWeapons.contains(myth) else { return }
        p.ownedWeapons.append(myth)
        if !p.x46.mythicEarned.contains(base) { p.x46.mythicEarned.append(base) }
    }
    static func title(_ level: Int) -> String {
        switch level {
        case 0: return T("Untrained", "بدون تدريب")
        case 1...3: return T("Trained", "متدرّب")
        case 4...6: return T("Veteran", "محترف")
        case 7...9: return T("Elite", "نخبة")
        default: return T("Master", "أستاذ")
        }
    }
    static func color(_ level: Int) -> Color {
        switch level {
        case 0: return Theme.dim
        case 1...3: return Rarity.rare.color
        case 4...6: return Rarity.epic.color
        case 7...9: return Rarity.legendary.color
        default: return Rarity.mythic.color
        }
    }
}

// MARK: - Achievements (the badges that can be pinned)

struct Achievement40: Identifiable {
    let id: String
    let en: String
    let ar: String
    let detailEN: String
    let detailAR: String
    let symbol: String
    let tint: UInt32
    let goal: Int
    let value: (Profile) -> Int
    var title: String { T(en, ar) }
    var detail: String { T(detailEN, detailAR) }
    var color: Color { Color(hex: tint) }
    func done(_ p: Profile) -> Bool { value(p) >= goal }
    func progress(_ p: Profile) -> Double { goal <= 0 ? 1 : min(1, Double(value(p)) / Double(goal)) }
}

enum Achievements40 {
    static let all: [Achievement40] = [
        Achievement40(id: "first", en: "First Light", ar: "أول ضوء", detailEN: "Finish your first match", detailAR: "كمّل أول مباراة", symbol: "sparkle", tint: 0x45E6D6, goal: 1) { $0.matches },
        Achievement40(id: "m10", en: "Regular", ar: "لاعب دائم", detailEN: "Play 10 matches", detailAR: "العب ١٠ مباريات", symbol: "repeat", tint: 0x3F9EFF, goal: 10) { $0.matches },
        Achievement40(id: "m100", en: "Centurion", ar: "المئوي", detailEN: "Play 100 matches", detailAR: "العب ١٠٠ مباراة", symbol: "100.circle.fill", tint: 0xFFB43C, goal: 100) { $0.matches },
        Achievement40(id: "k50", en: "Drone Hunter", ar: "صياد الدرونات", detailEN: "Destroy 50 drones", detailAR: "دمّر ٥٠ درون", symbol: "scope", tint: 0x4FD36A, goal: 50) { $0.kills },
        Achievement40(id: "k500", en: "Swarm Breaker", ar: "كاسر السرب", detailEN: "Destroy 500 drones", detailAR: "دمّر ٥٠٠ درون", symbol: "burst.fill", tint: 0xFF8F4A, goal: 500) { $0.kills },
        Achievement40(id: "k2000", en: "Sky Cleaner", ar: "منظّف السماء", detailEN: "Destroy 2,000 drones", detailAR: "دمّر ٢٠٠٠ درون", symbol: "tornado", tint: 0xFF4F7A, goal: 2_000) { $0.kills },
        Achievement40(id: "w5", en: "Wave Rider", ar: "راكب الموج", detailEN: "Reach wave 5", detailAR: "وصل الموجة ٥", symbol: "water.waves", tint: 0x2FE0C8, goal: 5) { $0.bestWave },
        Achievement40(id: "w10", en: "Storm Wall", ar: "جدار العاصفة", detailEN: "Reach wave 10", detailAR: "وصل الموجة ١٠", symbol: "hurricane", tint: 0xA86BFF, goal: 10) { $0.bestWave },
        Achievement40(id: "ta3k", en: "Quick Draw", ar: "السحب السريع", detailEN: "3,000 in Time Attack", detailAR: "٣٠٠٠ بسباق الوقت", symbol: "timer", tint: 0xFFE14A, goal: 3_000) { $0.bests[GameMode.timeAttack.rawValue] ?? 0 },
        Achievement40(id: "boss", en: "Boss Breaker", ar: "محطم الزعماء", detailEN: "Clear Boss Rush", detailAR: "خلّص هجوم الزعماء", symbol: "bolt.shield.fill", tint: 0xFF4D3D, goal: 1) { ($0.bests[GameMode.bossRush.rawValue] ?? 0) > 0 ? 1 : 0 },
        Achievement40(id: "acc", en: "Sharpshooter", ar: "قنّاص ماهر", detailEN: "70% accuracy over 100+ shots", detailAR: "دقة ٧٠٪ على ١٠٠ طلقة وأكثر", symbol: "target", tint: 0x3F9EFF, goal: 70) { $0.shots >= 100 ? $0.hits * 100 / max(1, $0.shots) : 0 },
        Achievement40(id: "win10", en: "Winner", ar: "فائز", detailEN: "Win 10 matches", detailAR: "افوز ١٠ مباريات", symbol: "trophy.fill", tint: 0xFFC94A, goal: 10) { $0.x.winsTotal },
        Achievement40(id: "lv10", en: "Rising", ar: "صاعد", detailEN: "Reach level 10", detailAR: "وصل المستوى ١٠", symbol: "arrow.up.circle.fill", tint: 0x4FD36A, goal: 10) { $0.level },
        Achievement40(id: "lv50", en: "Veteran", ar: "مخضرم", detailEN: "Reach level 50", detailAR: "وصل المستوى ٥٠", symbol: "star.circle.fill", tint: 0x3F9EFF, goal: 50) { $0.level },
        Achievement40(id: "lv150", en: "Elite", ar: "نخبة", detailEN: "Reach level 150", detailAR: "وصل المستوى ١٥٠", symbol: "crown.fill", tint: 0xFFB43C, goal: 150) { $0.level },
        Achievement40(id: "col40", en: "Collector", ar: "جامع", detailEN: "Own 40 items", detailAR: "امتلك ٤٠ غرض", symbol: "square.stack.3d.up.fill", tint: 0x45E6D6, goal: 40) { $0.cos.count + $0.ownedSkins.count },
        Achievement40(id: "col120", en: "Curator", ar: "أمين المتحف", detailEN: "Own 120 items", detailAR: "امتلك ١٢٠ غرض", symbol: "building.columns.fill", tint: 0xB77CFF, goal: 120) { $0.cos.count + $0.ownedSkins.count },
        Achievement40(id: "arsenal", en: "Arsenal", ar: "الترسانة", detailEN: "Own 6 weapons", detailAR: "امتلك ٦ أسلحة", symbol: "shippingbox.fill", tint: 0xFF8F4A, goal: 6) { $0.ownedWeapons.count },
        Achievement40(id: "master", en: "Weapon Master", ar: "أستاذ السلاح", detailEN: "Mastery 5 with any weapon", detailAR: "إتقان ٥ بأي سلاح", symbol: "medal.fill", tint: 0xFFC94A, goal: 5) { p in p.x40.weaponKills.values.map { Mastery40.level($0) }.max() ?? 0 },
        Achievement40(id: "variety", en: "All-Rounder", ar: "متعدد المواهب", detailEN: "Play 6 different modes", detailAR: "العب ٦ أطوار مختلفة", symbol: "square.grid.3x3.fill", tint: 0x2FE0C8, goal: 6) { $0.x40.modePlays.count },
        Achievement40(id: "crates", en: "Crate Cracker", ar: "فاتح الصناديق", detailEN: "Open 25 crates", detailAR: "افتح ٢٥ صندوق", symbol: "shippingbox.and.arrow.backward.fill", tint: 0xB77CFF, goal: 25) { $0.crates },
        Achievement40(id: "streak", en: "Every Day", ar: "كل يوم", detailEN: "7-day login streak", detailAR: "سلسلة ٧ أيام", symbol: "calendar", tint: 0x4FD36A, goal: 7) { $0.loginStreak },
        Achievement40(id: "season", en: "Pass Climber", ar: "متسلق التذكرة", detailEN: "Season pass level 20", detailAR: "مستوى ٢٠ بالتذكرة", symbol: "flag.checkered", tint: 0x5BFF6A, goal: 20) { Season39.level($0.x.seasonXP) },
        Achievement40(id: "hours", en: "Dedicated", ar: "مخلص", detailEN: "Play for 5 hours", detailAR: "العب ٥ ساعات", symbol: "hourglass", tint: 0xFFE14A, goal: 5 * 3_600) { Int($0.x.seconds) },
        Achievement40(id: "friends", en: "Squad Up", ar: "جمّع الفريق", detailEN: "Play 5 matches with friends", detailAR: "العب ٥ مباريات ويا الأصدقاء", symbol: "person.3.fill", tint: 0x45E6D6, goal: 5) { ($0.x40.modePlays[GameMode.ffa.rawValue] ?? 0) + ($0.x40.modePlays[GameMode.teams.rawValue] ?? 0) },
        Achievement40(id: "league", en: "Gold Standard", ar: "المعيار الذهبي", detailEN: "Reach Gold league", detailAR: "وصل دوري الذهب", symbol: "shield.fill", tint: 0xFFC94A, goal: 6) { $0.leagueTier },
        Achievement40(id: "flag", en: "Patriot", ar: "وطني", detailEN: "Show your country flag", detailAR: "اعرض علم بلدك", symbol: "flag.fill", tint: 0x4FD36A, goal: 1) { p in (p.wearing(.flag).map { !Cosmetics.isDefault($0) } ?? false) ? 1 : 0 },
        Achievement40(id: "style", en: "Stylist", ar: "أنيق", detailEN: "Wear a banner, frame and name card", detailAR: "البس بانر وإطار وبطاقة", symbol: "paintbrush.pointed.fill", tint: 0xFF5FA8, goal: 3) { p in
            [Cosmetic.Cat.banner, .frame, .card].filter { c in p.wearing(c).map { !Cosmetics.isDefault($0) } ?? false }.count },
        Achievement40(id: "prestige", en: "Reborn", ar: "ولادة جديدة", detailEN: "Prestige once", detailAR: "سوّي برستيج مرة", symbol: "infinity", tint: 0xFF4F7A, goal: 1) { $0.x.prestige },
        Achievement40(id: "rich", en: "Treasurer", ar: "أمين الخزنة", detailEN: "Hold 50,000 Sparks", detailAR: "خلي عندك ٥٠٬٠٠٠ شرارة", symbol: "bitcoinsign.circle.fill", tint: 0xFFB43C, goal: 50_000) { $0.sparks },
    ]
    static func item(_ id: String) -> Achievement40? { all.first { $0.id == id } }
    static func unlocked(_ p: Profile) -> [Achievement40] { all.filter { $0.done(p) } }
}

/// Weekly rotating mode (featured on the Modes screen; the same for everyone, changes Monday 00:00 UTC).
enum WeeklyMode40 {
    static let pool: [GameMode] = [.oneShot, .sniperDuel, .zone, .core, .ladder, .survival, .vsBots]
    static func current(_ d: Date = TrustedClock.now()) -> GameMode { pool[((StoreRotation.weekIndex(d) % pool.count) + pool.count) % pool.count] }
}

// MARK: - Own photo (PhotosPicker): square, downscaled, kept as a file on this phone

enum PhotoStore40 {
    static var url: URL {
        let dir = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return dir.appendingPathComponent("babylon_avatar.jpg")
    }
    private static var cached: UIImage?
    /// Centre-cropped to a square and scaled to 256 px (about 20 KB).
    static func save(_ data: Data) -> Bool {
        guard let img = UIImage(data: data) else { return false }
        let side = min(img.size.width, img.size.height)
        guard side > 8 else { return false }
        let out = CGSize(width: 256, height: 256)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        let r = UIGraphicsImageRenderer(size: out, format: fmt).image { _ in
            let k = 256 / side
            let w = img.size.width * k, h = img.size.height * k
            img.draw(in: CGRect(x: (256 - w) / 2, y: (256 - h) / 2, width: w, height: h))
        }
        guard let jpg = r.jpegData(compressionQuality: 0.8) else { return false }
        do { try jpg.write(to: url, options: .atomic) } catch { return false }
        cached = r
        return true
    }
    static func image() -> UIImage? {
        if let c = cached { return c }
        guard let d = try? Data(contentsOf: url), let i = UIImage(data: d) else { return nil }
        cached = i
        return i
    }
    /// Small copy (96 px) for friends in the same room / Game Center match.
    static func thumb() -> Data? {
        guard let i = image() else { return nil }
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        let r = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96), format: fmt).image { _ in i.draw(in: CGRect(x: 0, y: 0, width: 96, height: 96)) }
        return r.jpegData(compressionQuality: 0.6)
    }
    static func delete() {
        cached = nil
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - Store side

extension ProfileStore {
    /// Build 40: after every match: per-weapon mastery (shards at each level), per-mode stats, play time incl.
    /// countdown and pauses (wall clock), new achievements.
    func after40(_ r: MatchResult, weapon: String, wallSeconds: Double) {
        update { p in
            // b46 (audit H6): Galaxy Play runs ("galaxy") no longer count for the Camera Play weapon's mastery
            let w = Tiers.base(weapon)
            if weapon != "galaxy" && Catalog.weapons.contains(where: { $0.id == w }) {
                let before = Mastery40.level(p.x40.weaponKills[w] ?? 0)
                p.x40.weaponKills[w, default: 0] += max(0, r.kills)
                p.x40.weaponMatches[w, default: 0] += 1
                let after = Mastery40.level(p.x40.weaponKills[w] ?? 0)
                let paid = p.x40.masteryPaid[w] ?? before
                if after > paid {
                    for l in (paid + 1)...after { p.addBonusXP(Mastery40.reward(l)) }
                    p.x40.masteryPaid[w] = after
                }
                Mastery40.checkMythic(&p, w)
            }
            let m = r.mode.rawValue
            p.x40.modePlays[m, default: 0] += 1
            var list = p.x40.modeScores[m] ?? []
            list.append(max(0, r.score))
            if list.count > 12 { list = Array(list.suffix(12)) }
            p.x40.modeScores[m] = list
            // record() already counted the match clock; the rest of the time on the match screen counts too
            let extra = wallSeconds - r.seconds
            if extra.isFinite && extra > 0 && extra < 3_600 { p.x.seconds += extra }
            if !p.x.seconds.isFinite { p.x.seconds = 0 }
        }
    }

    func setPhoto(_ data: Data) -> Bool {
        guard PhotoStore40.save(data) else { return false }
        update { $0.x40.hasPhoto = true; $0.x40.usePhoto = true }
        return true
    }
    func removePhoto() {
        PhotoStore40.delete()
        update { $0.x40.hasPhoto = false; $0.x40.usePhoto = false }
    }
    func togglePin(_ id: String) {
        update { p in
            if let i = p.x40.pins.firstIndex(of: id) { p.x40.pins.remove(at: i) }
            else if p.x40.pins.count < 3 { p.x40.pins.append(id) }
            else { p.x40.pins = Array(p.x40.pins.dropFirst()) + [id] }
        }
    }
    func hidePhoto(of playerID: String, report: Bool) {
        update { p in
            if !p.x40.hiddenPhotos.contains(playerID) { p.x40.hiddenPhotos.append(playerID) }
            if report && !p.x40.reported.contains(playerID) { p.x40.reported.append(playerID) }
        }
    }

    /// Permanent account deletion (Settings > Account > Delete account; Apple 5.1.1(v)): the save on this phone, its
    /// backups, the iCloud copy, the photo, the purchase ledger and Game Center / Apple links are wiped. Sign in with
    /// Apple token revocation needs a server and is not done here (the player can remove the app in Settings > Apple ID).
    func deleteAccount() {
        let keep = profile.settings.lang
        PhotoStore40.delete()
        CloudSave.shared.wipe()
        for k in [Self.key, Self.backupKey, Self.backupKey + ".w", Self.key + ".unreadable"] { defaults.removeObject(forKey: k) }
        defaults.removeObject(forKey: CloudSave.stampKey)
        var fresh = Profile()
        fresh.settings.lang = keep
        allowDowngradeOnce = true
        profile = fresh
    }
}

extension CloudSave {
    /// Build 40 delete account: removes the iCloud copy too.
    func wipe() {
        #if !targetEnvironment(simulator)
        if FileManager.default.ubiquityIdentityToken != nil {
            let kv = NSUbiquitousKeyValueStore.default
            kv.removeObject(forKey: Self.key)
            kv.removeObject(forKey: Self.stampKey)
            kv.synchronize()
        }
        #endif
        UserDefaults.standard.removeObject(forKey: Self.stampKey)
    }
}

/// Build 40 report (Apple 1.2, no server of ours): the photo is hidden on this phone at once and a prepared e-mail to
/// the developer opens with the player's public ID, so the report can be acted on.
enum Report40 {
    static let email = "hello@irqus.com"
    static func open(_ p: NetPlayer) {
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = email
        c.queryItems = [URLQueryItem(name: "subject", value: "Babylon report: player \(p.id)"),
                        URLQueryItem(name: "body", value: "Player ID: \(p.id)\nName: \(p.name)\nReason: inappropriate photo or name\n")]
        if let u = c.url { UIApplication.shared.open(u) }
    }
}

/// Build 40: the crosshair theme and HUD theme worn for the current match (set when the match is configured).
enum CrossTheme40 {
    static var crosshair: Cosmetic?
    static var hud: Cosmetic?
}

// MARK: - ===== from Build41.swift =====

// MARK: - Build 41 (owner 2026-12-31 20:19-20:41 PST)

/// Everything build 41 adds to the save (one tolerant container; older saves decode with defaults).
struct Extras41: Codable, Equatable {
    /// Season pass: season XP earned from matches today (daily soft cap) and this week's missions.
    var seasonDay = ""
    var seasonDayXP = 0
    var weekKey = ""
    var weekly: [String: Int] = [:]
    var weeklyDone: [String] = []
    /// Galaxy Play controls: tilt aim (gyro), inverted tilt, tilt sensitivity.
    var tiltAim = true
    var tiltInvert = false
    var tiltSens: Double = 1

    init() {}
    enum CodingKeys: String, CodingKey { case seasonDay, seasonDayXP, weekKey, weekly, weeklyDone, tiltAim, tiltInvert, tiltSens }
    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        seasonDay = c.v(.seasonDay, ""); seasonDayXP = c.v(.seasonDayXP, 0)
        weekKey = c.v(.weekKey, ""); weekly = c.v(.weekly, [String: Int]()); weeklyDone = c.v(.weeklyDone, [String]())
        tiltAim = c.v(.tiltAim, true); tiltInvert = c.v(.tiltInvert, false); tiltSens = c.v(.tiltSens, 1.0)
        if !tiltSens.isFinite || tiltSens < 0.3 || tiltSens > 3 { tiltSens = 1 }
    }
}

// MARK: - Devices (universal app)

enum Device41 {
    /// Camera Play needs ARKit world tracking (A12 and later). The simulator counts as capable so the menus can be
    /// checked in snapshots; the match itself still shows its own no-AR screen there.
    static var worldTracking: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return ARWorldTrackingConfiguration.isSupported
        #endif
    }
    static var pad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
}

// MARK: - Season pass (item 12 + 13)

/// Build 41 (owner 20:37 PST: "harder and fair like other games"): a season is 8 weeks (Season 1 = 28 Dec 2026 ...
/// 22 Feb 2027, Monday 00:00 UTC). 50 levels x 1,000 XP. Matches give a modest amount with a daily soft cap; daily
/// and weekly missions are the main source. A regular player (45-60 min a day) finishes in about 6-8 weeks and even
/// non-stop play cannot finish it in under a week.
enum Season41 {
    /// StoreRotation week index of the first Season 1 week (Mon 2026-12-28).
    static let epochWeek = 2_973
    static let weeks = 8
    static let levels = 50
    static let xpPerLevel = 1_000
    static var totalXP: Int { levels * xpPerLevel }

    static func number(_ d: Date = TrustedClock.now()) -> Int {
        let w = StoreRotation.weekIndex(d) - epochWeek
        return (w >= 0 ? w / weeks : (w - weeks + 1) / weeks) + 1
    }
    static func key(_ d: Date = TrustedClock.now()) -> String { "P\(number(d))" }
    static func starts(_ d: Date = TrustedClock.now()) -> Date {
        Date(timeIntervalSince1970: Double((number(d) - 1) * weeks + epochWeek) * 604_800 + 345_600)
    }
    static func ends(_ d: Date = TrustedClock.now()) -> Date { starts(d).addingTimeInterval(Double(weeks) * 604_800) }

    // match XP: modest, with a daily soft cap (full, then half, then a tenth) and a hard cap
    // b43 economy (audit H1): up to 150 a match, daily cap 2,500 (30-60 min a day finishes the pass in ~6-7 weeks)
    static let perMatchMax = 150
    static let dayFull = 1_000
    static let dayHalf = 1_800
    static let dayHard = 2_500
    static func matchXP(_ got: Int) -> Int { got <= 0 ? 0 : min(perMatchMax, max(15, got / 2)) }
    /// XP actually added for `raw` when `today` was already earned from matches today.
    static func capped(_ raw: Int, today: Int) -> Int {
        var left = max(0, raw), have = max(0, today), out = 0
        while left > 0 && have < dayHard {
            let rate: Double = have < dayFull ? 1 : (have < dayHalf ? 0.5 : 0.1)
            let step = min(left, 10)
            let add = max(1, Int((Double(step) * rate).rounded()))
            out += add; have += add; left -= step
        }
        return min(out, max(0, dayHard - today))
    }

    static let dailyMissionXP = 100
    struct Weekly: Identifiable { let id: String; let en: String; let ar: String; let goal: Int
        var title: String { T(en, ar) } }
    static let weeklyXP = 300
    static let weeklies: [Weekly] = [
        Weekly(id: "w.matches", en: "Play 20 matches", ar: "العب ٢٠ جولة", goal: 20),
        Weekly(id: "w.kills", en: "Destroy 250 enemies", ar: "دمّر ٢٥٠ عدو", goal: 250),
        Weekly(id: "w.galaxy", en: "Finish 5 Galaxy Play runs", ar: "كمّل ٥ جولات بلعب المجرة", goal: 5),
        Weekly(id: "w.modes", en: "Play 4 different modes", ar: "العب ٤ أطوار مختلفة", goal: 4),
        Weekly(id: "w.wins", en: "Win 8 matches", ar: "افوز بـ٨ جولات", goal: 8),
    ]
    /// Most season XP one UTC day can ever give (matches hard cap + 3 daily missions), without weekly / one-time ones.
    static var maxDaily: Int { dayHard + 3 * dailyMissionXP }
    /// Weekly missions + the one-time season missions (Season39.missions) over a whole season.
    static var weeklyTotal: Int { weeklies.count * weeklyXP }

    static func weekKey(_ d: Date) -> String { "W\(StoreRotation.weekIndex(d))" }

    /// Adds season XP from a finished match (after the daily curve of match XP).
    static func addMatch(_ p: inout Profile, got: Int, now: Date = TrustedClock.now()) {
        Season39.roll(&p, now: now)
        if p.x.season == "P1" { p.x46.s1Level = max(p.x46.s1Level, Season39.level(p.x.seasonXP)) }
        let day = SpinWheel.dayKey(now)
        if p.x41.seasonDay != day { p.x41.seasonDay = day; p.x41.seasonDayXP = 0 }
        let add = capped(matchXP(got), today: p.x41.seasonDayXP)
        p.x41.seasonDayXP += add
        p.x.seasonXP += add
        p.x.seasonBest = max(p.x.seasonBest, p.x.seasonXP)
    }

    static func addMissionXP(_ p: inout Profile, _ n: Int) {
        guard n > 0 else { return }
        p.x.seasonXP += n
        p.x.seasonBest = max(p.x.seasonBest, p.x.seasonXP)
    }

    /// Counts a match toward this week's missions (each pays `weeklyXP` once a week).
    static func applyWeekly(_ r: MatchResult, to p: inout Profile, now: Date = TrustedClock.now()) {
        let k = weekKey(now)
        if p.x41.weekKey != k { p.x41.weekKey = k; p.x41.weekly = [:]; p.x41.weeklyDone = [] }
        guard r.sparks > 0 || r.ranked else { return }
        func bump(_ id: String, _ n: Int) {
            guard n > 0, let w = weeklies.first(where: { $0.id == id }), !p.x41.weeklyDone.contains(id) else { return }
            let v = min(w.goal, (p.x41.weekly[id] ?? 0) + n)
            p.x41.weekly[id] = v
            if v >= w.goal { p.x41.weeklyDone.append(id); addMissionXP(&p, weeklyXP) }
        }
        bump("w.matches", 1)
        bump("w.kills", r.kills)
        if r.mode.galaxy { bump("w.galaxy", 1) }
        if r.isWin { bump("w.wins", 1) }
        let modeTag = "m." + r.mode.rawValue
        if p.x41.weekly[modeTag] == nil {
            p.x41.weekly[modeTag] = 1
            bump("w.modes", 1)
        }
    }

    // MARK: premium pass (real money, one non-consumable per season; owner OK 20:37 PST for Season 1 only)

    static let productSeason1 = "com.irqus.lumotag.season1.premium"
    /// The pass product of a season (only Season 1 exists in App Store Connect).
    static func product(_ season: Int) -> String? { season == 1 ? productSeason1 : nil }
    static func season(ofProduct id: String) -> Int? { id == productSeason1 ? 1 : nil }
}

extension ProfileStore {
    /// A verified pass purchase (or restore): the premium track of that season unlocks while it runs.
    func unlockPass(season n: Int, now: Date = TrustedClock.now()) {
        update { p in
            Season39.roll(&p, now: now)
            guard Season41.product(n) != nil else { return }
            if n == 1 { p.x46.s1Owned = true }
            p.unrevokePass()
            let cur = Season41.number(now)
            if cur == n {
                guard !p.x.seasonPremium else { return }
                p.x.seasonPremium = true
                p.logPurchase("pass:" + p.x.season, 0)
            } else if n == 1 && cur > 1 {
                // build 46 (audit H4): Season 1 premium stays restorable in any later season
                p.restoreSeason1Items()
            }
        }
    }
}

// MARK: - Enemy types (item 10)

/// Build 41 (owner 20:31 PST: "all modes look the same, same bots"): enemy kinds beyond the scout drone. Each is a
/// small procedural low-poly model (FoeModels41) and behaves differently; every mode has its own mix.
enum Foe41: String, CaseIterable, Codable {
    case drone, dart, walker, turret, kamikaze, shield, missile
    var title: String {
        switch self {
        case .drone: return T("Scout drone", "درون استطلاع")
        case .dart: return T("Dart", "السهم")
        case .walker: return T("Walker", "الماشي")
        case .turret: return T("Turret", "البرج")
        case .kamikaze: return T("Kamikaze", "الانتحاري")
        case .shield: return T("Shield drone", "درون الدرع")
        case .missile: return T("Homing missile", "صاروخ موجّه")
        }
    }
    var line: String {
        switch self {
        case .drone: return T("Orbits and fires orbs.", "يدور ويرمي كرات.")
        case .dart: return T("Small and very fast.", "صغير وسريع كلش.")
        case .walker: return T("Armoured robot, fires missiles.", "روبوت مدرّع يرمي صواريخ.")
        case .turret: return T("Hovers in place, rapid shots.", "واقف بمكانه ويرمي بسرعة.")
        case .kamikaze: return T("Dives at you. Shoot it first!", "ينقض عليك. اضربه قبل!")
        case .shield: return T("Hit the glowing core to break the shield.", "اضرب النواة المضوية حتى تكسر الدرع.")
        case .missile: return T("Slow, homing. Shoot it down.", "بطيء وموجّه. طيّحه.")
        }
    }
    var symbol: String {
        switch self {
        case .drone: return "circle.hexagongrid.fill"
        case .dart: return "location.north.fill"
        case .walker: return "figure.walk"
        case .turret: return "scope"
        case .kamikaze: return "flame.fill"
        case .shield: return "shield.lefthalf.filled"
        case .missile: return "arrow.up.forward"
        }
    }
    var tint: UInt32 {
        switch self {
        case .drone: return 0x45E6D6
        case .dart: return 0xFFE14A
        case .walker: return 0xFF8F4A
        case .turret: return 0xB77CFF
        case .kamikaze: return 0xFF3B3B
        case .shield: return 0x6FB8FF
        case .missile: return 0xFF5A3C
        }
    }
    var color: Color { Color(hex: tint) }
    /// Health x the scout's.
    var hpFactor: Double {
        switch self {
        case .drone: return 1
        case .dart: return 0.6
        case .walker: return 2.6
        case .turret: return 1.6
        case .kamikaze: return 0.7
        case .shield: return 1.2
        case .missile: return 0.3
        }
    }
    /// Drawn size x the scout's.
    var scale: Float {
        switch self {
        case .dart: return 0.7
        case .walker: return 1.35
        case .turret: return 1.05
        case .kamikaze: return 0.8
        case .missile: return 0.6
        default: return 1
        }
    }
    /// Movement speed x the scout's.
    var speed: Float {
        switch self {
        case .dart: return 2.1
        case .walker: return 0.45
        case .turret: return 0
        case .kamikaze: return 1.0
        default: return 1
        }
    }
    /// Shield hits a shield drone soaks (only a hit on its core goes through).
    static let shieldHits = 3
}

enum Foes41 {
    /// The enemy mix of a mode (weights). The Weapon Ladder and Galaxy Play use their own rules on top.
    static func mix(_ m: GameMode, wave: Int = 1) -> [(Foe41, Double)] {
        switch m {
        case .waves:
            var list: [(Foe41, Double)] = [(Foe41.drone, 5), (Foe41.dart, 2)]
            if wave >= 3 { list.append((Foe41.shield, 1.5)) }
            if wave >= 5 { list.append((Foe41.walker, 1.2)); list.append((Foe41.kamikaze, 1)) }
            return list
        case .timeAttack: return [(.dart, 6), (.drone, 2), (.kamikaze, 1)]
        case .bossRush: return [(.turret, 2), (.shield, 2), (.drone, 1)]
        case .survival:
            let kam: Double = wave >= 2 ? 2 : 0.5
            let walk: Double = wave >= 3 ? 1.2 : 0
            return [(Foe41.drone, 3), (Foe41.dart, 2), (Foe41.kamikaze, kam), (Foe41.walker, walk), (Foe41.shield, 1)]
        case .ladder: return ladderFoes.map { ($0, 1.0) }
        case .vsBots: return [(.dart, 3), (.drone, 2), (.shield, 1)]
        case .zone: return [(.walker, 2), (.turret, 2), (.drone, 2)]
        case .core: return [(.dart, 3), (.drone, 2), (.kamikaze, 1)]
        case .sniperDuel: return [(.turret, 3), (.walker, 2), (.shield, 1)]
        case .oneShot: return [(.kamikaze, 3), (.dart, 3), (.drone, 1)]
        case .training: return [(.drone, 3), (.turret, 2), (.walker, 1), (.shield, 1)]
        case .ffa, .teams: return [(.drone, 3), (.dart, 2), (.shield, 1)]
        case .astro: return [(.drone, 2), (.dart, 2), (.kamikaze, 1)]
        case .nebula: return [(.dart, 3), (.drone, 2), (.shield, 1)]
        case .station: return [(.turret, 3), (.shield, 2), (.kamikaze, 1)]
        case .tunnel: return [(.kamikaze, 2), (.dart, 2), (.drone, 2), (.turret, 1)]
        case .trial: return [(.drone, 1), (.dart, 1)]
        case .route: return [(.drone, 2), (.dart, 2), (.turret, 1), (.shield, 1), (.kamikaze, 1)]
        }
    }
    /// Weapon Ladder: each rung brings its own enemy type.
    static let ladderFoes: [Foe41] = [.drone, .dart, .shield, .walker, .turret, .kamikaze, .dart, .walker]

    static func pick(_ m: GameMode, wave: Int, rung: Int = 0, u: Double) -> Foe41 {
        if m == .ladder { return ladderFoes[max(0, min(ladderFoes.count - 1, rung))] }
        let list = mix(m, wave: wave).filter { $0.1 > 0 }
        let total = list.reduce(0) { $0 + $1.1 }
        guard total > 0 else { return .drone }
        var x = max(0, min(0.999_999, u)) * total
        for (f, w) in list {
            if x < w { return f }
            x -= w
        }
        return list.last?.0 ?? .drone
    }
    /// The distinct enemies a player meets in a mode (intro card).
    static func roster(_ m: GameMode) -> [Foe41] {
        var seen: [Foe41] = []
        if m == .ladder {
            for f in ladderFoes where !seen.contains(f) { seen.append(f) }
            return seen
        }
        for (f, w) in mix(m, wave: 9) where w > 0 && !seen.contains(f) { seen.append(f) }
        if missileEvery(m) != nil && !seen.contains(.missile) { seen.append(.missile) }
        return seen
    }
    /// Seconds between homing missiles the mode launches at the player (nil = none; walkers and bosses fire their own).
    static func missileEvery(_ m: GameMode) -> Double? {
        switch m {
        case .survival: return 11
        case .bossRush, .station: return 9
        case .tunnel: return 14
        default: return nil
        }
    }
    /// The mode's twist, shown on its intro card.
    static func twist(_ m: GameMode) -> String {
        switch m {
        case .waves: return T("Each wave adds a new enemy type. Walkers and kamikazes from wave 5.", "كل موجة تضيف نوع عدو جديد. الماشين والانتحاريين من الموجة ٥.")
        case .timeAttack: return T("Swarms of fast darts. Chain kills before the clock runs out.", "أسراب سهام سريعة. تابع التدمير قبل لا يخلص الوقت.")
        case .bossRush: return T("Multi-phase machines: at half health each boss raises a shield and fires missiles.", "آلات بمراحل: بنص الصحة كل زعيم يرفع درع ويرمي صواريخ.")
        case .survival: return T("Mixed waves that escalate, plus homing missiles to shoot down.", "موجات مختلطة تتصاعد، وصواريخ موجّهة لازم تطيّحها.")
        case .vsBots: return T("Darts dodge when your crosshair is on them. Lead your shots.", "السهام تتفادى لما تصوّب عليها. اسبقها بالرمي.")
        case .ladder: return T("Every rung: a new weapon AND a new enemy type.", "كل درجة: سلاح جديد ونوع عدو جديد.")
        case .zone: return T("Walkers and turrets drain the zone fastest.", "الماشين والأبراج يسحبون المنطقة أسرع.")
        case .core: return T("Fast targets drop the cores. Kamikazes guard them.", "الأهداف السريعة تطيّح النوى. الانتحاريين يحرسوها.")
        case .sniperDuel: return T("Far turrets and armoured walkers. Make every shot count.", "أبراج بعيدة وماشين مدرّعين. خلي كل طلقة تحسب.")
        case .oneShot: return T("Kamikazes dive at you. One hit kills them, three hits end you.", "الانتحاريين ينقضون عليك. إصابة وحدة تطيّحهم، وثلاث تنهيك.")
        case .training: return T("Every enemy type, none shoot back. Learn their weak points.", "كل أنواع الأعداء وما يرمون. تعلّم نقاط ضعفهم.")
        case .ffa, .teams: return T("Same drones for everyone. Most points wins.", "نفس الدرونات للكل. أكثر نقاط يفوز.")
        case .astro: return T("Survive the waves. Dodge rocks, shoot drones.", "اصمد بالموجات. تفادى الصخور واضرب الدرونات.")
        case .nebula: return T("Stay on the raider's tail. Escorts try to cut you off.", "خليك ورا المغير. الحراس يحاولون يقطعون طريقك.")
        case .station: return T("Three phases: turrets, shields, then the core.", "ثلاث مراحل: أبراج، دروع، وبعدين النواة.")
        case .tunnel: return T("Faster every 20 seconds. Crystals and rocks block the way.", "أسرع كل ٢٠ ثانية. كريستال وصخور بالطريق.")
        case .trial: return T("Steer through the gold gates. Drones only slow you down.", "وجّه خلال البوابات الذهبية. الدرونات بس تأخرك.")
        case .route: return T("A fixed route for today. Learn it and beat your score.", "مسار ثابت لليوم. احفظه وكسّر نتيجتك.")
        }
    }
    /// Mood colour of a mode (intro card and match tint).
    static func mood(_ m: GameMode) -> UInt32 {
        switch m {
        case .bossRush, .station: return 0xFF4D3D
        case .timeAttack, .trial: return 0xFFB43C
        case .survival, .tunnel: return 0xFF6A2B
        case .vsBots: return 0xFF6F8A
        case .ladder: return 0xFFC94A
        case .zone: return 0xA98CFF
        case .core: return 0xFF5AA8
        case .sniperDuel: return 0x7FFFA0
        case .oneShot: return 0xFFE07A
        case .nebula: return 0xFF6FCF
        case .route: return 0x5BFF9A
        default: return 0x45E6D6
        }
    }
    /// Match music per mode (when "music in match" is on; build 39 rule kept: calm, quiet tracks in a match).
    static func music(_ m: GameMode) -> String {
        switch m {
        case .bossRush, .station, .survival, .tunnel: return "music_calm3"
        case .timeAttack, .vsBots, .core, .trial, .oneShot: return "music_calm2"
        case .astro, .nebula, .route: return "music_calm1"
        default: return "music_menu"
        }
    }
}

// MARK: - Player bodies (item 8 / 9)

/// Build 41 (owner 20:25 / 20:27 PST): a choosable 3D operator in a sci-fi laser suit, shown on Home holding the
/// equipped weapon, on the results podium, the mini profile, the share card and to friends. All procedural low-poly
/// (FoeModels41 / SuitFigure), our own designs.
struct SuitSpec: Equatable {
    enum Build: String { case neutral, male, female, robot, heavy, scout }
    enum Helmet: String { case visor, dome, crest, mono, horned, hood }
    let build: Build
    let helmet: Helmet
    /// Armour, glow accent, under-suit.
    let armor: UInt32
    let glow: UInt32
    let under: UInt32
}

enum Suits41 {
    struct Row { let en: String; let ar: String; let rarity: Rarity; let source: Cosmetic.Source; let spec: SuitSpec }
    static let rows: [Row] = [
        Row(en: "Recruit", ar: "مجنّد", rarity: .common, source: .level, spec: SuitSpec(build: .neutral, helmet: .visor, armor: 0x4A545C, glow: 0x45E6D6, under: 0x14181C)),
        Row(en: "Scout Vela", ar: "الكشّافة فيلا", rarity: .common, source: .level, spec: SuitSpec(build: .female, helmet: .visor, armor: 0x2F4A66, glow: 0x6FD3FF, under: 0x101820)),
        Row(en: "Unit-7", ar: "الوحدة ٧", rarity: .common, source: .level, spec: SuitSpec(build: .robot, helmet: .mono, armor: 0x8A949C, glow: 0xFFB43C, under: 0x2A2E33)),
        Row(en: "Ranger Kai", ar: "الحارس كاي", rarity: .rare, source: .store, spec: SuitSpec(build: .male, helmet: .crest, armor: 0x3A4A2A, glow: 0x8CFF9A, under: 0x141A10)),
        Row(en: "Nova", ar: "نوفا", rarity: .rare, source: .store, spec: SuitSpec(build: .female, helmet: .crest, armor: 0x5A2A6A, glow: 0xFF6FCF, under: 0x1A0E20)),
        Row(en: "Ember Warden", ar: "حارس الجمر", rarity: .epic, source: .store, spec: SuitSpec(build: .heavy, helmet: .visor, armor: 0x5A1512, glow: 0xFF6A1A, under: 0x141210)),
        Row(en: "Ghost Lynx", ar: "الوشق الشبح", rarity: .epic, source: .store, spec: SuitSpec(build: .female, helmet: .hood, armor: 0x1C1E24, glow: 0xA86BFF, under: 0x0C0C10)),
        Row(en: "Tigris Warden", ar: "حارس دجلة", rarity: .legendary, source: .store, spec: SuitSpec(build: .male, helmet: .horned, armor: 0x0A3A4A, glow: 0x45E6D6, under: 0x061A20)),
        Row(en: "Ishtar Sentinel", ar: "حارسة عشتار", rarity: .legendary, source: .store, spec: SuitSpec(build: .female, helmet: .crest, armor: 0x1B3A9A, glow: 0xFFD45A, under: 0x0A1430)),
        Row(en: "Nova Vanguard", ar: "طليعة نوفا", rarity: .rare, source: .level, spec: SuitSpec(build: .male, helmet: .visor, armor: 0x1A1D22, glow: 0x27E8FF, under: 0x0E1014)),
        Row(en: "Strider", ar: "العدّاء", rarity: .epic, source: .level, spec: SuitSpec(build: .scout, helmet: .visor, armor: 0xC8B894, glow: 0x3F9EFF, under: 0x1A2030)),
        Row(en: "Colossus", ar: "العملاق", rarity: .legendary, source: .level, spec: SuitSpec(build: .heavy, helmet: .mono, armor: 0x2A2E33, glow: 0xFF2E3B, under: 0x0E0F12)),
        Row(en: "Babylon Gold", ar: "ذهب بابل", rarity: .legendary, source: .league, spec: SuitSpec(build: .male, helmet: .horned, armor: 0xC9A040, glow: 0x4FB8FF, under: 0x101830)),
        Row(en: "Storm Seer", ar: "عرّافة العاصفة", rarity: .epic, source: .league, spec: SuitSpec(build: .female, helmet: .horned, armor: 0x0A3A4A, glow: 0x45E6D6, under: 0x041A20)),
        Row(en: "Rift Walker", ar: "ماشي الشق", rarity: .legendary, source: .league, spec: SuitSpec(build: .scout, helmet: .hood, armor: 0x2A0A3A, glow: 0xC04BFF, under: 0x10041A)),
        Row(en: "Ishtar Ascendant", ar: "عشتار الصاعدة", rarity: .mythic, source: .league, spec: SuitSpec(build: .female, helmet: .crest, armor: 0xE8D8B0, glow: 0xFF4F7A, under: 0x2A1020)),
        Row(en: "Zenith Core", ar: "نواة الذروة", rarity: .mythic, source: .crate, spec: SuitSpec(build: .robot, helmet: .mono, armor: 0x101418, glow: 0x5BFF6A, under: 0x060808)),
    ]
    static func symbol(_ s: SuitSpec) -> String {
        switch s.build {
        case .robot: return "gearshape.fill"
        case .heavy: return "shield.fill"
        case .female: return "figure.stand.dress"
        default: return "figure.stand"
        }
    }
    static let items: [Cosmetic] = rows.enumerated().map { i, r in
        Cosmetic(id: i == 0 ? "suit.default" : "suit.\(i)", cat: .suit, nameEN: r.en, nameAR: r.ar, rarity: i == 0 ? .common : r.rarity,
                 c1: r.spec.armor, c2: r.spec.glow, symbol: symbol(r.spec), source: r.source)
    }
    /// Free for everyone (the three starter bodies).
    static let free: Set<String> = ["suit.default", "suit.1", "suit.2"]
    /// Earned by reaching a player level.
    static let levelGate: [String: Int] = ["suit.9": 10, "suit.10": 25, "suit.11": 50]
    static func owned(_ id: String, level: Int) -> Bool {
        if free.contains(id) { return true }
        if let l = levelGate[id] { return level >= l }
        return false
    }
    /// Build 42: the suit id whose look this is (specs are unique per suit).
    static func id(for spec: SuitSpec) -> String? {
        guard let i = rows.firstIndex(where: { $0.spec == spec }) else { return nil }
        return i == 0 ? "suit.default" : "suit.\(i)"
    }
    static func spec(_ id: String?) -> SuitSpec {
        guard let id, id.hasPrefix("suit.") else { return rows[0].spec }
        if id == "suit.default" { return rows[0].spec }
        if let n = Int(id.dropFirst(5)), rows.indices.contains(n) { return rows[n].spec }
        return rows[0].spec
    }
    /// How a body is obtained (store / level / season / crates), one line.
    static func how(_ c: Cosmetic) -> String {
        if free.contains(c.id) { return T("Free", "مجاني") }
        if let l = levelGate[c.id] { return T("Reach level \(l)", "وصل المستوى \(l)") }
        switch c.source {
        case .league: return T("Season pass", "تذكرة الموسم")
        case .crate: return T("Crates", "صناديق")
        default: return c.price > 0 ? c.price.compact : T("Crates", "صناديق")
        }
    }
}

// MARK: - Save vault (Sparks-loss finding)

/// Build 41: the b39 -> b40 owner report (Sparks 70,728 / LV 3 -> 264 / LV 1) was a different save (new player ID)
/// that replaced the old one on build 39, before the build-40 backup existed. So nothing can be lost that way again,
/// the richest save of every player ID ever seen on this phone is kept here (up to 4) and can be brought back from
/// Settings > Account.
enum SaveVault41 {
    static let key = "babylon.v41.vault"
    struct Entry: Codable, Equatable {
        var playerID: String
        var weight: Int
        var level: Int
        var sparks: Int
        var matches: Int
        var saved: Double
        var data: Data
        /// Build 46: the copy's seal (nil in older vaults).
        var sig: String?
    }
    static func load(_ d: UserDefaults) -> [Entry] {
        guard let raw = d.data(forKey: key), let list = try? JSONDecoder().decode([Entry].self, from: raw) else { return [] }
        return list
    }
    /// Keeps `data` when it is the richest copy of its player ID. Returns the vault as saved.
    @discardableResult
    static func keep(_ p: Profile, data: Data, in d: UserDefaults, now: Date = Date()) -> [Entry] {
        let id = p.x.playerID
        guard !id.isEmpty, !p.looksFresh else { return load(d) }
        var list = load(d)
        let e = Entry(playerID: id, weight: p.progressWeight, level: p.level, sparks: p.sparks, matches: p.matches, saved: now.timeIntervalSince1970, data: data,
                      sig: SaveSeal.seal(data, d))
        if let i = list.firstIndex(where: { $0.playerID == id }) {
            guard e.weight >= list[i].weight else { return list }
            list[i] = e
        } else {
            list.append(e)
        }
        list.sort { $0.weight > $1.weight }
        if list.count > 4 { list = Array(list.prefix(4)) }
        if let raw = try? JSONEncoder().encode(list) { d.set(raw, forKey: key) }
        return list
    }
    /// Saves of other player IDs that hold more progress than the one in use (offered in Settings > Account).
    static func richerOthers(than p: Profile, in d: UserDefaults) -> [Entry] {
        load(d).filter { $0.playerID != p.x.playerID && $0.weight > p.progressWeight }
    }
}

extension ProfileStore {
    /// Earlier saves kept on this phone (any player ID), richest first.
    var vault: [SaveVault41.Entry] { SaveVault41.load(defaults) }

    /// Brings back an earlier save from the vault (the one in use is kept in the vault too).
    @discardableResult
    func restoreVault(_ playerID: String) -> Bool {
        guard let e = vault.first(where: { $0.playerID == playerID }), let p = try? JSONDecoder().decode(Profile.self, from: e.data) else { return false }
        if let cur = try? JSONEncoder().encode(profile) { SaveVault41.keep(profile, data: cur, in: defaults) }
        allowDowngradeOnce = true
        profile = p
        CloudSave.shared.flush()
        return true
    }

    /// Build 41 launch check: any copy on this phone richer than the save in use (the unreadable copy, the build-40
    /// backup) goes into the vault so it can be restored.
    func collectOldCopies() {
        for k in [Self.key + ".unreadable", Self.backupKey] {
            if let d = defaults.data(forKey: k), let p = try? JSONDecoder().decode(Profile.self, from: d) { SaveVault41.keep(p, data: d, in: defaults) }
        }
        if let d = try? JSONEncoder().encode(profile) { SaveVault41.keep(profile, data: d, in: defaults) }
    }
}

// MARK: - Not enough Sparks (item 14)

/// What the player is short of when a buy fails.
struct Shortfall41: Identifiable, Equatable {
    enum Currency { case sparks, shards }
    let currency: Currency
    let need: Int
    var id: String { (currency == .sparks ? "s" : "h") + "\(need)" }
    static func sparks(price: Int, have: Int) -> Shortfall41? { price > have ? Shortfall41(currency: .sparks, need: price - have) : nil }
    static func shards(price: Int, have: Int) -> Shortfall41? { price > have ? Shortfall41(currency: .shards, need: price - have) : nil }
}
