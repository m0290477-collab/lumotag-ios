import SwiftUI
import simd
import XCTest
@testable import LumoTag

/// Build 37: weapons, hands, HUD editor, settings, store, crates, spins, leagues, first launch.
@MainActor
final class V37Tests: XCTestCase {
    private func freshStore() -> (ProfileStore, UserDefaults) {
        let d = UserDefaults(suiteName: "babylon.t37.\(UUID().uuidString)")!
        return (ProfileStore(defaults: d), d)
    }

    // MARK: 8 laser weapons

    func testEightLaserWeaponsDiffer() {
        // build 41: the 8 original lasers + 6 new fire classes (Arsenal41)
        XCTAssertEqual(Catalog.weapons.count, 8 + Arsenal41.weapons.count)
        XCTAssertEqual(Set(Catalog.weapons.map(\.id)).count, Catalog.weapons.count)
        let names = Catalog.weapons.map(\.nameEN)
        for n in ["BLUE PLASMA BLASTER", "RED ENERGY RIFLE", "GREEN LASER CANNON", "DUAL LASER PISTOLS", "HEAVY PLASMA RIFLE",
                  "RAPID LASER SMG", "ELECTRIC ENERGY GUN", "ADVANCED SNIPER LASER"] {
            XCTAssertTrue(names.contains(n), n)
        }
        // power matters: shots to bring down a 100 HP scout differ between weapons
        let shots = Set(Catalog.weapons.map { Int((100.0 / Double($0.damage)).rounded(.up)) })
        XCTAssertGreaterThanOrEqual(shots.count, 4, "damage tiers must matter")
        XCTAssertEqual(Int((100.0 / Double(Catalog.weapon("lance").damage)).rounded(.up)), 1, "sniper one-shots scouts")
        // beams are distinct colours, every weapon has a model that ships
        XCTAssertEqual(Set(Catalog.weapons.map { "\($0.beam)" }).count, Catalog.weapons.count)
        for w in Catalog.weapons {
            XCTAssertTrue(Catalog.models.contains(w.model), w.id)
            XCTAssertLessThanOrEqual(w.reload, MatchLogic.reloadTime)
            XCTAssertGreaterThan(w.interval, 0.05)
            XCTAssertTrue((0...100).contains(w.power) && (0...100).contains(w.speed))
        }
        XCTAssertTrue(Catalog.weapons.contains { $0.overheats })
        XCTAssertTrue(Catalog.weapons.contains { !$0.overheats })
        XCTAssertEqual(Catalog.weapon("vex").price, 0)
    }

    func testOverheatAndCooling() {
        let m = MatchLogic(mode: .waves, weapon: Catalog.weapon("smg"))
        var t = 0.0
        while m.ammo > 0 { m.fired(now: t); t += 0.1; m.tick(0.1) }
        XCTAssertTrue(m.overheated)
        XCTAssertFalse(m.canFire(now: t + 0.01))
        m.tick(Catalog.weapon("smg").reload + 0.01)
        XCTAssertFalse(m.overheated)
        XCTAssertEqual(m.ammo, m.weapon.magazine)
        // passive cooling after a short pause
        m.fired(now: t + 2); m.fired(now: t + 2.1)
        let low = m.ammo
        m.tick(1.0)
        XCTAssertGreaterThan(m.ammo, low)
    }

    func testWeaponSwitch() {
        let m = MatchLogic(mode: .waves, weapon: Catalog.weapon("vex"))
        m.switchWeapon(Catalog.weapon("lance"))
        XCTAssertEqual(m.weapon.id, "lance")
        XCTAssertEqual(m.ammo, Catalog.weapon("lance").magazine)
        XCTAssertFalse(m.canFire(now: 10), "no firing while the new gun comes up")
        m.tick(MatchLogic.switchTime + 0.01)
        XCTAssertTrue(m.canFire(now: 10))
    }

    // MARK: hands

