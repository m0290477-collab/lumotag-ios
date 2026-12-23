import XCTest

/// Menu/flow tests on the Simulator. The AR camera does not exist in the Simulator, so game screens run in
/// the app's preview stage (virtual camera); real AR tracking, beacons, badges and multi-phone play need iPhones.
final class LumoTagUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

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

    func test01SafetyGateArabicThenHome() {
        let app = launch()
        let agree = app.buttons["safetyAgree"]
        XCTAssertTrue(agree.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["لومو تاغ"].exists, "Arabic is the default language")
        shot(app, "01-safety-ar")
        agree.tap()
        XCTAssertTrue(app.buttons["modeParty"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["modeSolo"].exists)
        XCTAssertTrue(app.buttons["modePractice"].exists)
        shot(app, "02-home-ar")
    }

    func test02MenusEnglish() {
        let app = launch(["-skipSafety", "-lang", "en", "-richProfile"])
        XCTAssertTrue(app.buttons["modeSolo"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Solo vs Drones"].exists)
        shot(app, "03-home-en")

        app.buttons["tileLoadout"].tap()
        XCTAssertTrue(app.buttons["equip_pulse"].waitForExistence(timeout: 5))
        app.buttons["equip_pulse"].tap()
        XCTAssertTrue(app.buttons["equip_pulse"].label.contains("Equipped"))
        app.buttons["tune_pulse"].tap()
        shot(app, "04-loadout")
        app.buttons["closeSheet"].tap()

        XCTAssertTrue(app.buttons["dailyBanner"].waitForExistence(timeout: 5))
        app.buttons["tileRewards"].tap()
        XCTAssertTrue(app.buttons["claimDaily"].waitForExistence(timeout: 5))
        app.buttons["claimDaily"].tap()
        XCTAssertTrue(app.staticTexts["rewardMessage"].waitForExistence(timeout: 3))
        app.buttons["openCache"].tap()
        shot(app, "05-rewards")
        app.buttons["closeSheet"].tap()
        XCTAssertFalse(app.buttons["dailyBanner"].waitForExistence(timeout: 1))

        app.buttons["tileBadge"].tap()
        XCTAssertTrue(app.images["badgeImage"].waitForExistence(timeout: 5))
        shot(app, "06-badge")
        app.buttons["closeSheet"].tap()

        app.buttons["tileStats"].tap()
        XCTAssertTrue(app.staticTexts["Best wave"].waitForExistence(timeout: 5))
        shot(app, "07-stats")
        app.buttons["closeSheet"].tap()

        app.buttons["settingsButton"].tap()
        XCTAssertTrue(app.staticTexts["privacyText"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["privacyText"].label.contains("collects no data"))
        shot(app, "08-settings-en")
        app.buttons["العربية"].tap()
        XCTAssertTrue(app.staticTexts["الإعدادات"].waitForExistence(timeout: 3))
        shot(app, "09-settings-ar")
    }

    /// RealityKit's preview stage needs an Apple-silicon Simulator (Metal); Intel CI simulators can't render it.
    private func requireRealityKitSimulator() throws {
        #if arch(x86_64)
        throw XCTSkip("RealityKit preview stage needs an Apple-silicon Simulator or a real iPhone")
        #endif
    }

    func test03SoloPreviewPlays() throws {
        try requireRealityKitSimulator()
        let app = launch(["-skipSafety"])
        XCTAssertTrue(app.buttons["modeSolo"].waitForExistence(timeout: 10))
        app.buttons["modeSolo"].tap()
        let fire = app.otherElements["fireButton"].exists ? app.otherElements["fireButton"] : app.descendants(matching: .any)["fireButton"]
        XCTAssertTrue(fire.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["previewNote"].exists)
        sleep(4)
        shot(app, "10-solo-wave1")
        fire.press(forDuration: 1.2)
        sleep(1)
        shot(app, "11-solo-firing")
        app.buttons["pauseButton"].tap()
        XCTAssertTrue(app.buttons["resumeButton"].waitForExistence(timeout: 3))
        shot(app, "12-solo-paused")
        app.buttons["leaveButton"].tap()
        XCTAssertTrue(app.buttons["modeSolo"].waitForExistence(timeout: 5))
    }

    func test04PracticePreview() throws {
        try requireRealityKitSimulator()
        let app = launch(["-skipSafety", "-lang", "en"])
        XCTAssertTrue(app.buttons["modePractice"].waitForExistence(timeout: 10))
        app.buttons["modePractice"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["practiceTimer"].waitForExistence(timeout: 10))
        sleep(3)
        shot(app, "13-practice")
        app.buttons["pauseButton"].tap()
        app.buttons["leaveButton"].tap()
        XCTAssertTrue(app.buttons["modePractice"].waitForExistence(timeout: 5))
    }

    func test05PartyHostLobbyAndJoinScreen() {
        let app = launch(["-skipSafety"])
        XCTAssertTrue(app.buttons["modeParty"].waitForExistence(timeout: 10))
        app.buttons["modeParty"].tap()
        XCTAssertTrue(app.buttons["hostButton"].waitForExistence(timeout: 5))
        shot(app, "14-party-start")
        app.buttons["hostButton"].tap()
        let code = app.staticTexts["roomCode"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        XCTAssertEqual(code.label.count, 4)
        app.buttons["mode_teams"].tap()
        XCTAssertFalse(app.buttons["startMatch"].isEnabled, "needs a second player")
        shot(app, "15-lobby-host-teams")
        app.buttons["lobbyLeave"].tap()
        XCTAssertTrue(app.buttons["modeParty"].waitForExistence(timeout: 5))
        app.buttons["modeParty"].tap()
        XCTAssertTrue(app.buttons["joinButton"].waitForExistence(timeout: 5))
        app.buttons["joinButton"].tap()
        let field = app.textFields["codeField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("ab1cd")
        XCTAssertEqual(field.value as? String, "ABCD")
        shot(app, "16-join")
    }
}
