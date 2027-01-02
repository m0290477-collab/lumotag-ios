import XCTest
@testable import LumoTag

/// Build 47: security (Keychain-only seal key, room code), Grok balance equations, packed models, 7 Sparks packs.
@MainActor
final class V47Tests: XCTestCase {

    // MARK: 1 security

    func testSealKeyNeverStaysInUserDefaults() {
        let k = KeychainSealBackend.fallbackKey
        UserDefaults.standard.set(Data(repeating: 7, count: 32), forKey: k)
        _ = KeychainSealBackend().loadKey()
        XCTAssertNil(UserDefaults.standard.data(forKey: k), "a build-46 plain copy of the key is erased on first read")
        let b = KeychainSealBackend()
        b.storeKey(Data(repeating: 9, count: 32))
        XCTAssertNil(UserDefaults.standard.data(forKey: k), "storing the key never writes UserDefaults")
    }

    func testRoomCode() {
        for _ in 0..<200 {
            let c = Net39.newCode()
            XCTAssertTrue(Net39.isValidCode(c), c)
            XCTAssertEqual(c.count, 6)
            XCTAssertFalse(c.contains("0") || c.contains("O") || c.contains("1") || c.contains("I"))
        }
        XCTAssertFalse(Net39.isValidCode("4701"), "old 4-digit codes are replaced")
        XCTAssertEqual(Net39.normalise(" k7q-m4t "), "K7QM4T")
        XCTAssertEqual(Net39.normalise("abcdefghij"), "ABCDEF")
        let t = Net39.tag("K7QM4T")
        XCTAssertEqual(t.count, 2, "only a 1-byte hint is advertised")
        XCTAssertFalse(t.contains("K7"))
        XCTAssertEqual(t, Net39.tag("K7QM4T"))
        // 32^6 codes (about a billion): guessing is not practical, and 8 wrong codes in a minute lock the door
        XCTAssertGreaterThan(pow(Double(Net39.codeAlphabet.count), Double(Net39.codeLength)), 1e9)
        let n = Net39()
        for i in 0..<(Net39.maxWrongPerMinute - 1) { n.noteWrongCode(now: 100 + Double(i)); XCTAssertFalse(n.doorLocked(now: 100 + Double(i))) }
        n.noteWrongCode(now: 110)
        XCTAssertTrue(n.doorLocked(now: 111))
        XCTAssertFalse(n.doorLocked(now: 171), "the door opens again after a minute")
    }

    func testUnlockRuleHasNoForceUnwrap() {
        XCTAssertFalse(World43.tigris.unlockRule.isEmpty)
        for w in World43.allCases.dropFirst() { XCTAssertTrue(w.unlockRule.contains(World43(rawValue: w.rawValue - 1)?.boss.title ?? "?")) }
    }

    // MARK: 2 balance (Grok equations 2027-01-02)

    func testXPCurveEquation() {
        for l in [1, 5, 10, 20, 30] {
            let base = 250 + 18 * pow(Double(l), 1.5)
            XCTAssertEqual(Progression.need(l), Int((base * 1.7).rounded()), "level \(l) x1.7")
        }
        for l in [40, 50] { XCTAssertEqual(Progression.need(l), Int(((250 + 18 * pow(Double(l), 1.5)) * 1.35).rounded()), "level \(l) x1.35") }
        for l in [70, 100, 300] { XCTAssertEqual(Progression.need(l), Int((250 + 18 * pow(Double(l), 1.5)).rounded()), "level \(l) x1.0") }
        // after level 50 the x1.0 value is lower, so a short plateau (+1 per level) keeps the curve monotonic
        for l in 1..<(Progression.maxLevel - 1) { XCTAssertGreaterThan(Progression.need(l + 1), Progression.need(l), "level \(l + 1)") }
        XCTAssertEqual(Progression.need(51), Progression.need(50) + 1)
        XCTAssertEqual(Progression.runXPCap, 240)
        let normal = 20 + 14 * 4 + 4 * 5 + 0 + 0
        XCTAssertEqual(Progression.matchXP(kills: 14, wave: 4, seconds: 190, win: false, quit: false, accuracy: 55), Int(Double(normal) * 0.68))
        XCTAssertEqual(Progression.matchXP(kills: 999, wave: 999, seconds: 9_999, win: true, quit: false, accuracy: 100), 240)
    }

