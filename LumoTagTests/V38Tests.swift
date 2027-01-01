import SwiftUI
import simd
import XCTest
@testable import LumoTag

/// Build 38: 16 languages, crosshair hits, economy, crates, Sparks history, flags, daily reward, missions, test reset.
@MainActor
final class V38Tests: XCTestCase {
    private func freshStore() -> (ProfileStore, UserDefaults) {
        let d = UserDefaults(suiteName: "babylon.t38.\(UUID().uuidString)")!
        return (ProfileStore(defaults: d), d)
    }

    func testSixteenLanguagesAndRTL() {
        XCTAssertEqual(Lang.picks.count, 16)
        XCTAssertEqual(Set(Lang.picks.map(\.rawValue)), ["en", "ar", "id", "ja", "ru", "de", "fr", "it", "zh-Hans", "zh-Hant", "ko", "vi", "pl", "ms", "ur", "bn"])
        XCTAssertTrue(Lang.ar.isRTL)
        XCTAssertTrue(Lang.ur.isRTL)
        XCTAssertFalse(Lang.ja.isRTL)
        XCTAssertEqual(L.match(["zh-Hant-TW"]), .zhHant)
        XCTAssertEqual(L.match(["zh-CN"]), .zhHans)
        XCTAssertEqual(L.match(["in-ID"]), .id)
        XCTAssertEqual(L.match(["ur-PK"]), .ur)
        let old = L.current
        L.current = .de
        XCTAssertFalse(T("PLAY", "العب").isEmpty)
        XCTAssertNotEqual(T("Settings", "الإعدادات"), "الإعدادات")
        L.current = old
        for l in Lang.allCases { XCTAssertFalse(l.label.isEmpty); XCTAssertFalse(l.voiceCode.isEmpty) }
    }

    func testCrosshairRayHitsOnlyWhatIsUnderIt() {
        let o = SIMD3<Float>(0, 0, 0), d = SIMD3<Float>(0, 0, -1)
        // a drone straight ahead is hit at its front surface
        let h = Arena.rayHit(origin: o, dir: d, center: [0, 0, -3], radius: 0.3, maxDist: 10)
        XCTAssertNotNil(h)
        XCTAssertEqual(h!.t, 2.7, accuracy: 0.001)
        // a drone half a metre to the side is NOT hit (no aim magnet)
        XCTAssertNil(Arena.rayHit(origin: o, dir: d, center: [0.5, 0, -3], radius: 0.3, maxDist: 10))
        // behind the player or out of range: no hit
        XCTAssertNil(Arena.rayHit(origin: o, dir: d, center: [0, 0, 3], radius: 0.3, maxDist: 10))
        XCTAssertNil(Arena.rayHit(origin: o, dir: d, center: [0, 0, -20], radius: 0.3, maxDist: 10))
        XCTAssertEqual(GameSettings().aimHelp, 0, "aim help off by default")
        XCTAssertLessThan(Catalog.weapon("vex").assist, 3)
    }

    func testZoomPerWeapon() {
        XCTAssertEqual(Catalog.weapon("lance").zoom, 4, accuracy: 0.001)
        XCTAssertTrue(Catalog.weapon("lance").scoped)
        for w in Catalog.weapons where w.id != "lance" {
            XCTAssertTrue((1.5...2.0).contains(w.zoom), w.id)
            XCTAssertFalse(w.scoped)
        }
        XCTAssertTrue(HUDControl.allCases.contains(.zoom), "zoom button is in the HUD editor")
        XCTAssertNotNil(HUD37.layout(GameSettings(), size: CGSize(width: 844, height: 390))[.zoom])
    }

    func testEveryWeaponHasItsOwnModelAndSound() throws {
        XCTAssertEqual(Set(Catalog.weapons.map(\.model)).count, 8)
        for w in Catalog.weapons {
            let m = try LMesh.load("w_" + w.model)
            XCTAssertGreaterThan(m.triangleCount, 2_000, w.id)
            XCTAssertNotNil(Hands37.placements[w.model], w.id)
            XCTAssertFalse(w.descEN.isEmpty)
            XCTAssertFalse(WeaponParts.list(w).isEmpty)
        }
        XCTAssertGreaterThanOrEqual(Set(Catalog.weapons.map(\.sound)).count, 7)
        XCTAssertNotNil(Bundle.main.url(forResource: "arms38", withExtension: "usdz"))
        XCTAssertNotNil(Arms38.data, "skinned-arm poses parse")
        XCTAssertEqual(Arms38.data?.weapons.count, 8)
    }

