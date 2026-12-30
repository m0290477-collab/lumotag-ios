import XCTest
@testable import LumoTag

/// Build 31: bug-fix pass. Each test pins one fixed bug so it cannot come back.
@MainActor
final class Build31Tests: XCTestCase {

    // MARK: Armory › Emotes: tiles get real width (names / "Unlocks at level" / buttons were one letter per line)

    func testEmoteGridFitsReadableTiles() {
        // iPhone SE landscape grid area ~380 pt: two tiles, each at least the minimum tile width
        let se = 667.0 - 8 * 2 - 78 - 8 - Emote31.previewWidth - 10
        let c = Emote31.columns(width: se)
        XCTAssertEqual(c, 2)
        XCTAssertGreaterThanOrEqual((se - Double(c - 1) * 8) / Double(c), Emote31.minTile)
        // 17 Pro Max landscape (~956 pt): three readable tiles
        XCTAssertEqual(Emote31.columns(width: 956 - 16 - 78 - 8 - Emote31.previewWidth - 10), 3)
        // never zero columns, never absurd
        XCTAssertEqual(Emote31.columns(width: 0), 1)
        XCTAssertEqual(Emote31.columns(width: .nan), 1)
        XCTAssertEqual(Emote31.columns(width: 120), 1)
        XCTAssertLessThanOrEqual(Emote31.columns(width: 5000), 4)
        for w in stride(from: 150.0, through: 2000, by: 7) {
            let n = Emote31.columns(width: w)
            if n > 1 { XCTAssertGreaterThanOrEqual((w - Double(n - 1) * 8) / Double(n), Emote31.minTile - 0.01, "width \(w)") }
        }
    }

    // MARK: challenges: no "party / online matches" (impossible alone; Online removed in build 28)

    func testChallengesNeverAskForPartyOrOnlineMatches() {
        XCTAssertFalse(Challenge31.pickable.contains(.matches))
        XCTAssertGreaterThanOrEqual(Challenge31.pickable.count, ChallengeRules.dailyTiers.count)
        var day = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 1, day: 1).date!
        for _ in 0..<400 {
            let key = Progression.dayKey(day)
            let d = DailyChallenge.forDay(key)
            XCTAssertEqual(d.count, 5, key)
            XCTAssertEqual(Set(d.map(\.kind)).count, 5, key)
            XCTAssertFalse(d.contains { $0.kind == .matches }, key)
            let w = DailyChallenge.forWeek(ResetClock.weekKey(day))
            XCTAssertEqual(w.count, 3)
            XCTAssertFalse(w.contains { $0.kind == .matches }, key)
            day = day.addingTimeInterval(86_400)
        }
    }

    func testRerollNeverPicksPartyMatches() {
        for i in 0..<40 {
            let s = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.b31.\(UUID().uuidString)")!)
            s.refreshDaily(today: Date().addingTimeInterval(Double(i) * 86_400))
            let first = s.dailyChallenges
            XCTAssertTrue(s.reroll(first[i % first.count]))
            XCTAssertFalse(s.dailyChallenges.contains { $0.kind == .matches })
            XCTAssertEqual(Set(s.dailyChallenges.map(\.kind)).count, 5)
        }
    }

    // MARK: mode picker never opens on the removed Online group (it showed an empty carousel)

    func testModePickerOpensOnAPlayableGroup() {
        XCTAssertEqual(ModeGroup31.opening(.online, current: nil), .solo)
        XCTAssertEqual(ModeGroup31.opening(.online, current: .bots), .bots)
        XCTAssertEqual(ModeGroup31.opening(.online, current: .online), .solo)
        for g in ArenaGroup.playable {
            XCTAssertEqual(ModeGroup31.opening(g, current: .solo), g)
            XCTAssertFalse(ModeCatalog25.modes(in: ModeGroup31.opening(g, current: nil)).isEmpty, g.rawValue)
        }
    }

    // MARK: Edit HUD from the pause menu no longer stops the match

    func testCoveringTheMatchIsNotAFullStop() {
        XCTAssertFalse(MatchLife31.fullStop(.covered))
        XCTAssertTrue(MatchLife31.fullStop(.left))
        // back from a cover with the pause card up: camera stays off (Resume starts it); not paused: camera on
        XCTAssertFalse(MatchLife31.cameraOnReturn(paused: true, backgrounded: false, online: false))
        XCTAssertTrue(MatchLife31.cameraOnReturn(paused: false, backgrounded: false, online: false))
        XCTAssertFalse(MatchLife31.cameraOnReturn(paused: false, backgrounded: true, online: false))
        XCTAssertTrue(MatchLife31.cameraOnReturn(paused: true, backgrounded: false, online: true))
    }

    func testSuspendKeepsTheRunAndStopIsFinal() throws {
        #if arch(x86_64)
        throw XCTSkip("RealityKit needs an Apple-silicon Simulator or a real iPhone")
        #else
        let s = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.b31.life.\(UUID().uuidString)")!)
        let g = SoloGame(kind: .practice, store: s)
        g.core.onFrame = { _ in }
        g.hud.b28.kills = 7
        g.suspend()
        XCTAssertFalse(g.stopped)
        XCTAssertNil(g.core.onFrame)
        XCTAssertEqual(g.hud.b28.kills, 7, "covering the match keeps the kill-streak meter")
        g.resume()
        XCTAssertNotNil(g.core.onFrame)
        g.stop()
        XCTAssertTrue(g.stopped)
        XCTAssertNil(g.core.onFrame)
        g.resume()
        XCTAssertNil(g.core.onFrame, "a stopped match never comes back")
        g.stop()   // safe twice
        #endif
    }

    // MARK: ability call no longer covers the crosshair

    func testAbilityCallSitsUnderTheCrosshair() {
        // the symbol + name block (symbol 40 pt + ~60 pt of text) stays clear of a 44 pt crosshair at the centre
        XCTAssertGreaterThan(AbilityCall31.offsetY - AbilityCall31.symbolSize / 2 - 30, 22)
        XCTAssertLessThan(AbilityCall31.offsetY, 160, "still near the centre on a 375 pt tall screen")
    }
}
