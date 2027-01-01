import SwiftUI
import XCTest
@testable import LumoTag

/// Build 41 (owner 2026-12-31 20:19-20:41 PST): season pass pacing, Galaxy Play rules, enemy mixes, bodies, the new
/// arsenal, the save vault and the not-enough-Sparks sheet.
@MainActor
final class V41Tests: XCTestCase {

    // MARK: season pass (item 12)

    /// The owner's rule: even non-stop play cannot finish the 50-level pass in under a week.
    func testPassCannotFinishInUnderAWeek() {
        let oneTime = Season39.missions.reduce(0) { $0 + $1.xp }
        // 6 full days at the daily maximum + every weekly mission + every one-time season mission
        let most = 6 * Season41.maxDaily + Season41.weeklyTotal + oneTime
        XCTAssertLessThan(most, Season41.totalXP, "max realistic season XP in 6 days must not finish the pass")
        // even 7 days at the maximum stay well short
        XCTAssertLessThan(7 * Season41.maxDaily + Season41.weeklyTotal + oneTime, Season41.totalXP)

        // a whole day of non-stop matches hits the daily hard cap and no more
        var p = Profile()
        let day = Date(timeIntervalSince1970: 1_798_761_600 + 3_600)   // 2027-01-01 01:00 UTC (Season 1)
        for i in 0..<300 { Season41.addMatch(&p, got: 220, now: day.addingTimeInterval(Double(i) * 60)) }
        XCTAssertLessThanOrEqual(p.x41.seasonDayXP, Season41.dayHard)
        XCTAssertEqual(p.x.seasonXP, p.x41.seasonDayXP)
        XCTAssertLessThan(Season39.level(p.x.seasonXP), 2, "one day of grinding is about one pass level")
        // next day the cap starts again
        Season41.addMatch(&p, got: 220, now: day.addingTimeInterval(86_400))
        XCTAssertEqual(p.x41.seasonDayXP, Season41.matchXP(220))
    }

    /// A regular player (about 12 matches, 3 daily missions and the weekly missions) finishes in about 6-8 weeks.
    func testRegularPlayerFinishesInSixToEightWeeks() {
        var xp = 0
        var days = 0
        while xp < Season41.totalXP && days < 200 {
            var today = 0
            for _ in 0..<12 {
                let add = Season41.capped(Season41.matchXP(120), today: today)
                today += add
            }
            xp += today + 3 * Season41.dailyMissionXP
            if days % 7 == 6 { xp += Season41.weeklyTotal }
            days += 1
        }
        XCTAssertGreaterThanOrEqual(days, 42, "not faster than 6 weeks")
        XCTAssertLessThanOrEqual(days, 56, "a regular player can finish within the 8-week season")
    }

    func testSoftCapCurve() {
        XCTAssertEqual(Season41.capped(100, today: 0), 100)
        XCTAssertEqual(Season41.capped(100, today: Season41.dayFull), 50)
        XCTAssertEqual(Season41.capped(100, today: Season41.dayHalf), 10)
        XCTAssertEqual(Season41.capped(100, today: Season41.dayHard), 0)
        XCTAssertEqual(Season41.matchXP(0), 0)
        XCTAssertLessThanOrEqual(Season41.matchXP(10_000), Season41.perMatchMax)
    }

    func testSeasonCalendarAndPass() {
        let s1 = Date(timeIntervalSince1970: 1_798_761_600)          // 2027-01-01 UTC
        XCTAssertEqual(Season41.number(s1), 1)
        XCTAssertEqual(Season41.key(s1), "P1")
        XCTAssertEqual(Season41.starts(s1).timeIntervalSince1970, 1_798_416_000, accuracy: 1)   // Mon 2026-12-28
        XCTAssertEqual(Season41.ends(s1).timeIntervalSince(Season41.starts(s1)), 8 * 604_800, accuracy: 1)
        XCTAssertEqual(Season41.number(Season41.ends(s1).addingTimeInterval(10)), 2)
        XCTAssertEqual(Season41.product(1), "com.irqus.lumotag.season1.premium")
        XCTAssertNil(Season41.product(2), "only Season 1's pass exists")
        XCTAssertEqual(Season41.season(ofProduct: Season41.productSeason1), 1)
        // an old 4-week season save keeps its pass progress in Season 1
        var p = Profile()
        p.x.season = "S743"
        p.x.seasonXP = 4_200
        p.x.seasonPremium = true
        Season39.roll(&p, now: s1)
        XCTAssertEqual(p.x.season, "P1")
        XCTAssertEqual(p.x.seasonXP, 4_200)
        XCTAssertTrue(p.x.seasonPremium)
        // the pass unlocks for the running season only
        let st = ProfileStore(defaults: UserDefaults(suiteName: "v41.\(UUID().uuidString)")!)
        st.unlockPass(season: 2, now: s1)
        XCTAssertFalse(st.profile.x.seasonPremium)
        st.unlockPass(season: 1, now: s1)
        XCTAssertTrue(st.profile.x.seasonPremium)
        // real item rewards on both tracks
        XCTAssertGreaterThanOrEqual(Season39.freeItems.count, 12)
        XCTAssertGreaterThanOrEqual(Season39.premiumItems.count, 18)
        for id in Season39.freeItems.values.map({ $0 }) + Season39.premiumItems.values.map({ $0 }) {
            if id.hasPrefix("weapon:") || id.hasPrefix("skin:") { continue }
            XCTAssertNotNil(Cosmetics.item(id), id)
        }
    }

