import XCTest
import SwiftUI
@testable import LumoTag

final class Build19Tests: XCTestCase {
    private func store() -> ProfileStore { ProfileStore(defaults: UserDefaults(suiteName: "lumotag.b19.\(UUID().uuidString)")!) }
    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    // MARK: crosshair colour + style apply and persist

    func testCrosshairColourAndStyleApplyLiveAndPersist() {
        let suite = "lumotag.b19.cross.\(UUID().uuidString)"
        let a = ProfileStore(defaults: UserDefaults(suiteName: suite)!)
        for c in CrosshairColors.all {
            a.profile.settings.crosshairColor = c
            XCTAssertEqual(LiveSettings.shared.value.crosshairColor, c, "the HUD crosshair follows the tap at once")
        }
        a.profile.settings.crosshair = .circle
        XCTAssertEqual(LiveSettings.shared.value.crosshair, .circle)
        a.profile.settings.crosshairColor = 0xFF4FD8
        // a fresh launch reads the saved choice
        let b = ProfileStore(defaults: UserDefaults(suiteName: suite)!)
        XCTAssertEqual(b.profile.settings.crosshairColor, 0xFF4FD8)
        XCTAssertEqual(b.profile.settings.crosshair, .circle)
        XCTAssertEqual(Set(CrosshairColors.all).count, CrosshairColors.all.count)
    }

    // MARK: Arabic text safety

    func testArabicDigitsAndTracking() {
        XCTAssertEqual(ArabicText.westernDigits("منظار ٤× و ١٢٠"), "منظار 4× و 120")
        XCTAssertEqual(ArabicText.tracking(5, for: "حفلة الضوء"), 0)
        XCTAssertEqual(ArabicText.tracking(5, for: "BABYLON AR"), 5)
        // build 26b: the far-sight add-on has an imaginary name (no scope / 4x wording)
        XCTAssertFalse(Attachment.scope4x.name.lowercased().contains("scope") || Attachment.scope4x.name.contains("4"))
    }

    // MARK: daily + weekly challenges

    func testFiveDailyMixedTiersAndThreeWeekly() {
        let d = DailyChallenge.forDay("2026-12-26")
        XCTAssertEqual(d.count, 5)
        XCTAssertEqual(Set(d.map(\.kind)).count, 5)
        XCTAssertEqual(d.map(\.tier), [.easy, .easy, .medium, .medium, .hard])
        XCTAssertEqual(d, DailyChallenge.forDay("2026-12-26"))
        let w = DailyChallenge.forWeek("2026-W52")
        XCTAssertEqual(w.count, 3)
        XCTAssertEqual(w.map(\.tier), [.medium, .hard, .elite])
        XCTAssertTrue(w.allSatisfy { $0.weekly })
        XCTAssertEqual(w.last?.cache, 1)
        // harder than before: every hard daily goal beats the old build-9 maximums
        XCTAssertGreaterThanOrEqual(DailyChallenge.table(.drones).goals[2], 160)
        XCTAssertGreaterThan(DailyChallenge.weeklyTable(.boss).goals[3], DailyChallenge.table(.boss).goals[2])
    }

