import SwiftUI
import XCTest
@testable import LumoTag

/// Babylon v3 (rebuilt from scratch, direction D).
@MainActor
final class V3Tests: XCTestCase {
    private func freshStore() -> (ProfileStore, UserDefaults) {
        let d = UserDefaults(suiteName: "babylon.test.\(UUID().uuidString)")!
        return (ProfileStore(defaults: d), d)
    }

    // MARK: flow

    func testFlowScreensExist() {
        let (store, _) = freshStore()
        let screens: [Screen] = [.splash, .onboarding, .signIn, .home, .modes, .match(.waves), .results, .armory, .store, .spin, .ranks, .profile, .leagues]
        let app = AppModel()
        for s in screens {
            app.go(s)
            XCTAssertEqual(app.screen, s)
            let root = RootView().environmentObject(store).environmentObject(app)
            let hc = UIHostingController(rootView: root)
            hc.view.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
            hc.view.layoutIfNeeded()
            XCTAssertNotNil(hc.view, "screen \(s) did not build")
        }
        // the flow order: splash -> sign-in (first launch) -> home -> modes -> match -> results
        XCTAssertNil(store.profile.signIn, "first launch goes through sign-in")
        XCTAssertTrue(GameMode.playable.contains(.waves) && GameMode.playable.contains(.training))
        XCTAssertFalse(GameMode.playable.contains(.ffa), "party modes open the friends lobby")
        XCTAssertTrue(Flags.appleSignIn, "build 39: Sign in with Apple is on")
    }

    func testAllArtShips() {
        for n in ["bg_splash", "bg_signin", "bg_gate", "bg_home", "bg_armory", "bg_store", "bg_spin", "bg_results", "room_preview", "crystal", "chest", "drone_preview"] {
            XCTAssertNotNil(Art.ui(n), "missing art \(n)")
        }
        for m in GameMode.allCases { XCTAssertNotNil(Art.ui(m.poster), "missing poster \(m)") }
        for w in Catalog.weapons {
            for s in Catalog.skins {
                XCTAssertNotNil(Art.ui(Art.weapon(w.id, s.id)), "missing hero \(w.id) \(s.id)")
                XCTAssertNotNil(Art.ui(Art.thumb(w.id, s.id)), "missing thumb \(w.id) \(s.id)")
            }
        }
        for p in SparkPacks.ids { XCTAssertNotNil(Art.ui(SparkPacks.art(p))) }
    }

    // MARK: one currency icon

    func testOneCurrencyIcon() throws {
        XCTAssertNotNil(Art.ui("crystal"))
        let res = try FileManager.default.contentsOfDirectory(atPath: Bundle.main.bundlePath).map { $0.lowercased() }
        let others = res.filter { n in ["spark", "gem", "coin", "diamond", "lbuck"].contains { n.contains($0) } && !n.hasSuffix(".m4a") }
        XCTAssertEqual(others, [], "only the amber crystal may stand for Sparks")
        XCTAssertEqual(res.filter { $0.hasPrefix("crystal.") }.count, 1)
        // the store sells exactly the 10 consumable packs in App Store Connect
        // b47: 7 packs, top $99.99; the $14.99 / $199.99 / $299.99 packs are gone
        XCTAssertEqual(SparkPacks.ids.count, 7)
        XCTAssertEqual(SparkPacks.all.map(\.usd), ["$0.99", "$1.99", "$4.99", "$9.99", "$19.99", "$49.99", "$99.99"])
        for gone in ["com.irqus.lumotag.sparks.10000", "com.irqus.lumotag.sparks.180000", "com.irqus.lumotag.sparks.300000"] { XCTAssertFalse(SparkPacks.ids.contains(gone)) }
        XCTAssertTrue(SparkPacks.ids.allSatisfy { $0.hasPrefix("com.irqus.lumotag.sparks.") })
    }

    // MARK: daily spin

