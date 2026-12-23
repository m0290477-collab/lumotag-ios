import XCTest
import simd
@testable import LumoTag

final class MatchEngineTests: XCTestCase {
    private func cards(_ n: Int, teams: Bool = false) -> [PlayerCard] {
        (0..<n).map { i in
            PlayerCard(id: "p\(i)", name: "P\(i)", colorID: "cyan", blasterID: "spark", tune: 0, cores: [], team: teams ? i % 2 : 0, arSession: nil, isHost: i == 0)
        }
    }

    func testFFALastShieldStandingWins() {
        var e = MatchEngine(rules: MatchRules(mode: .ffa), cards: cards(3), now: 0)
        var t = 1.0
        // p0 takes out p1 and p2
        for target in ["p1", "p2"] {
            var out = HitOutcome.ignored("")
            while out != .tagged { out = e.applyHit(from: "p0", to: target, damage: 25, at: t); t += 0.2 }
        }
        XCTAssertTrue(e.over)
        XCTAssertEqual(e.winners, ["p0"])
        XCTAssertEqual(e.player("p0")?.tags, 2)
        XCTAssertEqual(e.standings().first?.id, "p0")
    }

    func testTeamsScoreRecoverAndFriendlyFireIgnored() {
        var e = MatchEngine(rules: MatchRules(mode: .teams, teamTarget: 2), cards: cards(4, teams: true), now: 0)
        XCTAssertEqual(e.applyHit(from: "p0", to: "p2", damage: 30, at: 1), .ignored("friendly"))
        var t = 1.0
        var out = HitOutcome.ignored("")
        while out != .tagged { out = e.applyHit(from: "p0", to: "p1", damage: 50, at: t); t += 0.2 }
        XCTAssertEqual(e.teamScores, [1, 0])
        XCTAssertNotNil(e.player("p1")?.recoverAt)
        // tagged player can't be hit or shoot while recharging
        XCTAssertEqual(e.applyHit(from: "p2", to: "p1", damage: 10, at: t + 0.1), .ignored("target-down"))
        XCTAssertEqual(e.applyHit(from: "p1", to: "p0", damage: 10, at: t + 0.2), .ignored("shooter-down"))
        // after recovery: full shield + short guard
        e.advance(to: t + 6)
        XCTAssertNil(e.player("p1")?.recoverAt)
        XCTAssertEqual(e.player("p1")?.shield, 100)
        XCTAssertEqual(e.applyHit(from: "p0", to: "p1", damage: 10, at: t + 6.5), .ignored("guarded"))
        // reach target
        var t2 = t + 8
        out = .ignored("")
        while out != .tagged { out = e.applyHit(from: "p2", to: "p3", damage: 50, at: t2); t2 += 0.2 }
        XCTAssertTrue(e.over)
        XCTAssertEqual(e.winningTeam, 0)
        XCTAssertEqual(Set(e.winners), ["p0", "p2"])
    }

    func testSelfHitSpamAndDamageCap() {
        var e = MatchEngine(rules: MatchRules(), cards: cards(2), now: 0)
        XCTAssertEqual(e.applyHit(from: "p0", to: "p0", damage: 10, at: 1), .ignored("self"))
        XCTAssertEqual(e.applyHit(from: "p0", to: "p1", damage: 9999, at: 1), .hit(remaining: 100 - MatchEngine.maxBeamDamage))
        XCTAssertEqual(e.applyHit(from: "p0", to: "p1", damage: 5, at: 1.01), .ignored("too-fast"))
        XCTAssertEqual(e.applyHit(from: "ghost", to: "p1", damage: 5, at: 2), .ignored("unknown"))
    }

    func testAegisAndMend() {
        var e = MatchEngine(rules: MatchRules(), cards: cards(2), now: 0)
        _ = e.applyHit(from: "p0", to: "p1", damage: 60, at: 1)
        e.applyCore(.mend, by: "p1", at: 2)
        XCTAssertEqual(e.player("p1")?.shield, 80)
        e.applyCore(.aegis, by: "p1", at: 3)
        XCTAssertEqual(e.applyHit(from: "p0", to: "p1", damage: 30, at: 4), .ignored("guarded"))
        XCTAssertEqual(e.applyHit(from: "p0", to: "p1", damage: 30, at: 7.1), .hit(remaining: 50))
    }

