import XCTest
import simd
@testable import LumoTag

final class Build9LogicTests: XCTestCase {
    private func store() -> ProfileStore { ProfileStore(defaults: UserDefaults(suiteName: "babylon.b9.\(UUID().uuidString)")!) }

    // MARK: accuracy
    func testAccuracyZeroWithoutShotsAndConsistentWithHits() {
        var s = Stats()
        XCTAssertEqual(s.accuracyPercent, 0)
        s.beamsLanded = 3                // hits recorded without shots can never show a percentage
        XCTAssertEqual(s.accuracyPercent, 0)
        XCTAssertEqual(s.hitsCounted, 0)
        s.beamsFired = 40; s.beamsLanded = 3
        XCTAssertEqual(s.hitsCounted, 3)
        XCTAssertEqual(s.accuracyPercent, 8)   // 7.5 rounds to 8, shown with "Hits 3 / Shots 40"
        s.beamsLanded = 90                // pellets can't push it over 100%
        XCTAssertEqual(s.accuracyPercent, 100)
    }

    // MARK: wheel
    func testWheelLayoutLandsOnTheChosenSegment() {
        let w = WheelLayout(count: 8, radius: 128)
        for i in 0..<8 { XCTAssertEqual(w.segment(atRotation: w.target(for: i)), i) }
        XCTAssertEqual(WheelLayout.shortLabel("150 Sparks"), "150")
        XCTAssertEqual(WheelLayout.shortLabel("+80 XP"), "80")
        // a 4-digit label in a 15 pt numeral font (~9 pt per digit) fits the arc at the label radius
        XCTAssertGreaterThan(w.labelArc, 4 * 9)
        let ticks = WheelTicks.times(from: 0, to: w.target(for: 3), sweep: w.sweep, duration: 3.2)
        XCTAssertFalse(ticks.isEmpty)
        XCTAssertEqual(ticks, ticks.sorted())
        XCTAssertLessThanOrEqual(ticks.last ?? 0, 3.2)
    }

    // MARK: Game Center mapping + sanity
    func testLeaderboardMappingAndSanity() {
        XCTAssertEqual(GCBoard.board(for: .waves), .waves)
        XCTAssertEqual(GCBoard.board(for: .bossRush), .bossRush)
        XCTAssertTrue(GCBoard.bossRush.ascending)
        XCTAssertEqual(Set(GCBoard.allCases.map(\.rawValue)).count, GCBoard.allCases.count)
        XCTAssertTrue(GCBoard.allCases.allSatisfy { $0.rawValue.hasPrefix("babylon.lb.") })
        XCTAssertEqual(GameCenter.achievementID("boss_1"), "babylon.ach.boss_1")
        XCTAssertEqual(Achievement.all.count, 15)
        XCTAssertTrue(ScoreSanity.plausible(score: 12_000, seconds: 240, wave: 9))
        XCTAssertFalse(ScoreSanity.plausible(score: 9_000_000, seconds: 30))
        XCTAssertFalse(ScoreSanity.plausible(score: 100, seconds: 2))
        XCTAssertFalse(ScoreSanity.plausible(score: -1, seconds: 60))
        XCTAssertFalse(ScoreSanity.plausibleRush(seconds: 10))
        XCTAssertTrue(ScoreSanity.plausibleRush(seconds: 210))
    }

    // MARK: online
    func testOnlineSeedGivesEveryoneTheSameWaves() {
        XCTAssertEqual(OnlineSeed.host(of: ["G:3", "G:1", "G:2"]), "G:1")
        XCTAssertEqual(OnlineSeed.plans(seed: 424242, waves: 12), OnlineSeed.plans(seed: 424242, waves: 12))
    }

    func testOnlinePacketsRejectHostileData() {
        let ok = OnlinePacket(k: .score, score: 1200, wave: 4, alive: true, t: 30)
        XCTAssertEqual(OnlinePacket.decode(ok.encoded()), ok)
        XCTAssertNil(OnlinePacket.decode(Data(repeating: 0x41, count: 5000)))                  // too big
        XCTAssertNil(OnlinePacket.decode(Data("{not json".utf8)))
        XCTAssertNil(OnlinePacket.decode(OnlinePacket(k: .score, score: -5, wave: 1, alive: true, t: 1).encoded()))
        XCTAssertNil(OnlinePacket.decode(OnlinePacket(k: .score, score: 5, wave: 999, alive: true, t: 1).encoded()))
        XCTAssertNil(OnlinePacket.decode(OnlinePacket(k: .emote, emote: 99).encoded()))
        XCTAssertNil(OnlinePacket.decode(OnlinePacket(k: .seed, seed: 4, startIn: 900).encoded()))
        var v2 = ok; v2.v = 2
        XCTAssertNil(OnlinePacket.decode(v2.encoded()))
        XCTAssertNil(OnlinePacket.decode(Data()))
    }