    func testDailyAndWeeklyResetInLocalTime() {
        let s = store()
        let fri = date(2026, 12, 25, 23)    // Friday 23:00 local
        s.refreshDaily(today: fri)
        let day = s.profile.dailyDay, week = s.profile.weekKey
        // same day: nothing rolls over
        s.recordSolo(wave: 3, score: 100, drones: 10, bosses: 0, fired: 20, landed: 10)
        s.refreshDaily(today: date(2026, 12, 25, 23).addingTimeInterval(30 * 60))
        XCTAssertEqual(s.profile.dailyDay, day)
        XCTAssertEqual(s.profile.dailyBase.drones, 0)
        // after midnight: new day, same ISO week (Mon-Sun)
        s.refreshDaily(today: date(2026, 12, 26, 0).addingTimeInterval(60))
        XCTAssertNotEqual(s.profile.dailyDay, day)
        XCTAssertEqual(s.profile.dailyBase.drones, 10)
        XCTAssertEqual(s.profile.weekKey, week)
        XCTAssertEqual(s.profile.weekBase.drones, 0)
        // Monday: new week
        s.refreshDaily(today: date(2026, 12, 28, 9))
        XCTAssertNotEqual(s.profile.weekKey, week)
        XCTAssertEqual(s.profile.weekBase.drones, 10)
        XCTAssertTrue(s.profile.weekClaimed.isEmpty)
        // clocks
        XCTAssertEqual(ResetClock.nextDaily(after: date(2026, 12, 26, 15)), date(2026, 12, 27, 0))
        XCTAssertEqual(ResetClock.nextWeekly(after: date(2026, 12, 26, 15)), date(2026, 12, 28, 0))
        XCTAssertEqual(ResetClock.format(3 * 3600 + 5 * 60 + 9, ar: false), "03:05:09")
        XCTAssertEqual(ResetClock.format(2 * 86_400 + 5 * 3600, ar: false), "2d 05h")
    }

    func testChallengeProgressNumbersAndClaimOnce() {
        let s = store()
        s.refreshDaily(today: Date())
        let c = DailyChallenge(id: "t-drones", kind: .drones, goal: 40, reward: 70)
        XCTAssertEqual(s.dailyProgress(c), 0)
        XCTAssertEqual(c.progressText(0), "0/40")
        s.recordSolo(wave: 4, score: 300, drones: 25, bosses: 0, fired: 50, landed: 30)
        XCTAssertEqual(s.dailyProgress(c), 25)
        XCTAssertFalse(s.claimDaily(c))
        s.recordSolo(wave: 4, score: 300, drones: 25, bosses: 0, fired: 50, landed: 30)
        XCTAssertEqual(s.dailyProgress(c), 40)   // capped at the goal
        let before = s.profile.sparks
        XCTAssertTrue(s.claimDaily(c))
        XCTAssertEqual(s.profile.sparks, before + 70)
        XCTAssertFalse(s.claimDaily(c))
        // accuracy needs enough shots
        let acc = DailyChallenge(id: "t-acc", kind: .accuracy, goal: 50, reward: 70)
        XCTAssertEqual(s.dailyProgress(acc), 0, "100 shots is under the 120-shot minimum")
        s.recordSolo(wave: 1, score: 0, drones: 0, bosses: 0, fired: 100, landed: 70)
        XCTAssertEqual(s.dailyProgress(acc), 50)
        // weekly elite pays a cache too
        let w = DailyChallenge(id: "t-w", kind: .drones, goal: 10, reward: 1100, tier: .elite, weekly: true, cache: 1)
        let caches = s.profile.caches
        XCTAssertTrue(s.claimDaily(w))
        XCTAssertEqual(s.profile.caches, caches + 1)
        XCTAssertTrue(s.isClaimed(w))
    }

    // MARK: ranks

    func testTwelveRanksSteeperCurveAndOldSavesNotPaidTwice() {
        XCTAssertEqual(RankStep.ladder.count, 12)
        XCTAssertEqual(RankStep.ladder.last?.level, 60)
        XCTAssertEqual(Set(RankStep.ladder.map(\.symbol)).count, 12)
        XCTAssertEqual(Progression.cost(for: 5), 200 + 4 * 120, "early levels unchanged")
        XCTAssertGreaterThan(Progression.cost(for: 30), 200 + 29 * 120)
        // an old save that had been paid the first two old ranks (levels 1 and 5)
        let s = store()
        s.profile.modeWins["_rankPaid"] = 2
        s.profile.xp = Progression.totalXP(toLevel: 6)
        let paid = s.payRanks()
        XCTAssertEqual(paid, 0, "level-3 Uruk Scout sits below the old paid level 5, so nothing is paid twice")
        s.profile.xp = Progression.totalXP(toLevel: 8)
        XCTAssertEqual(s.payRanks(), 250)
        XCTAssertEqual(s.payRanks(), 0)
        XCTAssertEqual(Progression.xpToReach(level: 8, from: s.profile.xp), 0)
    }

