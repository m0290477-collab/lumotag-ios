import XCTest
import UIKit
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
        // build 26: a new player starts in the device's language (one of the 16), English when it isn't one of them
        XCTAssertEqual(s.profile.settings.lang, Lang.deviceDefault)
        XCTAssertEqual(L.lang, Lang.deviceDefault)
        XCTAssertEqual(s.profile.blasterID, "ar")
        XCTAssertEqual(s.profile.secondaryID, "p9")
        XCTAssertFalse(s.isUnlocked(Blaster.by("launcher")))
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
        let ar = Blaster.by("ar")
        XCTAssertFalse(s.tuneUp(ar))
        s.profile.sparks = 1000
        XCTAssertTrue(s.tuneUp(ar))
        XCTAssertEqual(s.tune("ar"), 1)
        XCTAssertEqual(s.profile.sparks, 1000 - Blaster.tuneCost(next: 1))
        XCTAssertGreaterThan(ar.damage(tune: 3), ar.damage)
        XCTAssertLessThan(ar.reload(tune: 3), ar.reload)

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
        // realistic-looking taggers are named by class (pistol, rifle...) but no killing/blood language anywhere
        let banned = ["kill", "killed", "dead", "death", "blood", "murder", "gore", "قتل", "دم", "موت"]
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
        XCTAssertNil(ArenaCore.rayHit(origin: o, dir: d, center: [0, 0, -140], radius: 0.2))   // too far (build 28: hitscan reaches 120 m)
    }

    func testCatalogs() {
        XCTAssertEqual(Set(Blaster.all.map(\.id)).count, Blaster.all.count)
        XCTAssertEqual(Set(BeamColor.all.map(\.id)).count, BeamColor.all.count)
        XCTAssertTrue(Blaster.all.allSatisfy { $0.damage * $0.pellets <= MatchEngine.maxBeamDamage })
        XCTAssertTrue(Blaster.all.allSatisfy { $0.mag > 0 && $0.reload > 0 && $0.interval > 0 })
        XCTAssertEqual(Set(WeaponSkin.all.map(\.id)).count, WeaponSkin.all.count)
        for s in SFX.Sound.allCases {
            XCTAssertNotNil(SFX.Sound.url(s), s.rawValue)
        }
        for b in Blaster.all {
            XCTAssertNotNil(SFX.Sound(rawValue: b.sound), b.sound)
            XCTAssertNotNil(SFX.Sound(rawValue: b.reloadSound), b.reloadSound)
        }
        for m in ["music_menu", "music_match", "music_match2", "music_boss"] {
            XCTAssertNotNil(Bundle.main.url(forResource: m, withExtension: "m4a"), m)
        }
    }
}

final class ModelBuildTests: XCTestCase {
    /// Builds every drone, boss and effect entity (RealityKit; needs a GPU-capable Simulator or a real iPhone).
    func testAllModelsBuild() throws {
        #if arch(x86_64)
        throw XCTSkip("RealityKit needs an Apple-silicon Simulator or a real iPhone")
        #else
        for k in DroneKind.allCases {
            let p = DroneFactory.drone(k)
            XCTAssertNotNil(p.body?.children.first, k.rawValue)
            XCTAssertNotNil(p.hitGlow, k.rawValue)
        }
        for b in BossKind.allCases {
            let p = DroneFactory.boss(b)
            XCTAssertNotNil(p.spinner, b.rawValue)
        }
        for w in Blaster.all { XCTAssertNotNil(ModelLibrary.entity(w.model), w.model) }
        XCTAssertFalse(DroneFactory.orb(color: .cyan).children.isEmpty)
        XCTAssertFalse(DroneFactory.ring(color: .cyan).children.isEmpty)
        XCTAssertFalse(DroneFactory.buddy().children.isEmpty)
        let beacon = DroneFactory.beacon(color: .magenta, name: "سارة")
        XCTAssertNotNil(beacon.root.findEntity(named: "label"))
        #endif
    }
}

/// Pure checks of the baked model files (no rendering).
final class ModelFileTests: XCTestCase {
    func testEveryModelParses() throws {
        for name in ModelLibrary.weaponIDs + ModelLibrary.droneIDs + ModelLibrary.handIDs {
            let m = try LMesh.load(name)
            XCTAssertFalse(m.parts.isEmpty, name)
            // build 25: weapon files are fit data only (one tiny triangle); drones and hands keep full meshes
            if !ModelLibrary.weaponIDs.contains(name) { XCTAssertGreaterThan(m.triangleCount, 100, name) }
            for p in m.parts {
                XCTAssertEqual(p.positions.count, p.normals.count, name)
                XCTAssertEqual(p.positions.count, p.uvs.count, name)
                XCTAssertEqual(p.indices.count % 3, 0, name)
                XCTAssertTrue(p.indices.allSatisfy { Int($0) < p.positions.count }, name)
                for t in [p.material.texture, p.material.normalMap, p.material.roughMap, p.material.metalMap, p.material.aoMap].compactMap({ $0 }) {
                    XCTAssertNotNil(Bundle.main.url(forResource: t, withExtension: "png") ?? Bundle.main.url(forResource: t, withExtension: "jpg"), t)
                }
            }
            XCTAssertTrue(m.bboxMin.x < m.bboxMax.x && m.bboxMin.z < m.bboxMax.z, name)
        }
    }

    func testWeaponsPointForwardWithMuzzleAtFront() throws {
        for b in Blaster.all {
            let m = try LMesh.load(b.model)
            XCTAssertEqual(m.kind, "weapon")
            XCTAssertEqual(m.muzzle.z, m.bboxMin.z, accuracy: (m.bboxMax.z - m.bboxMin.z) * 0.02, b.id)    // barrel along -Z
            XCTAssertGreaterThan(m.bboxMax.z - m.bboxMin.z, m.bboxMax.x - m.bboxMin.x, b.id)
            XCTAssertNotNil(UIImage(named: "gthumb_" + b.model), "thumbnail \(b.model)")
            // the held model stays in front of the camera
            let rear = b.hold.z + m.bboxMax.z * b.hold.scale
            XCTAssertLessThan(rear, -0.05, b.id)
        }
        for t in ["fx_glow", "fx_flash", "fx_smoke", "fx_ring", "fx_floor", "fx_fire", "fx_shaft", "fx_mflame0"] {
            XCTAssertNotNil(Bundle.main.url(forResource: t, withExtension: "png"), t)
        }
    }