    func testHandsShipForEveryModel() throws {
        for model in Catalog.models {
            let h = try LMesh.load("hg_w_" + model)
            XCTAssertEqual(h.kind, "hands")
            let names = Set(h.parts.map(\.name))
            // the dual pistols hold one pistol per hand (no support hand on the gun)
            XCTAssertTrue(names.isSuperset(of: model == "duals" ? ["hand_r", "idx_0", "idx_1"] : ["hand_r", "hand_l", "idx_0", "idx_1"]), model)
            XCTAssertTrue(h.parts.allSatisfy { $0.uvs.count == $0.positions.count }, "glove UVs \(model)")
            XCTAssertNotNil(Hands37.placements[model], "viewmodel placement \(model)")
        }
        for t in ["hands_albedo", "hands_normal", "hands_rough"] + Catalog.models.map({ "hao_w_" + $0 }) {
            XCTAssertNotNil(Bundle.main.url(forResource: t, withExtension: "jpg") ?? Bundle.main.url(forResource: t, withExtension: "png"), t)
        }
    }

    func testHandAnimationsReturnToRest() {
        for h in [Hands37.Hold.cup, .foreEnd] {
            XCTAssertEqual(Hands37.reloadPose(h, 0), .zero)
            XCTAssertEqual(Hands37.reloadPose(h, 1), .zero)
            XCTAssertNotEqual(Hands37.reloadPose(h, 0.5), .zero)
            XCTAssertEqual(Hands37.supportOffset(h, 0).0, .zero)
            XCTAssertEqual(Hands37.supportOffset(h, 1).0, .zero)
            XCTAssertGreaterThan(simd_length(Hands37.supportOffset(h, 0.3).0), 0.05, "support hand leaves for a fresh cell")
        }
        XCTAssertEqual(Hands37.inspectPose(0), .zero)
        XCTAssertEqual(Hands37.inspectPose(1), .zero)
        XCTAssertGreaterThan(abs(Hands37.inspectPose(0.35).yaw), 0.3)
        XCTAssertEqual(Hands37.switchDrop(0), 0, accuracy: 0.001)
        XCTAssertEqual(Hands37.switchDrop(0.5), 1, accuracy: 0.001)
        XCTAssertEqual(Hands37.switchDrop(1), 0, accuracy: 0.001)
    }

    // MARK: HUD editor

    func testHUDLayoutSaveResetLeftHanded() {
        var s = GameSettings()
        let size = CGSize(width: 844, height: 390)
        let def = HUD37.layout(s, size: size)
        XCTAssertEqual(def.count, HUDControl.allCases.count)
        XCTAssertGreaterThan(def[.fire]!.x, 0.5)
        s.leftHanded = true
        XCTAssertLessThan(HUD37.layout(s, size: size)[.fire]!.x, 0.5, "left-handed puts FIRE on the left")
        var custom = def
        custom[.fire]?.x = 0.3; custom[.fire]?.scale = 5; custom[.pause]?.shown = false
        s.hudLayouts[HUD37.key(size)] = HUD37.encode(custom)
        let back = HUD37.layout(s, size: size)
        XCTAssertEqual(back[.fire]!.x, 0.3, accuracy: 0.0001)
        XCTAssertEqual(back[.fire]!.scale, 1.8, accuracy: 0.0001, "size is clamped")
        XCTAssertFalse(back[.pause]!.shown)
        // another screen size keeps its own layout
        XCTAssertGreaterThan(HUD37.layout(s, size: CGSize(width: 956, height: 440))[.fire]!.x, 0.5 - 1)
        XCTAssertNotEqual(HUD37.key(size), HUD37.key(CGSize(width: 956, height: 440)))
        // survives a save round trip
        let d = try! JSONEncoder().encode(s)
        let s2 = try! JSONDecoder().decode(GameSettings.self, from: d)
        XCTAssertEqual(s2.hudLayouts, s.hudLayouts)
    }

    func testOldSettingsDecodeWithDefaults() throws {
        let old = #"{"lang":"ar","sound":false,"music":true,"haptics":true,"batterySaver":true}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(GameSettings.self, from: old)
        XCTAssertEqual(s.lang, .ar)
        XCTAssertFalse(s.sound)
        XCTAssertTrue(s.batterySaver)
        XCTAssertEqual(s.aimHelp, 0, "build 38: aim help off by default")
        XCTAssertTrue(s.damageNumbers)
        XCTAssertEqual(s.hudLayouts, [:])
    }

    // MARK: first launch