    func testRateLimiterAndPeerScoreClamp() {
        var r = RateLimiter(rate: 8, burst: 12)
        var allowed = 0
        for _ in 0..<100 { if r.allow("p", now: 0) { allowed += 1 } }
        XCTAssertEqual(allowed, 12)
        XCTAssertTrue(r.allow("p", now: 1))     // refills
        XCTAssertTrue(r.allow("q", now: 0))     // per peer
        var ps = PeerScore()
        ps.apply(OnlinePacket(k: .score, score: 40_000_000, wave: 150, alive: true, t: 1))
        XCTAssertLessThan(ps.score, 5_000)       // a one-second jump to 40 M is clamped
        XCTAssertLessThanOrEqual(ps.wave, 3)
        let before = ps
        ps.apply(OnlinePacket(k: .score, score: 10, wave: 1, alive: true, t: 0.5))   // older clock ignored
        XCTAssertEqual(ps, before)
    }

    // MARK: skins
    func testSkinCatalogueIsDistinct() {
        let skins = WeaponSkin.all.filter { $0.id != "factory" }
        XCTAssertEqual(Set(skins.map(\.pattern)).count, skins.count, "every finish has its own pattern")
        XCTAssertFalse(skins.contains { $0.pattern == .solid })
        func rgb(_ c: UInt32) -> SIMD3<Float> { SIMD3(Float((c >> 16) & 0xFF), Float((c >> 8) & 0xFF), Float(c & 0xFF)) }
        for (i, a) in skins.enumerated() {
            for b in skins[(i + 1)...] {
                let d = simd_length(rgb(a.tint ?? 0) - rgb(b.tint ?? 0)) + simd_length(rgb(a.colorB) - rgb(b.colorB))
                XCTAssertTrue(a.pattern != b.pattern || d > 60, "\(a.id) vs \(b.id) look too close")
            }
        }
        XCTAssertEqual(SkinMaterial.pack(0xE2B04A), Float(0xE2B04A))
        XCTAssertEqual(Set(WeaponSkin.all.map(\.en)).count, WeaponSkin.all.count)
    }

    // MARK: age gate
    func testAgeBracketsAndCooldown() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 23))!
        XCTAssertEqual(AgeGate.bracket(year: 2015, month: 1, now: now, calendar: cal), .under12)   // 11
        XCTAssertEqual(AgeGate.bracket(year: 2014, month: 12, now: now, calendar: cal), .under12)  // 12: build 25 is 17+
        XCTAssertEqual(AgeGate.bracket(year: 2010, month: 1, now: now, calendar: cal), .under12)   // 16
        XCTAssertEqual(AgeGate.bracket(year: 2009, month: 12, now: now, calendar: cal), .teen)     // 17 this month
        XCTAssertEqual(AgeGate.bracket(year: 2009, month: 1, now: now, calendar: cal), .teen)      // 17
        XCTAssertEqual(AgeGate.bracket(year: 2008, month: 12, now: now, calendar: cal), .adult)    // 18 this month
        XCTAssertNil(AgeGate.bracket(year: 2030, month: 1, now: now, calendar: cal))
        XCTAssertNil(AgeGate.bracket(year: 2000, month: 13, now: now, calendar: cal))
        let d = UserDefaults(suiteName: "babylon.age.\(UUID().uuidString)")!
        let g = AgeGate(defaults: d)
        XCTAssertTrue(g.canAsk(now: now))
        g.save(.under12, now: now)
        XCTAssertFalse(g.canAsk(now: now.addingTimeInterval(3600)))          // no instant retry
        XCTAssertTrue(g.canAsk(now: now.addingTimeInterval(24 * 3600 + 1)))  // after 24 h
        g.save(.teen, now: now)
        XCTAssertFalse(g.canAsk(now: now.addingTimeInterval(48 * 3600)))
        XCTAssertFalse(AgeBracket.teen.autoMatch)
        XCTAssertTrue(AgeBracket.adult.autoMatch)
        XCTAssertFalse(AgeBracket.under12.canPlay)
    }

    // MARK: names, links
    func testNameFilterAndLinks() {
        XCTAssertNotNil(NameFilter.sanitised("Molier"))
        XCTAssertNotNil(NameFilter.sanitised("صقر الرافدين"))
        XCTAssertNil(NameFilter.sanitised("f.u.c.k"))
        XCTAssertNil(NameFilter.sanitised("Sh1t"))
        XCTAssertNil(NameFilter.sanitised("   "))
        XCTAssertEqual(NameFilter.sanitised("ABCDEFGHIJKLMNOPQRST")?.count, 16)
        XCTAssertTrue(Brand.isSafeLink(Brand.termsURL))
        XCTAssertFalse(Brand.isSafeLink(URL(string: "http://irqus.com/x")))
        XCTAssertFalse(Brand.isSafeLink(URL(string: "https://evil.example/")))
    }

    // MARK: progression features
    func testDailyChallengesRanksAndTitles() {
        let s = store()
        let day = Date()
        s.refreshDaily(today: day)
        let cs = s.dailyChallenges
        XCTAssertEqual(cs.count, 5)                       // build 19: five a day, all different kinds
        XCTAssertEqual(Set(cs.map(\.kind)).count, 5)
        XCTAssertEqual(DailyChallenge.forDay("2026-12-23"), DailyChallenge.forDay("2026-12-23"))
        // nothing done yet: cannot claim
        XCTAssertFalse(cs.contains { s.claimDaily($0) })
        // the easy drones goal pays exactly once when met
        let easy = DailyChallenge(id: "x-d", kind: .drones, goal: 40, reward: 70)
        s.recordSolo(wave: 12, score: 5000, drones: 70, bosses: 2, fired: 400, landed: 300)
        let sparks0 = s.profile.sparks
        XCTAssertTrue(s.claimDaily(easy))
        XCTAssertGreaterThan(s.profile.sparks, sparks0)
        XCTAssertFalse(s.claimDaily(easy))
        // rank rewards are paid once
        s.profile.xp = 5_000_000
        let paid = s.payRanks()
        XCTAssertEqual(paid, RankStep.ladder.reduce(0) { $0 + $1.reward })
        XCTAssertEqual(s.payRanks(), 0)
        XCTAssertGreaterThan(PlayerTitle.unlocked(s.profile).count, 1)
    }

    // MARK: perf guard cool-down
    func testCoolDownAfterSustainedFair() {
        let g = PerfGuard()
        g.simulateThermal(.fair)
        XCTAssertFalse(g.isHot)
        for _ in 0..<(60 * 50) { g.tick(1.0 / 60) }   // 50 s at .fair
        XCTAssertTrue(g.coolDown)
        XCTAssertTrue(g.isHot)
        XCTAssertLessThanOrEqual(g.particleScale, 0.55 * 0.8 + 0.001)
    }

    func testAudioTogglesMigrateToZeroVolume() throws {
        let old = #"{"sound":false,"music":false,"haptics":false}"#
        let s = try JSONDecoder().decode(Settings.self, from: Data(old.utf8))
        XCTAssertEqual(s.sfxVolume, 0); XCTAssertEqual(s.musicVolume, 0); XCTAssertEqual(s.hapticStrength, 0)
        XCTAssertTrue(s.sound && s.music && s.haptics)
    }
}