    /// Build 25: the photo-real weapons are gone; each weapon file keeps only what the energy gear, hands and aim
    /// line need (reload style, sight, grip, muzzle), and every weapon has an original gear design.
    func testWeaponFitFilesKeepHoldData() throws {
        for b in Blaster.all {
            let m = try LMesh.load(b.model)
            XCTAssertTrue(["pistol", "mag", "pump", "bolt", "revolver", "cylinder"].contains(m.arch), b.id)
            XCTAssertNotNil(m.sight, b.id)
            XCTAssertNotNil(m.grip, b.id)
            XCTAssertGreaterThan(m.sight!.y, m.muzzle.y - 0.01, b.id)
            XCTAssertLessThanOrEqual(m.triangleCount, 1, b.id)
            XCTAssertNotNil(GearCatalog.design(b.model), b.id)
        }
    }

    func testCorruptDataIsRejected() {
        XCTAssertThrowsError(try LMesh.parse(Data("nope".utf8)))
        var d = Data("LMSH".utf8); d.append(contentsOf: [1, 0, 0, 0, 200, 0, 0, 0]); d.append(Data("{}".utf8))
        XCTAssertThrowsError(try LMesh.parse(d))
    }
}

final class LoadoutTests: XCTestCase {
    func testMagazineReloadAndSwitch() {
        var l = Loadout(primary: Blaster.by("ar"), secondary: Blaster.by("p9"))
        var t = 0.0
        var fired = 0
        while l.fire(now: t) == .fired { fired += 1; t += 0.2 }
        XCTAssertEqual(fired, 30)
        XCTAssertEqual(l.rounds, 0)
        // the empty trigger pull started a reload
        XCTAssertTrue(l.isReloading)
        XCTAssertEqual(l.fire(now: t + 0.1), .busy)
        XCTAssertNotNil(l.reloadProgress(now: t + 0.5))
        l.update(now: t + 2.5)
        XCTAssertFalse(l.isReloading)
        XCTAssertEqual(l.rounds, 30)
        // rate of fire is enforced
        XCTAssertEqual(l.fire(now: t + 3), .fired)
        XCTAssertEqual(l.fire(now: t + 3.01), .busy)
        // switch to the pistol: keeps its own magazine, short switch delay
        XCTAssertTrue(l.switchWeapon(now: t + 4))
        XCTAssertEqual(l.current.id, "p9")
        XCTAssertEqual(l.rounds, Blaster.by("p9").mag)  // build 27: Nabu Spark holds 14
        XCTAssertEqual(l.fire(now: t + 4.1), .busy)
        XCTAssertEqual(l.fire(now: t + 4.6), .fired)
        XCTAssertTrue(l.switchWeapon(now: t + 5))
        XCTAssertEqual(l.rounds, 29)
        // quick reload core
        l.refill()
        XCTAssertEqual(l.rounds, 30)
        XCTAssertFalse(l.startReload(now: t + 6))       // full mag: nothing to do
    }

    func testEquipSlotsNeverHoldTheSameWeapon() {
        let s = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.tests.\(UUID().uuidString)")!)
        s.equip(Blaster.by("p9"))                         // p9 was secondary -> slots swap
        XCTAssertEqual(s.profile.blasterID, "p9")
        XCTAssertEqual(s.profile.secondaryID, "ar")
        s.equip(Blaster.by("sniper"))                     // locked at level 1
        XCTAssertEqual(s.profile.blasterID, "p9")
        s.profile.xp = 100_000
        s.equip(Blaster.by("sniper"), secondary: true)
        XCTAssertEqual(s.profile.secondaryID, "sniper")
        XCTAssertEqual(s.card().secondaryID, "sniper")
    }
}

final class CosmeticsTests: XCTestCase {
    private func store() -> ProfileStore { ProfileStore(defaults: UserDefaults(suiteName: "lumotag.tests.\(UUID().uuidString)")!) }

    func testSkinsEffectsAndTracersCostSparksOnly() {
        let s = store()
        let desert = WeaponSkin.by("desert")
        XCTAssertFalse(s.buySkin(desert))
        s.profile.sparks = 5000
        s.profile.xp = Progression.totalXP(toLevel: 3)    // build 19: Sumer Clay unlocks at level 2
        XCTAssertTrue(s.buySkin(desert))
        XCTAssertEqual(s.profile.sparks, 5000 - desert.price)
        s.applySkin(desert, to: Blaster.by("ar"))
        XCTAssertEqual(s.skin(for: Blaster.by("ar")).id, "desert")
        XCTAssertFalse(s.buySkin(WeaponSkin.by("gold")))   // needs level 20
        XCTAssertTrue(s.buyEffect(.prism))
        s.selectEffect(.prism)
        XCTAssertEqual(s.profile.tagEffect, "prism")
        XCTAssertTrue(s.buyColor(BeamColor.by("gold")))
        XCTAssertTrue(s.profile.ownedColors.contains("gold"))
    }