    func testWeeklyMissions() {
        var p = Profile()
        let now = Date(timeIntervalSince1970: 1_798_761_600 + 7_200)
        let r = MatchResult(mode: .astro, score: 4_000, shots: 100, hits: 60, kills: 30, wave: 3, seconds: 120, victory: true, sparks: 200, xp: 90, ranked: true)
        let before = p.x.seasonXP
        for _ in 0..<5 { Season41.applyWeekly(r, to: &p, now: now) }
        XCTAssertTrue(p.x41.weeklyDone.contains("w.galaxy"), "5 Galaxy runs")
        XCTAssertGreaterThanOrEqual(p.x.seasonXP - before, Season41.weeklyXP)
        Season41.applyWeekly(r, to: &p, now: now)
        XCTAssertEqual(p.x41.weeklyDone.filter { $0 == "w.galaxy" }.count, 1, "paid once a week")
        XCTAssertEqual(p.x41.weekly["w.galaxy"], 5)
    }

    // MARK: Galaxy Play (item 7)

    func testGalaxyModes() {
        XCTAssertEqual(GameMode.galaxyModes.count, 4, "build 42: Survival, Mission, Boss Battle, Endless Galaxy")
        XCTAssertTrue(GameMode.galaxyModes.allSatisfy { $0.galaxy && !GameMode.playable.contains($0) })
        XCTAssertEqual(GameMode.modes(.galaxy), GameMode.galaxyModes)
        for m in GameMode.galaxyModes { XCTAssertNotNil(Art.ui(m.poster), m.rawValue) }
        XCTAssertNotNil(Art.ui("mode41_g_camera"))
        XCTAssertNotNil(Art.ui("mode41_g_galaxy"))
        XCTAssertNotNil(Art.ui("bg_results41"))
        XCTAssertEqual(GameMode.Group.cameraGroups.count, 3)
    }

    func testStationPhases() {
        let g = GalaxyLogic41(mode: .station)
        XCTAssertTrue(g.hasBoss)
        XCTAssertEqual(g.phase, 1)
        XCTAssertTrue(g.hitBoss(GalaxyLogic41.stationPhases[0]))
        XCTAssertEqual(g.phase, 2)
        XCTAssertFalse(g.over)
        g.hitBoss(GalaxyLogic41.stationPhases[1])
        g.hitBoss(GalaxyLogic41.stationPhases[2])
        XCTAssertTrue(g.over)
        XCTAssertTrue(g.victory)
        let r = g.result()
        XCTAssertTrue(r.victory)
        XCTAssertEqual(r.wave, 3)
        XCTAssertGreaterThan(r.sparks, 0)
    }

    func testTrialTunnelAndRoute() {
        let t = GalaxyLogic41(mode: .trial)
        for i in 0..<GalaxyLogic41.gateCount { t.tick(1); t.gate(passed: i % 5 != 0) }
        XCTAssertTrue(t.over)
        XCTAssertTrue(t.victory, "4 missed gates is a clear")
        XCTAssertGreaterThan(t.result().score, 0)
        let tun = GalaxyLogic41(mode: .tunnel)
        let s0 = tun.speed
        tun.tick(45)
        XCTAssertGreaterThan(tun.speed, s0, "the tunnel speeds up")
        tun.damage(100)
        XCTAssertTrue(tun.over)
        XCTAssertFalse(tun.victory)
        let q = GalaxyLogic41(mode: .astro)
        q.leave()
        XCTAssertEqual(q.result().sparks, 0, "leaving pays nothing")
        let d = Date(timeIntervalSince1970: 1_798_761_600)
        XCTAssertEqual(GalaxyLogic41.routeSeed(d), GalaxyLogic41.routeSeed(d.addingTimeInterval(3_600)))
        XCTAssertNotEqual(GalaxyLogic41.routeSeed(d), GalaxyLogic41.routeSeed(d.addingTimeInterval(86_400)))
    }

    // MARK: enemies (item 10)

