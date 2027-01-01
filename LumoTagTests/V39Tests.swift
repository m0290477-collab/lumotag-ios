import XCTest
@testable import LumoTag

/// Build 39: hard levels (curve simulation), drone distances, tiers, store refill, deals, season, friends messages.
final class V39Tests: XCTestCase {

    // (r) the owner's most important item: levels must be very hard
    func testXPCurveIsSteep() {
        XCTAssertEqual(Progression.level(0), 1)
        XCTAssertEqual(Progression.level(Progression.xpToReach(10)), 10)
        XCTAssertEqual(Progression.level(Progression.xpToReach(10) - 1), 9)
        XCTAssertEqual(Progression.level(Int.max / 4), Progression.maxLevel)
        for l in 1..<(Progression.maxLevel - 1) { XCTAssertGreaterThan(Progression.need(l + 1), Progression.need(l)) }
        // build 38 gave 905 XP in 9 matches (level ~2 of 1,000 XP steps). Simulate a typical player: 9 matches of ~3 min
        var p = Profile()
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        for _ in 0..<9 {
            let base = Progression.matchXP(kills: 14, wave: 4, seconds: 190, win: false, quit: false, accuracy: 55)
            p.gainXP(base, now: day)
        }
        XCTAssertLessThan(p.level, 5, "9 normal matches stay in the first levels")
        // a heavy player: 12 matches a day for 90 days
        var q = Profile()
        for d in 0..<90 {
            let now = day.addingTimeInterval(Double(d) * 86_400)
            for _ in 0..<12 { q.gainXP(Progression.matchXP(kills: 25, wave: 7, seconds: 300, win: true, quit: false, accuracy: 70), now: now) }
        }
        XCTAssertLessThan(q.level, 60, "three months of heavy play is still far from the top bands")
        XCTAssertGreaterThan(q.level, 15)
        // level 100 takes thousands of matches, level 500 is enormous
        XCTAssertGreaterThan(Progression.xpToReach(100) / 150, 4_000)
        XCTAssertGreaterThan(Progression.xpToReach(500), 30_000_000)
    }

    func testDiminishingAndSpam() {
        XCTAssertEqual(Progression.dailyFactor(0), 1)
        XCTAssertEqual(Progression.dailyFactor(10), 0.5)
        XCTAssertEqual(Progression.dailyFactor(40), 0.2)   // b44
        let short = Progression.matchXP(kills: 5, wave: 2, seconds: 20, win: false, quit: false, accuracy: 90)
        let normal = Progression.matchXP(kills: 5, wave: 2, seconds: 200, win: false, quit: false, accuracy: 90)
        XCTAssertLessThan(short, normal)   // b44: short runs still pay less, but never ~0
        XCTAssertEqual(Progression.matchXP(kills: 50, wave: 9, seconds: 400, win: true, quit: true, accuracy: 90), 0)
        XCTAssertLessThanOrEqual(Progression.matchXP(kills: 999, wave: 999, seconds: 9_999, win: true, quit: false, accuracy: 100), Progression.runXPCap)
        var p = Profile()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var got: [Int] = []
        for _ in 0..<20 { got.append(p.gainXP(100, now: now)) }
        XCTAssertEqual(got.first, 100)
        XCTAssertEqual(got.last, 25)
    }

    func testBandsAndDifficulty() {
        XCTAssertEqual(Progression.bands.count, 20)
        XCTAssertEqual(Progression.band(1).index, 0)
        XCTAssertEqual(Progression.band(26).index, 1)
        XCTAssertEqual(Progression.band(500).index, 19)
        XCTAssertEqual(Set(Progression.bands.map(\.c1)).count, 20, "every band has its own colour")
        let a = Progression.difficulty(1), b = Progression.difficulty(300)
        XCTAssertGreaterThan(b.health, a.health)
        XCTAssertLessThan(b.fireEvery, a.fireEvery)
        XCTAssertGreaterThan(b.damage, a.damage)
        XCTAssertLessThanOrEqual(Progression.maxLeagueTier(1), 2, "no Gold at level 1")
        var p = Profile()
        p.league.lp = 640
        XCTAssertLessThanOrEqual(p.leagueTier, 2)
        let m = MatchLogic(mode: .waves, weapon: Catalog.weapon("vex"), level: 200)
        XCTAssertGreaterThan(m.health(of: .scout), 100)
    }