    func testDailySpinOncePerDay() {
        let s = store()
        let d = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 12))!
        var g = SeededRandom(seed: 4)
        let before = s.profile
        XCTAssertNotNil(s.spin(today: d, using: &g))
        XCTAssertNil(s.spin(today: d, using: &g))
        XCTAssertNotEqual(s.profile, before)              // a reward or gift was given (and the day recorded)
        XCTAssertTrue(s.canSpin(today: Calendar.current.date(byAdding: .day, value: 1, to: d)!))
    }

    func testOldProfilesStillLoad() throws {
        // a build-1 profile: no new fields, old blaster id
        let json = #"{"playerID":"X","name":"Molier","xp":900,"sparks":70,"caches":1,"colorID":"lime","ownedColors":["cyan","lime"],"blasterID":"spark","tunes":{"spark":2},"cores":["coolant","mend"],"streak":3,"achievements":["first_match"],"stats":{"matches":2,"wins":1,"tags":5,"beamsFired":40,"beamsLanded":20,"drones":9,"bosses":0,"bestWave":4,"bestScore":300,"practiceBest":7},"settings":{"lang":"en","sound":true,"haptics":false,"lefty":false,"safetyAccepted":true}}"#
        let p = try JSONDecoder().decode(Profile.self, from: Data(json.utf8))
        XCTAssertEqual(p.name, "Molier")
        XCTAssertEqual(p.xp, 900)
        XCTAssertEqual(p.blasterID, "ar")
        XCTAssertEqual(p.secondaryID, "p9")
        XCTAssertEqual(p.stats.bestWave, 4)
        XCTAssertTrue(p.settings.safetyAccepted)
        XCTAssertTrue(p.settings.music)
        XCTAssertEqual(p.ownedSkins, ["factory"])
    }

    func testLocalStandings() {
        let s = store()
        s.recordSolo(wave: 3, score: 100, drones: 5, bosses: 0, fired: 10, landed: 5)
        s.recordSolo(wave: 7, score: 900, drones: 20, bosses: 1, fired: 50, landed: 30)
        XCTAssertEqual(s.profile.runs.first?.wave, 7)
        let a = MatchPlayer(id: "a", name: "Sara", colorID: "lime", team: 0, shield: 0, tags: 2)
        s.recordBoard([a], winners: ["a"])
        s.recordBoard([a], winners: [])
        XCTAssertEqual(s.profile.board.first?.matches, 2)
        XCTAssertEqual(s.profile.board.first?.wins, 1)
        XCTAssertEqual(s.profile.board.first?.tags, 4)
    }

    func testRadarProjection() {
        let pose = ArenaCore.Pose(pos: .zero, fwd: [0, 0, -1], up: [0, 1, 0], right: [1, 0, 0])
        let ahead = RadarView.project([0, 0, -3], from: pose)
        XCTAssertEqual(ahead.0, 0, accuracy: 0.001); XCTAssertEqual(ahead.1, 0.5, accuracy: 0.001)
        let right = RadarView.project([3, 0, 0], from: pose)
        XCTAssertEqual(right.0, 0.5, accuracy: 0.001)
        let far = RadarView.project([0, 0, 30], from: pose)
        XCTAssertEqual(far.1, -1, accuracy: 0.001)     // clamped to the edge, behind
    }
}


final class JuiceTests: XCTestCase {
    func testComboMultiTagsAndStreaks() {
        var c = ComboTracker()
        for i in 0..<10 { c.hit(now: Double(i) * 0.5) }
        XCTAssertEqual(c.combo, 10)
        XCTAssertEqual(c.multiplier, 3)
        c.update(now: 4.5 + ComboTracker.comboWindow + 0.1)
        XCTAssertEqual(c.combo, 0)
        XCTAssertEqual(c.best, 10)
        XCTAssertEqual(c.tag(now: 10).multi, 1)
        XCTAssertEqual(c.tag(now: 11).multi, 2)
        XCTAssertEqual(c.tag(now: 12).multi, 3)
        XCTAssertEqual(c.tag(now: 20).multi, 1)        // too late: new chain
        XCTAssertEqual(c.streak, 4)
        c.hurt()
        XCTAssertEqual(c.streak, 0)
        L.lang = .en
        XCTAssertEqual(ComboTracker.multiName(2), "DOUBLE TAG")
        XCTAssertNil(ComboTracker.multiName(1))
        XCTAssertNotNil(ComboTracker.streakName(5))
        XCTAssertNil(ComboTracker.streakName(6))
        L.lang = .ar
        XCTAssertNotNil(ComboTracker.multiName(3))
    }

    func testPowerUpsAndMissions() {
        XCTAssertNil(PowerUp.drop(roll: 0.9, boss: false, pick: 0.1))
        XCTAssertEqual(PowerUp.drop(roll: 0.05, boss: false, pick: 0.0), .shield)
        XCTAssertEqual(PowerUp.drop(roll: 0.99, boss: true, pick: 0.99), .slowmo)
        XCTAssertTrue(PowerUp.allCases.allSatisfy { $0 == .shield ? $0.duration == 0 : $0.duration > 0 })
        var e = SoloEngine(seed: 3)
        _ = e.takeHit(50)
        e.heal(30)
        XCTAssertEqual(e.shield, 80)
        e.heal(500)
        XCTAssertEqual(e.shield, e.maxShield)
        e.bonus(120)
        XCTAssertEqual(e.score, 120)
        var m = SoloMissions(seed: 9)
        XCTAssertEqual(m.list.count, 3)
        XCTAssertEqual(Set(m.list.map(\.kind)).count, 3)
        XCTAssertEqual(SoloMissions(seed: 9), m)       // deterministic
        let k = m.list[0].kind
        var done: [SoloMission] = []
        for _ in 0..<30 { done += m.record(k) }
        XCTAssertEqual(done.count, 1)                 // completes once
        XCTAssertEqual(m.completed, 1)
    }