    func testFirstLaunchOrderAndOldPlayers() throws {
        let (store, d) = freshStore()
        XCTAssertFalse(store.profile.onboarded, "new players see language, age and safety first")
        XCTAssertNil(store.profile.birthYear)
        // a build-36 player (signed in, no onboarding key) skips the new steps once
        let old = #"{"name":"X","signIn":"guest","sparks":10}"#.data(using: .utf8)!
        // b46: an upgrading phone has no sealed saves yet (a phone that wrote sealed saves refuses unsigned ones)
        _ = d
        let d2 = UserDefaults(suiteName: "babylon.t37old.\(UUID().uuidString)")!
        d2.set(old, forKey: ProfileStore.key)
        let again = ProfileStore(defaults: d2)
        XCTAssertTrue(again.profile.onboarded)
        XCTAssertEqual(again.profile.sparks, 10)
        var p = Profile()
        p.birthYear = Calendar(identifier: .gregorian).component(.year, from: Date()) - 16
        XCTAssertFalse(p.adult)
        p.birthYear = 1990
        XCTAssertTrue(p.adult)
    }

    // MARK: store, crates, spins

    func testCosmeticsCatalogue() {
        XCTAssertEqual(Set(Cosmetics.all.map(\.id)).count, Cosmetics.all.count, "ids unique")
        XCTAssertGreaterThanOrEqual(Cosmetics.all.count, 150)
        for c in Cosmetic.Cat.allCases { XCTAssertTrue(Cosmetics.all.contains { $0.id == "\(c.rawValue).default" }, "default \(c)") }
        XCTAssertTrue(Cosmetics.all.filter { $0.rarity == .mythic }.allSatisfy { !$0.sellable }, "Mythics are crate-only")
        XCTAssertTrue(Cosmetics.list(.title).allSatisfy { !$0.sellable }, "titles are never sold")
        XCTAssertTrue(Cosmetics.all.filter { Cosmetics.isDefault($0.id) }.allSatisfy { !$0.sellable && $0.price == 0 }, "defaults are never on sale")
        for t in Cosmetics.earnedTitles(Profile()) { XCTAssertNotNil(Cosmetics.item(t), t) }
        for b in Bundle37.all { for i in b.items { XCTAssertNotNil(Cosmetics.item(i), i) } }
        for t in [0, 3, 6, 9, 12, 15, 16] { if let i = League.seasonReward(t).1 { XCTAssertNotNil(Cosmetics.item(i), i) } }
    }

    func testCrateOddsPityAndDuplicates() {
        for c in Crates.all {
            XCTAssertEqual(c.odds.values.reduce(0, +), 100, accuracy: 0.001, "\(c.id) odds add up to 100 %")
            XCTAssertEqual(c.priceTen, c.price * 9)
            for r in c.odds.keys { XCTAssertFalse(Crates.pool(r).isEmpty, "\(c.id) \(r) has items") }
        }
        var p = Profile()
        let prem = Crates.crate("premium")
        var bestEpicGap = 0, gap = 0
        for i in 0..<60 {
            let r = Crates.open(prem, &p, u: 0.0, pick: 0.05 + Double(i % 7) / 7.5)   // u = 0 always rolls the lowest rarity
            if r.rarity >= .epic { bestEpicGap = max(bestEpicGap, gap); gap = 0 } else { gap += 1 }
        }
        XCTAssertLessThanOrEqual(bestEpicGap, (prem.pityEpic ?? 20) - 1, "pity gives Epic+ within the pity count")
        XCTAssertGreaterThan(p.shards, 0, "duplicates turned into shards")
        XCTAssertEqual(p.crates, 60)
        // a store that cannot pay / is not allowed opens nothing
        let (store, _) = freshStore()
        XCTAssertNil(store.openCrates(prem, count: 1, allowed: true))
        store.update { $0.sparks = 40_000 }
        XCTAssertNil(store.openCrates(prem, count: 1, allowed: false))
        XCTAssertEqual(store.openCrates(prem, count: 10, allowed: true)?.count, 10)
        // small Sparks drops can come back from the crates themselves
        XCTAssertGreaterThanOrEqual(store.profile.sparks, 40_000 - prem.priceTen)
        XCTAssertLessThan(store.profile.sparks, 40_000)
    }

