import XCTest
import simd
@testable import LumoTag

/// Build 10: room-aware rules (spawn distance, small space, portal, glass, cover), treasure, ghost, voice.
final class Build10Tests: XCTestCase {

    // MARK: spawn distance

    func testPushOutKeepsSpawnDistance() {
        let me = SIMD3<Float>(0, 1.4, 0)
        let close = SpawnRules.pushOut(SIMD3<Float>(0.5, 1.2, -0.5), from: me)
        XCTAssertEqual(SpawnRules.flatDistance(close, me), 3.5, accuracy: 0.001)   // build 15: 3.5 m
        XCTAssertEqual(close.y, 1.2, accuracy: 0.0001)            // height kept
        XCTAssertGreaterThan(close.x, 0); XCTAssertLessThan(close.z, 0)  // same direction
        let far = SIMD3<Float>(0, 1, -4)
        XCTAssertEqual(SpawnRules.pushOut(far, from: me), far)
        // exactly on top of the player: pushed along the fallback (facing) direction
        let onTop = SpawnRules.pushOut(me, from: me, fallbackDir: SIMD3<Float>(1, 0, 0))
        XCTAssertEqual(onTop.x, 3.5, accuracy: 0.001)
        XCTAssertTrue(SpawnRules.isSafe(onTop, player: me))
    }

    private func arena(_ d: [Float?], walls: Bool = true) -> RoomArena {
        let a = RoomArena.angles(count: d.count)
        return RoomArena(probes: zip(a, d).map { RoomProbe(angle: $0.0, distance: $0.1, isWall: walls && $0.1 != nil, normalY: 0) })
    }

    func testSmallSpaceCarCab() {
        // driver's seat: door, seat back, roof pillars all within ~1 m; windscreen not seen (glass)
        let cab = arena([nil, 0.9, 0.5, 0.4, 0.3, 0.3, 0.4, 0.5, 0.6, 1.1, 1.3, nil])
        XCTAssertTrue(cab.tooSmall)
        XCTAssertGreaterThanOrEqual(cab.crowded, 0.5)
    }

    func testSmallSpaceCorridorAndRoom() {
        let corridor = arena(Array(repeating: 1.8, count: 12))
        XCTAssertTrue(corridor.tooSmall)                      // nowhere with 2.5 m free
        let room = arena([3.5, 3.2, 2.8, 2.6, 2.0, 1.6, 1.5, 1.7, 2.4, 3.0, 3.6, 3.8])
        XCTAssertFalse(room.tooSmall)
        XCTAssertGreaterThanOrEqual(room.bestFree, 2.5)
        // nothing scanned yet: unknown, not "too small"
        XCTAssertFalse(arena(Array(repeating: nil, count: 12)).tooSmall)
    }

    func testSpawnRadiusStaysInsideTheRoom() {
        let room = arena([3.0, 3.0, 3.0, 2.2, 1.0, 1.0, 1.0, 1.0, 1.0, 2.2, 3.0, 3.0])
        // open direction toward angle 0
        let r = room.radius(atAngle: 0, wanted: 3.4)
        XCTAssertLessThanOrEqual(r, 3.0 - SpawnRules.wallMargin + 0.001)
        XCTAssertGreaterThanOrEqual(r, room.spawnMin)
        XCTAssertTrue(room.isSmall)                            // only 3 m open: small-room spawn distance
        XCTAssertEqual(room.spawnMin, SpawnRules.smallRoomDistance)
        // a blocked direction is never chosen as a spawn direction
        let blocked = RoomArena.angles(count: 12)[6]
        let open = room.openAngle(near: blocked)
        XCTAssertNotNil(open)
        XCTAssertGreaterThanOrEqual(room.free(atAngle: open!), room.spawnMin + SpawnRules.wallMargin)
        // nowhere open at all
        XCTAssertNil(arena(Array(repeating: 1.2, count: 12)).openAngle(near: 0))
    }

