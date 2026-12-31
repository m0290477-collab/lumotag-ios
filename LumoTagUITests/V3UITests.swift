import XCTest

/// Launch smoke test: splash -> sign-in -> guest -> home.
final class V3UITests: XCTestCase {
    func testLaunchToHome() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        let splash = app.otherElements["screen.splash"]
        if splash.waitForExistence(timeout: 10) { splash.tap() }
        // build 37 first launch: language, birth year, safety
        let en = app.buttons["onb.lang.en"]
        if en.waitForExistence(timeout: 5) {
            en.tap()
            for k in ["1", "9", "9", "0"] { app.buttons["key." + k].tap() }
            app.buttons["onb.age.next"].tap()
            let ok = app.buttons["onb.safety.ok"]
            if ok.waitForExistence(timeout: 5) { ok.tap() }
        }
        let guest = app.buttons["signin.guest"]
        if guest.waitForExistence(timeout: 5) { guest.tap() }
        XCTAssertTrue(app.buttons["home.play"].waitForExistence(timeout: 10))
    }
}