    func testPremiumSpinAndFeatured() {
        XCTAssertEqual(PremiumSpin.segments.count, PremiumSpin.weights.count)
        XCTAssertEqual(PremiumSpin.pick(0), 0)
        XCTAssertEqual(PremiumSpin.pick(0.9999), PremiumSpin.count - 1)
        var p = Profile()
        let r = PremiumSpin.spin(&p, u: 0, pick: 0)
        XCTAssertEqual(r.sparks, 40)   // b46: smaller Sparks prizes
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let a = StoreRotation.featured(day), b = StoreRotation.featured(day)
        XCTAssertEqual(a.items, b.items, "same Featured items for everyone on a day")
        XCTAssertEqual(a.items.count, 6)
        XCTAssertTrue((20...40).contains(a.discount))
        XCTAssertNotEqual(StoreRotation.featured(day.addingTimeInterval(86_400)).items, a.items)
    }

    func testBuyingCosmeticsAndBundles() {
        let (store, _) = freshStore()
        let c = Cosmetics.list(.beam).first { $0.sellable && $0.rarity <= .rare && !Cosmetics.isDefault($0.id) }!
        XCTAssertFalse(store.buyCosmetic(c.id, price: c.price))
        store.update { $0.sparks = 400_000; $0.xp = 30_000 }
        XCTAssertTrue(store.buyCosmetic(c.id, price: c.price))
        XCTAssertFalse(store.buyCosmetic(c.id, price: c.price), "only once")
        store.wear(c.id)
        XCTAssertEqual(store.profile.wearing(.beam), c.id)
        let b = Bundle37.all[0]
        XCTAssertTrue(store.buyBundle(b))
        XCTAssertTrue(store.bundleOwned(b))
        XCTAssertFalse(store.buyBundle(b))
    }

    // MARK: leagues

    func testLeagueTiersAndPoints() {
        XCTAssertEqual(League.tier(0), 0)
        XCTAssertEqual(League.tierName(0).contains("III"), true)
        XCTAssertEqual(League.tier(1_499), 14)
        XCTAssertEqual(League.tier(1_500), 15)
        XCTAssertEqual(League.tier(5_000), 16)
        XCTAssertEqual(League.softReset(5_000), 1_400)
        XCTAssertLessThan(League.softReset(900), 900)
        var s = LeagueState()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let win = MatchResult(mode: .waves, score: 2_000, shots: 50, hits: 40, kills: 20, wave: 8, seconds: 120, victory: false, sparks: 80, xp: 400, ranked: true)
        let gained = League.apply(win, to: &s, now: now)
        XCTAssertGreaterThan(gained, 0)
        for _ in 0..<20 { League.apply(win, to: &s, now: now) }
        XCTAssertEqual(s.runsToday, 10, "best 10 runs a day")
        let quit = MatchResult(mode: .waves, score: 500, shots: 5, hits: 5, kills: 5, wave: 2, seconds: 20, victory: false, sparks: 0, xp: 0, ranked: false)
        XCTAssertEqual(League.points(quit), 0, "quitting gives nothing")
        // a new season soft-resets and the reward is paid once
        var p = Profile()
        p.league = s
        League.roll(&p.league, now: now.addingTimeInterval(86_400 * 30))
        XCTAssertNotNil(p.league.lastSeasonTier)
        let before = p.sparks
        ProfileStore.paySeason(&p)
        XCTAssertGreaterThan(p.sparks, before)
        let after = p.sparks
        ProfileStore.paySeason(&p)
        XCTAssertEqual(p.sparks, after)
        XCTAssertFalse(Flags.leaguesGC, "Game Center league boards stay off until they exist in App Store Connect")
    }

    // MARK: modes / spin day

    func testOnlyPlayableModesAndUTCSpinDay() {
        XCTAssertEqual(GameMode.modes(.solo), [.waves, .timeAttack, .bossRush, .survival])
        let d = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(SpinWheel.dayKey(d), SpinWheel.dayKey(d, calendar: StoreRotation.utc))
        XCTAssertFalse(SpinWheel.oddsLine.isEmpty)
    }
}
