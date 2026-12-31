import XCTest

/// Launch smoke test: splash -> sign-in -> guest -> home.
final class V3UITests: XCTestCase {
    func testLaunchToHome() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
        let splash = app.otherElements["screen.splash"]
        if splash.waitForExistence(timeout: 10) { splash.tap() }
        let guest = app.buttons["signin.guest"]
        if guest.waitForExistence(timeout: 5) { guest.tap() }
        XCTAssertTrue(app.buttons["home.play"].waitForExistence(timeout: 10))
    }
}