    func testRoomBuiltBossKeepsItsDistance() {
        for f: Float in [3.0, 3.6, 4.5, 6.0] {
            let a = arena([f, f - 0.2, 1.5, 1.2, 1.0, 1.0, 1.0, 1.0, 1.2, 1.5, f - 0.3, f])
            let l = a.bossLayout(facing: 0)
            XCTAssertGreaterThanOrEqual(l.center, a.bossMin)
            XCTAssertGreaterThanOrEqual(l.center, SpawnRules.holdMin)
            if !a.isSmall { XCTAssertGreaterThanOrEqual(l.center, SpawnRules.bossMin) }   // build 15: ≥ 4 m
            XCTAssertLessThanOrEqual(l.center + l.orbit, a.bestFree - SpawnRules.wallMargin + 0.41)
            // it paces an arc on the far side: nearest point = centre + orbit·cos(span) ≥ centre ≥ boss distance
            XCTAssertGreaterThanOrEqual(l.center + l.orbit * cos(0.6), a.bossMin)
            XCTAssertLessThan(angleGap(l.angle, 0), 0.6)
        }
    }

    // MARK: portal

    func testPortalOnlyOnARealWallTwoMetresAway() {
        XCTAssertTrue(PortalRules.allowed(distance: 2.6, kindIsWall: true, normalY: 0.05))
        XCTAssertFalse(PortalRules.allowed(distance: 2.4, kindIsWall: true, normalY: 0.05))   // build 15: 2.5 m floor
        XCTAssertFalse(PortalRules.allowed(distance: 0.8, kindIsWall: true, normalY: 0))     // windscreen / near surface
        XCTAssertFalse(PortalRules.allowed(distance: 3, kindIsWall: false, normalY: 0))      // glass / furniture
        XCTAssertFalse(PortalRules.allowed(distance: 3, kindIsWall: true, normalY: 0.9))     // a table top
        XCTAssertFalse(PortalRules.allowed(distance: nil, kindIsWall: true, normalY: 0))
        let a = arena([0.9, 3.0, nil, nil, nil, nil, nil, nil, nil, nil, nil, 2.2])
        // facing angle 0: the 0.9 m surface is skipped, the nearest-in-angle real wall ≥ 3 m wins
        let i = a.portalWall(facing: 0)
        XCTAssertNotNil(i)
        XCTAssertGreaterThanOrEqual(a.probes[i!].distance!, 3.0)            // build 15: 3 m when the room has it
        // no wall at all -> no portal
        XCTAssertNil(arena(Array(repeating: nil, count: 12)).portalWall(facing: 0))
        XCTAssertNil(arena([3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3], walls: false).portalWall(facing: 0))
    }

    // MARK: glass rule

    func testGlassOnlyForWindows() {
        let side = SIMD3<Float>(1, 0, 0)
        XCTAssertEqual(SurfaceClassifier.kind(.window, normal: side, aboveFloor: 1.0), .wall)   // build 11: no glass at all
        for h: Float in [0.5, 1.0, 1.5, 2.0] {
            XCTAssertEqual(SurfaceClassifier.kind(.unclassified, normal: side, aboveFloor: h), .wall)
            XCTAssertEqual(SurfaceClassifier.kind(nil, normal: side, aboveFloor: h), .wall)
        }
    }

    // MARK: line of sight / cover

    private func box(_ g: inout [Int64: UInt8], x: ClosedRange<Float>, y: ClosedRange<Float>, z: ClosedRange<Float>, cls: UInt8) {
        var px = x.lowerBound
        while px <= x.upperBound {
            var py = y.lowerBound
            while py <= y.upperBound {
                var pz = z.lowerBound
                while pz <= z.upperBound { g[RoomGrid.key(SIMD3<Float>(px, py, pz))] = cls; pz += 0.1 }
                py += 0.1
            }
            px += 0.1
        }
    }

    func testGridKeyRoundTrip() {
        for p in [SIMD3<Float>(1.23, -0.4, -2.9), SIMD3<Float>(-3.05, 1.7, 0.01), SIMD3<Float>(0, 0, 0)] {
            let c = RoomGrid.center(RoomGrid.key(p))
            XCTAssertLessThanOrEqual(abs(c.x - p.x), 0.1001)
            XCTAssertLessThanOrEqual(abs(c.y - p.y), 0.1001)
            XCTAssertLessThanOrEqual(abs(c.z - p.z), 0.1001)
        }
    }

