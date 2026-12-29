import CoreGraphics
import XCTest
import simd
@testable import LumoTag

/// Build 15: camera view (no crop zoom) and enemy distances.
final class Build15Tests: XCTestCase {

    private func arena(_ d: [Float?], walls: Bool = true) -> RoomArena {
        let a = RoomArena.angles(count: d.count)
        return RoomArena(probes: zip(a, d).map { RoomProbe(angle: $0.0, distance: $0.1, isWall: walls && $0.1 != nil, normalY: 0) })
    }

    // MARK: camera view

    func testWideViewShowsMoreOfThePictureThanFill() {
        let screen = CGSize(width: 956, height: 440)               // iPhone 17 Pro Max landscape, points
        let cam: CGFloat = 1920.0 / 1440.0
        // fill (old): the whole screen, only ~61% of the picture's height is visible -> looks zoomed
        XCTAssertNil(CameraFit.aspect(.fill, camera: cam))
        XCTAssertEqual(CameraFit.frame(in: screen, aspect: nil), CGRect(origin: .zero, size: screen))
        let fillShown = CameraFit.shownHeight(viewAspect: screen.width / screen.height, camera: cam)
        XCTAssertLessThan(fillShown, 0.65)
        // wide (default): 16:9, as tall as the screen, centred
        let a = CameraFit.aspect(.wide, camera: cam)!
        XCTAssertEqual(a, 16.0 / 9.0, accuracy: 0.001)
        let f = CameraFit.frame(in: screen, aspect: a)
        XCTAssertEqual(f.height, screen.height)
        XCTAssertEqual(f.midX, screen.width / 2, accuracy: 1)
        XCTAssertLessThan(f.width, screen.width)
        XCTAssertGreaterThan(f.width / screen.width, 0.8)             // thin side bars only
        XCTAssertGreaterThan(CameraFit.shownHeight(viewAspect: a, camera: cam), fillShown + 0.1)
        // whole picture: nothing cut
        let full = CameraFit.aspect(.full, camera: cam)!
        XCTAssertEqual(CameraFit.shownHeight(viewAspect: full, camera: cam), 1, accuracy: 0.001)
        // a 16:9 camera format is shown whole in Wide
        XCTAssertEqual(CameraFit.aspect(.wide, camera: 1920.0 / 1080.0)!, 16.0 / 9.0, accuracy: 0.001)
        // a screen narrower than the aspect: just fill it
        XCTAssertEqual(CameraFit.frame(in: CGSize(width: 400, height: 300), aspect: a), CGRect(x: 0, y: 0, width: 400, height: 300))
    }

    func testCameraFormatPickIsWidestAt60AndKeepsShapeWhenHot() {
        let fs: [CameraFit.Format] = [
            .init(width: 1920, height: 1080, fps: 60),
            .init(width: 1920, height: 1440, fps: 60),
            .init(width: 1280, height: 720, fps: 60),
            .init(width: 3840, height: 2880, fps: 30),
            .init(width: 1920, height: 1440, fps: 30),
            .init(width: 1920, height: 1080, fps: 30),
            .init(width: 1920, height: 1440, fps: 60, wideCamera: false),
        ]
        XCTAssertEqual(CameraFit.pick(fs, lowPower: false), 1)       // 4:3 full sensor, 60 fps, not 4K
        XCTAssertEqual(CameraFit.pick(fs, lowPower: true), 4)        // same 4:3 shape at 30 fps
        XCTAssertNil(CameraFit.pick([], lowPower: false))
        // only 4K / 30 available: still returns something
        XCTAssertEqual(CameraFit.pick([.init(width: 3840, height: 2160, fps: 30)], lowPower: false), 0)
        XCTAssertEqual(CameraFit.horizontalFOV(imageWidth: 1920, fx: 1920 / 2), 90, accuracy: 0.01)
    }