    func testEconomyFullStoreCostsManyBigPacks() {
        let cosmetics = Cosmetics.all.reduce(0) { $0 + $1.price }
        let weapons = Catalog.weapons.reduce(0) { $0 + $1.price }
        let skins = Catalog.skins.reduce(0) { $0 + $1.price } * Catalog.weapons.count
        // build 41 (owner 20:39 PST: fair like other games): the whole store still takes a long time (many hundreds of
        // matches at ~64 Sparks each), but a common item is a few matches and no bundle is out of reach by play
        XCTAssertGreaterThan(cosmetics + weapons + skins, 64 * 2_000, "the whole store takes a long time to earn")
        XCTAssertLessThanOrEqual(Rarity.common.price, 64 * 6)
        XCTAssertTrue(Bundle37.all.allSatisfy { $0.price <= 64 * 500 }, "every bundle is reachable by play")
        XCTAssertTrue(Cosmetics.all.filter { $0.rarity == .mythic }.allSatisfy { !$0.sellable })
        // only part of the store is on sale on a day
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let onSale = Cosmetics.all.filter { StoreRotation.onSale($0, day) }.count
        XCTAssertLessThan(onSale, Cosmetics.all.filter(\.sellable).count * 2 / 3)
        XCTAssertEqual(StoreRotation.weeklyLimited(day).count, 3)
        XCTAssertTrue(StoreRotation.weeklyLimited(day).allSatisfy { $0.rarity == .legendary })
        XCTAssertEqual(StoreRotation.daily(.beam, count: 6, day), StoreRotation.daily(.beam, count: 6, day))
        // rare items need a level
        XCTAssertGreaterThan(Cosmetics.all.first { $0.sellable && $0.rarity == .epic }!.unlockLevel, 1)
    }

    func testCratesAreTightAndOddsAddUp() {
        for c in Crates.all {
            XCTAssertEqual(c.odds.values.reduce(0, +), 100, accuracy: 0.001)
            XCTAssertLessThanOrEqual((c.odds[.mythic] ?? 0), 1)
        }
        XCTAssertGreaterThanOrEqual((Crates.crate("standard").odds[.common] ?? 0) + (Crates.crate("standard").odds[.rare] ?? 0), 90)
        XCTAssertEqual(PremiumSpin.segments.count, PremiumSpin.weights.count)
        XCTAssertLessThan(PremiumSpin.weights.last!, 0.1)
        // a crate can give a small Sparks drop, written in the history
        var p = Profile()
        var sawDrop = false
        for i in 0..<40 {
            let r = Crates.open(Crates.crate("standard"), &p, u: 0, pick: Double(i) / 40)
            if r.reward.hasPrefix("sparks:") || r.reward.hasPrefix("shards:") { sawDrop = true; XCTAssertFalse(r.name.isEmpty) }
        }
        XCTAssertTrue(sawDrop)
        XCTAssertTrue(p.sparkLog.allSatisfy { $0.source == "crate" })
    }

    func testSparksHistoryAndTestLabel() throws {
        var p = Profile()
        p.addSparks(500, "iap:TEST", test: true)
        p.addSparks(-200, "cosmetic")
        p.addSparks(-10_000, "crate")
        XCTAssertEqual(p.sparks, 0, "never below zero")
        XCTAssertEqual(p.sparkLog.count, 3)
        XCTAssertTrue(p.sparkLog.last!.test)
        XCTAssertFalse(p.sparkLog.first!.text.isEmpty)
        let d = try JSONEncoder().encode(p)
        let back = try JSONDecoder().decode(Profile.self, from: d)
        XCTAssertEqual(back.sparkLog, p.sparkLog)
        // an old save starts its history with one line for the balance it had
        let old = #"{"name":"X","signIn":"guest","sparks":777}"#.data(using: .utf8)!
        let o = try JSONDecoder().decode(Profile.self, from: old)
        XCTAssertEqual(o.sparkLog.first?.source, "start")
        XCTAssertEqual(o.sparkLog.first?.amount, 777)
    }