    func testGalaxyRewards() {
        for m in Mission43.all where !m.isBoss { XCTAssertEqual(m.reward, 160 + m.world.rawValue * 90 + m.index * 35) }
        XCTAssertEqual(Boss43.allCases.map(\.reward), [700, 1_000, 1_350, 1_800, 2_500])
        XCTAssertEqual(Mission43.all[0].reward, 160)
        XCTAssertEqual(Mission43.all[14].reward, 160 + 2 * 90 + 2 * 35)   // galaxy 3, mission 3 = 410 with 0-based indices
        let ach = Dictionary(uniqueKeysWithValues: Achievement43.all.map { ($0.id, $0.reward) })
        XCTAssertEqual(ach["g.first"], 100); XCTAssertEqual(ach["g.k100"], 180); XCTAssertEqual(ach["g.k1000"], 700)
        XCTAssertEqual(ach["g.m30"], 1_400); XCTAssertEqual(ach["g.stars90"], 2_200)
        let total = Achievement43.all.reduce(0) { $0 + $1.reward }
        XCTAssertEqual(Double(total) / 33_400, 0.45, accuracy: 0.02, "achievements are ~45 % of build 46 (33,400)")
    }

    func testDifficultyUp() {
        GameDifficulty.current = .normal
        let l = GalaxyLogic43(.make(.survival, world: .tigris, x: Extras43(), level: 1))
        let b46 = Int((Double(Foe43.raider.hp) * l.toughness * GameDifficulty.normal.foeHP).rounded())
        XCTAssertEqual(Double(l.hp(.raider)) / Double(b46), 1.30, accuracy: 0.02)
        XCTAssertEqual(GalaxyLogic43.foeDamageK, 1.20)
        XCTAssertEqual(Boss43.etemen.phaseHP(1), 1_620, "1,200 x 1.35")
        XCTAssertLessThan(Boss43.etemen.volleyEvery(3), 2.0 - 2 * 0.35, "phase 3 volleys come faster than build 46")
    }

    func testDailyMultiplierAndReplayPrice() {
        XCTAssertEqual(Extras43.galaxyRewardMultiplier(runsToday: 1), 1.0)
        XCTAssertEqual(Extras43.galaxyRewardMultiplier(runsToday: 5), 1.0)
        XCTAssertEqual(Extras43.galaxyRewardMultiplier(runsToday: 6), 0.6)
        XCTAssertEqual(Extras43.galaxyRewardMultiplier(runsToday: 10), 0.6)
        XCTAssertEqual(Extras43.galaxyRewardMultiplier(runsToday: 11), 0.3)
        GameDifficulty.current = .normal
        var e = Extras43()
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let m0 = Mission43.all[0]
        for i in 0..<6 {
            XCTAssertEqual(e.nextRunMultiplier(now), i < 5 ? 1.0 : 0.6)
            let l = GalaxyLogic43(.make(.endless, world: .tigris, x: e, level: 1))
            l.tick(30)
            e.apply(l, now: now)
        }
        let cut = GalaxyLogic43(.make(.mission, world: m0.world, mission: m0, x: e, level: 1))
        for _ in 0..<Int(m0.target) { cut.hit(.raider, killed: true) }
        let full = cut.credits
        cut.dailyMult = e.nextRunMultiplier(now)
        XCTAssertEqual(cut.dailyMult, 0.6)
        XCTAssertEqual(Double(cut.credits), Double(full) * 0.6, accuracy: 1)
        XCTAssertEqual(e.nextRunMultiplier(now.addingTimeInterval(86_400)), 1.0, "a new UTC day starts fresh")
        // replay: first tries are free, a cleared mission costs 40-80, a beaten boss 100-200
        let cfg = GalaxyConfig43.make(.mission, world: m0.world, mission: m0, x: e, level: 1)
        XCTAssertEqual(e.replayCost(cfg), 0)
        e.stars[0] = 3
        XCTAssertEqual(e.replayCost(cfg), 40)
        XCTAssertEqual(Extras43.replayPrice(mission: Mission43.all[24]), 80)
        XCTAssertEqual(Extras43.replayPrice(boss: .etemen), 100)
        XCTAssertEqual(Extras43.replayPrice(boss: .pazuzu), 200)
        e.credits = 30
        XCTAssertEqual(e.payReplay(cfg), .credits(10))
        e.credits = 100
        XCTAssertNil(e.payReplay(cfg))
        XCTAssertEqual(e.credits, 60)
        let boss = GalaxyConfig43.make(.boss, world: .tigris, boss: .etemen, x: e, level: 1)
        XCTAssertEqual(e.replayCost(boss), 0, "boss not beaten yet")
        e.bosses = [0]
        XCTAssertEqual(e.replayCost(boss), 100)
    }