    // MARK: wheel

    func testWheelOddsWeightedAndGiftsAreRealEarnableItems() {
        XCTAssertEqual(SpinReward.wheel.count, SpinReward.weights.count)
        XCTAssertEqual(SpinReward.weights.reduce(0, +), 1000)
        XCTAssertEqual((0..<SpinReward.wheel.count).map(SpinReward.percent).reduce(0, +), 100, accuracy: 0.001)
        // big prizes rare
        let big = SpinReward.wheel.indices.filter { if case .sparks(let n) = SpinReward.wheel[$0] { return n >= 250 }; return false }
        XCTAssertLessThanOrEqual(big.map(SpinReward.percent).reduce(0, +), 7.5)
        // sampled frequencies match the table
        var g = SeededRandom(seed: 77)
        var counts = [Int](repeating: 0, count: SpinReward.wheel.count)
        for _ in 0..<20_000 { counts[SpinReward.pick(using: &g)] += 1 }
        for i in counts.indices { XCTAssertEqual(Double(counts[i]) / 200, SpinReward.percent(i), accuracy: 1.2, "slice \(i)") }
        // a gift is something you didn't own, never Pro / shop
        var p = Profile()
        let note = ProfileStore.grantGift(.tracer, to: &p, using: &g)
        XCTAssertFalse(note.isEmpty)
        XCTAssertEqual(p.ownedColors.count, Array(BeamColor.starter).count + 1)
        XCTAssertTrue(p.ownedColors.allSatisfy { !$0.hasPrefix("pro_") })
        for _ in 0..<40 { _ = ProfileStore.grantGift(.look, to: &p, using: &g) }
        XCTAssertTrue(p.ownedSkins.allSatisfy { !WeaponSkin.by($0).isPremium })
        // everything owned: Sparks instead
        let s0 = p.sparks
        _ = ProfileStore.grantGift(.look, to: &p, using: &g)
        XCTAssertGreaterThanOrEqual(p.sparks, s0)
    }

    func testOneSpinPerLocalDay() {
        let s = store()
        var g = SeededRandom(seed: 3)
        let d = date(2026, 12, 26, 22)
        XCTAssertNotNil(s.spin(today: d, using: &g))
        XCTAssertNil(s.spin(today: d.addingTimeInterval(3600), using: &g))
        XCTAssertNotNil(s.spin(today: date(2026, 12, 27, 0).addingTimeInterval(60), using: &g))
    }

    // MARK: Sparks spending

    func testSparkSpendingNeedsEnoughAndIsExact() {
        let s = store()
        s.profile.sparks = 188
        XCTAssertEqual(SpendRule.after(balance: 188, cost: 120), 68)
        XCTAssertNil(SpendRule.after(balance: 100, cost: 120))
        let tracer = StoreItem(kind: .tracer(BeamColor.by("lapis")))
        XCTAssertFalse(s.buyWithSparks(tracer, price: 350), "not enough")
        XCTAssertEqual(s.profile.sparks, 188)
        s.profile.sparks = 1000
        XCTAssertTrue(s.buyWithSparks(tracer, price: 350))
        XCTAssertEqual(s.profile.sparks, 650)
        XCTAssertFalse(s.buyWithSparks(tracer, price: 350), "can't buy twice")
        XCTAssertEqual(s.profile.sparks, 650)
        // level locks hold in the store too
        let gold = StoreItem(kind: .finish(WeaponSkin.by("gold")))
        XCTAssertEqual(s.state(of: gold), .locked(20))
        XCTAssertFalse(s.buyWithSparks(gold, price: 1))
    }

    // MARK: Pro (looks only)