/// 10-minute simulated match at max fire rate: pool caps, decal ring cap and resident memory must stay flat.
final class Build9StressTests: XCTestCase {
    final class Box { var v = 0 }

    private func residentMB() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let kr = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) } }
        return kr == KERN_SUCCESS ? Double(info.resident_size) / 1_048_576 : 0
    }

    func testTenMinuteMaxFireLoopStaysBounded() {
        let sprites = Pool<Box>(capacity: 140) { Box() }
        let sparks = Pool<Box>(capacity: 110) { Box() }
        let debris = Pool<Box>(capacity: 50) { Box() }
        sprites.prewarm(140); sparks.prewarm(110); debris.prewarm(50)
        var decals = RecycleRing<Int>(cap: 40)
        var live: [(Box, Int, Double)] = []          // (item, pool, expires)
        var engine = SoloEngine(seed: 77)
        var plan = engine.nextWave()
        var throttle = PublishThrottle(hz: 30)
        var published = 0
        let fps = 60.0, seconds = 600.0
        var t = 0.0
        var mem0 = 0.0
        var frame = 0
        while t < seconds {
            t += 1 / fps; frame += 1
            if frame == 600 { mem0 = residentMB() }        // after warm-up
            // max fire: one shot every frame, each makes sprites/sparks, every 3rd a decal, every 20th debris
            engine.fired()
            if frame % 2 == 0 { engine.droneHit() }
            for (pool, id, life) in [(sprites, 0, 0.4), (sparks, 1, 0.3)] {
                for _ in 0..<3 { if let b = pool.acquire() { live.append((b, id, t + life)) } }
            }
            if frame % 20 == 0, let b = debris.acquire() { live.append((b, 2, t + 2)) }
            if frame % 3 == 0 { _ = decals.push(frame) }
            // expire
            var w = 0
            for e in live {
                if e.2 <= t { [sprites, sparks, debris][e.1].release(e.0) } else { live[w] = e; w += 1 }
            }
            live.removeLast(live.count - w)
            // waves roll over (bosses included) every 20 s
            if frame % 1200 == 0 { plan = engine.nextWave() }
            if throttle.ready(t) { published += 1 }
            XCTAssertLessThanOrEqual(sprites.created, 140)
            XCTAssertLessThanOrEqual(sparks.created, 110)
            XCTAssertLessThanOrEqual(debris.created, 50)
            XCTAssertLessThanOrEqual(decals.count, 40)
        }
        XCTAssertGreaterThan(plan.number, 0)
        XCTAssertGreaterThan(engine.wave, 25)
        XCTAssertLessThanOrEqual(Double(published), seconds * 30 + 1)   // HUD never publishes faster than 30 Hz
        let grow = residentMB() - mem0
        XCTAssertLessThan(grow, 8, "resident memory grew \(grow) MB over 10 simulated minutes")
    }
}