    func testTestResetEmptiesEconomyKeepsRecords() {
        let (store, _) = freshStore()
        store.update { p in
            p.addSparks(300_000, "tester")
            p.ownedWeapons = Catalog.weapons.map(\.id)
            p.cos.append("beam.3")
            p.bests["waves"] = 1234
            p.worn["flag"] = "flag.IQ"
        }
        store.resetTestEconomy()
        XCTAssertEqual(store.profile.sparks, 0)
        XCTAssertEqual(store.profile.ownedWeapons, ["vex"])
        XCTAssertFalse(store.profile.cos.contains("beam.3"))
        XCTAssertEqual(store.profile.bests["waves"], 1234)
        XCTAssertEqual(store.profile.worn["flag"], "flag.IQ", "the flag is free and stays")
    }

    func testFlagsAreFreeAndNeutral() {
        XCTAssertGreaterThanOrEqual(Flags38.codes.count, 190)
        XCTAssertEqual(Set(Flags38.codes).count, Flags38.codes.count)
        XCTAssertEqual(Flags38.emoji("IQ"), "🇮🇶")
        XCTAssertEqual(Flags38.code(of: "flag.IQ"), "IQ")
        XCTAssertNil(Flags38.code(of: "flag.default"))
        let p = Profile()
        XCTAssertTrue(p.ownsCos("flag.IQ"))
        XCTAssertTrue(Cosmetics.list(.flag).allSatisfy { !$0.sellable && !$0.inCrates })
        XCTAssertFalse(Flags38.name("JP").isEmpty)
        // space charms
        XCTAssertTrue(Cosmetics.list(.charm).contains { $0.symbol == "planet" })
    }

    func testDailyLoginStreak() {
        var p = Profile()
        let d0 = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(DailyLogin.claim(&p, now: d0), DailyLogin.rewards[0])
        XCTAssertEqual(DailyLogin.claim(&p, now: d0), 0, "once a day")
        XCTAssertEqual(DailyLogin.claim(&p, now: d0.addingTimeInterval(86_400)), DailyLogin.rewards[1])
        XCTAssertEqual(DailyLogin.claim(&p, now: d0.addingTimeInterval(86_400 * 3)), DailyLogin.rewards[0], "a missed day starts again")
    }

    func testMissionsCountAndPayOnce() {
        var p = Profile()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        Missions.roll(&p, now: now)
        XCTAssertEqual(p.missions.count, 3)
        XCTAssertEqual(Set(p.missions).count, 3)
        let r = MatchResult(mode: .waves, score: 9_000, shots: 200, hits: 180, kills: 60, wave: 9, seconds: 300, victory: false, sparks: 200, xp: 900, ranked: true)
        for _ in 0..<3 { Missions.apply(r, to: &p, now: now) }
        let done = p.missions.filter { Missions.done(p, $0) }
        XCTAssertFalse(done.isEmpty)
        let before = p.sparks
        XCTAssertTrue(Missions.claim(&p, done[0]))
        XCTAssertGreaterThan(p.sparks, before)
        XCTAssertFalse(Missions.claim(&p, done[0]), "paid once")
        // a new day brings new missions with no progress
        Missions.roll(&p, now: now.addingTimeInterval(86_400))
        XCTAssertTrue(p.missionProgress.isEmpty)
    }

    func testNewSettingsDecodeAndOldAimHelpReset() throws {
        let old = #"{"lang":"fr","aimHelp":3}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(GameSettings.self, from: old)
        XCTAssertEqual(s.lang, .fr)
        XCTAssertEqual(s.aimHelp, 0, "saves from before build 38 get aim help off once")
        var n = GameSettings()
        n.aimHelp = 2
        let back = try JSONDecoder().decode(GameSettings.self, from: try JSONEncoder().encode(n))
        XCTAssertEqual(back.aimHelp, 2, "a choice made in build 38 is kept")
    }
}