    func testProCatalogueMatchesProductsAndIsCosmeticOnly() {
        XCTAssertEqual(ProCatalog.sets.count, 10)
        XCTAssertEqual(ProCatalog.fx.count, 10)
        XCTAssertEqual(ProCatalog.charms.count, 10)
        XCTAssertEqual(Set(ProCatalog.products).count, 30)
        XCTAssertTrue(ProCatalog.products.allSatisfy { $0.hasPrefix("com.irqus.ar.") })
        XCTAssertTrue(PurchaseIDs.loadable.contains("com.irqus.ar.weapon.comet"))
        XCTAssertEqual(PurchaseIDs.title("com.irqus.ar.fx.glacier"), ProCatalog.fx.first { $0.key == "glacier" }!.name)
        // every set finish has its own animated pattern, every Pro id resolves
        XCTAssertEqual(Set(ProCatalog.finishes.map(\.pattern)).count, 10)
        XCTAssertTrue(ProCatalog.finishes.allSatisfy { $0.pattern.animated && $0.isPremium && $0.isPro })
        XCTAssertTrue(ProCatalog.sets.allSatisfy { WeaponSkin.by($0.finishID!).id == $0.finishID })
        XCTAssertEqual(BeamColor.by("pro_comet").hex, ProCatalog.sets[0].b)
        // no stat changes: the weapons list is the same, Pro is never a Blaster
        XCTAssertFalse(Blaster.all.contains { $0.id.hasPrefix("pro_") })
        // build 25: Pro sets are bought with Sparks only (no real-money unlocks)
        let s = store()
        s.profile.sparks = 999_999; s.profile.xp = 5_000_000
        let set = StoreItem(kind: .proSet(ProCatalog.sets[0]))
        XCTAssertEqual(s.state(of: set), .buy(SparkStore25.price(product: "com.irqus.ar.weapon.comet")))
        XCTAssertEqual(s.state(of: set), .buy(3_500))
        XCTAssertFalse(s.buyColor(BeamColor.by("pro_comet")))
        let old = ProCatalog.owns
        ProCatalog.owns = { $0 == "com.irqus.ar.weapon.comet" }
        defer { ProCatalog.owns = old }
        XCTAssertEqual(s.state(of: set), .owned)
        s.equip(set)
        XCTAssertEqual(s.skin(for: s.blaster).id, "pro_comet")
        XCTAssertEqual(s.profile.colorID, "pro_comet")
        XCTAssertEqual(s.profile.tagEffect, "pro_comet")
        XCTAssertEqual(s.profile.charmID, "pro_comet")
        XCTAssertEqual(ProCatalog.muzzle(forFinish: "pro_comet"), ProCatalog.sets[0].b)
        XCTAssertFalse(ProCatalog.sets[0].contents.isEmpty)
    }

    func testHarderPrices() {
        XCTAssertEqual(Blaster.tuneCost(next: 1), 250)
        XCTAssertEqual(Blaster.tuneCost(next: 4), 1500)
        XCTAssertGreaterThanOrEqual(Attachment.scope4x.price, 700)
        XCTAssertEqual(Blaster.by("sniper").unlockLevel, 12)
        XCTAssertGreaterThan(WeaponSkin.by("gold").price, 2000)
        XCTAssertEqual(ProfileStore.colorPrice(BeamColor.by("rose")), Economy.tracerPrice)
    }

    func testFeaturedOffersRotateDailyWithDiscount() {
        let a = StoreCatalog.featured(day: "2026-12-26")
        XCTAssertEqual(a.count, 3)
        XCTAssertTrue(a[0].item.isPro)
        XCTAssertNil(a[0].deal)
        for o in a.dropFirst() { XCTAssertEqual(o.deal, StoreCatalog.dealPrice(for: o.item)); XCTAssertLessThan(o.deal!, StoreCatalog.basePrice(o.item)) }
        XCTAssertEqual(a.map(\.id), StoreCatalog.featured(day: "2026-12-26").map(\.id))
    }

    func testOnlyTopBackdropAnimates() {
        let st = BackdropStack.shared
        let a = st.push(), b = st.push()
        XCTAssertFalse(st.animates(a))
        XCTAssertTrue(st.animates(b))
        st.cover()
        XCTAssertFalse(st.animates(b))
        st.uncover()
        st.pop(b)
        XCTAssertTrue(st.animates(a))
        st.pop(a)
    }
}