    func testTimeLimitFFAMostShieldWinsAndTeamsDraw() {
        var e = MatchEngine(rules: MatchRules(mode: .ffa, timeLimit: 60), cards: cards(3), now: 0)
        _ = e.applyHit(from: "p0", to: "p1", damage: 30, at: 5)
        _ = e.applyHit(from: "p1", to: "p2", damage: 10, at: 6)
        e.advance(to: 61)
        XCTAssertTrue(e.over)
        XCTAssertEqual(e.winners, ["p0"])

        var t = MatchEngine(rules: MatchRules(mode: .teams, timeLimit: 30), cards: cards(2, teams: true), now: 0)
        t.advance(to: 31)
        XCTAssertTrue(t.over)
        XCTAssertNil(t.winningTeam)
        XCTAssertTrue(t.winners.isEmpty)
    }

    func testPlayerLeavingEndsFFA() {
        var e = MatchEngine(rules: MatchRules(), cards: cards(2), now: 0)
        e.remove("p1")
        XCTAssertTrue(e.over)
        XCTAssertEqual(e.winners, ["p0"])
    }

    func testHeatGauge() {
        var h = HeatGauge()
        var shots = 0
        var now = 0.0
        while h.shoot(heat: 24, now: now) { shots += 1; now += 0.01 }
        XCTAssertEqual(shots, 5)          // 24*5 = 120 -> overheated on the 5th
        XCTAssertTrue(h.overheated)
        XCTAssertFalse(h.shoot(heat: 1, now: now))
        for _ in 0..<100 { now += 0.05; h.update(now: now, dt: 0.05) }
        XCTAssertFalse(h.overheated)
        XCTAssertEqual(h.value, 0, accuracy: 0.001)
        h.value = 90; h.overheated = true; h.vent()
        XCTAssertFalse(h.overheated)
    }
}

final class SoloEngineTests: XCTestCase {
    func testWavesGrowAndBossEveryFive() {
        let e = SoloEngine(seed: 3)
        XCTAssertEqual(e.plan(for: 1).drones.count, 4)
        XCTAssertTrue(e.plan(for: 1).drones.allSatisfy { $0.kind == .mote })
        XCTAssertGreaterThan(e.plan(for: 9).drones.count, e.plan(for: 2).drones.count)
        XCTAssertNil(e.plan(for: 4).boss)
        XCTAssertNotNil(e.plan(for: 5).boss)
        XCTAssertNotNil(e.plan(for: 10).boss)
        XCTAssertNotEqual(e.plan(for: 5).boss, e.plan(for: 10).boss)
        XCTAssertGreaterThan(e.plan(for: 10).bossHP, 0)
        XCTAssertTrue(e.plan(for: 30).isSurge)
        XCTAssertLessThanOrEqual(e.plan(for: 60).drones.count, 14)
        // hp scales with wave
        XCTAssertGreaterThan(e.plan(for: 12).drones[0].hp, e.plan(for: 1).drones[0].hp)
    }

    func testPerksAndShield() {
        var e = SoloEngine(seed: 1)
        _ = e.nextWave()
        let offer = e.offer(seed: 42)
        XCTAssertEqual(offer.count, 3)
        XCTAssertEqual(Set(offer).count, 3)
        XCTAssertEqual(offer, e.offer(seed: 42))
        e.takeHit(50)
        e.pick(.mend)
        XCTAssertEqual(e.maxShield, 110)
        XCTAssertEqual(e.shield, 90)
        e.pick(.rapid)
        XCTAssertLessThan(e.fireRateMultiplier, 1)
        e.pick(.stun)
        XCTAssertEqual(e.stunEvery, 5)
        XCTAssertTrue(e.takeHit(1000))
        XCTAssertTrue(e.isOver)
    }

