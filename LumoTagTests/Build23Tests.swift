import XCTest
import UIKit
@testable import LumoTag

/// Build 23: instant fire (owner's real-iPhone bug: had to hold FIRE before it shot), COD/PUBG-style controls,
/// scopes + long range, settings, thermal mapping, fair-play guards.
final class Build23Tests: XCTestCase {

    // Same flow as SoloGame / PartyArena: touch-down tries a shot at once, then each AR tick (30 fps) tries again
    // while the latch wants one; a round that leaves the gun consumes the pending pull.
    private struct Sim {
        var latch = TriggerLatch()
        var loadout: Loadout
        var time: Double = 0
        var shots: [Double] = []
        init(_ b: Blaster) { loadout = Loadout(primary: b, secondary: b) }
        mutating func attempt() {
            let b = loadout.current
            if !b.isAuto && !latch.pending { return }
            switch loadout.fire(now: time) {
            case .fired: latch.consumed(); shots.append(time)
            case .empty: latch.consumed()
            case .busy: break
            }
        }
        mutating func press() { if latch.press() { attempt() } }
        mutating func release() { latch.release() }
        mutating func tick(_ dt: Double = 1.0 / 30) {
            time += dt
            if latch.wantsShot(isAuto: loadout.current.isAuto) { attempt() }
        }
    }

    private var auto: Blaster { Blaster.all.first { $0.isAuto }! }
    private var semi: Blaster { Blaster.all.first { $0.style == .single }! }

    func testTouchDownFiresImmediatelyZeroTicks() {
        var s = Sim(auto)
        s.time = 5
        s.press()
        XCTAssertEqual(s.shots.count, 1, "first round must leave on touch-down")
        XCTAssertEqual(s.shots.first, 5, "time to first shot = 0 ticks")
        var p = Sim(semi)
        p.time = 2
        p.press()
        XCTAssertEqual(p.shots, [2])
    }

    func testQuickTapShorterThanAFrameStillFires() {
        for b in [auto, semi] {
            var s = Sim(b)
            s.press(); s.release()          // down + up inside one frame
            s.tick(); s.tick()
            XCTAssertEqual(s.shots.count, 1, "\(b.en): a tap = exactly one round")
        }
    }

    func testTapDuringCooldownIsLatchedNotLost() {
        var s = Sim(semi)
        s.press(); s.release()
        XCTAssertEqual(s.shots.count, 1)
        s.tick(0.01)
        s.press(); s.release()              // second tap before the fire interval ends
        XCTAssertEqual(s.shots.count, 1)
        for _ in 0..<60 { s.tick() }
        XCTAssertEqual(s.shots.count, 2, "the early tap fires as soon as the gun is ready")
    }

    func testHoldIsContinuousForAutoAndReleaseStops() {
        var s = Sim(auto)
        s.press()
        for _ in 0..<30 { s.tick() }        // hold 1 s
        let ticksPerShot = max(1, (auto.interval * 30 - 1e-9).rounded(.up))
        XCTAssertGreaterThanOrEqual(Double(s.shots.count), 30 / ticksPerShot - 1, "full-auto at the weapon's rate")
        s.release()
        let n = s.shots.count
        for _ in 0..<30 { s.tick() }
        XCTAssertEqual(s.shots.count, n, "release stops fire")
    }

    func testSemiHoldFiresOncePerPress() {
        var s = Sim(semi)
        s.press()
        for _ in 0..<60 { s.tick() }
        XCTAssertEqual(s.shots.count, 1)
    }

    func testCancelClearsPendingPull() {
        var l = TriggerLatch()
        l.press(); l.cancel()
        XCTAssertFalse(l.wantsShot(isAuto: true))
        let again = l.press()
        XCTAssertTrue(again, "a fresh press works after a cancel")
    }

    func testFireTouchAreaIsAtLeast88pt() {
        let v = FireTouchView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
        v.minHit = 88
        XCTAssertTrue(v.point(inside: CGPoint(x: 30 + 43, y: 30), with: nil), "ring edge out to 44 pt radius is tappable")
        XCTAssertFalse(v.point(inside: CGPoint(x: 30 + 50, y: 30), with: nil))
        XCTAssertFalse(v.isExclusiveTouch, "a second finger (AIM) keeps working")
    }

