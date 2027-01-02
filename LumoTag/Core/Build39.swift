import Foundation
import SwiftUI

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