    func testScoring() {
        var e = SoloEngine(seed: 1)
        _ = e.nextWave(); _ = e.nextWave()
        e.droneCleared(.dart)
        XCTAssertEqual(e.score, DroneKind.dart.points * 2)
        e.fired(); e.fired(); e.droneHit()
        XCTAssertEqual(e.accuracy, 0.5, accuracy: 0.0001)
    }
}

final class ProgressTests: XCTestCase {
    private func freshStore() -> ProfileStore {
        let suite = "lumotag.tests.\(UUID().uuidString)"
        return ProfileStore(defaults: UserDefaults(suiteName: suite)!)
    }

    func testLevelCurve() {
        XCTAssertEqual(Progression.level(for: 0).level, 1)
        XCTAssertEqual(Progression.level(for: 199).level, 1)
        XCTAssertEqual(Progression.level(for: 200).level, 2)
        XCTAssertEqual(Progression.level(for: 200 + 320).level, 3)
        XCTAssertGreaterThan(Progression.level(for: 50_000).level, 10)
    }

    func testDefaultsAreArabicAndStarterLoadout() {
        let s = freshStore()
        XCTAssertEqual(s.profile.settings.lang, .ar)
        XCTAssertEqual(L.lang, .ar)
        XCTAssertEqual(s.profile.blasterID, "spark")
        XCTAssertFalse(s.isUnlocked(Blaster.by("comet")))
        XCTAssertFalse(s.profile.name.isEmpty)
    }

    func testDailyStreak() {
        let s = freshStore()
        let cal = Calendar.current
        let d0 = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12))!
        XCTAssertTrue(s.canClaim(today: d0))
        XCTAssertEqual(s.claimDaily(today: d0)?.sparks, Progression.daily[0].sparks)
        XCTAssertNil(s.claimDaily(today: d0))
        for i in 1...6 {
            let d = cal.date(byAdding: .day, value: i, to: d0)!
            XCTAssertEqual(s.nextDayIndex(today: d), i)
            XCTAssertNotNil(s.claimDaily(today: d))
        }
        XCTAssertEqual(s.profile.streak, 7)
        XCTAssertTrue(s.profile.achievements.contains("streak_7"))
        XCTAssertEqual(s.profile.caches, 2)
        // missing a day resets
        let gap = cal.date(byAdding: .day, value: 9, to: d0)!
        XCTAssertEqual(s.nextDayIndex(today: gap), 0)
        s.claimDaily(today: gap)
        XCTAssertEqual(s.profile.streak, 1)
    }

    func testTuneCoresColorsAndCaches() {
        let s = freshStore()
        let spark = Blaster.by("spark")
        XCTAssertFalse(s.tuneUp(spark))
        s.profile.sparks = 1000
        XCTAssertTrue(s.tuneUp(spark))
        XCTAssertEqual(s.tune("spark"), 1)
        XCTAssertEqual(s.profile.sparks, 1000 - Blaster.tuneCost(next: 1))
        XCTAssertGreaterThan(spark.damage(tune: 3), spark.damage)
        XCTAssertLessThan(spark.heat(tune: 3), spark.heat)

        s.profile.xp = 10_000
        s.toggleCore(.aegis); s.toggleCore(.glare)
        XCTAssertEqual(s.profile.cores.count, 2)
        XCTAssertEqual(s.profile.cores, [.aegis, .glare])

        s.selectColor("gold")
        XCTAssertNotEqual(s.profile.colorID, "gold")   // not owned

        s.profile.caches = 50
        var g = SeededRandom(seed: 5)
        var kinds = Set<String>()
        for _ in 0..<50 {
            switch s.openCache(using: &g) {
            case .sparks?: kinds.insert("s")
            case .color?: kinds.insert("c")
            case .xp?: kinds.insert("x")
            case nil: XCTFail("cache missing")
            }
        }
        XCTAssertEqual(s.profile.caches, 0)
        XCTAssertNil(s.openCache(using: &g))
        XCTAssertEqual(kinds, ["s", "c", "x"])
    }

    func testRecordAwards() {
        let s = freshStore()
        let a = s.recordMatch(tags: 3, won: true, fired: 20, landed: 12)
        XCTAssertEqual(a.caches, 1)
        XCTAssertEqual(s.profile.stats.wins, 1)
        XCTAssertTrue(s.profile.achievements.contains("first_win"))
        s.recordSolo(wave: 6, score: 900, drones: 30, bosses: 1, fired: 50, landed: 40)
        XCTAssertEqual(s.profile.stats.bestWave, 6)
        XCTAssertTrue(s.profile.achievements.contains("boss_1"))
        s.reset()
        XCTAssertEqual(s.profile.xp, 0)
    }

    func testPersistence() {
        let suite = "lumotag.tests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        let a = ProfileStore(defaults: d)
        a.profile.name = "Molier"
        a.setLang(.en)
        let b = ProfileStore(defaults: d)
        XCTAssertEqual(b.profile.name, "Molier")
        XCTAssertEqual(b.profile.settings.lang, .en)
        a.setLang(.ar)
    }
}