    func testEveryModeHasItsOwnEnemies() {
        var mixes = Set<String>()
        for m in GameMode.allCases {
            let roster = Foes41.roster(m)
            XCTAssertFalse(roster.isEmpty, m.rawValue)
            XCTAssertFalse(Foes41.twist(m).isEmpty)
            mixes.insert(Foes41.mix(m, wave: 6).map { "\($0.0.rawValue)\($0.1)" }.joined(separator: ","))
            for u in stride(from: 0.0, to: 1.0, by: 0.07) {
                let f = Foes41.pick(m, wave: 6, rung: 2, u: u)
                XCTAssertTrue(roster.contains(f) || m == .ladder, "\(m) \(f)")
            }
        }
        XCTAssertGreaterThanOrEqual(mixes.count, 14, "modes differ")
        XCTAssertGreaterThanOrEqual(Set(GameMode.allCases.flatMap { Foes41.roster($0) }).count, 7, "all enemy kinds are used")
        XCTAssertNotNil(Foes41.missileEvery(.survival))
        XCTAssertNil(Foes41.missileEvery(.training))
        XCTAssertEqual(Foes41.pick(.ladder, wave: 1, rung: 3, u: 0.5), Foes41.ladderFoes[3])
        // waves add kinds as they go
        XCTAssertLessThan(Foes41.mix(.waves, wave: 1).count, Foes41.mix(.waves, wave: 6).count)
    }

    func testMatchLogicLostEnemyEndsWave() {
        let m = MatchLogic(mode: .waves, weapon: Catalog.weapon("vex"))
        var spawned: [MatchLogic.Enemy] = []
        while let e = m.nextSpawn() { spawned.append(e) }
        XCTAssertFalse(spawned.isEmpty)
        let w = m.wave
        for e in spawned { m.lost(e) }
        m.tick(5)
        XCTAssertTrue(m.wave > w || m.over || m.nextSpawn() != nil, "the wave moves on when its enemies are gone")
    }

    // MARK: bodies (items 8 / 9)

    func testBodies() {
        let suits = Cosmetics.list(.suit)
        XCTAssertEqual(suits.count, Suits41.rows.count)
        XCTAssertGreaterThanOrEqual(suits.count, 12)
        XCTAssertEqual(Set(Suits41.rows.map { "\($0.spec.build)" }).count, 6, "male / female / robot / neutral / heavy / scout")
        var p = Profile()
        XCTAssertTrue(p.ownsCos("suit.default"))
        XCTAssertTrue(p.ownsCos("suit.1"))
        XCTAssertFalse(p.ownsCos("suit.5"))
        XCTAssertFalse(p.ownsCos("suit.9"))
        p.xp = Progression.xpToReach(10)
        XCTAssertTrue(p.ownsCos("suit.9"), "level 10 body")
        XCTAssertEqual(Suits41.spec("suit.3"), Suits41.rows[3].spec)
        XCTAssertEqual(Suits41.spec(nil), Suits41.rows[0].spec)
        XCTAssertEqual(Suits41.spec("bogus"), Suits41.rows[0].spec)
        XCTAssertTrue(Suits41.items.filter { $0.rarity == .mythic }.allSatisfy { !$0.sellable })
        // friends see the body (older builds' messages still decode without it)
        let me = NetPlayer.me({ var q = Profile(); q.worn["suit"] = "suit.4"; return q }())
        XCTAssertEqual(me.suit, "suit.4")
        let old = #"{"id":"1","name":"A","level":2,"league":0,"weapon":"vex","kills":0,"score":0,"lifetimeKills":0,"hours":0,"team":0,"host":false,"done":false}"#
        XCTAssertNil(try JSONDecoder().decode(NetPlayer.self, from: Data(old.utf8)).suit)
    }

    // MARK: arsenal (items 15 / 15b)

    func testArsenalCoversEveryFireClass() {
        let classes = Set(Catalog.weapons.map { FireClass41.of($0) })
        XCTAssertEqual(classes, Set(FireClass41.allCases), "semi, burst, auto, spray, scatter, charge, stream, sniper, launcher, homing")
        XCTAssertEqual(Arsenal41.weapons.count, 6)
        for w in Arsenal41.weapons {
            XCTAssertNotNil(Bundle.main.url(forResource: w.sound, withExtension: "m4a"), w.sound)
            XCTAssertTrue(Catalog.models.contains(w.model))
            XCTAssertNotNil(Art.ui(Art.thumb(w.id, "factory")), w.id)
            XCTAssertNotEqual(Art.thumb(w.id, "factory"), Art.thumb(Arsenal41.modelBase(w.id), "factory"), "own finish")
            XCTAssertLessThanOrEqual(w.reload, MatchLogic.reloadTime)
            XCTAssertFalse(WeaponParts.list(w).isEmpty)
            // every tier exists and is stronger
            let myth = Catalog.weapon(Tiers.variantID(w.id, 4))
            XCTAssertGreaterThan(myth.damage, w.damage)
            XCTAssertEqual(FireClass41.of(myth), FireClass41.of(w))
        }
        XCTAssertEqual(Set(Arsenal41.weapons.map(\.sound)).count, 6, "own sounds")
        XCTAssertFalse(FireClass41.semi.holdRepeats)
        XCTAssertFalse(FireClass41.sniper.holdRepeats)
        XCTAssertTrue(FireClass41.spray.holdRepeats)
        XCTAssertTrue(FireClass41.auto.holdRepeats)
        XCTAssertEqual(Catalog.weapon("orb").splash, Arsenal41.orbSplash)
        XCTAssertEqual(Catalog.weapon("homing").chains, 0)
    }