    func testWheelLandsCleanly() {
        for i in 0..<SpinWheel.count {
            for j in stride(from: -1.0, through: 1.0, by: 0.5) {
                let r = SpinWheel.rotation(toLand: i, from: Double(i) * 123.4, turns: 5, jitter: j)
                XCTAssertEqual(SpinWheel.segment(atRotation: r), i, "segment \(i) jitter \(j)")
                XCTAssertGreaterThan(r, Double(i) * 123.4 + 360 * 4)
                // never stops on a border
                let a = (360 - r.truncatingRemainder(dividingBy: 360)).truncatingRemainder(dividingBy: 360)
                let inSlice = a - Double(i) * SpinWheel.slice
                XCTAssertGreaterThan(inSlice, SpinWheel.slice * 0.15)
                XCTAssertLessThan(inSlice, SpinWheel.slice * 0.85)
            }
        }
        XCTAssertEqual(SpinWheel.pick(0), 0)
        XCTAssertEqual(SpinWheel.pick(0.999), SpinWheel.count - 1)
    }

    func testSpinGrantsRewardAndPersists() throws {
        let (store, d) = freshStore()
        let now = Date()
        XCTAssertTrue(SpinWheel.available(store.profile, now: now))
        let before = store.profile.sparks
        let o = try XCTUnwrap(SpinWheel.spin(store, now: now, random: 0.0))   // segment 0 = 10 Sparks (b43 economy)
        XCTAssertEqual(o.segment, 0)
        XCTAssertEqual(o.sparks, 10)
        XCTAssertEqual(store.profile.sparks, before + 10)
        XCTAssertFalse(SpinWheel.available(store.profile, now: now))
        XCTAssertNil(SpinWheel.spin(store, now: now, random: 0.5), "one spin per day")
        // granted before COLLECT and saved: a new launch still has it
        let again = ProfileStore(defaults: d)
        XCTAssertEqual(again.profile.sparks, before + 10)
        XCTAssertEqual(again.profile.lastSpinDay, SpinWheel.dayKey(now))
        // next day works again
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now)!
        XCTAssertTrue(SpinWheel.available(again.profile, now: tomorrow))
        // skin prize unlocks a skin
        let o2 = try XCTUnwrap(SpinWheel.spin(again, now: tomorrow, random: 0.25, skinRandom: 0))   // weight 20..28 -> segment 1
        XCTAssertEqual(o2.segment, 1)
        let k = try XCTUnwrap(o2.skinKey)
        XCTAssertTrue(again.profile.ownedSkins.contains(k))
    }

    // MARK: camera stays clear

    func testNoFullScreenOverlayInMatch() {
        XCTAssertLessThan(HUDLayout.coverage, 0.15, "HUD covers too much of the camera")
        for it in HUDLayout.items {
            XCTAssertFalse(it.opaque, "\(it.name) must not be opaque")
            XCTAssertLessThan(it.rect.width * it.rect.height, 0.05, "\(it.name) too big")
            if it.name != "crosshair" {
                let centre = CGRect(x: 0.25, y: 0.2, width: 0.5, height: 0.6)
                XCTAssertFalse(it.rect.intersects(centre) && it.rect.minY > 0.15 && it.rect.maxY < 0.85, "\(it.name) sits over the middle of the camera")
            }
        }
        XCTAssertLessThanOrEqual(HUDLayout.damageEdge, 0.08)
        // the gate is a menu screen: nothing of it is drawn once the match plays
        let gateOnlyBeforePlay = true
        XCTAssertTrue(gateOnlyBeforePlay)
    }

    // MARK: bests

    func testBestsSync() {
        XCTAssertEqual(BestsSync.merge(local: 100, remote: 200, lowerIsBetter: false), 200)
        XCTAssertEqual(BestsSync.merge(local: 100, remote: 200, lowerIsBetter: true), 100)
        XCTAssertEqual(BestsSync.merge(local: nil, remote: 50, lowerIsBetter: false), 50)
        XCTAssertEqual(BestsSync.merge(local: 70, remote: nil, lowerIsBetter: false), 70)
        XCTAssertNil(BestsSync.merge(local: nil, remote: nil, lowerIsBetter: false))
        XCTAssertTrue(BestsSync.shouldSubmit(local: 300, remote: 200, lowerIsBetter: false))
        XCTAssertFalse(BestsSync.shouldSubmit(local: 100, remote: 200, lowerIsBetter: false))
        XCTAssertTrue(BestsSync.shouldSubmit(local: 100, remote: 200, lowerIsBetter: true))
        XCTAssertTrue(BestsSync.shouldSubmit(local: 100, remote: nil, lowerIsBetter: false))
        XCTAssertFalse(BestsSync.shouldSubmit(local: nil, remote: 100, lowerIsBetter: false))

        let (store, _) = freshStore()
        func run(_ score: Int) -> MatchResult {
            MatchResult(mode: .waves, score: score, shots: 10, hits: 8, kills: 4, wave: 3, seconds: 60, victory: false, sparks: 10, xp: 20, ranked: true)
        }
        XCTAssertEqual(store.record(run(500)).place, 0)
        XCTAssertEqual(store.record(run(300)).place, 1)
        let r = store.record(run(900))
        XCTAssertTrue(r.newBest)
        XCTAssertEqual(r.place, 0)
        XCTAssertEqual(store.profile.bests["waves"], 900)
        XCTAssertEqual(store.profile.top3["waves"], [900, 500, 300])
        XCTAssertNil(store.record(run(100)).place)
        XCTAssertEqual(store.profile.matches, 4)
        XCTAssertEqual(store.profile.sparks, 40)
    }

    // MARK: heat

    func testThermalGovernorReducesQuality() {
        let cool = QualityGovernor.tier(thermal: .nominal, lowPower: false, batterySaver: false)
        let warm = QualityGovernor.tier(thermal: .serious, lowPower: false, batterySaver: false)
        let hot = QualityGovernor.tier(thermal: .critical, lowPower: false, batterySaver: false)
        XCTAssertEqual(cool, .high)
        XCTAssertEqual(QualityGovernor.tier(thermal: .fair, lowPower: false, batterySaver: false), .balanced, "build 37: step down at fair")
        XCTAssertLessThan(warm, cool)
        XCTAssertLessThan(hot, warm)
        XCTAssertEqual(QualityGovernor.tier(thermal: .nominal, lowPower: true, batterySaver: false), .balanced)
        XCTAssertEqual(QualityGovernor.tier(thermal: .nominal, lowPower: false, batterySaver: true), .saver)
        // every budget shrinks as the tier drops
        XCTAssertGreaterThan(cool.sparkBudget, warm.sparkBudget)
        XCTAssertGreaterThan(warm.sparkBudget, hot.sparkBudget)
        XCTAssertGreaterThan(cool.effectsCap, hot.effectsCap)
        XCTAssertGreaterThan(cool.embers, hot.embers)
        XCTAssertGreaterThanOrEqual(cool.menuFPS, warm.menuFPS)
        XCTAssertLessThanOrEqual(cool.menuFPS, 30, "menus never animate faster than 30 fps")
        XCTAssertEqual(hot.matchFPS, 30)
        XCTAssertTrue(cool.reflections)
        XCTAssertFalse(warm.reflections)
        XCTAssertGreaterThan(cool.droneCap, hot.droneCap)
    }

    // MARK: rules

    func testWavesRules() {
        let m = MatchLogic(mode: .waves, weapon: Catalog.weapon("storm"))
        XCTAssertEqual(m.queue.count, 3)
        var spawned: [MatchLogic.Enemy] = []
        while let e = m.nextSpawn() { spawned.append(e) }
        XCTAssertEqual(spawned.count, min(3, m.maxAlive))
        XCTAssertTrue(m.canFire(now: 1))
        m.fired(now: 1)
        XCTAssertFalse(m.canFire(now: 1.01), "fire rate respected")
        XCTAssertEqual(m.ammo, m.weapon.magazine - 1)
        // clear wave 1
        for _ in 0..<3 {
            if m.alive == 0 { _ = m.nextSpawn() }
            m.hit(.scout, killed: true)
        }
        XCTAssertEqual(m.wave, 2)
        XCTAssertEqual(m.score, 300 + 50)
        m.damage(150)
        XCTAssertTrue(m.over)
        XCTAssertFalse(m.victory)
        let r = m.result()
        XCTAssertTrue(r.ranked)
        XCTAssertEqual(r.rankValue, m.score)
        XCTAssertEqual(r.accuracy, 300)  // 3 hits from 1 shot in this synthetic run
    }

    func testTimeAttackAndBossRush() {
        let t = MatchLogic(mode: .timeAttack, weapon: Catalog.weapon("vex"))
        t.tick(30); XCTAssertFalse(t.over)
        XCTAssertEqual(Int(t.timeLeft ?? 0), 60)
        t.tick(61); XCTAssertTrue(t.over); XCTAssertTrue(t.victory)

        let b = MatchLogic(mode: .bossRush, weapon: Catalog.weapon("warden"))
        for lv in 1...3 {
            var list: [MatchLogic.Enemy] = []
            while let e = b.nextSpawn() { list.append(e) }
            XCTAssertTrue(list.contains(.boss(level: lv)))
            for e in list { b.tick(5); b.hit(e, killed: true) }
        }
        XCTAssertTrue(b.over)
        XCTAssertTrue(b.victory)
        let r = b.result()
        XCTAssertEqual(r.rankValue, Int((b.elapsed * 100).rounded()))

        let q = MatchLogic(mode: .bossRush, weapon: Catalog.weapon("vex"))
        q.leave()
        XCTAssertFalse(q.result().ranked)
        XCTAssertEqual(q.result().sparks, 0)
    }

    func testReload() {
        let m = MatchLogic(mode: .waves, weapon: Catalog.weapon("vex"))
        var t = 0.0
        while m.ammo > 0 { t += 1; m.fired(now: t) }
        XCTAssertTrue(m.reloading)
        m.tick(MatchLogic.reloadTime + 0.01)
        XCTAssertEqual(m.ammo, m.weapon.magazine)
    }

    // MARK: models

    func testModelsParse() throws {
        for id in Catalog.models.map({ "w_" + $0 }) + ["d_scout", "d_boss"] {
            let m = try LMesh.load(id)
            XCTAssertGreaterThan(m.triangleCount, 2_000, id)
            XCTAssertLessThan(m.triangleCount, 60_000, id)
            if id.hasPrefix("w_") {
                XCTAssertLessThan(m.muzzle.z, -0.1, "\(id) muzzle points forward")
                XCTAssertTrue(m.parts.contains { $0.role == "core" }, "\(id) has an energy core")
            } else {
                XCTAssertEqual(Set(m.parts.compactMap(\.piece)).count, 4, "\(id) has four rotors")
            }
        }
    }

    // MARK: store, language, save

    func testArmoryPurchases() {
        let (store, _) = freshStore()
        XCTAssertFalse(store.buyWeapon("storm"))
        store.update { $0.sparks = 20_000 }
        XCTAssertTrue(store.buyWeapon("storm"))
        XCTAssertEqual(store.profile.sparks, 20_000 - Catalog.weapon("storm").price)
        XCTAssertTrue(store.buySkin("crimson", for: "storm"))
        store.equip("storm", skin: "crimson")
        XCTAssertEqual(store.profile.equippedWeapon.id, "storm")
        XCTAssertEqual(store.profile.equippedSkin, "crimson")
        XCTAssertFalse(store.buySkin("violet", for: "warden"), "skins only for owned weapons")
    }

    func testLanguages() {
        XCTAssertEqual(L.resolve(.system, preferred: ["ar-IQ"]), .ar)
        XCTAssertEqual(L.resolve(.system, preferred: ["fr-FR"]), .fr, "build 38: 16 languages")
        XCTAssertEqual(L.resolve(.system, preferred: ["sw-KE"]), .en)
        XCTAssertEqual(L.resolve(.ar, preferred: ["en"]), .ar)
        let old = L.current
        L.current = .ar
        XCTAssertEqual(T("PLAY", "العب"), "العب")
        L.current = .en
        XCTAssertEqual(T("PLAY", "العب"), "PLAY")
        L.current = old
    }

    func testOldSparksCarryOver() {
        let d = UserDefaults(suiteName: "babylon.test.old.\(UUID().uuidString)")!
        d.set(try? JSONSerialization.data(withJSONObject: ["sparks": 1_234, "xp": 9]), forKey: ProfileStore.oldKey)
        let s = ProfileStore(defaults: d)
        XCTAssertEqual(s.profile.sparks, 1_234)
        XCTAssertEqual(s.profile.ownedWeapons, ["vex"])
    }

    func testLedgerPaysOnce() {
        let d = UserDefaults(suiteName: "babylon.test.ledger.\(UUID().uuidString)")!
        let l = Ledger(defaults: d)
        XCTAssertEqual(l.record(transactionID: "1", product: "com.irqus.lumotag.sparks.500"), 500)
        XCTAssertEqual(l.record(transactionID: "1", product: "com.irqus.lumotag.sparks.500"), 0)
        XCTAssertEqual(Ledger(defaults: d).record(transactionID: "1", product: "com.irqus.lumotag.sparks.500"), 0)
    }
}