    // MARK: Simple mode / bloom

    func testSimpleModeAutoFireTrigger() {
        XCTAssertTrue(SimpleFireRule.shouldFire(mode: .simple, onTarget: true, fighting: true, safetyBlocked: false, competitive: false))
        XCTAssertFalse(SimpleFireRule.shouldFire(mode: .advanced, onTarget: true, fighting: true, safetyBlocked: false, competitive: false))
        XCTAssertFalse(SimpleFireRule.shouldFire(mode: .simple, onTarget: false, fighting: true, safetyBlocked: false, competitive: false))
        XCTAssertFalse(SimpleFireRule.shouldFire(mode: .simple, onTarget: true, fighting: false, safetyBlocked: false, competitive: false))
        XCTAssertFalse(SimpleFireRule.shouldFire(mode: .simple, onTarget: true, fighting: true, safetyBlocked: true, competitive: false), "people safety wins")
        XCTAssertFalse(SimpleFireRule.shouldFire(mode: .simple, onTarget: true, fighting: true, safetyBlocked: false, competitive: true), "online stays manual")
        var st = Settings()
        XCTAssertEqual(st.fireMode, .advanced, "manual is the default")
        st.fireMode = .simple
        XCTAssertTrue(st.autoFire)
    }

    func testBloomGrowsWithSustainedFireAndRecovers() {
        var b = CrosshairBloom()
        for _ in 0..<5 { b.fired(recoil: 0.5) }
        XCTAssertEqual(b.value, 2.5, accuracy: 0.001)
        for _ in 0..<20 { b.fired(recoil: 1) }
        XCTAssertEqual(b.value, CrosshairBloom.maxValue)
        var held = b, released = b
        held.update(dt: 0.2, holding: true)
        released.update(dt: 0.2, holding: false)
        XCTAssertLessThan(released.value, held.value, "shrinks faster once you let go")
        released.update(dt: 2, holding: false)
        XCTAssertEqual(released.value, 0)
        XCTAssertLessThan(b.cone(base: 0.01, aiming: true), b.cone(base: 0.01, aiming: false), "ADS tightens spread")
    }

    // MARK: Zoom / range / ballistics

    func testZoomStepsAndFOVMapping() {
        XCTAssertEqual(ScopeZoom.allowed(sniper: true, scope4x: false), [1, 2, 4, 8])
        XCTAssertEqual(ScopeZoom.allowed(sniper: false, scope4x: true), [1, 2, 4])
        XCTAssertEqual(ScopeZoom.allowed(sniper: false, scope4x: false), [1, 2])
        XCTAssertEqual(ScopeZoom.next(after: 8, sniper: true, scope4x: false), 1)
        XCTAssertEqual(ScopeZoom.next(after: 2, sniper: true, scope4x: false), 4)
        XCTAssertEqual(ScopeZoom.clamp(12, sniper: false, scope4x: true), 4)
        XCTAssertEqual(ScopeZoom.fov(base: 60, zoom: 1), 60, accuracy: 0.0001)
        // tan(fov/2) scales by 1/zoom
        for z in [2.0, 4, 8] {
            let f = ScopeZoom.fov(base: 60, zoom: z)
            XCTAssertEqual(tan(f * .pi / 360), tan(30 * Double.pi / 180) / z, accuracy: 1e-9)
        }
        XCTAssertEqual(ScopeZoom.label(4), "4x")
        XCTAssertGreaterThan(ScopeZoom.sway(zoom: 8, ads: false), ScopeZoom.sway(zoom: 8, ads: true))
    }

    func testRangeCalc() {
        XCTAssertEqual(RangeFinder.distance(SIMD3<Float>(0, 0, 0), SIMD3<Float>(3, 4, 0)), 5, accuracy: 0.0001)
        XCTAssertEqual(RangeFinder.readout(4.5), "4.5 m")
        XCTAssertEqual(RangeFinder.readout(87.4), "87 m")
        XCTAssertNil(RangeFinder.readout(nil))
        XCTAssertNil(RangeFinder.readout(.infinity))
    }