    func testLineOfSightBlockedByFurnitureNotByFloor() {
        var cells: [Int64: UInt8] = [:]
        // a sofa back (seat class) between the player (z=0) and a drone (z=-3), chest height
        box(&cells, x: -0.6...0.6, y: 0.9...1.3, z: -1.6 ... -1.4, cls: 5)
        // floor everywhere (never blocks)
        box(&cells, x: -1...1, y: 0...0.05, z: -3...0, cls: 2)
        let g = RoomGrid(cells: cells)
        let me = SIMD3<Float>(0, 1.1, 0), drone = SIMD3<Float>(0, 1.1, -3)
        let t = g.firstBlock(from: drone, to: me)
        XCTAssertNotNil(t)
        XCTAssertEqual(t!, 1.5, accuracy: 0.25)
        XCTAssertFalse(g.clear(me, drone))
        // above the sofa: clear
        XCTAssertTrue(g.clear(me, SIMD3<Float>(0, 2.0, -3)))
        // empty room: clear
        XCTAssertTrue(RoomGrid(cells: [:]).clear(me, drone))
    }

    func testDronePlansCoverBehindRealFurniture() {
        var cells: [Int64: UInt8] = [:]
        box(&cells, x: -0.5...0.5, y: 0.5...1.1, z: -2.6 ... -2.4, cls: 4)     // a table / cabinet 2.5 m ahead
        let g = RoomGrid(cells: cells)
        let me = SIMD3<Float>(0, 1.4, 0)
        let cands = CoverMath.candidates(g, player: me, floorY: 0)
        XCTAssertFalse(cands.isEmpty)
        let plan = CoverMath.plan(drone: SIMD3<Float>(1.2, 1.0, -3.0), player: me, grid: g, candidates: cands)
        XCTAssertNotNil(plan)
        guard let p = plan else { return }
        XCTAssertFalse(g.clear(me, p.hide))                   // hidden from the player
        XCTAssertTrue(g.clear(me, p.peek))                    // the peek spot sees the player
        XCTAssertTrue(SpawnRules.isSafe(p.hide, player: me))  // ≥ 2.5 m away
        XCTAssertLessThan(p.hide.z, -2.4)                      // behind the furniture, not in front of it
        // nothing to hide behind -> no plan
        XCTAssertNil(CoverMath.plan(drone: SIMD3<Float>(0, 1, -3), player: me, grid: RoomGrid(cells: [:]), candidates: []))
    }

    func testCoveredIndicatorHysteresis() {
        var c = CoverState()
        XCTAssertFalse(c.update(threats: 2, blocked: 2))      // needs two checks in a row
        XCTAssertTrue(c.update(threats: 2, blocked: 2))
        XCTAssertTrue(c.update(threats: 2, blocked: 1))       // one exposed check does not flicker it off
        XCTAssertFalse(c.update(threats: 2, blocked: 1))
        XCTAssertFalse(c.update(threats: 0, blocked: 0))      // no threats = not "covered"
    }

    // MARK: shield

    func testShieldCooldown() {
        XCTAssertTrue(ShieldRules.ready(lastUsed: nil, now: 5))
        XCTAssertFalse(ShieldRules.ready(lastUsed: 10, now: 20))
        XCTAssertTrue(ShieldRules.ready(lastUsed: 10, now: 10 + ShieldRules.cooldown))
        XCTAssertEqual(ShieldRules.cooldownLeft(lastUsed: 10, now: 15), ShieldRules.cooldown - 5, accuracy: 0.0001)
    }

    // MARK: treasure

