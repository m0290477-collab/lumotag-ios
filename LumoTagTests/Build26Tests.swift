import XCTest
import SwiftUI
import UIKit
import UserNotifications
@testable import LumoTag

/// Build 26: weapon placement bounds (every weapon low-right, consistent size, never over the crosshair), the
/// arsenal v3 designs, the 16 languages, the age wheels, the daily reminder and the solo people-safety filter.
final class Build26Tests: XCTestCase {
    /// iPhone (19.5:9), iPhone with camera side bars, 16:9, iPad mini, iPad 4:3.
    let aspects: [Float] = [2.164, 2.0, 1.778, 1.523, 1.333]

    func testEveryWeaponHasAV3Design() {
        for b in Blaster.all {
            guard let d = GearCatalog.design(b.gearKey) else { XCTFail("no gear for \(b.id)"); continue }
            XCTAssertNotNil(d.muzzle, b.id)
            XCTAssertNotNil(d.cls, b.id)
            XCTAssertGreaterThanOrEqual(d.parts.count, 14, b.id)
            // imaginary gear: glowing light parts on every design, a pearl shell, no flat black "shell" body parts
            XCTAssertTrue(d.parts.contains { $0.m == "glow" || $0.m == "core" }, b.id)
            XCTAssertTrue(d.parts.contains { $0.m == "pearl" }, b.id)
            XCTAssertFalse(d.parts.contains { $0.m == "shell" }, b.id)
        }
        // the two variants have their own look (they shared Saqr's / Asifa's body before)
        XCTAssertEqual(Blaster.by("tempest").gearKey, "w_tempest")
        XCTAssertEqual(Blaster.by("lmg").gearKey, "w_lmg")
        XCTAssertNotEqual(GearCatalog.design("w_tempest")?.parts.count, GearCatalog.design("w_ar")?.parts.count)
    }

    func testEveryWeaponSitsLowRightAndNeverCoversTheCrosshair() {
        let crosshair = CGRect(x: 0.44, y: 0.40, width: 0.12, height: 0.20)   // build 26b: the clear zone around the crosshair
        for b in Blaster.all {
            guard let d = GearCatalog.design(b.gearKey) else { continue }
            for a in aspects {
                for ads: Float in [0, 0.5, 1] {
                    let r = Viewmodel26.screenBox(d, aspect: a, ads: ads)
                    let tag = "\(b.id) aspect \(a) ads \(ads) box \(r)"
                    XCTAssertFalse(r.intersects(crosshair), "covers the crosshair: " + tag)
                    XCTAssertGreaterThan(r.minX, 0.5, "too far left: " + tag)
                    XCTAssertGreaterThan(r.minY, 0.52, "too high: " + tag)
                    // build 27: held in the hand from below, so the grip may dip at most ~4% under the bottom edge; stays left of FIRE
                    XCTAssertLessThan(r.maxY, 1.046, "cut off at the bottom: " + tag)
                    XCTAssertLessThan(r.maxX, 0.83, "runs into FIRE: " + tag)
                    // on-screen part of the box: never more than about a fifth of the screen
                    let vis = r.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
                    XCTAssertLessThan(vis.width * vis.height, 0.12, "too big: " + tag)
                    XCTAssertLessThan(min(1, r.maxY) - r.minY, 0.45, "too tall: " + tag)
                    XCTAssertGreaterThan(vis.width * vis.height, 0.02, "too small to read: " + tag)
                }
            }
        }
    }

    func testConsistentSizeAcrossTheArsenal() {
        // the tip of every weapon lands on its class's fixed screen point, so sizes read the same in every mode
        for b in Blaster.all {
            guard let d = GearCatalog.design(b.gearKey), let m = d.muzzle else { continue }
            let pl = Viewmodel26.place(d, aspect: 2.164)
            guard let tip = Viewmodel26.project(pl.apply(SIMD3<Float>(m[0], m[1], m[2])), aspect: 2.164) else { XCTFail(b.id); continue }
            let c = Viewmodel26.cls(d)
            XCTAssertEqual(Double(tip.x), Double(c.tip[0]), accuracy: 0.01, b.id)
            XCTAssertEqual(Double(tip.y), Double(c.tip[1]), accuracy: 0.01, b.id)
        }
    }

