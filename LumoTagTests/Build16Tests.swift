import CoreGraphics
import XCTest
@testable import LumoTag

/// Build 16: heat / battery rules, start-up settle, HUD in the side bars, smaller gun, pedestal fit.
final class Build16Tests: XCTestCase {
    func testThirtyFPSIsTheDefaultAndOldSavesMoveOnce() throws {
        XCTAssertEqual(Settings().frameRate, 30)
        XCTAssertTrue(Settings().batterySaver)   // build 25: Battery saver on by default
        XCTAssertTrue(Settings().leftFire)   // build 23: a FIRE button for each thumb by default
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"fxVersion":11,"frameRate":60}"#.utf8))
        XCTAssertEqual(old.frameRate, 30)
        var s = Settings(); s.frameRate = 60; s.batterySaver = true; s.leftFire = true
        let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.frameRate, 60)      // the player's Performance choice sticks after the one-time move
        XCTAssertTrue(back.batterySaver)
        XCTAssertTrue(back.leftFire)
    }

    func testCameraFormatKeepsShapeAndSaverTakesSmallerSameShape() {
        let fs: [CameraFit.Format] = [
            .init(width: 1920, height: 1440, fps: 60),
            .init(width: 1440, height: 1080, fps: 60),
            .init(width: 1440, height: 1080, fps: 30),
            .init(width: 1920, height: 1080, fps: 30),
            .init(width: 1280, height: 720, fps: 30),
        ]
        XCTAssertEqual(CameraFit.pick(fs, lowPower: false), 0)
        // 30 fps exists only at 1440x1080 in 4:3: same shape, never the 16:9 one
        XCTAssertEqual(CameraFit.pick(fs, lowPower: true), 2)
        XCTAssertEqual(CameraFit.pick(fs, lowPower: true, saver: true), 2)
        // no 4:3 at 30 fps at all: keep the 60 fps 4:3 picture (no narrower view)
        let only60: [CameraFit.Format] = [.init(width: 1920, height: 1440, fps: 60), .init(width: 1920, height: 1080, fps: 30)]
        XCTAssertEqual(CameraFit.pick(only60, lowPower: true), 0)
    }

    func testRenderScale() {
        XCTAssertEqual(RenderScaleRule.factor(batterySaver: false, thermal: 1), 1)
        XCTAssertEqual(RenderScaleRule.factor(batterySaver: true, thermal: 1), 0.8)
        XCTAssertEqual(RenderScaleRule.factor(batterySaver: false, thermal: 0.9), 0.9)
        XCTAssertEqual(RenderScaleRule.factor(batterySaver: true, thermal: 0.5), 0.75)
    }

    func testWarmPhoneWantsThirtyFPSAndLowerScale() {
        let g = PerfGuard()
        g.simulateThermal(.nominal)
        XCTAssertFalse(g.wantsLowPowerCamera)
        g.simulateThermal(.fair)
        XCTAssertTrue(g.wantsLowPowerCamera)
        XCTAssertEqual(g.thermalRenderScale, 0.9)
        g.simulateThermal(.serious)
        XCTAssertEqual(g.thermalRenderScale, 0.8)
    }

    func testStartUpSettleKeepsLevel() {
        let g = PerfGuard()
        g.simulateThermal(.nominal)
        g.settle(10)
        for _ in 0..<100 { g.tick(1.0 / 20) }     // 5 s of slow start-up frames
        XCTAssertEqual(g.level, 2)
    }

    func testSideBars() {
        let screen = CGSize(width: 956, height: 440)   // 17 Pro Max landscape
        XCTAssertEqual(HUDBars.barWidth(screen: screen, aspect: nil), 0)
        XCTAssertFalse(HUDBars.useBars(screen: screen, aspect: nil))   // Fill screen: no bars
        let wide = HUDBars.barWidth(screen: screen, aspect: 16.0 / 9.0)
        XCTAssertEqual(wide, 87, accuracy: 1)
        XCTAssertTrue(HUDBars.useBars(screen: screen, aspect: 16.0 / 9.0))
        XCTAssertGreaterThan(HUDBars.barWidth(screen: screen, aspect: 4.0 / 3.0), 180)
        XCTAssertEqual(HUDBars.fit(86, bar: wide), 77, accuracy: 1)
        XCTAssertEqual(HUDBars.fit(86, bar: 200), 86)
    }

    func testHipGunSmallerButFullSizeWhenAimed() {
        let s: Float = 0.85
        XCTAssertEqual(ViewmodelFit.scale(size: s, adsBlend: 0), s * 0.88, accuracy: 0.0001)
        XCTAssertEqual(ViewmodelFit.scale(size: s, adsBlend: 1), s, accuracy: 0.0001)
        // ~23% less screen area at hip
        let area = ViewmodelFit.hipShrink * ViewmodelFit.hipShrink
        XCTAssertLessThan(area, 0.8); XCTAssertGreaterThan(area, 0.75)
    }

    func testShowcaseFitsEveryShape() {
        let rifle = ShowcaseFit.scale(size: [0.08, 0.25, 0.95], fovY: 28, distance: 1.2, aspect: 1.6)
        let pistol = ShowcaseFit.scale(size: [0.04, 0.16, 0.22], fovY: 28, distance: 1.2, aspect: 1.6)
        let visH: Float = 2 * 1.2 * tan(14 * .pi / 180)
        // whole weapon inside the view with padding, in both directions
        XCTAssertLessThan(0.25 * rifle, visH * 0.75)
        XCTAssertLessThan(0.95 * rifle, visH * 1.6 * 0.75)
        XCTAssertLessThan(0.16 * pistol, visH * 0.6)
        // a pistol is no longer blown up to a rifle's length
        XCTAssertLessThan(0.22 * pistol, 0.95 * rifle)
    }

    func testRoomProbeJobInPreviewIsImmediate() throws {
        #if arch(x86_64)
        throw XCTSkip("RealityKit needs an Apple-silicon Simulator or a real iPhone")
        #else
        let core = ArenaCore(preferAR: false)
        let job = RoomProbeJob(pose: core.pose())
        XCTAssertNotNil(job.step(core))
        XCTAssertEqual(job.finish(core).probes.count, 12)
        #endif
    }
}