    func testUpgradeSinks() {
        let old = [0, 0, 1_500, 3_500, 7_000, 12_000], oldU = [0, 0, 1_200, 2_800, 5_500, 9_500]
        for lv in 3...5 {
            let k = Double(ShipWeapon43.upgradePrice(lv)) / Double(old[lv])
            XCTAssertTrue(k >= 1.39 && k <= 1.71, "weapon level \(lv) +40-70 % (\(k))")
            let u = Double(Upgrade43.price(lv)) / Double(oldU[lv])
            XCTAssertTrue(u >= 1.39 && u <= 1.71, "upgrade level \(lv) +40-70 % (\(u))")
        }
    }

    // MARK: 3 app size: packed models

    func testEveryModelIsPackedAndLoads() throws {
        let urls = Bundle.main.urls(forResourcesWithExtension: "lmsh", subdirectory: nil) ?? []
        XCTAssertGreaterThan(urls.count, 50)
        var packed = 0
        for u in urls {
            let d = try Data(contentsOf: u)
            if d.prefix(4) == Data("LMSQ".utf8) { packed += 1 }
            let name = u.deletingPathExtension().lastPathComponent
            let m = try LMesh.load(name)
            XCTAssertGreaterThan(m.triangleCount, 0, name)
            for p in m.parts {
                XCTAssertEqual(p.positions.count, p.normals.count, name)
                XCTAssertEqual(p.uvs.count, p.positions.count, name)
                XCTAssertTrue(p.indices.allSatisfy { Int($0) < p.positions.count }, name)
                if let n = p.normals.first { XCTAssertEqual((n * n).sum(), 1, accuracy: 0.01, name) }
                for v in p.positions.prefix(500) where name.hasPrefix("suit43_") {
                    XCTAssertTrue(all(v .>= m.bboxMin - 0.01) && all(v .<= m.bboxMax + 0.01), "\(name) vertex inside its box")
                }
            }
        }
        XCTAssertEqual(packed, urls.count, "every bundled model is packed")
    }

    func testOctDecode() {
        XCTAssertEqual(LMesh.octDecode(0, 0), SIMD3<Float>(0, 0, 1))
        let x = LMesh.octDecode(32_767, 0)
        XCTAssertEqual(x.x, 1, accuracy: 1e-4)
        let down = LMesh.octDecode(32_767, 32_767)
        XCTAssertLessThan(down.z, -0.99)
    }

    // MARK: 4 IAP

    func testSevenPacks() {
        XCTAssertEqual(SparkPacks.all.count, 7)
        XCTAssertEqual(SparkPacks.all.last?.usd, "$99.99")
        XCTAssertEqual(SparkPacks.bestID, "com.irqus.lumotag.sparks.80000")
        XCTAssertEqual(SparkPacks.sparks("com.irqus.lumotag.sparks.300000"), 0)
    }

    // MARK: headline + naming

    func testFriendsFirstAndName() {
        XCTAssertEqual(GameMode.Group.cameraGroups.first, .party)
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, "Babylon")
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.irqus.lumotag")
    }
}
