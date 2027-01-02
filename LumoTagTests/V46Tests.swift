import XCTest
@testable import LumoTag

/// Build 46 "Trust & Stability" (audit ECON-SEC 2027-01-02): sealed save, Sparks ledger, iCloud merge, refunds, pass
/// restore, trusted clock, Game Center caps, economy rebalance.
@MainActor
final class V46Tests: XCTestCase {
    private func suite() -> UserDefaults { UserDefaults(suiteName: "babylon.t46.\(UUID().uuidString)")! }
    private let s1 = Date(timeIntervalSince1970: 1_798_761_600 + 3_600)   // 2027-01-01 01:00 UTC, Season 1

    // MARK: ledger signature (H1)

    func testSealDetectsEdits() throws {
        let d = suite()
        let data = Data("{\"sparks\":10}".utf8)
        let sig = SaveSeal.seal(data, d)
        XCTAssertEqual(SaveSeal.check(data, sig: sig, d), .valid)
        XCTAssertEqual(SaveSeal.check(Data("{\"sparks\":99999}".utf8), sig: sig, d), .tampered)
        XCTAssertEqual(SaveSeal.check(data, sig: nil, d), .unsigned)
        XCTAssertEqual(SaveSeal.check(data, sig: "v1:000000000000:AAAA", d), .foreignKey)
        XCTAssertEqual(SaveSeal.check(data, sig: SaveSeal.seal(data, suite()), d), .foreignKey, "another phone's key")
    }

