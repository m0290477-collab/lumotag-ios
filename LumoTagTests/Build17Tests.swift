import CoreGraphics
import XCTest
@testable import LumoTag

/// Build 17: menus + Settings redesign. New settings persist, older saves keep working, rules behind the new options.
final class Build17Tests: XCTestCase {
    func testNewSettingsDefaults() {
        let s = Settings()
        XCTAssertEqual(s.aimAssist, .standard)
        XCTAssertFalse(s.reduceMotion)
        XCTAssertFalse(s.captions)
        XCTAssertEqual(s.fxVersion, 25)   // build 25 schema
    }

    func testNewSettingsRoundTrip() throws {
        var s = Settings()
        s.aimAssist = .high
        s.reduceMotion = true
        s.captions = true
        s.colorBlind = .deuteranopia
        s.hudScale = 0.8
        let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.aimAssist, .high)
        XCTAssertTrue(back.reduceMotion)
        XCTAssertTrue(back.captions)
        XCTAssertEqual(back.colorBlind, .deuteranopia)
        XCTAssertEqual(back.hudScale, 0.8, accuracy: 0.0001)
    }

    func testBuild16SaveLoadsWithBuild17DefaultsAndKeepsItsChoices() throws {
        let b16 = Data(#"{"fxVersion":16,"frameRate":60,"batterySaver":true,"leftFire":true,"cameraView":"full","lang":"en","lefty":true}"#.utf8)
        let s = try JSONDecoder().decode(Settings.self, from: b16)
        XCTAssertEqual(s.frameRate, 60)
        XCTAssertTrue(s.batterySaver)
        XCTAssertTrue(s.leftFire)
        XCTAssertEqual(s.cameraView, .fill)   // build 28: older saves move to full screen once
        XCTAssertTrue(s.lefty)
        XCTAssertEqual(s.aimAssist, .standard)
        XCTAssertFalse(s.reduceMotion)
        XCTAssertFalse(s.captions)
    }

    func testUnknownAimAssistValueFallsBackToStandard() throws {
        let s = try JSONDecoder().decode(Settings.self, from: Data(#"{"fxVersion":16,"aimAssist":"ultra"}"#.utf8))
        XCTAssertEqual(s.aimAssist, .standard)
    }

    func testProfileWithNewSettingsSurvivesSave() throws {
        var p = Profile()
        p.settings.aimAssist = .low
        p.settings.captions = true
        let back = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(back.settings.aimAssist, .low)
        XCTAssertTrue(back.settings.captions)
    }

    func testAimAssistMultipliers() {
        XCTAssertEqual(AimAssistLevel.standard.multiplier, 1)   // default = the game exactly as before
        XCTAssertLessThan(AimAssistLevel.low.multiplier, 1)
        XCTAssertGreaterThan(AimAssistLevel.high.multiplier, 1)
        XCTAssertEqual(AimAssistLevel.effective(.high, competitive: true), 1)
        XCTAssertEqual(AimAssistLevel.effective(.low, competitive: true), 1)
        XCTAssertEqual(AimAssistLevel.effective(.high, competitive: false), AimAssistLevel.high.multiplier)
    }

    func testReduceMotionRules() {
        XCTAssertTrue(MotionRule.reduced(setting: false, system: true))
        XCTAssertTrue(MotionRule.reduced(setting: true, system: false))
        XCTAssertFalse(MotionRule.reduced(setting: false, system: false))
        XCTAssertEqual(MotionRule.shake(6, reduced: true), 0)
        XCTAssertEqual(MotionRule.shake(6, reduced: false), 6)
        XCTAssertEqual(MotionRule.weaponShake(1, reduced: true), 0.3, accuracy: 0.0001)
        XCTAssertEqual(MotionRule.weaponShake(1, reduced: false), 1)
    }

    func testCaptionsOnlyForSoundsThatMatter() {
        for ar in [false, true] {
            XCTAssertNotNil(CaptionRule.text(for: .hurt, ar: ar))
            XCTAssertNotNil(CaptionRule.text(for: .boss, ar: ar))
            XCTAssertNotNil(CaptionRule.text(for: .droneShot, ar: ar))
            XCTAssertNil(CaptionRule.text(for: .shotRifle, ar: ar))
            XCTAssertNil(CaptionRule.text(for: .tap, ar: ar))
            XCTAssertNil(CaptionRule.text(for: .casing, ar: ar))
        }
        XCTAssertNotEqual(CaptionRule.text(for: .boss, ar: true), CaptionRule.text(for: .boss, ar: false))
    }

    func testCaptionsFollowTheSetting() {
        let saved = GameConfig.settings
        defer { GameConfig.settings = saved }
        var s = saved
        s.captions = true
        GameConfig.settings = s
        XCTAssertTrue(Captions.enabled)
        s.captions = false
        GameConfig.settings = s
        XCTAssertFalse(Captions.enabled)
    }

    func testRestoreDefaultSettingsKeepsLanguageAndSafety() {
        var s = Settings()
        s.lang = .en
        s.safetyAccepted = true
        s.frameRate = 60
        s.aimAssist = .high
        s.captions = true
        s.hudOpacity = 0.5
        let r = SettingsReset.defaults(keeping: s)
        XCTAssertEqual(r.lang, .en)
        XCTAssertTrue(r.safetyAccepted)
        XCTAssertEqual(r.frameRate, 30)
        XCTAssertEqual(r.aimAssist, .standard)
        XCTAssertFalse(r.captions)
        XCTAssertEqual(r.hudOpacity, 1)
    }

    func testSettingsTabsAreTheSevenAskedFor() {
        XCTAssertEqual(SettingsTab.allCases.map(\.rawValue), ["graphics", "controls", "audio", "gameplay", "language", "account", "accessibility", "help"])   // build 26: + Language
        for t in SettingsTab.allCases { XCTAssertFalse(t.title.isEmpty); XCTAssertFalse(t.symbol.isEmpty) }
    }

    func testFinishStates() {
        let factory = WeaponSkin.by("factory")
        let gold = WeaponSkin.by("gold")          // Sparks, level 20 (build 19)
        let lapis = WeaponSkin.by("midnight")     // premium (Babylon Shop)
        XCTAssertEqual(FinishState.of(factory, owned: true, equipped: true, level: 1), .equipped)
        XCTAssertEqual(FinishState.of(factory, owned: true, equipped: false, level: 1), .owned)
        XCTAssertEqual(FinishState.of(gold, owned: false, equipped: false, level: 3), .locked(20))
        XCTAssertEqual(FinishState.of(gold, owned: false, equipped: false, level: 25), .buy(gold.price))
        XCTAssertEqual(FinishState.of(lapis, owned: false, equipped: false, level: 30), .shop)
    }

    func testEveryFinishLooksDifferent() {
        // each finish has its own pattern or colours and its own description line
        let keys = WeaponSkin.all.map { "\($0.pattern.rawValue)-\($0.tint ?? 0)-\($0.colorB)" }
        XCTAssertEqual(Set(keys).count, WeaponSkin.all.count)
        XCTAssertEqual(Set(WeaponSkin.all.map(\.look)).count, Set(WeaponSkin.all.map(\.pattern)).count)
    }

    func testMenuMetrics() {
        XCTAssertLessThan(MenuMetrics.title, 22)     // build 8-16 titles were 22-26 pt
        XCTAssertLessThanOrEqual(MenuMetrics.topBar, 44)
        XCTAssertEqual(MenuMetrics.columns(count: 13, width: 520), 4)
        XCTAssertEqual(MenuMetrics.columns(count: 2, width: 900), 2)
        XCTAssertEqual(MenuMetrics.columns(count: 5, width: 200), 1)
        XCTAssertEqual(MenuMetrics.columns(count: 0, width: 200), 1)
    }
}
