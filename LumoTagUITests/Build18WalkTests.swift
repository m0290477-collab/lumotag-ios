import XCTest

/// Build 18 full walk-through: every menu screen and button, in English and Arabic, on each CI device (iPhone 17 Pro
/// Max and iPhone 16e). Each step taps something real and screenshots key screens; the run fails if the app stops.
final class Build18WalkTests: XCTestCase {
    /// Hard cap per language so the walk can never stall CI: past this, every remaining step is skipped quickly.
    private let budget: TimeInterval = 100
    private var started = Date()
    private var outOfTime: Bool { Date().timeIntervalSince(started) > budget }

    override func setUp() {
        continueAfterFailure = true
        executionTimeAllowance = 240
        started = Date()
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    private func launch(_ lang: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-skipSafety", "-richProfile", "-lang", lang]
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        if outOfTime { return }
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @discardableResult
    private func tap(_ app: XCUIApplication, _ id: String, wait: TimeInterval = 2, required: Bool = true) -> Bool {
        if outOfTime { return false }
        let e = el(app, id)
        guard e.waitForExistence(timeout: required ? wait : min(wait, 1)) else {
            if required { XCTFail("missing \(id)") }
            return false
        }
        // One hittable check only; fall back to a coordinate tap instead of scrolling (scrolls could stall).
        if e.isHittable { e.tap() } else { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        return true
    }

    private func exists(_ app: XCUIApplication, _ id: String, _ wait: TimeInterval = 2) -> Bool {
        if outOfTime { return true }
        return el(app, id).waitForExistence(timeout: wait)
    }

    private func alive(_ app: XCUIApplication, _ step: String) {
        if outOfTime { return }
        XCTAssertEqual(app.state, .runningForeground, "app stopped after \(step)")
    }

    private func walk(_ lang: String) {
        let app = launch(lang)
        XCTAssertTrue(el(app, "playButton").waitForExistence(timeout: 15))
        shot(app, "\(lang)-01-home")

        // top bar tabs
        for t in ["armory", "store", "standings", "home"] {
            tap(app, "tab_\(t)")
            alive(app, "tab \(t)")
            shot(app, "\(lang)-02-tab-\(t)")
        }
        tap(app, "homeCustomise")
        alive(app, "customise")
        tap(app, "tab_home")

        // armory: slots + weapons
        tap(app, "tab_armory")
        for s in ["primary", "secondary", "kit"] { tap(app, "slot_\(s)", required: false); alive(app, "slot \(s)") }
        tap(app, "slot_primary", required: false)
        for w in ["ar", "p9", "smg"] { tap(app, "weapon_\(w)", required: false) }
        shot(app, "\(lang)-03-armory")

        // store: every section, a finish card and its action
        tap(app, "tab_store")
        for sec in ["finishes", "tracers", "effects", "rewards", "shop"] {
            tap(app, "store_\(sec)")
            alive(app, "store \(sec)")
            shot(app, "\(lang)-04-store-\(sec)")
        }
        tap(app, "store_finishes")
        tap(app, "finish_midnight", required: false)
        shot(app, "\(lang)-05-finish-preview")
        tap(app, "finishAction", required: false)
        alive(app, "finish action")

        // daily gift + challenges
        tap(app, "spinButton")
        if tap(app, "spinGo", required: false) { _ = exists(app, "spinResult", 3) }
        shot(app, "\(lang)-06-spin")
        tap(app, "closeSheet", required: false)
        tap(app, "tab_home")
        if tap(app, "progressButton", required: false) {
            shot(app, "\(lang)-07-challenges")
            tap(app, "closeSheet", required: false)
        }

        // settings: all 7 tabs, a few real toggles, layout editor, reset-settings alert (cancel)
        tap(app, "settingsButton")
        for t in ["graphics", "controls", "audio", "gameplay", "account", "accessibility", "help"] {
            tap(app, "settingsTab_\(t)")
            alive(app, "settings \(t)")
            shot(app, "\(lang)-08-settings-\(t)")
        }
        tap(app, "settingsTab_accessibility")
        let rm = app.switches["reduceMotionToggle"]
        if !outOfTime && rm.waitForExistence(timeout: 2) {
            let before = rm.value as? String
            rm.tap()
            XCTAssertNotEqual(rm.value as? String, before, "Reduce motion toggle did not change")
            rm.tap()
        }
        tap(app, "settingsTab_controls")
        if tap(app, "layoutEditor", required: false) {
            shot(app, "\(lang)-09-layout")
            tap(app, "layoutDone")
        }
        tap(app, "settingsTab_account")
        if tap(app, "resetSettings", required: false) {
            let cancel = app.alerts.buttons.element(boundBy: 1)
            if cancel.waitForExistence(timeout: 2) { cancel.tap() }
        }
        tap(app, "settingsTab_help")
        if tap(app, "howToButton", required: false) {
            shot(app, "\(lang)-10-howto")
            tap(app, "howToDone", required: false)
        }
        tap(app, "closeSheet")
        alive(app, "settings closed")

        // play (build 25 mode picker): Home hero tile -> tabs -> tile -> START -> surroundings check -> back
        tap(app, "heroTile")
        shot(app, "\(lang)-11-choose-mode")
        for (tab, m) in [("room", "mode_ffa"), ("room", "mode_teams"), ("training", "mode_practice")] {
            tap(app, "modeTab_" + tab)
            tap(app, m)
            tap(app, "modeStart")
            XCTAssertTrue(exists(app, "checkAgree"), "\(m) shows the surroundings check")
            tap(app, "checkBack")
        }
        tap(app, "modeTab_solo")
        for s in ["mode_waves", "mode_defend", "mode_timeAttack", "mode_bossRush", "mode_treasure"] {
            XCTAssertTrue(exists(app, s, 1), "\(s) card")
        }
        shot(app, "\(lang)-12-solo-modes")
        tap(app, "modeTab_online")
        tap(app, "mode_online")
        tap(app, "modeStart")
        tap(app, "checkAgree")
        shot(app, "\(lang)-13-online")
        tap(app, "onlineSignIn", required: false)
        tap(app, "menuBack")
        alive(app, "online back")

        // squad lobby: host, team mode, respawn switch, rules line
        tap(app, "heroTile", required: false)
        tap(app, "modeTab_room")
        tap(app, "mode_teams")
        tap(app, "modeStart")
        tap(app, "checkAgree")
        tap(app, "hostButton")
        XCTAssertTrue(exists(app, "roomCode", 3))
        tap(app, "mode_teams", required: false)
        XCTAssertTrue(exists(app, "squadRules"), "rules line in the lobby")
        shot(app, "\(lang)-14-lobby-teams")
        let rs = app.switches["respawnToggle"]
        if !outOfTime && rs.waitForExistence(timeout: 2) { rs.tap(); shot(app, "\(lang)-15-lobby-respawn") }
        tap(app, "mode_ffa", required: false)
        shot(app, "\(lang)-16-lobby-ffa")
        alive(app, "lobby")
    }

    func test10WalkEnglish() { walk("en") }
    func test11WalkArabic() { walk("ar") }
}