    // (a) drones far away
    func testDroneDistances() {
        XCTAssertGreaterThanOrEqual(Arena.spawnFar.lowerBound, 6)
        XCTAssertLessThanOrEqual(Arena.spawnFar.upperBound, 12)
        for i in 0...20 {
            let u = Float(i) / 20
            XCTAssertGreaterThanOrEqual(Arena.nextDistance(current: 4.2, boss: false, u: u), 4)
            XCTAssertLessThanOrEqual(Arena.nextDistance(current: 11.5, boss: false, u: u), 12)
        }
        XCTAssertGreaterThanOrEqual(Catalog.weapon("vex").maxDistance, 12)
        // (f) zoom limited so the camera stays sharp
        XCTAssertLessThanOrEqual(Arena.zoom(for: Catalog.weapon("warden")), 1.2)
        XCTAssertLessThanOrEqual(Arena.zoom(for: Catalog.weapon("lance")), 2.5)
    }

    // (j) tiers: clearly stronger per tier, own colour, prices by tier
    func testTiers() {
        let base = Catalog.weapon("storm")
        var prev = base
        for t in 1..<Tiers.count {
            let w = Catalog.weapon(Tiers.variantID("storm", t))
            XCTAssertEqual(w.model, "storm")
            XCTAssertEqual(w.tier, t)
            XCTAssertGreaterThan(Double(w.damage), Double(prev.damage) * 1.1)
            XCTAssertLessThan(w.interval, prev.interval)
            XCTAssertGreaterThanOrEqual(w.range, prev.range)
            if t < 4 { XCTAssertGreaterThan(w.price, prev.price) }
            prev = w
        }
        XCTAssertEqual(Catalog.weapon("storm@4").price, 0, "Mythic: crates / season only")
        XCTAssertEqual(Set(Rarity.allCases.map { $0.title }).count, 5)
        XCTAssertEqual(Tiers.all.count, Catalog.weapons.count * Tiers.count)
        let s = ProfileStore(defaults: UserDefaults(suiteName: "v39.\(UUID().uuidString)")!)
        s.update { $0.sparks = 1_000_000; $0.xp = Progression.xpToReach(20) }
        XCTAssertTrue(s.buyWeapon("storm@2"))
        XCTAssertTrue(s.profile.owns(weapon: "storm@2"))
        XCTAssertFalse(s.buyWeapon("storm@3"), "Legendary needs level 30")
        XCTAssertFalse(s.buyWeapon("storm@4"), "Mythic is not sold")
        XCTAssertTrue(Tiers.armory(s.profile).contains { $0.id == "storm@2" })
        XCTAssertEqual(s.profile.x.purchases.first?.item, "weapon:storm@2")
    }

    // (i) bought items leave the store and another takes the slot
    func testStoreRefill() {
        let d = Date(timeIntervalSince1970: 1_800_000_000)
        let cat = Cosmetic.Cat.beam
        let before = StoreRotation.daily(cat, d)
        guard let first = before.first else { return XCTFail("no daily items") }
        let after = StoreRotation.daily(cat, d, skip: [first.id])
        XCTAssertFalse(after.contains(first))
        XCTAssertEqual(after.count, min(6, Cosmetics.list(cat).filter { $0.sellable && $0.rarity < .legendary }.count - 1))
    }

    // (n) deals on the phone, one-time specials never return
    func testDeals() {
        var p = Profile()
        p.x.playerID = "123456789"
        p.xp = Progression.xpToReach(40)
        let d = Date(timeIntervalSince1970: 1_800_000_000)
        let deals = Deals39.today(p, now: d)
        XCTAssertFalse(deals.isEmpty)
        for x in deals {
            XCTAssertTrue((15...45).contains(x.off))
            XCTAssertFalse(p.ownsCos(x.id))
            XCTAssertLessThan(Deals39.price(x), x.item!.price)
        }
        XCTAssertEqual(Deals39.today(p, now: d), deals, "same player, same day, same deals")
        // a special seen once is gone for good after it ends
        for k in 0..<30 {
            let day = Date(timeIntervalSince1970: Double(StoreRotation.dayIndex(d) + k) * 86_400 + 9 * 3_600)
            if let s = Deals39.special(p, now: day) {
                Deals39.markSeen(&p, now: day)
                Deals39.markSeen(&p, now: day.addingTimeInterval(86_400 * 2 + 3_600 * 17))
                XCTAssertTrue(p.x.specialsGone.contains(s.id))
                XCTAssertNotEqual(Deals39.special(p, now: day.addingTimeInterval(86_400 * 5))?.id, s.id)
                return
            }
        }
    }

