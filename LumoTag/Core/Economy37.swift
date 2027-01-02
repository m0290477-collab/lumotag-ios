import Foundation
import StoreKit

/// Build 37 spending: cosmetics, bundles, crates, premium spins, shards; titles and league bookkeeping.
extension ProfileStore {
    @discardableResult
    func buyCosmetic(_ id: String, price: Int) -> Bool {
        guard let c = Cosmetics.item(id), !profile.ownsCos(id), price > 0, profile.sparks >= price, c.cat != .title,
              profile.level >= c.unlockLevel else { return false }
        update { $0.addSparks(-price, "cosmetic"); $0.cos.append(id); $0.logPurchase(id, price) }
        return true
    }

    @discardableResult
    func buyWithShards(_ id: String) -> Bool {
        guard let c = Cosmetics.item(id), !profile.ownsCos(id), c.cat != .title, c.source != .league else { return false }
        let n = Crates.shardPrice(c)
        guard profile.shards >= n else { return false }
        update { $0.shards -= n; $0.cos.append(id); $0.logPurchase(id, n, shards: true) }
        return true
    }

    func wear(_ id: String) {
        guard let c = Cosmetics.item(id), profile.ownsCos(id) else { return }
        update { $0.worn[c.cat.rawValue] = id }
    }

    @discardableResult
    func buyBundle(_ b: Bundle37) -> Bool {
        guard profile.sparks >= b.price, !bundleOwned(b) else { return false }
        update { p in
            p.addSparks(-b.price, "bundle")
            if let w = b.weapon, !p.ownedWeapons.contains(w) { p.ownedWeapons.append(w) }
            for i in b.items where !p.cos.contains(i) { p.cos.append(i) }
            p.addSparks(b.sparksBonus, "bundle")
        }
        return true
    }

    func bundleOwned(_ b: Bundle37) -> Bool {
        (b.weapon.map { profile.owns(weapon: $0) } ?? true) && b.items.allSatisfy { profile.ownsCos($0) }
    }

    /// Opens 1 or 10 crates (10 cost 9). Nil when the player cannot pay or paid crates are not allowed.
    func openCrates(_ c: CrateDef, count: Int, allowed: Bool, random: () -> Double = { Double.random(in: 0..<1) }) -> [CrateResult]? {
        let cost = count >= 10 ? c.priceTen : c.price * count
        guard allowed, count > 0, profile.sparks >= cost else { return nil }
        var out: [CrateResult] = []
        update { p in
            p.addSparks(-cost, "crate")
            for _ in 0..<count { out.append(Crates.open(c, &p, u: random(), pick: random())) }
        }
        return out
    }

    func premiumSpin(count: Int, allowed: Bool, random: () -> Double = { Double.random(in: 0..<1) }) -> [(segment: Int, result: CrateResult?, sparks: Int, shards: Int)]? {
        let cost = count >= 5 ? PremiumSpin.priceFive : PremiumSpin.price * count
        guard allowed, count > 0, profile.sparks >= cost else { return nil }
        var out: [(segment: Int, result: CrateResult?, sparks: Int, shards: Int)] = []
        update { p in
            p.addSparks(-cost, "premium")
            for _ in 0..<count { out.append(PremiumSpin.spin(&p, u: random(), pick: random())) }
        }
        return out
    }

    /// After a match: league points, season rewards, earned titles. Returns LP gained.
    @discardableResult
    func afterMatch(_ r: MatchResult, weekend: Bool = false) -> Int {
        var lp = 0
        update { p in
            lp = League.apply(r, to: &p.league, weekend: weekend)
            // build 41: daily missions finished by this match and this week's missions fill the season pass
            let doneBefore = p.missions.filter { Missions.done(p, $0) }.count
            Missions.apply(r, to: &p)
            let doneAfter = p.missions.filter { Missions.done(p, $0) }.count
            if doneAfter > doneBefore { Season41.addMissionXP(&p, (doneAfter - doneBefore) * Season41.dailyMissionXP) }
            Season41.applyWeekly(r, to: &p)
            Self.paySeason(&p)
            for t in Cosmetics.earnedTitles(p) where !p.cos.contains(t) && !Cosmetics.isDefault(t) { p.cos.append(t) }
        }
        return lp
    }

    /// Pays the reward of a season that just ended (once).
    static func paySeason(_ p: inout Profile) {
        guard let t = p.league.lastSeasonTier, !p.league.season.isEmpty else { return }
        let key = "paid-" + p.league.season
        guard !p.league.claimed.contains(key) else { return }
        let (sparks, item) = League.seasonReward(t)
        p.addSparks(sparks, "season")
        if let i = item, !p.cos.contains(i) { p.cos.append(i) }
        p.league.claimed.append(key)
        p.league.lastSeasonTier = nil
    }

    func rollLeague() { update { League.roll(&$0.league, now: TrustedClock.now()); Self.paySeason(&$0) } }
}

/// Paid crates and premium spins are hidden where the law asks for it (Belgium, the Netherlands) and for players
/// under 18. Everything else in the store stays.
final class LootRules: ObservableObject {
    static let shared = LootRules()
    @Published private(set) var blockedCountry = false
    private var checked = false
    static let blocked: Set<String> = ["BEL", "NLD"]

    @MainActor
    func check() async {
        guard !checked, !GameCenter.disabled else { return }
        checked = true
        if let sf = await Storefront.current { blockedCountry = Self.blocked.contains(sf.countryCode) }
    }

    func allowed(_ p: Profile) -> Bool { !blockedCountry && p.adult }
}