final class NetTests: XCTestCase {
    func testRoomCode() {
        var g = SeededRandom(seed: 9)
        for _ in 0..<50 { XCTAssertTrue(RoomCode.isValid(RoomCode.make(using: &g))) }
        XCTAssertEqual(RoomCode.normalize("ab-c d9x"), "ABCD")
        XCTAssertFalse(RoomCode.isValid("AB1D"))
        XCTAssertFalse(RoomCode.isValid("OOOO"))   // O and I are excluded to avoid confusion
    }

    func testWireRoundTrip() {
        let card = PlayerCard(id: "a", name: "سارة", colorID: "lime", blasterID: "nova", tune: 2, cores: [.aegis], team: 1, arSession: "S", isHost: false)
        let msgs: [Wire] = [
            .hello(card),
            .lobby(LobbyState(code: "ABCD", rules: MatchRules(mode: .teams, fairPlay: true), players: [card], started: false)),
            .beam(shooter: "a", target: nil, damage: 12, shot: 4),
            .beam(shooter: "a", target: "b", damage: 12, shot: 5),
            .core(player: "a", core: .glare),
            .go(at: 0),
            .leave("a"),
        ]
        for m in msgs { XCTAssertEqual(Wire.decode(m.encoded()), m) }
        XCTAssertNil(Wire.decode(Data([Wire.collabTag, 1, 2, 3])))
        XCTAssertNil(Wire.decode(Data()))
    }

    func testLobbyTeamsAndCapacity() {
        func c(_ id: String) -> PlayerCard { PlayerCard(id: id, name: id, colorID: "cyan", blasterID: "spark", tune: 0, cores: [], team: 0, arSession: nil, isHost: id == "h") }
        var s = LobbyState(code: "ABCD", rules: MatchRules(mode: .ffa), players: [c("h")], started: false)
        XCTAssertFalse(s.canStart)
        s.upsert(c("a"))
        XCTAssertTrue(s.canStart)
        s.upsert(c("b")); s.upsert(c("x"))
        XCTAssertFalse(s.canAdd())            // FFA max 4
        s.rules.mode = .teams
        s.upsert(c("y")); s.upsert(c("z"))
        XCTAssertFalse(s.canAdd())            // teams max 6
        s.rebalance()
        XCTAssertEqual(s.players.filter { $0.team == 0 }.count, 3)
        XCTAssertEqual(s.players.filter { $0.team == 1 }.count, 3)
        XCTAssertTrue(s.canStart)
        s.swapTeam("h")                       // full team: no swap
        XCTAssertEqual(s.players.filter { $0.team == 0 }.count, 3)
        // re-sending a card keeps the host's team choice
        let before = s.players.first { $0.id == "a" }!.team
        var changed = c("a"); changed.team = 1 - before; changed.blasterID = "pulse"
        s.upsert(changed)
        XCTAssertEqual(s.players.first { $0.id == "a" }?.team, before)
        XCTAssertEqual(s.players.first { $0.id == "a" }?.blasterID, "pulse")
    }
}

