import XCTest
import SwiftUI
@testable import LumoTag

final class Build20Tests: XCTestCase {
    private func store() -> ProfileStore { ProfileStore(defaults: UserDefaults(suiteName: "lumotag.b20.\(UUID().uuidString)")!) }

    private var allItems: [StoreItem] {
        var a = StoreCatalog.finishes + StoreCatalog.tracers + StoreCatalog.effects + StoreCatalog.charms
        a += StoreCatalog.proSets + StoreCatalog.proEffects + StoreCatalog.proCharms
        for k in LookKind.allCases { a += StoreCatalog.looks(k) }
        a += WeaponSkin.all.filter { $0.isPro }.map { StoreItem(kind: .finish($0)) }
        return a
    }

    // MARK: previews

    func testEveryCosmeticHasAPreviewRenderer() {
        let cur = BeamColor.by("cyan")
        for it in allItems {
            let r = CosmeticPreview.renderer(it)
            XCTAssertNotNil(r, "no preview for \(it.id)")
            let s = CosmeticPreview.spec(it, current: cur)
            switch it.kind {
            case .tracer(let c): XCTAssertEqual(s.tracer.id, c.id)
            case .effect(let e): XCTAssertEqual(s.effect, e)
            case .proEffect: XCTAssertNotNil(s.proEffect, it.id)
            case .proSet:
                XCTAssertNotNil(s.finish, it.id); XCTAssertNotNil(s.proEffect, it.id); XCTAssertNotNil(s.charm, it.id); XCTAssertNotNil(s.muzzle, it.id)
                XCTAssertEqual(CosmeticPreview.captions(it).count, 5)
            case .finish(let f): XCTAssertEqual(s.finish?.id, f.id)
            case .charm(let c): XCTAssertEqual(s.charm?.id, c.id)
            case .look(let l): XCTAssertEqual(s.look?.id, l.id)
            }
        }
        XCTAssertGreaterThan(allItems.count, 80)
    }

    func testTryItNeverGrantsOwnership() {
        let s = store()
        let before = s.profile
        for it in allItems {
            _ = CosmeticPreview.spec(it, current: BeamColor.by(s.profile.colorID))
            var t = TryItSession(itemID: it.id, started: 100)
            t.shots += 5
            XCTAssertFalse(t.over(now: 105))
            XCTAssertTrue(t.over(now: 100 + TryItSession.seconds))
        }
        XCTAssertEqual(s.profile, before, "trying items must not change the profile")
        XCTAssertEqual(TryItSession.seconds, 15)   // build 22: 15 s
    }

    // MARK: challenges

    func testClaimPaysOnceAndCountsStreak() {
        let s = store()
        s.refreshDaily(today: Date())
        let c = DailyChallenge(id: "x-drones", kind: .drones, goal: 10, reward: 70)
        s.recordSolo(wave: 3, score: 100, drones: 12, bosses: 0, fired: 20, landed: 12)
        let before = s.profile.sparks
        let r = s.claimChallenge(c, today: "2026-12-26")
        XCTAssertNotNil(r)
        XCTAssertEqual(s.profile.sparks, before + 70)
        XCTAssertNil(s.claimChallenge(c, today: "2026-12-26"), "no double claim")
        XCTAssertEqual(s.profile.sparks, before + 70)
        XCTAssertEqual(s.profile.chStreak, 1)
    }

    func testRerollOncePerDayAndNotWhenDone() {
        let s = store()
        s.refreshDaily(today: Date())
        XCTAssertTrue(s.canReroll)
        let first = s.dailyChallenges
        let pick = first[0]
        XCTAssertTrue(s.reroll(pick))
        XCTAssertFalse(s.canReroll)
        let after = s.dailyChallenges
        XCTAssertEqual(after.count, 5)
        XCTAssertEqual(Set(after.map(\.kind)).count, 5, "the new challenge is a different kind")
        XCTAssertFalse(after.contains { $0.kind == pick.kind })
        XCTAssertEqual(after[0].tier, pick.tier)
        XCTAssertFalse(s.reroll(after[1]), "only one reroll a day")
        // a new day gives a new reroll
        s.profile.reroll = "2000-01-01|drones|wave"
        XCTAssertTrue(s.canReroll)
    }

    func testStreakGrowsOnConsecutiveDaysAndResets() {
        let s = store()
        XCTAssertNil(s.bumpStreak(today: "2026-12-01"))
        XCTAssertEqual(s.profile.chStreak, 1)
        s.bumpStreak(today: "2026-12-01")   // same day: no change
        XCTAssertEqual(s.profile.chStreak, 1)
        s.bumpStreak(today: "2026-12-02")
        let sp = s.profile.sparks
        let r = s.bumpStreak(today: "2026-12-03")   // day 3 milestone
        XCTAssertEqual(s.profile.chStreak, 3)
        XCTAssertEqual(r?.sparks, 150)
        XCTAssertEqual(s.profile.sparks, sp + 150)
        XCTAssertEqual(s.streakNow(today: "2026-12-04"), 3, "yesterday counts")
        XCTAssertEqual(s.streakNow(today: "2026-12-05"), 0, "a missed day resets it")
        s.bumpStreak(today: "2026-12-06")
        XCTAssertEqual(s.profile.chStreak, 1)
        XCTAssertEqual(StreakRules.reward(day: 7)?.cache, 1)
        XCTAssertNil(StreakRules.reward(day: 5))
        XCTAssertTrue(StreakRules.isNextDay("2026-12-31", "2027-01-01"))
    }