    func testTreasurePlacementSpreadAndDeterministic() {
        var cands: [SIMD3<Float>] = []
        for i in 0..<60 { cands.append(SIMD3<Float>(Float(i % 10) * 0.6 - 2.7, 0.05, -Float(i / 10) * 0.8 - 1.2)) }
        cands.append(SIMD3<Float>(0.1, 0.05, 0.1))          // under your feet: never used
        let me = SIMD3<Float>(0, 1.4, 0)
        let a = TreasureRules.choose(cands, player: me, seed: 42)
        let b = TreasureRules.choose(cands, player: me, seed: 42)
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.count, TreasureRules.count)
        for (i, p) in a.enumerated() {
            XCTAssertGreaterThanOrEqual(SpawnRules.flatDistance(p, me), 1.0)
            for q in a[(i + 1)...] { XCTAssertGreaterThanOrEqual(simd_distance(p, q), 0.9) }
        }
        let ring = TreasureRules.floorRing(player: me, floorY: 0, arena: nil, seed: 7)
        XCTAssertEqual(ring.count, TreasureRules.count)
        XCTAssertTrue(ring.allSatisfy { abs($0.y - 0.06) < 0.001 })
    }

    func testTreasurePingAndScore() {
        XCTAssertLessThan(TreasureRules.pingInterval(0.5), TreasureRules.pingInterval(3))
        XCTAssertGreaterThanOrEqual(TreasureRules.pingInterval(0), 0.349)
        XCTAssertEqual(TreasureRules.score(found: 3, timeLeft: 50), 1500)
        XCTAssertEqual(TreasureRules.score(found: 6, timeLeft: 50), 3500)
    }

    // MARK: ghost

    func testGhostFrameRoundTrip() {
        let f = GhostFrame(origin: SIMD3<Float>(1, 1.4, -2), forward: simd_normalize(SIMD3<Float>(1, 0, 1)))
        let w = SIMD3<Float>(2.3, 0.9, -0.5)
        let back = f.toWorld(f.toLocal(w))
        XCTAssertEqual(simd_distance(back, w), 0, accuracy: 0.0001)
        // straight ahead in the world is +z locally
        let ahead = f.toLocal(SIMD3<Float>(1, 1.4, -2) + simd_normalize(SIMD3<Float>(1, 0, 1)) * 2)
        XCTAssertEqual(ahead.z, 2, accuracy: 0.001)
        XCTAssertEqual(ahead.x, 0, accuracy: 0.001)
    }

    func testGhostRecordAndReplay() {
        var r = GhostRecorder(kind: "waves")
        for i in 0...80 {
            let t = Float(i) * 0.05                           // recorder keeps only every 0.2 s
            r.sample(t: t, local: SIMD3<Float>(t, 0, 0), yaw: 0, score: Int(t * 100))
        }
        r.hit(t: 1.0, local: SIMD3<Float>(0, 0, 3))
        r.hit(t: 2.5, local: SIMD3<Float>(1, 0, 3))
        let run = r.finish(score: 400)
        XCTAssertTrue((20...22).contains(run.samples.count), "\(run.samples.count)")
        XCTAssertEqual(run.score, 400)
        let mid = GhostPlayback.at(run, t: 1.3)!
        XCTAssertEqual(mid.pos.x, 1.3, accuracy: 0.05)
        XCTAssertEqual(GhostPlayback.at(run, t: 99)!.pos.x, run.samples.last!.x)
        XCTAssertEqual(GhostPlayback.hits(run, from: 0.5, to: 1.0).count, 1)
        XCTAssertEqual(GhostPlayback.hits(run, from: 1.0, to: 3.0).count, 1)
        XCTAssertNil(GhostPlayback.at(GhostRun(kind: "x", score: 0), t: 1))
    }

    func testGhostStoreKeepsOnlyTheBest() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ghost-test-\(UUID().uuidString)")
        defer { GhostStore.clear(in: dir) }
        func run(_ score: Int) -> GhostRun {
            var r = GhostRecorder(kind: "defend")
            for i in 0..<20 { r.sample(t: Float(i) * 0.2, local: .zero, yaw: 0, score: score) }
            return r.finish(score: score)
        }
        XCTAssertTrue(GhostStore.offer(run(500), in: dir))
        XCTAssertFalse(GhostStore.offer(run(300), in: dir))
        XCTAssertTrue(GhostStore.offer(run(900), in: dir))
        XCTAssertEqual(GhostStore.load("defend", in: dir)?.score, 900)
        XCTAssertNil(GhostStore.load("waves", in: dir))
        // too short to be a ghost
        var tiny = GhostRecorder(kind: "waves")
        tiny.sample(t: 0, local: .zero, yaw: 0, score: 1)
        XCTAssertFalse(GhostStore.offer(tiny.finish(score: 9999), in: dir))
    }

    // MARK: voice

    func testVoiceCommandParsingIraqi() {
        XCTAssertEqual(VoiceCommand.parse("ريلود"), .reload)
        XCTAssertEqual(VoiceCommand.parse("عبّي"), .reload)
        XCTAssertEqual(VoiceCommand.parse("بدّل"), .swap)
        XCTAssertEqual(VoiceCommand.parse("بدل"), .swap)
        XCTAssertEqual(VoiceCommand.parse("درع"), .shield)
        XCTAssertEqual(VoiceCommand.parse("والدرع"), .shield)
        XCTAssertEqual(VoiceCommand.parse("وكف"), .pause)
        XCTAssertEqual(VoiceCommand.parse("وگف"), .pause)       // گ normalised to ك
        XCTAssertEqual(VoiceCommand.parse("كمّل"), .resume)
        XCTAssertEqual(VoiceCommand.parse("صوّب"), .aim)
        XCTAssertEqual(VoiceCommand.parse("سكان"), .scan)
        XCTAssertEqual(VoiceCommand.parse("Reload!"), .reload)
        XCTAssertNil(VoiceCommand.parse("هلو شلونك"))
        XCTAssertNil(VoiceCommand.parse(""))
        XCTAssertEqual(VoiceCommand.parseAll("يلا ريلود وبعدين بدل"), [.resume, .reload, .swap])
        XCTAssertEqual(VoiceCommand.normalize("أإآة ى"), "اااه ي")
    }

    // MARK: HUD text

    func testKillPopupAndBidi() {
        let s = Bidi.killPopup(points: 100, name: "كشّاف", mult: 1)
        XCTAssertTrue(s.hasPrefix("\u{2066}+100\u{2069}"))
        XCTAssertTrue(s.hasSuffix("كشّاف"))
        XCTAssertTrue(Bidi.killPopup(points: 200, name: "", mult: 2).contains("×2"))
        XCTAssertEqual(Bidi.num(5), "\u{2066}5\u{2069}")
    }

    // MARK: weapon framing + settings

    func testViewmodelSmallerLowerFurther() {
        let base = SIMD3<Float>(0.074, -0.076, -0.49)
        let hip = ViewmodelFit.hip(base, reach: Float(ViewmodelFit.defaultReach))
        XCTAssertLessThan(hip.z, base.z)                      // further
        XCTAssertLessThan(hip.y, base.y)                      // lower
        XCTAssertLessThan(ViewmodelFit.apparent(size: ViewmodelFit.defaultSize, reach: ViewmodelFit.defaultReach), 0.8)
    }

    func testBuild10SettingsDecodeDefaultsAndClamp() throws {
        let old = try JSONDecoder().decode(Settings.self, from: Data("{}".utf8))
        XCTAssertFalse(old.voiceCommands)                     // off by default
        XCTAssertFalse(old.ghost)                             // build 11: optional, off by default
        XCTAssertFalse(old.treasureHunt)
        XCTAssertFalse(old.roomCover)
        XCTAssertEqual(old.weaponSize, ViewmodelFit.defaultSize, accuracy: 0.0001)
        let wild = try JSONDecoder().decode(Settings.self, from: Data(#"{"weaponSize": 5, "weaponReach": 0.1}"#.utf8))
        XCTAssertEqual(wild.weaponSize, 1.2, accuracy: 0.0001)
        XCTAssertEqual(wild.weaponReach, 0.9, accuracy: 0.0001)
    }

    // MARK: build 11: light match

    /// A build 10 save with the extras on is reset to the light defaults once; after that the player's choice sticks.
    func testBuild11ExtrasResetOnceThenStick() throws {
        let b10 = Data(#"{"fxVersion":5,"ghost":true,"voiceCommands":true,"treasureHunt":true,"roomCover":true}"#.utf8)
        var s = try JSONDecoder().decode(Settings.self, from: b10)
        XCTAssertFalse(s.ghost); XCTAssertFalse(s.voiceCommands); XCTAssertFalse(s.treasureHunt); XCTAssertFalse(s.roomCover)
        XCTAssertEqual(s.fxVersion, 16)
        s.ghost = true
        s.roomCover = true
        let again = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertTrue(again.ghost)
        XCTAssertTrue(again.roomCover)
    }

    /// The LiDAR room mesh is not wanted unless an optional room feature asks for it.
    func testRoomMeshOffByDefault() {
        XCTAssertFalse(Settings().roomCover)
        XCTAssertFalse(Settings().treasureHunt)
        XCTAssertTrue(Settings().roomDamage)          // light scorch marks stay on (plane ray casts only)
    }

    /// Lower effect caps for a steady frame rate.
    func testLighterEffectCaps() {
        let g = PerfGuard()
        XCTAssertLessThanOrEqual(g.maxFX, 120)
    }
}