    func testDropAndFalloff() {
        XCTAssertLessThan(Ballistics.drop(5, .rifle), 0.001, "room-range drones are unchanged")
        XCTAssertGreaterThan(Ballistics.drop(100, .rifle), Ballistics.drop(50, .rifle))
        XCTAssertLessThan(Ballistics.drop(100, .sniper), Ballistics.drop(100, .rifle), "faster round drops less")
        XCTAssertEqual(Ballistics.falloff(4, .smg), 1)
        XCTAssertLessThan(Ballistics.falloff(80, .smg), 1)
        XCTAssertGreaterThanOrEqual(Ballistics.falloff(1000, .shotgun), 0.15)
        XCTAssertEqual(Ballistics.falloff(100, .sniper), 1, "sniper keeps full damage to 100 m")
        XCTAssertGreaterThan(Ballistics.weakSpotBonus(100), Ballistics.weakSpotBonus(10))
        XCTAssertEqual(LongShotRule.bonus(10), 0)
        XCTAssertEqual(LongShotRule.bonus(87), 87)
        XCTAssertNotNil(LongShotRule.banner(87))
        XCTAssertEqual(LongRangeRules.distance(forHit: 0), 50)
        XCTAssertEqual(LongRangeRules.distance(forHit: 2), 100)
        XCTAssertEqual(LongRangeRules.distance(forHit: 3), 50)
        XCTAssertGreaterThan(LongRangeRules.scale(100), LongRangeRules.scale(50))
    }

    // MARK: Settings / thermal

