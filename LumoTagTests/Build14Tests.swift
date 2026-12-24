import XCTest
@testable import LumoTag

/// Build 14: auto-pause, first-match tips, camera text.
final class Build14Tests: XCTestCase {

    private func fresh() -> UserDefaults {
        let name = "lumo.b14.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    func testHowToShowsOnceThenNever() {
        let d = fresh()
        XCTAssertTrue(HowToPlay.shouldShow(uiTest: false, online: false, defaults: d))
        HowToPlay.markSeen(d)
        XCTAssertFalse(HowToPlay.shouldShow(uiTest: false, online: false, defaults: d))
    }

    func testHowToNeverInUITestsOrOnline() {
        let d = fresh()
        XCTAssertFalse(HowToPlay.shouldShow(uiTest: true, online: false, defaults: d))
        XCTAssertFalse(HowToPlay.shouldShow(uiTest: false, online: true, defaults: d))
    }

    func testTipsAreShortAndBilingual() {
        XCTAssertGreaterThanOrEqual(HowToPlay.tips.count, 4)
        XCTAssertLessThanOrEqual(HowToPlay.tips.count, 6)
        for t in HowToPlay.tips {
            XCTAssertFalse(t.en.isEmpty); XCTAssertFalse(t.ar.isEmpty)
            XCTAssertLessThan(t.en.count, 140, "tip \(t.id) too long")
            XCTAssertNotNil(t.ar.range(of: "\\p{Arabic}", options: .regularExpression))
        }
        XCTAssertEqual(Set(HowToPlay.tips.map(\.id)).count, HowToPlay.tips.count)
    }

    func testAutoPauseRule() {
        XCTAssertTrue(AutoPauseRule.shouldPause(over: false, alreadyPaused: false, pickingPerk: false, roomCheck: false, online: false))
        XCTAssertFalse(AutoPauseRule.shouldPause(over: true, alreadyPaused: false, pickingPerk: false, roomCheck: false, online: false))
        XCTAssertFalse(AutoPauseRule.shouldPause(over: false, alreadyPaused: true, pickingPerk: false, roomCheck: false, online: false))
        XCTAssertFalse(AutoPauseRule.shouldPause(over: false, alreadyPaused: false, pickingPerk: true, roomCheck: false, online: false))
        XCTAssertFalse(AutoPauseRule.shouldPause(over: false, alreadyPaused: false, pickingPerk: false, roomCheck: true, online: false))
        XCTAssertFalse(AutoPauseRule.shouldPause(over: false, alreadyPaused: false, pickingPerk: false, roomCheck: false, online: true))
    }

    func testCameraDeniedTextHasNoTypo() {
        let saved = L.lang
        defer { L.lang = saved }
        L.lang = .ar
        let t = L.t("ar.camera.denied")
        XCTAssertFalse(t.contains("ARg"))
        XCTAssertTrue(t.contains("بابل"))
    }
}