    func testOldSavesDefaultToWideCamera() throws {
        let data = try JSONEncoder().encode([String: String]())
        let s = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertEqual(s.cameraView, .fill)   // build 28: full screen for every save
        var t = Settings(); t.cameraView = .fill
        let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(t))
        XCTAssertEqual(back.cameraView, .fill)
    }

    // MARK: distances

    func testSpawnDistances() {
        XCTAssertEqual(SpawnRules.minDistance, 3.5)
        XCTAssertEqual(SpawnRules.smallRoomDistance, 2.5)
        XCTAssertEqual(SpawnRules.holdMin, 2.5)
        XCTAssertEqual(SpawnRules.bossMin, 4.0)
        let big = arena(Array(repeating: nil, count: 12))
        XCTAssertFalse(big.isSmall)
        XCTAssertEqual(big.spawnMin, 3.5)
        XCTAssertEqual(big.bossMin, 4.0)
        // a new drone in an open room: 3.5-5 m, inside the preferred band
        for u: Float in [0, 0.3, 0.85, 1] {
            let w = SpawnRules.wantedRadius(small: false, unit: u)
            XCTAssertGreaterThanOrEqual(w, 3.5); XCTAssertLessThanOrEqual(w, SpawnRules.preferredMax)
            let r = big.radius(atAngle: 0, wanted: w)
            XCTAssertGreaterThanOrEqual(r, 3.5)
            XCTAssertLessThanOrEqual(r, RoomArena.range - SpawnRules.wallMargin + 0.001)
        }
        // small room (3.2 m open): 2.5 m spawns, boss 3 m, still playable
        let small = arena([3.2, 3.2, 3.0, 2.0, 1.6, 1.5, 1.5, 1.6, 2.0, 3.0, 3.2, 3.2])
        XCTAssertTrue(small.isSmall)
        XCTAssertFalse(small.tooSmall)
        XCTAssertEqual(small.spawnMin, 2.5)
        XCTAssertEqual(small.bossMin, 2.8, accuracy: 0.001)          // 3 m capped by the room (3.2 - margin)
        XCTAssertGreaterThanOrEqual(small.radius(atAngle: 0, wanted: SpawnRules.wantedRadius(small: true, unit: 0)), 2.5)
        // under ~3 m free: the "space too small" card
        XCTAssertTrue(arena(Array(repeating: 2.7, count: 12)).tooSmall)
        XCTAssertFalse(arena(Array(repeating: 3.0, count: 12)).tooSmall)
        XCTAssertEqual(SpawnRules.minFree, 2.9, accuracy: 0.001)
    }

    func testDronesNeverCloseInUnderTwoAndAHalfMetres() {
        let me = SIMD3<Float>(1, 1.4, -1)
        // you walked up to a drone: it is pushed back out to 2.5 m, keeping its height and side
        let p = SpawnRules.pushOut(SIMD3<Float>(1.5, 1.0, -2), from: me, minimum: EngageRules.holdDistance(boss: false, arena: nil))
        XCTAssertEqual(SpawnRules.flatDistance(p, me), 2.5, accuracy: 0.001)
        XCTAssertEqual(p.y, 1.0, accuracy: 0.0001)
        XCTAssertEqual(EngageRules.holdDistance(boss: true, arena: nil), 4.0)
        XCTAssertEqual(EngageRules.holdDistance(boss: true, arena: arena(Array(repeating: 3.4, count: 12))), 3.0, accuracy: 0.001)
        XCTAssertTrue(SpawnRules.isSafe(SIMD3<Float>(1, 1, -3.5), player: me))
        XCTAssertFalse(SpawnRules.isSafe(SIMD3<Float>(1, 1, -3.0), player: me))   // 2 m: too close
        // Defend the Core: core 3 m ahead (2.5 m when the room in front is tighter)
        XCTAssertEqual(EngageRules.coreDistance(arena: nil, facing: 0), 3.0)
        XCTAssertEqual(EngageRules.coreDistance(arena: arena(Array(repeating: 2.9, count: 12)), facing: 0), 2.5, accuracy: 0.001)
    }

    func testPortalPrefersThreeMetres() {
        // open room with a 2.7 m wall ahead and a 3.4 m wall to the side: the 3.4 m one
        var d: [Float?] = Array(repeating: nil, count: 12)
        d[0] = 2.7; d[1] = 3.4
        let a = arena(d)
        XCTAssertFalse(a.isSmall)
        let i = a.portalWall(facing: 0)
        XCTAssertEqual(i, 1)
        // only a 2.7 m wall in an open room: no portal (enemies appear in open space ≥ 3.5 m)
        var e: [Float?] = Array(repeating: nil, count: 12); e[0] = 2.7
        XCTAssertNil(arena(e).portalWall(facing: 0))
        // small room: a 2.7 m wall is fine
        let s = arena([2.7, 3.2, 3.2, 2.0, 1.6, 1.5, 1.5, 1.6, 2.0, 3.0, 3.2, 3.2])
        XCTAssertTrue(s.isSmall)
        XCTAssertEqual(s.portalWall(facing: 0), 0)
    }

    func testAimHelpGrowsWithRangeOnly() {
        XCTAssertEqual(EngageRules.aimScale(distance: 2.0), 1, accuracy: 0.0001)
        XCTAssertEqual(EngageRules.aimScale(distance: 2.5), 1, accuracy: 0.0001)
        XCTAssertEqual(EngageRules.aimScale(distance: 3.5), 1.12, accuracy: 0.0001)
        XCTAssertEqual(EngageRules.aimScale(distance: 5.0), 1.30, accuracy: 0.0001)
        XCTAssertEqual(EngageRules.aimScale(distance: 9.0), 1.36, accuracy: 0.0001)
        // the angle a drone covers on screen at 4 m with the help stays close to what it was at 2.7 m without it
        let before: Float = atan(0.2 / 2.7), after: Float = atan(0.2 * EngageRules.aimScale(distance: 4) / 4)
        XCTAssertGreaterThan(after / before, 0.75)
    }
}
