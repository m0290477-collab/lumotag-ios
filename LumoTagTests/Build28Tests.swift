import XCTest
import simd
@testable import LumoTag

/// Build 28: straight hitscan (30 m / 100 m), kill-streak abilities, callouts, HUD layout editor persistence,
/// Spark packs, emotes, weapons, daily spin outcomes, Online removed from play, Armory families.
final class Build28Tests: XCTestCase {

    // MARK: straight shots

    private func straightHit(at dist: Float) -> Float? {
        let o = SIMD3<Float>(0, 1.4, 0)
        let fwd = simd_normalize(SIMD3<Float>(0.3, -0.05, -1))
        let target = o + fwd * dist
        let center = Straight28.testPoint(target)
        XCTAssertEqual(center, target, "no drop / drift applied")
        return ArenaCore.rayHit(origin: o, dir: fwd, center: center, radius: 0.05)
    }

    func testStraightShotAt30m() {
        let t = straightHit(at: 30)
        XCTAssertNotNil(t)
        XCTAssertEqual(t ?? 0, 30, accuracy: 0.06)
    }

    func testStraightShotAt100m() {
        let t = straightHit(at: 100)
        XCTAssertNotNil(t, "hitscan reaches 100 m")
        XCTAssertEqual(t ?? 0, 100, accuracy: 0.06)
    }

    func testBeamEndsExactlyOnCrosshairRay() {
        let o = SIMD3<Float>(0.2, 1.3, -0.1), d = simd_normalize(SIMD3<Float>(-0.4, 0.1, -1))
        for dist: Float in [3, 30, 100] {
            let e = Straight28.end(origin: o, dir: d, hit: dist)
            XCTAssertLessThan(Straight28.offRay(e, origin: o, dir: d), 0.0005)
            XCTAssertEqual(simd_distance(e, o), dist, accuracy: 0.01)
        }
        XCTAssertEqual(simd_distance(Straight28.end(origin: o, dir: d, hit: nil), o), Straight28.missLength, accuracy: 0.01)
    }

    func testOnlyMultiPelletWeaponsSpread() {
        XCTAssertEqual(Straight28.cone(pellets: 1, spread: 0.05), 0)
        XCTAssertGreaterThan(Straight28.cone(pellets: 6, spread: 0.05), 0)
        // a single-pellet shot that is slightly off a 100 m target misses (no magnetism beyond the radius)
        let o = SIMD3<Float>(0, 0, 0)
        XCTAssertNil(ArenaCore.rayHit(origin: o, dir: SIMD3<Float>(0, 0, -1), center: SIMD3<Float>(0.2, 0, -100), radius: 0.05))
    }

    // MARK: kill streak

    func testAbilityEveryTenKills() {
        var s = KillStreak28()
        for _ in 0..<9 { XCTAssertNil(s.kill(roll: 0.3)) }
        XCTAssertEqual(s.kills, 9)
        let a = s.kill(roll: 0.3)
        XCTAssertNotNil(a)
        XCTAssertEqual(s.kills, 0)
        XCTAssertEqual(s.granted, 1)
    }

    func testNoDoubleTriggerWhileActive() {
        var s = KillStreak28()
        for _ in 0..<10 { _ = s.kill(roll: 0.1) }
        let first = s.active
        XCTAssertNotNil(first)
        // ten more kills while it runs: no second ability at once
        var extra: [Ability28] = []
        for _ in 0..<10 { if let a = s.kill(roll: 0.5) { extra.append(a) } }
        XCTAssertTrue(extra.isEmpty)
        XCTAssertTrue(s.pending)
        XCTAssertEqual(s.granted, 1)
        // when it ends, the queued one starts, and it is a different ability
        let r = s.tick((first?.duration ?? 10) + 0.1, roll: 0.0)
        XCTAssertEqual(r.ended, first)
        XCTAssertNotNil(r.granted)
        XCTAssertNotEqual(r.granted, first)
        XCTAssertEqual(s.granted, 2)
    }