    func testArsenalBalance() {
        for w in Catalog.weapons {
            let d = Arsenal41.dps(w)
            XCTAssertTrue((80...330).contains(d), "\(w.id) dps \(d)")
        }
        let mini = Catalog.weapon("minigun")
        XCTAssertEqual(Arsenal41.sprayInterval(mini, spin: 1), mini.interval, accuracy: 0.0001)
        XCTAssertGreaterThan(Arsenal41.sprayInterval(mini, spin: 0), mini.interval * 2)
        XCTAssertGreaterThanOrEqual(1 / mini.interval, 10, "10-15 shots a second")
        XCTAssertLessThanOrEqual(1 / mini.interval, 15)
        XCTAssertTrue(mini.overheats)
        XCTAssertLessThan(Arsenal41.chargeK(0.1), Arsenal41.chargeK(0.6))
        XCTAssertEqual(Arsenal41.chargeK(5), Arsenal41.chargeMax, accuracy: 0.0001)
        XCTAssertGreaterThan(Arsenal41.galaxyDamage(Catalog.weapon("scatter")), Catalog.weapon("scatter").damage)
    }

    // MARK: save vault (Sparks-loss finding)

    func testVaultKeepsRichestSavePerPlayer() throws {
        let d = UserDefaults(suiteName: "v41.vault.\(UUID().uuidString)")!
        func profile(_ id: String, matches: Int) -> Profile {
            var p = Profile(); p.x.playerID = id; p.matches = matches; p.sparks = matches * 100; p.ownedWeapons = ["vex", "storm"]
            return p
        }
        let rich = profile("111", matches: 80)
        SaveVault41.keep(rich, data: try JSONEncoder().encode(rich), in: d)
        let poor = profile("111", matches: 3)
        SaveVault41.keep(poor, data: try JSONEncoder().encode(poor), in: d)
        XCTAssertEqual(SaveVault41.load(d).first?.matches, 80, "a poorer copy never replaces the richest")
        for (i, id) in ["222", "333", "444", "555"].enumerated() {
            let p = profile(id, matches: 10 + i)
            SaveVault41.keep(p, data: try JSONEncoder().encode(p), in: d)
        }
        XCTAssertEqual(SaveVault41.load(d).count, 4, "at most 4 kept")
        XCTAssertEqual(SaveVault41.load(d).first?.playerID, "111")
        let fresh = Profile()
        SaveVault41.keep(fresh, data: try JSONEncoder().encode(fresh), in: d)
        XCTAssertEqual(SaveVault41.load(d).count, 4, "fresh saves are not kept")
        XCTAssertFalse(SaveVault41.richerOthers(than: profile("999", matches: 1), in: d).isEmpty)

        // restore brings the earlier save back and keeps the current one
        let st = ProfileStore(defaults: d)
        st.update { $0.x.playerID = "777"; $0.matches = 2; $0.ownedWeapons = ["vex", "smg"] }
        XCTAssertTrue(st.restoreVault("111"))
        XCTAssertEqual(st.profile.x.playerID, "111")
        XCTAssertEqual(st.profile.matches, 80)
        XCTAssertFalse(st.restoreVault("nope"))
    }

    // MARK: not enough Sparks (item 14)

    func testShortfall() {
        XCTAssertEqual(Shortfall41.sparks(price: 3_000, have: 650)?.need, 2_350)
        XCTAssertNil(Shortfall41.sparks(price: 300, have: 650))
        XCTAssertEqual(Shortfall41.shards(price: 90, have: 10)?.currency, .shards)
        let app = AppModel()
        app.needSparks(900, have: 100)
        XCTAssertEqual(app.shortfall?.need, 800)
        // fair prices against ~64 Sparks a match
        XCTAssertLessThanOrEqual(Rarity.common.price / 64, 6)
        XCTAssertLessThanOrEqual(Rarity.legendary.price / 64, 120)
        XCTAssertTrue(Catalog.weapons.allSatisfy { $0.price <= 64 * 400 })
    }
}