    func testGearStaysClearOfFireOnRealPhones() {
        // iPhone 16e and 17 Pro Max landscape, real safe areas: the FIRE ring's left edge is right of every gear box
        for (w, h, side) in [(CGFloat(844), CGFloat(390), CGFloat(47)), (956, 440, 62)] {
            let l = MinimalHUDLayout.make(screen: CGSize(width: w, height: h), insets: (top: 0, left: side, bottom: 21, right: side))
            let fireLeft = l.fire.minX / w
            for b in Blaster.all {
                guard let d = GearCatalog.design(b.gearKey) else { continue }
                for ads: Float in [0, 1] {
                    let r = Viewmodel26.screenBox(d, aspect: Float(w / h), ads: ads)
                    XCTAssertLessThan(r.maxX, fireLeft, "\(b.id) touches FIRE on \(w)x\(h)")
                }
            }
        }
    }

    func testWeaponSizeSettingNeverGrowsPastTheDefault() {
        guard let d = GearCatalog.design("w_launcher") else { return XCTFail("launcher") }
        let a = Viewmodel26.screenBox(d, aspect: 2.164)
        let b = Viewmodel26.place(d, aspect: 2.164, size: 1.4).scale
        XCTAssertEqual(Viewmodel26.place(d, aspect: 2.164, size: 1).scale, b, accuracy: 0.0001)
        XCTAssertLessThan(a.maxY, 1.046)
    }

    func testAimingOnlySlidesInward() {
        for b in Blaster.all {
            guard let d = GearCatalog.design(b.gearKey) else { continue }
            let hip = Viewmodel26.screenBox(d, aspect: 2.164, ads: 0)
            let ads = Viewmodel26.screenBox(d, aspect: 2.164, ads: 1)
            XCTAssertLessThan(ads.minX, hip.minX + 0.001, b.id)
            // build 32: aiming brings it further toward the centre (0.06 / 0.02 of the screen), still clear of the crosshair
            XCTAssertLessThan(abs(ads.minX - hip.minX), 0.075, b.id)
        }
    }

    // MARK: languages

    func testSixteenLanguages() {
        XCTAssertEqual(Lang.allCases.count, 16)
        XCTAssertEqual(Set(Lang.allCases.map(\.label)).count, 16)
        XCTAssertEqual(Lang.allCases.filter(\.isRTL), [.ar, .ur])
        for l in Lang.allCases { XCTAssertFalse(l.englishName.isEmpty) }
    }

    func testEveryLanguageSelectable() {
        // build 27: all 16 languages are translated and can be picked (no "Coming soon")
        XCTAssertEqual(Lang.selectable, Lang.allCases)
        for l in Lang.allCases { XCTAssertTrue(l.available); XCTAssertEqual(l.playable, l) }
        let st = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.lang27.\(UUID().uuidString)")!)
        st.setLang(.ja)
        XCTAssertEqual(st.profile.settings.lang, .ja)
        st.setLang(.ur)
        XCTAssertEqual(st.profile.settings.lang, .ur)
        st.setLang(.en)
        XCTAssertEqual(st.profile.settings.lang, .en)
    }

    func testDeviceLanguageMatch() {
        XCTAssertEqual(Lang.match(["fr-FR"]), .fr)
        XCTAssertEqual(Lang.match(["zh-Hant-TW"]), .zhHant)
        XCTAssertEqual(Lang.match(["zh-Hans-CN"]), .zhHans)
        XCTAssertEqual(Lang.match(["zh-TW"]), .zhHant)
        XCTAssertEqual(Lang.match(["ar-IQ"]), .ar)
        XCTAssertEqual(Lang.match(["ur-PK"]), .ur)
        XCTAssertEqual(Lang.match(["ms-MY"]), .ms)
        XCTAssertEqual(Lang.match(["sv-SE", "de-DE"]), .de)
        XCTAssertEqual(Lang.match(["sv-SE"]), .en)
        XCTAssertEqual(Lang.match([]), .en)
    }

    func testPairKeepsEnglishAndArabicExactly() {
        let saved = L.lang
        defer { L.lang = saved }
        L.lang = .en
        XCTAssertEqual(L.p(false, "Back", "رجوع"), "Back")
        XCTAssertEqual(L.p(true, "Back", "رجوع"), "رجوع")
        L.lang = .ar
        XCTAssertEqual(L.p(true, "Back", "رجوع"), "رجوع")
        L.lang = .fr
        // an English text with no translation falls back to the English
        XCTAssertEqual(L.p(false, "zz-no-such-text-zz", "x"), "zz-no-such-text-zz")
    }