    func testRankRewardsAndCelebrationOnce() {
        let s = store()
        XCTAssertNil(s.rankToCelebrate(), "old saves start at their rank")
        s.profile.xp = Progression.totalXP(toLevel: 5)
        let r = s.rankToCelebrate()
        XCTAssertEqual(r?.level, 5)
        if let r { s.markRankSeen(r) }
        XCTAssertNil(s.rankToCelebrate())
        for step in RankStep.ladder {
            XCTAssertTrue(step.rewards.contains { $0.kind == .title })
            XCTAssertTrue(PlayerTitle.all.contains { $0.id == step.titleID })
        }
        XCTAssertEqual(PlayerTitle.current(Profile(), chosen: nil).id, "recruit")
    }

    // MARK: live store

    func testTodaysPicksDeterministicNotOwnedDiscountBounded() {
        let s = store()
        let a = LiveOps.picks(day: "2026-12-26", store: s)
        XCTAssertTrue((1...LiveOps.picksCount).contains(a.count), "build 21: only buyable-now picks, no look-alike names")
        XCTAssertEqual(a.map(\.id), LiveOps.picks(day: "2026-12-26", store: s).map(\.id))
        XCTAssertNotEqual(a.map(\.id), LiveOps.picks(day: "2026-12-27", store: s).map(\.id))
        for o in a {
            XCTAssertFalse(o.item.isPro)
            let base = StoreCatalog.basePrice(o.item)
            let off = 100 - Double(o.deal ?? base) * 100 / Double(base)
            XCTAssertGreaterThanOrEqual(off, Double(LiveOps.minOff) - 1)
            XCTAssertLessThanOrEqual(off, Double(LiveOps.maxOff) + 1)
        }
        // owned items are never offered
        for o in a { if case .finish(let f) = o.item.kind { s.profile.ownedSkins.append(f.id) } }
        for o in a { if case .look(let l) = o.item.kind { s.profile.ownedLooks.append(l.id) } }
        for o in a { if case .charm(let c) = o.item.kind { s.profile.ownedCharms.append(c.id) } }
        for o in a { if case .effect(let e) = o.item.kind { s.profile.ownedEffects.append(e.rawValue) } }
        for o in a { if case .tracer(let c) = o.item.kind { s.profile.ownedColors.append(c.id) } }
        let b = LiveOps.picks(day: "2026-12-26", store: s)
        XCTAssertTrue(Set(a.map(\.id)).isDisjoint(with: Set(b.map(\.id))))
        for d in 0..<50 { let x = LiveOps.discount("i\(d)", day: "d", player: "p"); XCTAssertTrue((10...40).contains(x)); XCTAssertEqual(x % 5, 0) }
    }

    // MARK: looks

    func testLooksNeedGoalThenSparksProOnlyViaSet() {
        let s = store()
        let hard = LookCatalog.frames.first { $0.id == "fr_bronze" }!
        s.profile.sparks = 100_000
        XCTAssertFalse(s.buyLook(hard), "goal not met")
        s.profile.stats.drones = 300
        XCTAssertTrue(s.buyLook(hard))
        XCTAssertFalse(s.buyLook(hard), "already owned")
        s.equipLook(hard)
        XCTAssertEqual(s.equippedLook(.frame)?.id, "fr_bronze")
        let starter = LookCatalog.avatars[0]
        XCTAssertEqual(starter.req, .none)
        XCTAssertLessThan(starter.price, 200)
        let pro = LookCatalog.backgrounds.first { $0.isPro }!
        XCTAssertFalse(s.buyLook(pro))
        XCTAssertTrue(LookCatalog.all.filter(\.isPro).allSatisfy { ProCatalog.products.contains($0.product!) }, "no new purchases")
        XCTAssertGreaterThanOrEqual(LookCatalog.all.filter { !$0.isPro }.map(\.price).max() ?? 0, 8000, "best free ones take real play")
    }

    // MARK: results, shots, hit overlay, clock

    func testCountUpAndHurtRules() {
        XCTAssertEqual(CountUp.partial("62%", 0.5), "31%")
        XCTAssertEqual(CountUp.partial("2/3", 1), "2/3")
        XCTAssertEqual(CountUp.partial("550", 0), "0")
        XCTAssertEqual(CountUp.partial("—", 0.3), "—")
        XCTAssertEqual(HurtRule.cracks(hpFrac: 1), 0)
        XCTAssertEqual(HurtRule.cracks(hpFrac: 0.7), 0)
        XCTAssertEqual(HurtRule.cracks(hpFrac: 0), 9)
        XCTAssertTrue(HurtRule.lowPulse(hpFrac: 0.2))
        XCTAssertFalse(HurtRule.lowPulse(hpFrac: 0))
        XCTAssertLessThan(ShotLook.coreWidth, 0.5)
        XCTAssertLessThanOrEqual(ShotLook.life, 0.08)
        XCTAssertEqual(ShotLook.scorchCool, 2, accuracy: 0.01)
        XCTAssertGreaterThan(ShotLook.distanceVolume(1), ShotLook.distanceVolume(8))
        XCTAssertGreaterThanOrEqual(ShotLook.distanceVolume(30), 0.25)
    }

    func testClockRollbackBlocksSpinAndDailyRoll() {
        let s = store()
        let cal = Calendar.current
        let d1 = cal.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 12))!
        let d0 = cal.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12))!
        s.refreshDaily(today: d1)
        XCTAssertEqual(s.profile.dailyDay, "2026-12-26")
        s.refreshDaily(today: d0)
        XCTAssertEqual(s.profile.dailyDay, "2026-12-26", "turning the date back does not reopen a day")
        XCTAssertFalse(s.canSpin(today: d0))
        XCTAssertTrue(ClockGuard.rolledBack(today: "2026-12-25", maxSeen: ClockGuard.dayNumber("2026-12-26")))
        XCTAssertFalse(ClockGuard.rolledBack(today: "2027-01-01", maxSeen: ClockGuard.dayNumber("2026-12-31")))
    }
}