    func testNeverSameAbilityTwiceInARow() {
        for k in 0..<50 {
            let last = Ability28.allCases[k % Ability28.allCases.count]
            for roll in stride(from: 0.0, to: 1.0, by: 0.05) {
                XCTAssertNotEqual(Ability28.next(after: last, roll: roll), last)
            }
        }
    }

    func testStreakResetsOnDeathAndCleanup() {
        var s = KillStreak28()
        for _ in 0..<7 { _ = s.kill(roll: 0.2) }
        s.playerDown()
        XCTAssertEqual(s.kills, 0)
        XCTAssertNil(s.active)
        for _ in 0..<10 { _ = s.kill(roll: 0.2) }
        XCTAssertNotNil(s.active)
        s.clear()
        XCTAssertEqual(s, KillStreak28())
        XCTAssertEqual(s.tick(1, roll: 0.2).ended, nil)
    }

    func testEightDistinctAbilities() {
        XCTAssertEqual(Ability28.allCases.count, 8)
        XCTAssertEqual(Set(Ability28.allCases.map(\.symbol)).count, 8)
        XCTAssertEqual(Set(Ability28.allCases.map(\.hex)).count, 8)
        for a in Ability28.allCases { XCTAssertGreaterThan(a.duration, 0) }
    }

    // MARK: callouts

    func testCalloutZones() {
        XCTAssertEqual(Callout28.pick(threats: [(angle: .pi, distance: 3)]), .behind)
        XCTAssertEqual(Callout28.pick(threats: [(angle: 1.4, distance: 3)]), .right)
        XCTAssertEqual(Callout28.pick(threats: [(angle: -1.4, distance: 3)]), .left)
        // behind beats a side threat
        XCTAssertEqual(Callout28.pick(threats: [(angle: 1.4, distance: 3), (angle: 3.0, distance: 3)]), .behind)
    }

    func testCalloutGateNoSpam() {
        var g = CalloutGate28()
        XCTAssertTrue(g.allow(.behind, now: 10))
        XCTAssertFalse(g.allow(.left, now: 10.5))      // global gap
        XCTAssertTrue(g.allow(.left, now: 13))
        XCTAssertFalse(g.allow(.behind, now: 14))      // same kind repeat gap
        XCTAssertTrue(g.allow(.behind, now: 17))
    }

    func testTrainingShownOnce() {
        let d = UserDefaults(suiteName: "b28.training")!
        d.removePersistentDomain(forName: "b28.training")
        XCTAssertTrue(Training28.shouldShow(uiTest: false, online: false, calloutsOn: true, defaults: d))
        XCTAssertFalse(Training28.shouldShow(uiTest: false, online: false, calloutsOn: false, defaults: d))
        Training28.markSeen(d)
        XCTAssertFalse(Training28.shouldShow(uiTest: false, online: false, calloutsOn: true, defaults: d))
        Training28.reset(d)
        XCTAssertTrue(Training28.shouldShow(uiTest: false, online: false, calloutsOn: true, defaults: d))
    }

    // MARK: HUD layout editor

    private let screen = CGSize(width: 956, height: 440)
    private var base: MinimalHUDLayout {
        MinimalHUDLayout.make(screen: screen, insets: (top: 0, left: 62, bottom: 21, right: 62), lefty: false, leftFire: false,
                              treasure: false, bars: 0, scale: 1, gadget: true)
    }

    func testLayoutPersistsInProfile() throws {
        var s = Settings()
        let k = HUDLayout28.key(.fire, screen: screen)
        s.hudLayout28[k] = HUDTweak28(cx: 0.8, cy: 0.7, scale: 1.4, opacity: 0.6)
        let data = try JSONEncoder().encode(s)
        let back = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertEqual(back.hudLayout28[k], s.hudLayout28[k])
        // per screen size: another device does not pick it up
        XCTAssertNotEqual(HUDLayout28.key(.fire, screen: CGSize(width: 852, height: 393)), k)
    }