final class MiscTests: XCTestCase {
    func testEveryStringHasBothLanguagesAndMatchingPlaceholders() {
        for (k, v) in L.table {
            XCTAssertFalse(v.0.isEmpty, k); XCTAssertFalse(v.1.isEmpty, k)
            let count: (String) -> [String] = { s in ["%d", "%@"].map { p in "\(p)x\(s.components(separatedBy: p).count - 1)" } }
            XCTAssertEqual(count(v.0), count(v.1), "placeholders differ for \(k)")
        }
        L.lang = .en
        XCTAssertEqual(L.f("home.level", 3), "Level 3")
        L.lang = .ar
        XCTAssertTrue(L.t("home.party").contains("جماعي"))
    }

    func testNoViolentWords() {
        let banned = ["kill", "dead", "death", "blood", "gun", "shoot", "murder", "قتل", "دم", "مسدس", "رصاص"]
        for (_, v) in L.table {
            let s = (v.0 + " " + v.1).lowercased()
            for b in banned {
                XCTAssertFalse(s.range(of: "\\b\(b)\\b", options: .regularExpression) != nil, "found \(b) in \(v.0)")
            }
        }
    }

    func testBadgeIsDeterministicAndDistinct() {
        let a1 = BadgeMaker.image(playerID: "alpha", name: "A", color: .cyan, size: 128).pngData()
        let a2 = BadgeMaker.image(playerID: "alpha", name: "A", color: .cyan, size: 128).pngData()
        let b = BadgeMaker.image(playerID: "beta", name: "A", color: .cyan, size: 128).pngData()
        XCTAssertEqual(a1, a2)
        XCTAssertNotEqual(a1, b)
        XCTAssertNotEqual(BadgeMaker.seed(for: "x"), BadgeMaker.seed(for: "y"))
    }

    func testRayHit() {
        let o = SIMD3<Float>(0, 0, 0), d = SIMD3<Float>(0, 0, -1)
        XCTAssertEqual(ArenaCore.rayHit(origin: o, dir: d, center: [0, 0.1, -2], radius: 0.2) ?? -1, 2, accuracy: 0.001)
        XCTAssertNil(ArenaCore.rayHit(origin: o, dir: d, center: [0, 0.5, -2], radius: 0.2))
        XCTAssertNil(ArenaCore.rayHit(origin: o, dir: d, center: [0, 0, 2], radius: 0.2))      // behind
        XCTAssertNil(ArenaCore.rayHit(origin: o, dir: d, center: [0, 0, -40], radius: 0.2))    // too far
    }

    func testCatalogs() {
        XCTAssertEqual(Set(Blaster.all.map(\.id)).count, Blaster.all.count)
        XCTAssertEqual(Set(BeamColor.all.map(\.id)).count, BeamColor.all.count)
        XCTAssertTrue(Blaster.all.allSatisfy { $0.damage <= MatchEngine.maxBeamDamage })
        for s in SFX.Sound.allCases {
            XCTAssertNotNil(Bundle.main.url(forResource: s.rawValue, withExtension: "wav"), s.rawValue)
        }
    }
}

final class ModelBuildTests: XCTestCase {
    /// Builds every drone, boss and effect model (CPU mesh generation only; no rendering).
    func testAllModelsBuild() throws {
        #if arch(x86_64)
        // RealityKit's engine can't start in Intel CI simulators (no Metal GPU: SIGFPE in TextureManager::init).
        throw XCTSkip("RealityKit needs an Apple-silicon Simulator or a real iPhone")
        #else
        for k in DroneKind.allCases {
            let p = DroneFactory.drone(k)
            XCTAssertFalse(p.root.children.isEmpty, k.rawValue)
            XCTAssertEqual(p.flashTargets.count, 1, k.rawValue)
        }
        for b in BossKind.allCases {
            let p = DroneFactory.boss(b)
            XCTAssertNotNil(p.spinner, b.rawValue)
        }
        XCTAssertFalse(DroneFactory.orb(color: .cyan).children.isEmpty)
        XCTAssertFalse(DroneFactory.ring(color: .cyan).children.isEmpty)
        XCTAssertFalse(DroneFactory.buddy().children.isEmpty)
        let beacon = DroneFactory.beacon(color: .magenta, name: "سارة")
        XCTAssertNotNil(beacon.root.findEntity(named: "label"))
        #endif
    }
}
