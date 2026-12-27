import XCTest

/// Menu/flow tests on the Simulator (landscape). The AR camera does not exist in the Simulator and RealityKit is
/// replaced by 2D thumbnails there; real AR, the 3D weapon, beacons, badges and multi-phone play need iPhones.
final class LumoTagUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"] + extra
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func requireRealityKitSimulator() throws {
        #if arch(x86_64)
        throw XCTSkip("RealityKit preview stage needs an Apple-silicon Simulator or a real iPhone")
        #endif
    }

    func test01SafetyGateArabicThenHome() {
        // Build 12 entry gate: one short screen (age pre-set by -adultAge) -> one tick -> agree -> home. No Game Center wall.
        let app = launch(["-adultAge"])
        let agree = app.buttons["safetyAgree"]
        XCTAssertTrue(agree.waitForExistence(timeout: 10))
        shot(app, "01-safety-ar")
        XCTAssertFalse(agree.isEnabled, "needs the tick first")
        let t = app.buttons["safetyTick0"]
        if !t.isHittable { app.swipeUp() }
        XCTAssertTrue(t.waitForExistence(timeout: 3))
        t.tap()
        if !agree.isHittable { app.swipeUp() }
        XCTAssertTrue(agree.isEnabled)
        agree.tap()
        XCTAssertTrue(app.buttons["playButton"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["tab_armory"].exists)
        XCTAssertFalse(app.buttons["gateContinue"].exists, "Game Center is not a gate any more")
        shot(app, "02-home-ar")
        app.buttons["progressButton"].tap()
        XCTAssertTrue(app.otherElements["progressSheet"].waitForExistence(timeout: 5) || app.buttons["closeSheet"].waitForExistence(timeout: 2))
        shot(app, "02b-challenges")
    }

    func test02TabsEnglish() {
        let app = launch(["-skipSafety", "-lang", "en", "-richProfile"])
        XCTAssertTrue(app.buttons["playButton"].waitForExistence(timeout: 10))
        shot(app, "03-home-en")
        app.buttons["tab_armory"].tap()
        XCTAssertTrue(app.buttons["weapon_smg"].waitForExistence(timeout: 5))
        app.buttons["weapon_smg"].tap()
        app.buttons["equip_smg"].tap()
        shot(app, "04-armory")
        app.buttons["slot_kit"].tap()
        XCTAssertTrue(app.buttons["core_coolant"].waitForExistence(timeout: 3))
        shot(app, "05-field-kit")
        app.buttons["tab_store"].tap()
        XCTAssertTrue(app.buttons["store_finishes"].waitForExistence(timeout: 3))
        shot(app, "06-store")
        app.buttons["tab_standings"].tap()
        shot(app, "07-standings")
        app.buttons["spinButton"].tap()
        XCTAssertTrue(app.buttons["spinGo"].waitForExistence(timeout: 5))
        app.buttons["spinGo"].tap()
        XCTAssertTrue(app.staticTexts["spinResult"].waitForExistence(timeout: 6))
        shot(app, "08-spin")
        app.buttons["closeSheet"].tap()
        app.buttons["settingsButton"].tap()
        XCTAssertTrue(app.buttons["settingsTab_help"].waitForExistence(timeout: 5))
        app.buttons["settingsTab_help"].tap()
        // Build 12 (build 8 settings): the licence text sits inside a collapsed "Licenses" disclosure.
        let lic = app.buttons["Licenses"]
        XCTAssertTrue(lic.waitForExistence(timeout: 3))
        lic.tap()
        XCTAssertTrue(app.staticTexts["credits"].waitForExistence(timeout: 3))
        shot(app, "09-settings-help")
    }

    func test03ChooseModeAndSurroundingsCheck() {
        let app = launch(["-skipSafety", "-lang", "en"])
        // build 25: Home hero tile opens the mode picker (tabs modeTab_<group>, tiles mode_<id>, START = modeStart)
        XCTAssertTrue(app.buttons["heroTile"].waitForExistence(timeout: 10))
        app.buttons["heroTile"].tap()
        XCTAssertTrue(app.buttons["modeTab_room"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["modeTab_solo"].exists)
        app.buttons["modeTab_room"].tap()
        XCTAssertTrue(app.buttons["mode_ffa"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["mode_teams"].exists)
        shot(app, "10-choose-mode")
        app.buttons["mode_ffa"].tap()
        app.buttons["modeStart"].tap()
        XCTAssertTrue(app.buttons["checkAgree"].waitForExistence(timeout: 3))
        shot(app, "11-check-surroundings")
        app.buttons["checkAgree"].tap()
        XCTAssertTrue(app.buttons["hostButton"].waitForExistence(timeout: 5))
        shot(app, "12-party-start")
        app.buttons["hostButton"].tap()
        let code = app.staticTexts["roomCode"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        XCTAssertEqual(code.label.count, 4)
        XCTAssertFalse(app.buttons["startMatch"].isEnabled, "needs a second player")
        shot(app, "13-lobby")
    }

    func test04SoloPreviewPlays() throws {
        try requireRealityKitSimulator()
        let app = launch(["-skipSafety"])
        XCTAssertTrue(app.buttons["heroTile"].waitForExistence(timeout: 10))
        app.buttons["heroTile"].tap()
        XCTAssertTrue(app.buttons["modeTab_solo"].waitForExistence(timeout: 5))
        app.buttons["modeTab_solo"].tap()
        for id in ["mode_waves", "mode_defend", "mode_timeAttack", "mode_bossRush"] {
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 3), id)
        }
        shot(app, "13b-solo-modes")
        app.buttons["mode_waves"].tap()
        app.buttons["modeStart"].tap()
        app.buttons["checkAgree"].tap()
        let fire = app.descendants(matching: .any)["fireButton"]
        XCTAssertTrue(fire.waitForExistence(timeout: 10))
        sleep(4)
        fire.press(forDuration: 1.2)
        shot(app, "14-solo")
        app.buttons["pauseButton"].tap()
        app.buttons["leaveButton"].tap()
    }
}