    // (o) season pass
    func testSeason() {
        var p = Profile()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        Season39.roll(&p, now: now)
        Season39.addProgress(&p, xp: Season39.xpPerLevel * 3, now: now)
        XCTAssertEqual(Season39.level(p.x.seasonXP), 3)
        XCTAssertTrue(Season39.claim(&p, level: 1, premium: false))
        XCTAssertFalse(Season39.claim(&p, level: 1, premium: false), "once")
        XCTAssertFalse(Season39.claim(&p, level: 5, premium: false), "not reached")
        XCTAssertFalse(Season39.claim(&p, level: 1, premium: true), "premium not bought")
        p.x.seasonPremium = true
        XCTAssertTrue(Season39.claim(&p, level: 1, premium: true))
        XCTAssertEqual(Season39.ranking(p, now: now).count, 5)
        Season39.roll(&p, now: now.addingTimeInterval(86_400 * 60))
        XCTAssertEqual(p.x.seasonXP, 0)
        XCTAssertFalse(p.x.seasonPremium)
    }

    // (d) modes
    func testModes() {
        // build 41: 13 Camera Play modes + 6 Galaxy Play modes
        XCTAssertEqual(GameMode.allCases.count, 19)
        for m in GameMode.allCases { XCTAssertNotNil(Art.ui(m.poster), "poster \(m)") }
        let t = MatchLogic(mode: .training, weapon: Catalog.weapon("vex"))
        t.damage(500); XCTAssertFalse(t.over, "training: no damage")
        XCTAssertFalse(t.dronesShoot)
        let one = MatchLogic(mode: .oneShot, weapon: Catalog.weapon("vex"))
        XCTAssertEqual(one.health(of: .scout), 1)
        XCTAssertEqual(MatchLogic(mode: .sniperDuel, weapon: Catalog.weapon("vex")).weapon.id, "lance")
        let lad = MatchLogic(mode: .ladder, weapon: Catalog.weapon("cannon"))
        XCTAssertEqual(lad.weapon.id, "vex")
        for _ in 0..<MatchLogic.rungGoal { _ = lad.nextSpawn(); lad.hit(.scout, killed: true) }
        XCTAssertEqual(lad.weapon.id, MatchLogic.ladder[1])
        XCTAssertTrue(lad.ladderChanged)
        let core = MatchLogic(mode: .core, weapon: Catalog.weapon("vex"))
        for _ in 0..<MatchLogic.coreGoal { _ = core.nextSpawn(); core.hit(.scout, killed: true) }
        XCTAssertTrue(core.over && core.victory)
        let z = MatchLogic(mode: .zone, weapon: Catalog.weapon("vex"))
        _ = z.nextSpawn(); _ = z.nextSpawn()
        for _ in 0..<100 { z.tick(1) }
        XCTAssertTrue(z.over)
        let bots = MatchLogic(mode: .vsBots, weapon: Catalog.weapon("vex"))
        bots.tick(60)
        XCTAssertTrue(bots.bots.contains { $0.score > 0 })
        XCTAssertFalse(bots.objective.isEmpty)
    }

    // (p) friends messages stay tiny
    func testNetMessagesAreSmall() throws {
        let me = NetPlayer(id: "123456789", name: "Molierdawood", level: 57, league: 4, flag: "flag.IQ", card: "card.18", avatar: "avatar.4", weapon: "lance@3")
        let d = try JSONEncoder().encode(NetMsg(t: "state", p: me))
        XCTAssertLessThan(d.count, 400)
        let k = try JSONEncoder().encode(NetMsg(t: "kill", points: 100, by: me.id))
        XCTAssertLessThan(k.count, 80)
        let back = try JSONDecoder().decode(NetMsg.self, from: d)
        XCTAssertEqual(back.p?.name, "Molierdawood")
    }

    // (s) old saves load, new fields default, and history keeps duration + win
    func testSaveCompat() throws {
        let old = #"{"name":"A","sparks":500,"xp":9050,"matches":9,"history":[{"mode":"waves","score":100,"kills":1,"accuracy":18,"wave":2,"victory":false,"date":1}],"league":{"lp":640}}"#
        let p = try JSONDecoder().decode(Profile.self, from: Data(old.utf8))
        XCTAssertLessThanOrEqual(p.level, 3, "old easy XP is re-counted on the new curve")
        XCTAssertLessThanOrEqual(p.league.lp, 150)
        XCTAssertEqual(p.x.playerID.count, 9)
        XCTAssertNil(p.history.first?.seconds)
        let again = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(again, p)
        let s = ProfileStore(defaults: UserDefaults(suiteName: "v39b.\(UUID().uuidString)")!)
        s.record(MatchResult(mode: .waves, score: 900, shots: 20, hits: 15, kills: 9, wave: 6, seconds: 200, victory: false, sparks: 36, xp: 80, ranked: true))
        XCTAssertEqual(s.profile.history.first?.won, true)
        XCTAssertEqual(s.profile.history.first?.seconds, 200)
        XCTAssertEqual(s.profile.wins, 1)
        XCTAssertGreaterThan(s.profile.x.seasonXP, 0)
    }
}