    func testOldSavesKeepTheirLanguage() throws {
        let s = try JSONDecoder().decode(Settings.self, from: Data(#"{"lang":"ar"}"#.utf8))
        XCTAssertEqual(s.lang, .ar)
        let u = try JSONDecoder().decode(Settings.self, from: Data(#"{"lang":"zh-Hant"}"#.utf8))
        XCTAssertEqual(u.lang, .zhHant)
        XCTAssertEqual(u.birthYear, 0)
        XCTAssertFalse(u.dailyReminder)
    }

    // MARK: age wheels

    func testAgeWheels() {
        let now = Date()
        let y = Calendar(identifier: .gregorian).component(.year, from: now)
        let m = Calendar(identifier: .gregorian).component(.month, from: now)
        // the wheel opens on a year too young to play: Continue straight away never lets anyone in
        XCTAssertEqual(AgeGate.bracket(year: AgeWheel.defaultYear(now: now), month: 1, now: now), .under12)
        XCTAssertEqual(AgeGate.bracket(year: y - 17, month: m, now: now), .teen)
        XCTAssertEqual(AgeGate.bracket(year: y - 16, month: 1, now: now), .under12)
        XCTAssertEqual(AgeGate.bracket(year: y - 30, month: 6, now: now), .adult)
        XCTAssertEqual(AgeWheel.years(now: now).first, y)
        XCTAssertEqual(AgeWheel.years(now: now).count, 101)
        for lang in [Lang.en, .ar, .ja] {
            L.lang = lang
            for mm in 1...12 { XCTAssertFalse(AgeWheel.monthName(mm).isEmpty) }
        }
        L.lang = .en
    }

    func testBirthMonthYearStayLocalAndSurviveSettingsReset() throws {
        var s = Settings()
        s.birthYear = 1990; s.birthMonth = 4
        let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.birthYear, 1990)
        XCTAssertEqual(back.birthMonth, 4)
        let r = SettingsReset.defaults(keeping: s)
        XCTAssertEqual(r.birthYear, 1990)
        XCTAssertEqual(r.birthMonth, 4)
    }

    // MARK: notifications / safety

    func testDailyReminderIsLocalAt8pm() {
        let r = DailyReminder26.request()
        XCTAssertEqual(r.identifier, DailyReminder26.id)
        guard let t = r.trigger as? UNCalendarNotificationTrigger else { return XCTFail("calendar trigger") }
        XCTAssertTrue(t.repeats)
        XCTAssertEqual(t.dateComponents.hour, 20)
        XCTAssertFalse(r.content.title.isEmpty)
    }

    func testSoloSafetyIgnoresYourOwnLap() {
        XCTAssertFalse(SoloSafetyRule.counts(CGRect(x: 0.2, y: 0.55, width: 0.6, height: 0.45)))   // legs / lap
        XCTAssertFalse(SoloSafetyRule.counts(CGRect(x: 0.3, y: 0.45, width: 0.3, height: 0.55)))
        XCTAssertTrue(SoloSafetyRule.counts(CGRect(x: 0.4, y: 0.1, width: 0.2, height: 0.8)))    // someone standing
        XCTAssertGreaterThanOrEqual(SoloSafetyRule.minConfidence, 0.5)
        XCTAssertGreaterThanOrEqual(SoloSafetyRule.noticeEvery, 10)
    }

    func testMenuArtShips() {
        // build 29: one sunset backdrop for every menu; each weapon's own stage picture
        XCTAssertNotNil(MenuArt26.ui("obsidian33_bg"))   // build 33: obsidian backdrop replaced the sunset
        for b in Blaster.all { XCTAssertNotNil(StageArt29.image(b.stageKey), b.id) }
    }

    func testFullMagazineIsNeverLow() {
        XCTAssertEqual(AmmoBar25.state(rounds: 1, mag: 1), .normal)
        XCTAssertEqual(AmmoBar25.state(rounds: 3, mag: 3), .normal)
        XCTAssertEqual(AmmoBar25.state(rounds: 1, mag: 3), .low)
        XCTAssertEqual(AmmoBar25.state(rounds: 9, mag: 30), .low)
        XCTAssertEqual(AmmoBar25.state(rounds: 18, mag: 30), .normal)
        XCTAssertEqual(AmmoBar25.state(rounds: 0, mag: 1), .empty)
    }
}