    func testTweakMovesResizesAndStaysInSafeArea() {
        let safe = HUDLayout28.safeRect(screen: screen, insets: (top: 0, left: 62, bottom: 21, right: 62))
        let r0 = base.fire
        let r = HUDLayout28.apply(r0, tweak: HUDTweak28(cx: 0.5, cy: 0.5, scale: 1.5, opacity: 1), screen: screen, safe: safe)
        XCTAssertEqual(r.width, r0.width * 1.5, accuracy: 0.01)
        XCTAssertEqual(r.midX, screen.width / 2, accuracy: 0.5)
        // dragged off screen: clamped back inside
        let off = HUDLayout28.apply(r0, tweak: HUDTweak28(cx: 1.4, cy: -0.3, scale: 1, opacity: 1), screen: screen, safe: safe)
        XCTAssertTrue(safe.contains(off))
        // limits
        let c = HUDTweak28(cx: nil, cy: nil, scale: 9, opacity: 0).clamped()
        XCTAssertEqual(c.scale, HUDTweak28.maxScale)
        XCTAssertEqual(c.opacity, HUDTweak28.minOpacity)
    }

    func testTweakedLayoutIsWhatTheMatchDraws() {
        let safe = HUDLayout28.safeRect(screen: screen, insets: (top: 0, left: 62, bottom: 21, right: 62))
        let tweaks = [HUDLayout28.key(.reload, screen: screen): HUDTweak28(cx: 0.3, cy: 0.4, scale: 1.2, opacity: 0.8)]
        let t = HUDLayout28.tweaked(base, screen: screen, safe: safe, tweaks: tweaks)
        XCTAssertEqual(t.reload, HUDLayout28.rects(base, screen: screen, safe: safe, tweaks: tweaks)[.reload])
        XCTAssertEqual(t.fire, base.fire)
        XCTAssertEqual(HUDLayout28.opacity(.reload, screen: screen, tweaks: tweaks), 0.8, accuracy: 0.001)
        XCTAssertEqual(HUDLayout28.tweaked(base, screen: screen, safe: safe, tweaks: [:]), base)
    }

    func testResolvePushesOutOfOverlap() {
        let safe = CGRect(x: 0, y: 0, width: 900, height: 400)
        let other = CGRect(x: 400, y: 150, width: 100, height: 100)
        let r = HUDLayout28.resolve(CGRect(x: 420, y: 170, width: 60, height: 60), others: [other], safe: safe)
        XCTAssertFalse(r.intersects(other))
        XCTAssertTrue(safe.contains(r))
        let s = HUDLayout28.snap(CGPoint(x: 452, y: 205), screen: CGSize(width: 900, height: 400), others: [])
        XCTAssertEqual(s.0.x, 450)
        XCTAssertEqual(s.0.y, 200)
    }

    func testEveryElementHasADefault() {
        let d = HUDLayout28.defaults(base)
        for e in HUDElement28.allCases { XCTAssertNotNil(d[e], e.rawValue) }
    }

    // MARK: Spark packs

    func testEightSparkPacksWithBonus() {
        XCTAssertEqual(SparkPacks28.all.count, 8)
        XCTAssertEqual(Set(SparkPacks28.all).count, 8)
        for id in SparkPacks28.newPacks {
            XCTAssertTrue(PurchaseIDs.consumables.contains(id))
            XCTAssertTrue(PurchaseIDs.all.contains(id))
            XCTAssertGreaterThan(PurchaseIDs.sparks(for: id), 0)
        }
        XCTAssertEqual(SparkPacks28.fallbackPrice(SparkPacks28.p80000), "$99.99")
        XCTAssertEqual(SparkPacks28.sparks(SparkPacks28.p6500), 6_500)
        // bigger packs never give fewer Sparks per dollar
        let base = Double(PurchaseIDs.sparks(for: PurchaseIDs.sparks500)) / SparkPacks28.usd(PurchaseIDs.sparks500)
        for id in SparkPacks28.all { XCTAssertGreaterThanOrEqual(Double(PurchaseIDs.sparks(for: id)) / SparkPacks28.usd(id) + 0.01, base, id) }
        let rates = SparkPacks28.newPacks.map { Double(PurchaseIDs.sparks(for: $0)) / SparkPacks28.usd($0) }
        for i in 1..<rates.count { XCTAssertGreaterThanOrEqual(rates[i] + 0.01, rates[i - 1]) }
        XCTAssertEqual(SparkPacks28.bonusPercent(PurchaseIDs.sparks500), 0)
        XCTAssertGreaterThan(SparkPacks28.bonusPercent(SparkPacks28.p80000), 0)
    }