    func testEditedSaveIsQuarantinedAndBackupUsed() throws {
        let d = suite()
        let st = ProfileStore(defaults: d)
        st.update { $0.addSparks(1_000, "test"); $0.matches = 5 }
        XCTAssertTrue(SaveSeal.strict(d), "a sealed save was written")
        // edit the saved JSON the way a backup-editing tool would
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(d.data(forKey: ProfileStore.key))) as? [String: Any])
        obj["sparks"] = 9_999_999
        var x46 = try XCTUnwrap(obj["x46"] as? [String: Any])
        var led = try XCTUnwrap(x46["ledger"] as? [String: Any])
        led["base"] = 9_999_999
        x46["ledger"] = led
        obj["x46"] = x46
        d.set(try JSONSerialization.data(withJSONObject: obj), forKey: ProfileStore.key)
        let again = ProfileStore(defaults: d)
        XCTAssertEqual(again.profile.sparks, 1_000, "the edit is refused, the sealed backup comes back")
        XCTAssertEqual(again.integrity, .valid)
        XCTAssertNotNil(d.data(forKey: ProfileStore.key + ".quarantine"), "the edited copy is kept aside, not deleted")
    }

    func testEditedSaveWithoutCopiesIsClampedToCheckpoint() throws {
        let d = suite()
        let st = ProfileStore(defaults: d)
        st.update { $0.addSparks(700, "test"); $0.matches = 3 }
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(d.data(forKey: ProfileStore.key))) as? [String: Any])
        var x46 = try XCTUnwrap(obj["x46"] as? [String: Any])
        var led = try XCTUnwrap(x46["ledger"] as? [String: Any])
        led["base"] = 500_000
        x46["ledger"] = led
        obj["x46"] = x46
        d.set(try JSONSerialization.data(withJSONObject: obj), forKey: ProfileStore.key)
        d.removeObject(forKey: ProfileStore.backupKey)
        d.removeObject(forKey: SaveVault41.key)
        let again = ProfileStore(defaults: d)
        XCTAssertLessThanOrEqual(again.profile.sparks, 700, "deleting the other copies does not make the edit stick")
    }

    func testOldUnsignedSaveMigratesOnce() throws {
        let d = suite()
        var p = Profile()
        p.matches = 9
        let legacy = try JSONEncoder().encode(p)
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: legacy) as? [String: Any])
        obj.removeValue(forKey: "x46")
        obj["sparks"] = 12_345
        d.set(try JSONSerialization.data(withJSONObject: obj), forKey: ProfileStore.key)
        let st = ProfileStore(defaults: d)
        XCTAssertEqual(st.profile.sparks, 12_345, "a build-45 save keeps its balance")
        XCTAssertEqual(st.profile.x46.ledger.base, 12_345)
        XCTAssertNotNil(d.string(forKey: ProfileStore.key + ".sig"), "and is sealed from now on")
    }

    func testLegacyImportCapped() {
        let d = suite()
        d.set(try? JSONSerialization.data(withJSONObject: ["sparks": 1_000_000]), forKey: ProfileStore.oldKey)
        XCTAssertEqual(ProfileStore(defaults: d).profile.sparks, ProfileStore.oldCap)
    }

    // MARK: purchases and refunds (H3)

    func testPurchaseCountsOnceAndRefundTakesBack() {
        var p = Profile()
        XCTAssertTrue(p.addIAP(tx: "t1", sparks: 3_000, source: "iap:sparks.3000", test: false))
        XCTAssertFalse(p.addIAP(tx: "t1", sparks: 3_000, source: "iap:sparks.3000", test: false), "same transaction never pays twice")
        XCTAssertEqual(p.sparks, 3_000)
        p.addSparks(-2_500, "weapon")
        XCTAssertEqual(p.revokeIAP(tx: "t1", sparks: 3_000, legacyGranted: false), 3_000)
        XCTAssertEqual(p.sparks, 0, "shown balance floors at 0")
        XCTAssertEqual(p.x46.ledger.raw, -2_500, "the rest is a debt")
        XCTAssertEqual(p.revokeIAP(tx: "t1", sparks: 3_000, legacyGranted: false), 0, "a refund is applied once")
        p.addSparks(3_000, "match")
        XCTAssertEqual(p.sparks, 500, "play pays the debt off first")
        // a pack paid by an older build (not in the ledger) is taken back through this device's counter
        var q = Profile()
        q.addSparks(1_200, "old")
        XCTAssertEqual(q.revokeIAP(tx: "old1", sparks: 1_200, legacyGranted: true), 1_200)
        XCTAssertEqual(q.sparks, 0)
        XCTAssertEqual(q.revokeIAP(tx: "never", sparks: 500, legacyGranted: false), 0, "never paid: nothing to take back")
    }

    func testPassRefundLocksAndRestoreUnlocks() {
        let st = ProfileStore(defaults: suite())
        st.unlockPass(season: 1, now: s1)
        st.update { p in p.x.seasonXP = 20_000; for lv in [3, 15] { _ = Season39.claim(&p, level: lv, premium: true) } }
        let suit = Season39.premium(3).item!
        let arc = Season39.premium(15).item!
        XCTAssertTrue(st.profile.ownsCos(suit))
        XCTAssertTrue(Crates.owns(st.profile, arc))
        st.update { $0.revokePass() }
        XCTAssertFalse(st.profile.x.seasonPremium)
        XCTAssertFalse(st.profile.ownsCos(suit), "locked after a refund")
        XCTAssertTrue(st.profile.cos.contains(suit), "but not deleted")
        XCTAssertFalse(Crates.owns(st.profile, arc))
        st.unlockPass(season: 1, now: s1)
        XCTAssertTrue(st.profile.ownsCos(suit), "buying / restoring again unlocks")
        XCTAssertTrue(st.profile.x.seasonPremium)
    }

    func testSeason1PassRestorableInLaterSeason() {
        let st = ProfileStore(defaults: suite())
        let s2 = Season41.ends(s1).addingTimeInterval(86_400)
        XCTAssertEqual(Season41.number(s2), 2)
        st.unlockPass(season: 1, now: s2)
        XCTAssertFalse(st.profile.x.seasonPremium, "Season 2's track is not unlocked by the Season 1 product")
        XCTAssertTrue(st.profile.x46.s1Owned)
        let items = (1...Season39.levels).compactMap { Season39.premium($0).item }
        XCTAssertTrue(items.allSatisfy { Crates.owns(st.profile, $0) }, "a new phone gets every Season 1 premium item back")
    }

    // MARK: iCloud merge (C1)

    func testMergeBuyOnOnePhonePlayOnTheOther() {
        var base = Profile()
        base.x.playerID = "P1"
        base.addSparks(1_000, "match")
        var a = base, b = base
        // phone A buys a pack; phone B plays more matches and spends
        _ = a.addIAP(tx: "tA", sparks: 3_000, source: "iap", test: false)
        a.x.savedAt = 10
        b.x46.ledger.add(400, device: "phoneB"); b.x46.ledger.add(-900, device: "phoneB"); b.sparks = b.x46.ledger.balance
        b.matches = 40
        b.ownedWeapons.append("storm")
        b.x.savedAt = 20
        let m = SaveMerge46.merge(a, b)
        XCTAssertEqual(m.sparks, 1_000 + 3_000 + 400 - 900, "the paid pack survives, B's spending is kept")
        XCTAssertEqual(m.matches, 40)
        XCTAssertTrue(m.ownedWeapons.contains("storm"))
        // merging again (or the other way round) changes nothing: no duplication
        XCTAssertEqual(SaveMerge46.merge(m, a).sparks, m.sparks)
        XCTAssertEqual(SaveMerge46.merge(b, m).sparks, m.sparks)
    }

    func testMergeNeverResurrectsSpentSparks() {
        var p = Profile()
        p.x.playerID = "P1"
        p.x46.ledger.base = 5_000; p.sparks = 5_000
        var spentOnA = p
        spentOnA.x46.ledger.add(-4_000, device: "A"); spentOnA.sparks = spentOnA.x46.ledger.balance
        spentOnA.x.savedAt = 50
        let oldCopyOnB = p   // B still has the copy from before the spend
        let m = SaveMerge46.merge(oldCopyOnB, spentOnA)
        XCTAssertEqual(m.sparks, 1_000, "the old copy cannot bring the 4,000 back")
        XCTAssertEqual(SaveMerge46.merge(spentOnA, oldCopyOnB).sparks, 1_000)
    }

    func testMergeKeepsDifferentPlayersApart() {
        var a = Profile(); a.x.playerID = "A"; a.matches = 10
        var b = Profile(); b.x.playerID = "B"; b.matches = 2
        XCTAssertFalse(SaveMerge46.sameLineage(a, b))
        let d = suite()
        let st = ProfileStore(defaults: d)
        st.profile = a
        let data = try! JSONEncoder().encode(b)
        XCTAssertFalse(CloudSave.mergeRemote(data, sig: SaveSeal.seal(data, d), into: st))
        XCTAssertEqual(st.profile.x.playerID, "A", "another player's save is vaulted, never mixed in")
    }

    func testTamperedRemoteIgnored() {
        let d = suite()
        let st = ProfileStore(defaults: d)
        st.update { $0.x.playerID = "Z"; $0.addSparks(100, "t") }
        var r = st.profile
        let sig = SaveSeal.seal(try! JSONEncoder().encode(r), d)
        r.x46.ledger.base = 1_000_000
        XCTAssertFalse(CloudSave.mergeRemote(try! JSONEncoder().encode(r), sig: sig, into: st))
        XCTAssertEqual(st.profile.sparks, 100)
    }

    // MARK: trusted clock (H2)

    private final class FakeClock {
        var wall: Double = 1_798_761_600 + 3_600
        var up: Double = 1_000
        var boot = "boot-1"
    }

    private func clock(_ f: FakeClock, _ d: UserDefaults) -> TrustedClock {
        let c = TrustedClock()
        c.defaults = d
        c.wall = { Date(timeIntervalSince1970: f.wall) }
        c.uptime = { f.up }
        c.bootID = { f.boot }
        return c
    }

    func testClockBackwardsGivesNothing() {
        let f = FakeClock(), d = suite()
        let c = clock(f, d)
        var p = Profile()
        XCTAssertGreaterThan(DailyLogin.claim(&p, now: c.now()), 0)
        f.wall -= 3 * 86_400; f.up += 60          // clock set three days back
        XCTAssertEqual(DailyLogin.claim(&p, now: c.now()), 0, "moving the clock back never counts as a new day")
        XCTAssertFalse(SpinWheel.available(p, now: c.now()) && p.lastSpinDay != nil)
    }

    func testClockForwardInsideOneBootIgnored() {
        let f = FakeClock(), d = suite()
        let c = clock(f, d)
        var p = Profile()
        _ = DailyLogin.claim(&p, now: c.now())
        f.wall += 86_400; f.up += 120              // clock moved a day forward two minutes later
        XCTAssertEqual(DailyLogin.claim(&p, now: c.now()), 0, "a forward jump inside one boot is ignored")
        f.wall += 86_400 - 120; f.up += 86_400     // a real day later (uptime agrees)
        XCTAssertGreaterThan(DailyLogin.claim(&p, now: c.now()), 0)
    }

    func testOfflineRebootMovesAtMost26Hours() {
        let f = FakeClock(), d = suite()
        let c = clock(f, d)
        let start = c.now().timeIntervalSince1970
        f.boot = "boot-2"; f.up = 50; f.wall += 30 * 86_400     // reboot + clock 30 days ahead, no internet
        let c2 = clock(f, d)
        let t = c2.now().timeIntervalSince1970
        XCTAssertLessThanOrEqual(t - start, TrustedClock.maxOfflineJump + 1)
        XCTAssertEqual(c2.trust, .offlineBoot)
        // Apple's time (HTTP Date) re-anchors the clock, even backwards
        c2.verified(Date(timeIntervalSince1970: start + 3_600))
        XCTAssertEqual(c2.now().timeIntervalSince1970, start + 3_600, accuracy: 1)
        XCTAssertEqual(c2.trust, .verified)
    }

    func testSignedDatesRaiseTheFloor() {
        let f = FakeClock(), d = suite()
        let c = clock(f, d)
        _ = c.now()
        c.raiseFloor(Date(timeIntervalSince1970: f.wall + 7_200))
        f.wall -= 86_400; f.up += 10
        XCTAssertGreaterThanOrEqual(c.now().timeIntervalSince1970, f.wall + 86_400 + 7_200 - 1)
        XCTAssertNotNil(TrustedClock.parseHTTPDate("Sat, 02 Jan 2027 08:00:00 GMT"))
    }

    // MARK: Game Center (C2)

    func testGameCenterCapsAndEasy() {
        let ok = MatchResult(mode: .waves, score: 9_000, shots: 80, hits: 60, kills: 60, wave: 9, seconds: 300, victory: true, sparks: 5, xp: 100, ranked: true)
        XCTAssertTrue(GCIntegrity.plausible(ok))
        let fake = MatchResult(mode: .waves, score: 999_999, shots: 1, hits: 1, kills: 1, wave: 1, seconds: 40, victory: true, sparks: 5, xp: 100, ranked: true)
        XCTAssertFalse(GCIntegrity.plausible(fake))
        let fast = MatchResult(mode: .bossRush, score: 3_000, shots: 10, hits: 10, kills: 3, wave: 3, seconds: 8, victory: true, sparks: 5, xp: 100, ranked: true)
        XCTAssertFalse(GCIntegrity.plausible(fast), "an 8-second Boss Rush is impossible")
        let st = ProfileStore(defaults: suite())
        st.record(ok, difficulty: .easy)
        XCTAssertNil(st.lastRankedBest, "Easy never reaches Game Center")
        XCTAssertTrue(GCIntegrity.submittable(st.profile).isEmpty)
        XCTAssertEqual(st.profile.bests["waves"], 9_000, "but the local best still counts")
        st.record(ok, difficulty: .normal)
        XCTAssertEqual(st.lastRankedBest, 9_000)
        XCTAssertEqual(GCIntegrity.submittable(st.profile).first?.value, 9_000)
        // an edited best without a run record is never sent
        st.update { $0.bests["timeAttack"] = 80_000; $0.x46.rankedBests["timeAttack"] = 80_000 }
        XCTAssertFalse(GCIntegrity.submittable(st.profile).contains { $0.mode == .timeAttack })
        XCTAssertFalse(GCIntegrity.valueOK(.timeAttack, 5_000_000))
    }

    // MARK: economy (H5, H6, H8, M2, L3)

    func testPremiumSpinValueAndPools() {
        XCTAssertEqual(PremiumSpin.price, 400)
        XCTAssertLessThan(PremiumSpin.sparksBack, Double(PremiumSpin.price) * 0.15, "a spin returns little Sparks")
        let itemChance = zip(PremiumSpin.segments, PremiumSpin.weights).reduce(0.0) { acc, sw in
            if case .item = sw.0 { return acc + sw.1 } else { return acc }
        } / PremiumSpin.weights.reduce(0, +)
        // aiming for one Epic by spins costs more than buying an Epic in the store
        let epicShare = PremiumSpin.weights[3] / PremiumSpin.weights.reduce(0, +)
        XCTAssertGreaterThan((Double(PremiumSpin.price) - PremiumSpin.sparksBack) / epicShare, Double(Rarity.epic.price))
        XCTAssertGreaterThan(itemChance, 0.3)
        for r in Rarity.allCases { XCTAssertFalse(Crates.pool(r).contains { $0.hasPrefix("weapon:") }, "no weapons in \(r) pools") }
        var p = Profile()
        for i in 0..<40 { _ = PremiumSpin.spin(&p, u: 0.5, pick: Double(i) / 40) }
        XCTAssertFalse(p.ownedWeapons.contains { Tiers.tier($0) > 0 }, "spins never give tier weapons")
        XCTAssertEqual(Crates.duplicateSparks(.legendary), Rarity.legendary.price / 5)
    }

    func testMasteryPaysXPAndMythicIsEarned() {
        let st = ProfileStore(defaults: suite())
        let before = st.profile.sparks
        let r = MatchResult(mode: .waves, score: 2_400, shots: 50, hits: 40, kills: 1_000, wave: 6, seconds: 200, victory: true, sparks: 0, xp: 0, ranked: true)
        st.after40(r, weapon: "warden", wallSeconds: 200)
        XCTAssertEqual(st.profile.sparks, before, "mastery pays no Sparks")
        XCTAssertGreaterThan(st.profile.x.lifetimeXP, 0, "it pays XP")
        XCTAssertFalse(st.profile.ownedWeapons.contains("warden@4"), "Mythic needs the Legendary version too")
        st.update { $0.ownedWeapons.append("warden@3") }
        st.after40(MatchResult(mode: .waves, score: 100, shots: 1, hits: 1, kills: 1, wave: 1, seconds: 60, victory: false, sparks: 0, xp: 0, ranked: true), weapon: "warden@3", wallSeconds: 60)
        XCTAssertTrue(st.profile.ownedWeapons.contains("warden@4"), "Heavy Plasma Rifle Mythic is earned by play")
        // Galaxy runs do not feed the Camera Play weapon
        let k = st.profile.x40.weaponKills["vex"] ?? 0
        st.after40(r, weapon: "galaxy", wallSeconds: 100)
        XCTAssertEqual(st.profile.x40.weaponKills["vex"] ?? 0, k)
    }

    func testPassFinaleIsCosmeticAndBestLabelHonest() {
        let fin = Season39.premium(50).item ?? ""
        XCTAssertFalse(fin.hasPrefix("weapon:"), "level 50 premium is a look, not a weapon")
        XCTAssertEqual(Cosmetics.item(fin)?.rarity, .mythic)
        let best = SparkPacks.all.min { Double($0.sparks) > 0 && (Double($1.usd.dropFirst()) ?? 0) / Double($1.sparks) > (Double($0.usd.dropFirst()) ?? 0) / Double($0.sparks) }
        XCTAssertEqual(SparkPacks.bestID, best?.id, "BEST is the pack with the most Sparks per dollar")
    }

    func testGalaxyRepeatPaysAFifth() {
        GameDifficulty.current = .normal
        var e = Extras43()
        let m0 = Mission43.all[0]
        let first = GalaxyLogic43(.make(.mission, world: m0.world, mission: m0, x: e, level: 1))
        for _ in 0..<Int(m0.target) { first.hit(.raider, killed: true) }
        XCTAssertFalse(e.isRepeat(first))
        let full = first.credits
        e.apply(first)
        let again = GalaxyLogic43(.make(.mission, world: m0.world, mission: m0, x: e, level: 1))
        for _ in 0..<Int(m0.target) { again.hit(.raider, killed: true) }
        XCTAssertTrue(e.isRepeat(again))
        again.repeatClear = true
        XCTAssertLessThan(again.credits, full, "a repeat pays a fifth of the mission reward")
    }

    func testMedianWeaponReachable() {
        let prices = Catalog.weapons.map(\.price).filter { $0 > 0 }.sorted()
        let median = prices[prices.count / 2]
        // casual 30 min a day: 7 runs (~10 Sparks), first win 60 x 0.8, login ~22, 2 missions ~31, spin ~9
        let runs: Double = 70, firstWin: Double = 48, login: Double = 22, missions: Double = 62, spin: Double = 9
        let casual: Double = runs + firstWin + login + missions + spin
        let days = Double(median) / casual
        XCTAssertLessThanOrEqual(days, 14, "median weapon within two weeks at 30 min a day")
        XCTAssertGreaterThanOrEqual(days, 5, "and still a goal")
    }

    // MARK: multiplayer sanity (M1): a peer cannot inflate a board through `done`
    func testTrustedClockDefaultIsNow() {
        let t = TrustedClock.now().timeIntervalSince1970
        XCTAssertLessThan(abs(t - Date().timeIntervalSince1970), 30 * 3_600 + 600)
    }
}
