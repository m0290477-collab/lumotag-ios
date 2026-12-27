import XCTest
@testable import LumoTag

/// Build 25: Battery saver (owner measured ~30 %/hour on build 24).
final class Build25PowerTests: XCTestCase {
    func testSaverOnByDefaultAndOnceForOlderSaves() throws {
        XCTAssertTrue(Settings().batterySaver)
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"fxVersion":23,"batterySaver":false}"#.utf8))
        XCTAssertTrue(old.batterySaver)
        var s = Settings(); s.batterySaver = false   // High performance chosen in build 25 sticks
        let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertFalse(back.batterySaver)
    }

    func testAutomaticReasons() {
        XCTAssertFalse(PowerSaver25.active(setting: false, lowPowerMode: false, battery: 0.8, charging: false, thermal: .nominal))
        XCTAssertTrue(PowerSaver25.active(setting: true, lowPowerMode: false, battery: 0.8, charging: false, thermal: .nominal))
        XCTAssertTrue(PowerSaver25.active(setting: false, lowPowerMode: true, battery: 0.8, charging: false, thermal: .nominal))
        XCTAssertTrue(PowerSaver25.active(setting: false, lowPowerMode: false, battery: 0.15, charging: false, thermal: .nominal))
        XCTAssertFalse(PowerSaver25.active(setting: false, lowPowerMode: false, battery: 0.15, charging: true, thermal: .nominal))
        XCTAssertFalse(PowerSaver25.active(setting: false, lowPowerMode: false, battery: -1, charging: false, thermal: .nominal))
        XCTAssertTrue(PowerSaver25.active(setting: false, lowPowerMode: false, battery: 0.9, charging: false, thermal: .serious))
        XCTAssertTrue(PowerSaver25.active(setting: false, lowPowerMode: false, battery: 0.9, charging: false, thermal: .critical))
        XCTAssertFalse(PowerSaver25.active(setting: false, lowPowerMode: false, battery: 0.9, charging: false, thermal: .fair))
        XCTAssertEqual(PowerSaver25.autoReason(lowPowerMode: false, battery: 0.1, charging: false, thermal: .nominal), "battery")
        XCTAssertNil(PowerSaver25.autoReason(lowPowerMode: false, battery: 0.5, charging: false, thermal: .nominal))
    }

    func testSaverCapsThirtyFPSAndLightEffects() {
        XCTAssertEqual(Camera25.frameRate(setting: 60, auto: true, capable: true, thermalNominal: true, saver: true), 30)
        let saved = GameConfig.settings
        defer { GameConfig.settings = saved }
        var s = Settings(); s.quality = .high
        GameConfig.settings = s   // saver on (default)
        XCTAssertLessThanOrEqual(GameConfig.caps.maxLevel, 1)
        XCTAssertFalse(GameConfig.caps.sceneMesh)
        XCTAssertFalse(GameConfig.caps.reflections)
        XCTAssertEqual(GameConfig.frameRate, 30)
        let saverFX = GameConfig.caps.effects
        s.batterySaver = false
        GameConfig.settings = s
        XCTAssertEqual(GameConfig.caps.effects, saverFX * 2, accuracy: 0.001)
    }

    func testPauseStopsCamera() {
        XCTAssertTrue(PauseCamera25.shouldStop(paused: true, backgrounded: false, online: false))
        XCTAssertFalse(PauseCamera25.shouldStop(paused: true, backgrounded: false, online: true))
        XCTAssertFalse(PauseCamera25.shouldStop(paused: true, backgrounded: true, online: false))
        XCTAssertFalse(PauseCamera25.shouldStop(paused: false, backgrounded: false, online: false))
    }
}