    // MARK: weapons, reloads, emotes

    func testTwentySixWeaponsUniqueWithOwnReload() {
        XCTAssertEqual(Blaster.all.count, 26)
        XCTAssertEqual(Set(Blaster.all.map(\.id)).count, 26)
        XCTAssertEqual(Set(Blaster.all.map(\.name)).count, 26)
        for b in Blaster.all { XCTAssertNotNil(Reload28.styles[b.id], "reload for \(b.id)") }
    }

    func testReloadPoseStartsAndEndsAtRest() {
        for st in ReloadStyle28.allCases {
            let a = Reload28.pose(st, 0), b = Reload28.pose(st, 1)
            XCTAssertEqual(a.dy, 0, accuracy: 0.004, st.rawValue)
            XCTAssertEqual(remainder(b.roll, 2 * Float.pi), 0, accuracy: 0.02, st.rawValue)   // a full twirl counts as back at rest
            XCTAssertEqual(b.dy, 0, accuracy: 0.004, st.rawValue)
        }
    }

    func testEmotesUnlockAndWheel() {
        XCTAssertEqual(Emote28.allCases.count, 8)
        XCTAssertEqual(Emote28.starter.count, 2)
        for e in Emote28.starter { XCTAssertEqual(e.price, 0) }
        let p = Emote28.flourish.pose(0.5)
        XCTAssertNotEqual(p, .zero)
    }

    // MARK: spin, modes, armory

    func testSpinOutcomes() {
        let n = SpinReward.wheel.count
        var big = 0, near = 0
        for i in 0..<n {
            switch SpinOutcome28.of(i) {
            case .bigWin: big += 1; XCTAssertLessThanOrEqual(SpinReward.percent(i), 10)
            case .nearMiss(let j): near += 1; XCTAssertTrue(j == (i + 1) % n || j == (i - 1 + n) % n)
            case .win: break
            }
        }
        XCTAssertGreaterThan(big, 0)
        XCTAssertGreaterThan(near, 0)
        XCTAssertEqual(SpinOutcome28.creep(.win, sweep: 36), 0)
        XCTAssertGreaterThan(SpinOutcome28.creep(.nearMiss(rareIndex: 0), sweep: 36), 0)
        XCTAssertLessThan(SpinOutcome28.creep(.nearMiss(rareIndex: 0), sweep: 36), 18, "never crosses into the next slice")
    }

    func testOnlineRemovedFromPlay() {
        XCTAssertFalse(ArenaGroup.playable.contains(.online))
        XCTAssertFalse(ModeCatalog25.all.contains { $0.launch == .online || $0.group == .online })
        XCTAssertNil(ModeCatalog25.mode(id: "online"))
    }

    func testArmoryFamiliesCoverEveryWeaponOnce() {
        let families = ArmoryCat28.allCases.filter { $0 != .all }
        var total = 0
        for c in families { total += ArmoryCat28.list(c).count }
        XCTAssertEqual(total, Blaster.all.count)
        XCTAssertEqual(ArmoryCat28.list(.all).count, Blaster.all.count)
    }

    func testFullScreenDefault() {
        XCTAssertEqual(Settings().cameraView, .fill)
    }
}