    func testNewSettingsDefaultsForOldProfiles() throws {
        let old = Data(#"{"lang":"en","sound":true}"#.utf8)
        let s = try JSONDecoder().decode(Settings.self, from: old)
        XCTAssertFalse(s.cinematic)
        XCTAssertTrue(s.intro)
        XCTAssertFalse(s.occlusion)
        XCTAssertFalse(s.showFPS)
    }

    /// Build 5: a profile saved by builds 3-4 with cinematic ON is switched OFF once; after that the choice sticks.
    func testCinematicMigratesOffOnceThenSticks() throws {
        let b4 = Data(#"{"lang":"ar","cinematic":true,"intro":true}"#.utf8)
        var s = try JSONDecoder().decode(Settings.self, from: b4)
        XCTAssertFalse(s.cinematic)
        s.cinematic = true
        s.occlusion = true
        let again = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertTrue(again.cinematic)
        XCTAssertTrue(again.occlusion)
        XCTAssertEqual(again.fxVersion, 25)
    }

    func testPerfGuardStepsDownWhenSlowAndBackUpWhenSmooth() {
        let g = PerfGuard()
        guard ProcessInfo.processInfo.thermalState == .nominal else { return }
        XCTAssertEqual(g.level, 2)
        for _ in 0..<200 { g.tick(1.0 / 30) }       // ~6.7 s at 30 fps
        XCTAssertLessThan(g.level, 2)
        let low = g.level
        for _ in 0..<1500 { g.tick(1.0 / 60) }      // 25 s smooth
        XCTAssertGreaterThan(g.level, low)
        XCTAssertGreaterThanOrEqual(g.maxFX, 60)
        XCTAssertLessThanOrEqual(g.maxLights, 2)
    }

    func testSettingsKeepEveryFieldAcrossSave() throws {
        var s = Settings()
        s.showFPS = true
        let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
    }
}


/// Round 4: device tier, 2048 maps, hands/drones, solo modes, scope lens maths.
final class Round4Tests: XCTestCase {
    func testDeviceTier() {
        XCTAssertTrue(DeviceTier.isHigh(identifier: "iPhone16,1", memory: 8_000_000_000))   // 15 Pro
        XCTAssertTrue(DeviceTier.isHigh(identifier: "iPhone17,2", memory: 8_000_000_000))
        XCTAssertFalse(DeviceTier.isHigh(identifier: "iPhone15,4", memory: 6_000_000_000))  // 15
        XCTAssertFalse(DeviceTier.isHigh(identifier: "iPhone16,1", memory: 6_000_000_000))
        XCTAssertFalse(DeviceTier.isHigh(identifier: "iPad14,1", memory: 16_000_000_000))
        XCTAssertFalse(DeviceTier.isHigh(identifier: "x86_64", memory: 16_000_000_000))
    }

    func testTieredTextureSelection() {
        let saved = ModelLibrary.hiResWeapon
        defer { ModelLibrary.hiResWeapon = saved }
        ModelLibrary.hiResWeapon = nil
        XCTAssertEqual(ModelLibrary.tiered("wt_ar_albedo"), "wt_ar_albedo")
        ModelLibrary.hiResWeapon = "ar"
        // build 25: the 2k realistic weapon maps were removed, so tiering falls back to the base name
        XCTAssertEqual(ModelLibrary.tiered("wt_ar_albedo"), "wt_ar_albedo")
        XCTAssertEqual(ModelLibrary.tiered("wt_ar_normal"), "wt_ar_normal")
        XCTAssertEqual(ModelLibrary.tiered("wt_ar_rough"), "wt_ar_rough")
        XCTAssertEqual(ModelLibrary.tiered("wt_ak_albedo"), "wt_ak_albedo")
        // build 25: the realistic weapon textures no longer ship (energy gear has no texture maps)
        for w in ModelLibrary.weaponIDs.map({ String($0.dropFirst(2)) }) {
            for k in ["albedo", "normal"] {
                XCTAssertNil(Bundle.main.url(forResource: "wt_\(w)_\(k)_2k", withExtension: "jpg"), w + k)
                XCTAssertNil(Bundle.main.url(forResource: "wt_\(w)_\(k)", withExtension: "jpg"), w + k)
            }
        }
    }

    func testHandsAndDronesPresent() {
        XCTAssertEqual(ModelLibrary.handIDs.count, ModelLibrary.weaponIDs.count)
        for n in ModelLibrary.handIDs + ModelLibrary.droneIDs {
            XCTAssertNotNil(LMesh.url(n), n)
        }
        for d in ModelLibrary.droneIDs { XCTAssertNotNil(Bundle.main.url(forResource: "thumb_" + d, withExtension: "png"), d) }
    }

    func testModeRules() {
        XCTAssertEqual(SoloModeKind.allCases.count, 4)
        XCTAssertEqual(TimeAttackRules.medal(tags: 0), 0)
        XCTAssertEqual(TimeAttackRules.medal(tags: 22), 2)
        XCTAssertEqual(TimeAttackRules.medal(tags: 99), 3)
        XCTAssertEqual(DefendRules.plan(wave: 1).count, 6)
        XCTAssertEqual(DefendRules.plan(wave: 9).count, 16)
        XCTAssertTrue(DefendRules.plan(wave: 1).allSatisfy { $0.kind == .mote })
        XCTAssertEqual(BossRushRules.order.count, 5)
        XCTAssertGreaterThan(BossRushRules.hp(index: 4), BossRushRules.order[4].baseHP)
        XCTAssertFalse(BossRushRules.escorts(index: 0).isEmpty)
    }

    func testModeRewardsAndStandings() {
        let gold = ModeOutcome(mode: .timeAttack, score: 3000, won: true, tags: 40)
        XCTAssertEqual(gold.medal, 3)
        XCTAssertEqual(gold.award.caches, 1)
        let fast = ModeOutcome(mode: .bossRush, score: 1, won: true, bosses: 5, seconds: 100)
        let slow = ModeOutcome(mode: .bossRush, score: 1, won: true, bosses: 5, seconds: 200)
        XCTAssertGreaterThan(fast.rankValue, slow.rankValue)
        XCTAssertEqual(fast.award.caches, 2)
        let store = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.r4.\(UUID().uuidString)")!)
        store.recordMode(slow, drones: 3, fired: 10, landed: 5)
        store.recordMode(fast, drones: 3, fired: 10, landed: 5)
        store.recordMode(ModeOutcome(mode: .defend, score: 500, won: true, waves: 6), drones: 20, fired: 30, landed: 20)
        XCTAssertEqual(store.profile.modeBest["bossRush"], fast.rankValue)
        XCTAssertEqual(store.profile.modeWins["bossRush"], 2)
        let rush = store.profile.runs.filter { $0.modeKind == .bossRush }
        XCTAssertEqual(rush.first?.seconds, 100)
        XCTAssertTrue(store.profile.achievements.contains("rush_clear"))
        XCTAssertTrue(store.profile.achievements.contains("core_keeper"))
    }

    func testLensMaths() {
        let size = CGSize(width: 800, height: 400)
        let c = ScopeLens.lensToView(x: 0.5, y: 0.5, viewSize: size, zoom: 2.6)
        XCTAssertEqual(c.x, 0.5, accuracy: 1e-5); XCTAssertEqual(c.y, 0.5, accuracy: 1e-5)
        let edge1 = ScopeLens.lensToView(x: 1, y: 0.5, viewSize: size, zoom: 1)
        let edgeZ = ScopeLens.lensToView(x: 1, y: 0.5, viewSize: size, zoom: 2.6)
        XCTAssertEqual(edge1.x - 0.5, (edgeZ.x - 0.5) * 2.6, accuracy: 1e-4)
        XCTAssertEqual(edge1.x, (400 + 160) / 800, accuracy: 1e-4)
    }
}

/// Build 7: sustained fire must not grow anything, heat guard, solo results, pistol hold, driving reminder.
final class Build7Tests: XCTestCase {
    private final class Dummy {}

    /// 300 shots at a realistic rate through pools sized like the game's (impact flash + glow, smoke, 6 sparks,
    /// tracer): objects are only created while the pools warm up, then the count stays flat to shot 300.
    func testPoolsDoNotGrowOver300Shots() {
        let sprites = Pool<Dummy>(capacity: 140) { Dummy() }
        let sparks = Pool<Dummy>(capacity: 110) { Dummy() }
        let beams = Pool<Dummy>(capacity: 24) { Dummy() }
        sprites.prewarm(90); sparks.prewarm(70); beams.prewarm(12)
        var live: [(Pool<Dummy>, Dummy, Double)] = []
        var t = 0.0
        var createdAt50 = 0
        for shot in 1...300 {
            // fire: 3 sprites, 6 sparks, 1 beam (lives 0.08 ... 1.1 s)
            for life in [0.08, 0.18, 1.1] { if let d = sprites.acquire() { live.append((sprites, d, t + life)) } }
            for _ in 0..<6 { if let d = sparks.acquire() { live.append((sparks, d, t + 0.7)) } }
            if let d = beams.acquire() { live.append((beams, d, t + 0.1)) }
            // 0.075 s between shots (Viper SMG), simulated at 60 fps
            for _ in 0..<5 {
                t += 1.0 / 60
                live.removeAll { item in
                    if item.2 <= t { item.0.release(item.1); return true }
                    return false
                }
            }
            if shot == 50 { createdAt50 = sprites.created + sparks.created + beams.created }
        }
        let createdAt300 = sprites.created + sparks.created + beams.created
        XCTAssertEqual(createdAt300, createdAt50, "pools grew during sustained fire")
        XCTAssertLessThanOrEqual(sprites.created, 140)
        XCTAssertLessThanOrEqual(sparks.created, 110)
        XCTAssertLessThanOrEqual(beams.created, 24)
    }

    func testPoolRefusesBeyondCapacity() {
        let p = Pool<Dummy>(capacity: 3) { Dummy() }
        let a = p.acquire(), b = p.acquire(), c = p.acquire()
        XCTAssertNotNil(a); XCTAssertNotNil(b); XCTAssertNotNil(c)
        XCTAssertNil(p.acquire())
        p.release(a!)
        XCTAssertTrue(p.acquire() === a)
        XCTAssertEqual(p.created, 3)
    }

    /// Ejected casings: never more than 6 alive, the oldest is recycled.
    func testCasingRingHardCap() {
        var ring = RecycleRing<Int>(cap: WeaponRig.maxCasings)
        var evicted = 0
        for i in 0..<300 { if ring.push(i) != nil { evicted += 1 } }
        XCTAssertEqual(ring.count, 6)
        XCTAssertEqual(evicted, 294)
        XCTAssertEqual(ring.items, [294, 295, 296, 297, 298, 299])
        ring.retain { $0 % 2 == 0 }
        XCTAssertEqual(ring.items, [294, 296, 298])
    }

    /// HUD publishes are capped at 30 per second however many bullets / hits change it.
    func testHUDThrottleCapsPublishes() {
        var th = PublishThrottle(hz: 30)
        var t = 0.0
        for _ in 0..<600 {          // 10 s of 60 fps frames, each with a change
            _ = th.ready(t)
            t += 1.0 / 60
        }
        XCTAssertLessThanOrEqual(th.sent, 301)
        XCTAssertGreaterThanOrEqual(th.sent, 290)
        var hot = PublishThrottle(hz: 20)
        t = 0
        for _ in 0..<600 { _ = hot.ready(t); t += 1.0 / 60 }
        XCTAssertLessThanOrEqual(hot.sent, 201)
    }

    /// The real effect pools: 300 shots worth of effects through ArenaCore create nothing after warm-up.
    func testArenaEffectsDoNotGrowOver300Shots() throws {
        #if arch(x86_64)
        throw XCTSkip("RealityKit needs an Apple-silicon Simulator or a real iPhone")
        #else
        let core = ArenaCore(preferAR: false)
        core.prewarmFX(colors: [.cyan])
        let before = core.fxCreated
        for i in 0..<300 {
            let p = SIMD3<Float>(Float(i % 7) * 0.1, 0, -2)
            core.beam(from: .zero, to: p, color: .cyan, width: 0.009)
            core.impact(at: p, color: .cyan)
        }
        XCTAssertLessThanOrEqual(core.fxCreated - before, 140 + 110 + 24)
        let mats = FX.materialsBuilt
        for _ in 0..<300 { core.impact(at: [0, 0, -2], color: .cyan) }
        XCTAssertEqual(FX.materialsBuilt, mats, "materials created during sustained fire")
        #endif
    }

    /// Audio: shots never create players or voices.
    func testSFXObjectsFixedOver300Shots() {
        let sfx = SFX.shared
        let before = sfx.objectCounts()
        for _ in 0..<300 { sfx.play(.shotSMG, volume: 0.75); sfx.play(.casing, volume: 0.35) }
        let after = sfx.objectCounts()
        XCTAssertEqual(before.players, after.players)
        XCTAssertEqual(before.voices, after.voices)
        XCTAssertLessThanOrEqual(after.voices, SFX.voiceCount)
    }

    func testThermalReactsEarly() {
        XCTAssertEqual(PerfGuard.cap(for: .nominal), 2)
        XCTAssertEqual(PerfGuard.cap(for: .fair), 1)
        XCTAssertEqual(PerfGuard.cap(for: .serious), 0)
        XCTAssertEqual(PerfGuard.cap(for: .critical), 0)
        let g = PerfGuard()
        g.simulateThermal(.fair)
        XCTAssertLessThanOrEqual(g.level, 1)
        g.simulateThermal(.serious)
        XCTAssertEqual(g.level, 0)
        XCTAssertTrue(g.isHot)
        XCTAssertEqual(g.maxLights, 0)
        XCTAssertLessThanOrEqual(g.maxFX, 40)
        XCTAssertTrue(DeviceTier.allowsHiRes(.nominal))
        XCTAssertFalse(DeviceTier.allowsHiRes(.fair))
        XCTAssertFalse(DeviceTier.allowsHiRes(.serious))
    }

    /// Handguns sit further out and smaller, like a real FPS pistol (owner: P9 looked oversized / too close).
    func testHandgunHoldsFurtherOut() {
        for id in ["p9", "magnum"] {
            let h = Blaster.by(id).hold
            XCTAssertLessThanOrEqual(h.z, -0.48, id)
            XCTAssertLessThanOrEqual(h.scale, 0.75, id)
        }
    }

    func testDrivingReminderIsLocalised() {
        let saved = L.lang
        defer { L.lang = saved }
        L.lang = .en
        XCTAssertTrue(L.t("check.drive").lowercased().contains("driving"))
        L.lang = .ar
        XCTAssertTrue(L.t("check.drive").contains("سايق"))
    }
}

/// Build 8: room damage, portal, advanced settings, attachments / upgrade levels, Lumo Shop ledger.
final class Build8Tests: XCTestCase {
    private func freshStore() -> ProfileStore {
        ProfileStore(defaults: UserDefaults(suiteName: "lumotag.b8.\(UUID().uuidString)")!)
    }

    func testDecalPoolCapsAndRecyclesOldest() {
        var r = DecalRing(cap: 40, life: 20, fade: 3)
        var recycled = 0
        for i in 0..<45 {
            let (idx, rec) = r.place(now: Double(i) * 0.1)
            XCTAssertTrue(idx >= 0 && idx < 40)
            if rec { recycled += 1 }
        }
        XCTAssertEqual(r.liveCount, 40)
        XCTAssertEqual(recycled, 5)
        XCTAssertEqual(r.slots.count, 40)                 // never grows
        // a lower live limit (hot phone) recycles earlier
        var hot = DecalRing(cap: 40)
        for i in 0..<20 { _ = hot.place(now: Double(i), limit: 14) }
        XCTAssertEqual(hot.liveCount, 14)
        // fade over the last 3 s, gone after 20 s
        var f = DecalRing(cap: 4, life: 20, fade: 3)
        let (i, _) = f.place(now: 0)
        XCTAssertEqual(f.alpha(i, now: 10), 1)
        XCTAssertEqual(f.alpha(i, now: 18.5), 0.5, accuracy: 0.01)
        XCTAssertEqual(f.alpha(i, now: 20.5), 0)
        XCTAssertEqual(f.expire(now: 21), 1)
        XCTAssertEqual(f.liveCount, 0)
    }

    func testSurfaceClassificationToEffect() {
        let up = SIMD3<Float>(0, 1, 0), down = SIMD3<Float>(0, -1, 0), side = SIMD3<Float>(1, 0, 0)
        XCTAssertEqual(SurfaceClassifier.kind(.wall, normal: side, aboveFloor: 1), .wall)
        XCTAssertEqual(SurfaceClassifier.kind(.window, normal: side, aboveFloor: 1.2), .wall)   // build 11: no glass
        XCTAssertEqual(SurfaceClassifier.kind(.table, normal: up, aboveFloor: 0.75), .wood)
        XCTAssertEqual(SurfaceClassifier.kind(.seat, normal: up, aboveFloor: 0.45), .fabric)
        XCTAssertEqual(SurfaceClassifier.kind(.floor, normal: up, aboveFloor: 0), .floor)
        XCTAssertEqual(SurfaceClassifier.kind(.ceiling, normal: down, aboveFloor: 2.5), .ceiling)
        // no LiDAR mesh: planes only
        XCTAssertEqual(SurfaceClassifier.kind(nil, normal: up, aboveFloor: 0.02), .floor)
        XCTAssertEqual(SurfaceClassifier.kind(nil, normal: up, aboveFloor: 0.8), .wood)
        XCTAssertEqual(SurfaceClassifier.kind(nil, normal: side, aboveFloor: 1.0), .wall)
        XCTAssertEqual(SurfaceClassifier.kind(nil, normal: down, aboveFloor: nil), .ceiling)
        // LiDAR mesh seen but not classed, upright at screen height: treated as a screen / glass
        XCTAssertEqual(SurfaceClassifier.kind(.unclassified, normal: side, aboveFloor: 1.0), .wall)  // build 10: no TV/glass guess
        XCTAssertEqual(SurfaceClassifier.kind(.unclassified, normal: side, aboveFloor: 2.6), .wall)
        // effects per surface
        // build 11: every surface gets only one small scorch mark (no holes, cracks, glass webs, debris or breaks)
        for k in SurfaceKind.allCases { XCTAssertEqual(SurfaceFX.of(k).decals, [.scorch]) }
        XCTAssertEqual(DecalKind.allCases, [.scorch, .hole])
        XCTAssertEqual(SurfaceFX.of(.wood).sound, .hitWood)
        XCTAssertEqual(SurfaceFX.of(.wall).sound, .hitWall)
        XCTAssertLessThanOrEqual(RoomDamage.decalCap, 24)
        for d in DecalKind.allCases { XCTAssertNotNil(Bundle.main.url(forResource: d.texture, withExtension: "png"), d.texture) }
        // grid keys: same cell -> same key, next cell -> different
        XCTAssertEqual(RoomDamage.key([0.01, 0.01, 0.01]), RoomDamage.key([0.15, 0.1, 0.19]))
        XCTAssertNotEqual(RoomDamage.key([0.01, 0.01, 0.01]), RoomDamage.key([0.25, 0.01, 0.01]))
        XCTAssertNotEqual(RoomDamage.key([-0.01, 0, 0]), RoomDamage.key([0.01, 0, 0]))
    }

    /// Build 11: glass breaking is gone completely: no glass surface, no glass sounds, no glass textures.
    func testNoGlassBreaking() {
        let side = SIMD3<Float>(1, 0, 0)
        for c: MeshClass? in [.window, .unclassified, nil] {
            XCTAssertEqual(SurfaceClassifier.kind(c, normal: side, aboveFloor: 1.0), .wall)
        }
        XCTAssertFalse(SurfaceKind.allCases.map { "\($0)" }.contains("glass"))
        for name in ["hit_glass", "break_glass", "break_wall"] {
            XCTAssertNil(Bundle.main.url(forResource: name, withExtension: "wav"), name)
        }
        // Build 20: "dec_hole" is now the intended solo bullet-hole decal on walls (no glass), so it is allowed.
        for name in ["dec_web", "dec_crack", "dec_break"] {
            XCTAssertNil(Bundle.main.url(forResource: name, withExtension: "png"), name)
        }
        for q in QualityPreset.allCases { XCTAssertFalse(q.caps.cutouts) }
    }

    func testSettingsPersistAndDecodeOldSaves() throws {
        let suite = "lumotag.b8.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        let s = ProfileStore(defaults: d)
        s.profile.settings.quality = .low
        s.profile.settings.roomDamage = false
        s.profile.settings.frameRate = 30
        s.profile.settings.crosshair = .circle
        s.profile.settings.crosshairColor = 0xB6FF3B
        s.profile.settings.colorBlind = .deuteranopia
        s.profile.settings.hudScale = 1.2
        s.profile.settings.fireOffsetX = 0.4
        s.profile.settings.masterVolume = 0.3
        s.profile.settings.autoFire = true
        let again = ProfileStore(defaults: d)
        XCTAssertEqual(again.profile.settings, s.profile.settings)
        XCTAssertEqual(again.profile.settings.quality, .low)
        XCTAssertEqual(again.profile.settings.colorBlind, .deuteranopia)
        // a build-7 save without the new keys gets the defaults
        let old = #"{"lang":"en","sound":true,"music":false,"haptics":true,"lefty":true,"safetyAccepted":true,"fxVersion":5,"showFPS":true}"#
        let o = try JSONDecoder().decode(Settings.self, from: Data(old.utf8))
        XCTAssertEqual(o.quality, .auto)
        XCTAssertTrue(o.roomDamage)
        XCTAssertEqual(o.frameRate, 30)   // build 16: older saves go to 30 fps once
        XCTAssertEqual(o.crosshair, .cross)
        XCTAssertTrue(o.lefty)
        XCTAssertTrue(o.showFPS)
        XCTAssertEqual(o.musicVolume, 0)   // build 9: "music off" became volume 0
        XCTAssertTrue(o.music)
        // out-of-range values are clamped
        let bad = #"{"hudScale":9,"effectsDensity":0,"frameRate":144,"fireOffsetY":-7}"#
        let b = try JSONDecoder().decode(Settings.self, from: Data(bad.utf8))
        XCTAssertEqual(b.hudScale, 1.25)
        XCTAssertEqual(b.effectsDensity, 0.3)
        XCTAssertEqual(b.frameRate, 30)
        XCTAssertEqual(b.fireOffsetY, -1)
    }

    func testQualityPresetMapping() {
        XCTAssertEqual(QualityPreset.low.caps.maxLevel, 0)
        XCTAssertFalse(QualityPreset.low.caps.cutouts)
        XCTAssertFalse(QualityPreset.low.caps.sceneMesh)
        XCTAssertEqual(QualityPreset.medium.caps.maxLevel, 1)
        XCTAssertFalse(QualityPreset.medium.caps.cutouts)
        XCTAssertTrue(QualityPreset.medium.caps.sceneMesh)
        XCTAssertEqual(QualityPreset.high.caps.maxLevel, 2)
        XCTAssertFalse(QualityPreset.high.caps.reflections)
        XCTAssertTrue(QualityPreset.ultra.caps.reflections)
        XCTAssertEqual(QualityPreset.auto.caps.maxDecals, 24)   // build 28: clearly visible marks
        XCTAssertFalse(QualityPreset.auto.caps.reflections)
        for q in QualityPreset.allCases { XCTAssertLessThanOrEqual(q.caps.maxDecals, RoomDamage.decalCap) }
        // PerfGuard never goes above the preset
        let g = PerfGuard()
        g.presetCap = QualityPreset.low.caps.maxLevel
        XCTAssertEqual(g.level, 0)
        let m = PerfGuard()
        m.presetCap = 1
        XCTAssertLessThanOrEqual(m.level, 1)
        // settings feed the runtime caps
        let saved = GameConfig.settings
        defer { GameConfig.settings = saved }
        var s = Settings()
        s.quality = .high
        s.effectsDensity = 0.5
        s.hiResTextures = false
        s.batterySaver = false   // build 25: saver is on by default; this checks High performance caps
        GameConfig.settings = s
        XCTAssertEqual(GameConfig.caps.effects, 0.5, accuracy: 0.001)
        XCTAssertFalse(GameConfig.caps.hiRes)
        XCTAssertEqual(GameConfig.caps.maxLevel, 2)
    }

    func testPortalTimeline() {
        XCTAssertEqual(PortalTimeline.scale(at: 0), 0)
        XCTAssertEqual(PortalTimeline.scale(at: PortalTimeline.openTime), 1, accuracy: 0.001)
        XCTAssertEqual(PortalTimeline.scale(at: 5), 1)
        let peak = stride(from: 0.0, through: PortalTimeline.openTime, by: 0.02).map { PortalTimeline.scale(at: $0) }.max() ?? 0
        XCTAssertGreaterThan(peak, 1)                                      // snaps open with a small overshoot
        XCTAssertFalse(PortalTimeline.canSpawn(at: 0.3))
        XCTAssertTrue(PortalTimeline.canSpawn(at: 1.0))
        XCTAssertFalse(PortalTimeline.canSpawn(at: 4, closedAt: 3))
        XCTAssertTrue(PortalTimeline.isOpen(at: 3.2, closedAt: 3))
        XCTAssertFalse(PortalTimeline.isOpen(at: 3 + PortalTimeline.closeTime + 0.01, closedAt: 3))
        XCTAssertLessThan(PortalTimeline.scale(at: 3.3, closedAt: 3), 1)
        // build 34: the gate and its textures are gone from the app
        for t in ["portal_ring", "portal_vortex"] { XCTAssertNil(Bundle.main.url(forResource: t, withExtension: "png"), t) }
    }

    func testAttachmentsAndUpgradeLevels() {
        let ar = Blaster.by("ar")
        let m = ar.modded([.extMag, .grip, .holo])
        XCTAssertEqual(m.mag, 45)
        XCTAssertLessThan(m.recoil, ar.recoil)
        XCTAssertGreaterThan(m.assist, ar.assist)
        XCTAssertGreaterThan(m.reload, ar.reload)
        XCTAssertEqual(m.attachments.count, 3)
        // one per slot: the later optic wins
        XCTAssertEqual(ar.fitted([.redDot, .scope4x]).filter { $0.slot == .optic }, [.scope4x])
        XCTAssertTrue(ar.modded([.scope4x]).usesScopeLens)
        XCTAssertTrue(ar.modded([.suppressor]).suppressed)
        XCTAssertFalse(Attachment.scope4x.fits(Blaster.by("p9")))
        XCTAssertFalse(Attachment.suppressor.fits(Blaster.by("shotgun")))
        XCTAssertTrue(Attachment.allCases.allSatisfy { !$0.fits(Blaster.by("launcher")) })
        // new weapons
        // build 27: "tempest" is now Ishtar Bow (draw and release) and "lmg" is Enki Frost (60-cell frost stream)
        XCTAssertFalse(Blaster.by("tempest").isBurst)
        XCTAssertEqual(Blaster.burstCount, 3)
        XCTAssertGreaterThanOrEqual(Blaster.by("lmg").modded([]).mag, 60)
        // levels 1...5
        XCTAssertEqual(Blaster.maxTune, 4)
        XCTAssertEqual(Blaster.level(tune: 0), 1)
        XCTAssertEqual(Blaster.level(tune: 9), 5)
        XCTAssertGreaterThan(ar.damage(tune: 4), ar.damage(tune: 3))
        XCTAssertEqual(Blaster.tuneCost(next: 4), 1500)
        // buying needs Sparks and the weapon level
        let s = freshStore()
        s.profile.sparks = 5000
        XCTAssertFalse(s.buyAttachment(.scope4x, for: ar))          // needs level 4
        XCTAssertTrue(s.buyAttachment(.redDot, for: ar))
        XCTAssertEqual(s.attachments(for: ar), [.redDot])
        for _ in 0..<3 { XCTAssertTrue(s.tuneUp(ar)) }
        XCTAssertEqual(Blaster.level(tune: s.tune("ar")), 4)
        XCTAssertTrue(s.buyAttachment(.scope4x, for: ar))
        XCTAssertEqual(s.attachments(for: ar), [.scope4x])            // replaced the red dot in the optic slot
        s.toggleAttachment(.redDot, for: ar)
        XCTAssertEqual(s.attachments(for: ar), [.redDot])
        XCTAssertTrue(s.tuneUp(ar))
        XCTAssertFalse(s.tuneUp(ar))                                  // level 5 is the top
        XCTAssertEqual(s.moddedPrimary.attachments, [.redDot])
    }

    func testShopLedgerGrantsOnce() {
        let e = Entitlements(defaults: UserDefaults(suiteName: "lumotag.b8.\(UUID().uuidString)")!)
        XCTAssertEqual(e.record(transactionID: "1", originalID: "1", product: PurchaseIDs.sparks500), 500)
        XCTAssertEqual(e.record(transactionID: "1", originalID: "1", product: PurchaseIDs.sparks500), 0)   // same transaction again
        XCTAssertEqual(e.record(transactionID: "2", originalID: "2", product: PurchaseIDs.sparks500), 500) // bought again
        XCTAssertEqual(e.record(transactionID: "3", originalID: "3", product: PurchaseIDs.founder), 2000)
        XCTAssertEqual(e.record(transactionID: "9", originalID: "3", product: PurchaseIDs.founder), 0)     // restore: no Sparks twice
        XCTAssertTrue(e.owns(PurchaseIDs.founder))
        XCTAssertEqual(e.record(transactionID: "4", originalID: "4", product: PurchaseIDs.inferno), 0)
        XCTAssertTrue(e.owns(PurchaseIDs.inferno))
        e.revoke(product: PurchaseIDs.inferno)
        XCTAssertFalse(e.owns(PurchaseIDs.inferno))
        XCTAssertEqual(PurchaseIDs.all.count, 11)   // build 28: + five bigger Spark packs
        XCTAssertEqual(PurchaseIDs.skins(for: PurchaseIDs.inferno).count, 3)
        XCTAssertEqual(PurchaseIDs.skins(for: PurchaseIDs.midnight).count, 2)
        XCTAssertEqual(PurchaseIDs.skins(for: PurchaseIDs.founder), ["founder"])
        // premium finishes can't be bought with Sparks; Sparks finishes still can
        let s = freshStore()
        s.profile.sparks = 99999
        s.profile.xp = 999999
        let magma = WeaponSkin.by("magma")
        XCTAssertFalse(s.canBuy(magma))
        XCTAssertFalse(s.buySkin(magma))
        XCTAssertTrue(s.buySkin(WeaponSkin.by("gold")))
        // everything that is not premium stays earnable
        XCTAssertTrue(WeaponSkin.all.filter { !$0.isPremium }.allSatisfy { $0.price >= 0 })
        XCTAssertTrue(Blaster.all.allSatisfy { $0.unlockLevel <= 20 })
    }
}