    func testNewSettingsPersistAndMigrate() throws {
        var s = Settings()
        XCTAssertTrue(s.leftFire)
        XCTAssertFalse(s.adsHold)
        s.adsHold = true; s.invertLook = true; s.crosshairSize = 1.3; s.fireMode = .simple; s.leftFire = false
        s.lookSensitivity = 1.6; s.adsSensitivity = 0.5
        let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
        XCTAssertFalse(back.leftFire, "the player's off choice sticks after the one-time move")
        let b22 = try JSONDecoder().decode(Settings.self, from: Data(#"{"fxVersion":16,"leftFire":false,"crosshairSize":9}"#.utf8))
        XCTAssertTrue(b22.leftFire, "older saves get the second FIRE button once")
        XCTAssertEqual(b22.crosshairSize, 1.5)
        XCTAssertEqual(b22.fxVersion, 25)
    }

    func testThermalDowngrade() {
        let cool = ThermalPolicy.make(.nominal, wantedFPS: 60, batterySaver: false)
        XCTAssertEqual(cool.fpsCap, 60)
        XCTAssertTrue(cool.heavyEffects)
        let fair = ThermalPolicy.make(.fair, wantedFPS: 60, batterySaver: false)
        XCTAssertEqual(fair.fpsCap, 30)
        let hot = ThermalPolicy.make(.serious, wantedFPS: 120, batterySaver: false)
        XCTAssertEqual(hot.fpsCap, 30)
        XCTAssertFalse(hot.heavyEffects)
        let crit = ThermalPolicy.make(.critical, wantedFPS: 60, batterySaver: false)
        XCTAssertLessThan(crit.particleScale, hot.particleScale)
        XCTAssertLessThanOrEqual(crit.farTargetCap, hot.farTargetCap)
        XCTAssertEqual(ThermalPolicy.make(.nominal, wantedFPS: 60, batterySaver: true).fpsCap, 30)
        XCTAssertEqual(ThermalLevel(ProcessInfo.ThermalState.critical), .critical)
    }

    // MARK: Fair play / abuse

    func testMalformedPacketsNeverCrash() {
        var rng = SystemRandomNumberGenerator()
        for n in 0..<2000 {
            var d = Data([n % 3 == 0 ? Wire.jsonTag : UInt8.random(in: 0...255, using: &rng)])
            let len = Int.random(in: 0...600, using: &rng)
            d.append(contentsOf: (0..<len).map { _ in UInt8.random(in: 0...255, using: &rng) })
            _ = Wire.decode(d)
        }
        // truncated / oversized JSON
        let good = Wire.beam(shooter: "a", target: "b", damage: 10, shot: 1).encoded()
        for cut in 0..<good.count { _ = Wire.decode(good.prefix(cut)) }
        var big = Data([Wire.jsonTag]); big.append(Data(repeating: 0x20, count: Wire.maxBytes + 10))
        XCTAssertNil(Wire.decode(big))
    }

    func testBlockListIsLocal() {
        BlockList.clear()
        XCTAssertFalse(BlockList.isBlocked("p1"))
        BlockList.block("p1")
        XCTAssertTrue(BlockList.isBlocked("p1"))
        BlockList.unblock("p1")
        XCTAssertFalse(BlockList.isBlocked("p1"))
        BlockList.clear()
    }

    func testGameCenterNamesAreFiltered() {
        XCTAssertNil(NameFilter.sanitised("f u c k er"))
        XCTAssertEqual(NameFilter.sanitised("Saqr"), "Saqr")
        XCTAssertEqual(PlayerName.shown("sh1t lord"), PlayerName.fallback)
        XCTAssertEqual(PlayerName.shown("Ali"), "Ali")
    }

    // MARK: Leaving and coming back

    private func defaults() -> UserDefaults {
        let n = "b23.\(UUID().uuidString)"
        return UserDefaults(suiteName: n)!
    }

    func testSnapshotSaveRestore() {
        let d = defaults()
        let snap = SoloSnapshot(kind: "solo", longRange: false, wave: 4, score: 1200, shield: 64, elapsed: 151, rounds: 17, savedAt: 1_000_000)
        MatchResume.save(snap, defaults: d)
        XCTAssertEqual(MatchResume.load(now: 1_000_000 + 300, defaults: d), snap, "5 minutes later the run is still there")
        XCTAssertTrue(snap.resumable)
        XCTAssertNil(MatchResume.load(now: 1_000_000 + 31 * 60, defaults: d), "too old: dropped")
        XCTAssertNil(MatchResume.load(now: 1_000_000, defaults: d), "dropped means cleared")
        var bad = snap; bad.score = -5
        MatchResume.save(bad, defaults: d)
        XCTAssertNil(MatchResume.load(now: 1_000_000, defaults: d), "tampered values are never trusted")
        var other = snap; other.kind = "defend"
        XCTAssertFalse(other.resumable)
        d.set(Data("junk".utf8), forKey: MatchResume.key)
        XCTAssertNil(MatchResume.load(now: 1_000_000, defaults: d))
    }

    func testRestoredEngineCarriesOnTheSameWave() {
        var e = SoloEngine(seed: 3)
        e.restore(wave: 4, score: 1200, shield: 64)
        XCTAssertEqual(e.score, 1200)
        XCTAssertEqual(e.shield, 64)
        _ = e.nextWave()
        XCTAssertEqual(e.wave, 4, "the next wave is the saved one, not wave 1")
        var f = SoloEngine(seed: 3)
        f.restore(wave: 1, score: 0, shield: 5000)
        XCTAssertEqual(f.shield, f.maxShield)
    }

    func testIntroOnlyFirstTimeThenOncePerDay() {
        XCTAssertTrue(IntroRule.shouldShow(seenEver: false, introSetting: false, lastDay: nil, today: "2026-12-27"))
        XCTAssertTrue(IntroRule.shouldShow(seenEver: true, introSetting: true, lastDay: "2026-12-26", today: "2026-12-27"))
        XCTAssertFalse(IntroRule.shouldShow(seenEver: true, introSetting: true, lastDay: "2026-12-27", today: "2026-12-27"), "coming back the same day: straight in")
        XCTAssertFalse(IntroRule.shouldShow(seenEver: true, introSetting: false, lastDay: nil, today: "2026-12-27"))
    }

    func testTabIsRemembered() {
        let d = defaults()
        XCTAssertEqual(TabMemory.last(defaults: d), .home)
        TabMemory.save(.store, defaults: d)
        XCTAssertEqual(TabMemory.last(defaults: d), .store)
    }
}
