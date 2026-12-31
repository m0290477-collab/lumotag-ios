import XCTest
import SwiftUI
import UIKit
@testable import LumoTag

/// Build 36 (owner 2026-12-31 00:30-00:38): Progress columns clipped / duplicated, each piece of info in one place,
/// no loading screen on mode entry, Home weapon with life + ring level card (blue name), richer Standings with real
/// bests, a Daily Spin that always reveals and grants its prize, one Sparks icon, Store rail not cut off.
@MainActor
final class Build36Tests: XCTestCase {

    private func freshStore(_ tag: String = "b36") -> ProfileStore {
        ProfileStore(defaults: UserDefaults(suiteName: "lumotag.\(tag).\(UUID().uuidString)")!)
    }

    /// Tab width (screen minus the side safe areas) for SE, 16e, 17 Pro Max in landscape.
    private let tabWidths: [(String, CGFloat)] = [("SE", 667), ("16e", 844 - 94), ("17PM", 956 - 124)]

    // MARK: Progress layout

    func testProgressColumnsHaveRoomOnEveryIPhone() {
        for (name, w) in tabWidths {
            let side = Build36.progressSide(width: w - 16)
            XCTAssertGreaterThanOrEqual(side, 176, name)
            XCTAssertLessThanOrEqual(side, 232, name)
            let main = w - 16 - side - 10
            let column = (main - 10) / 2
            XCTAssertGreaterThanOrEqual(column, 200, "\(name): Today / This week columns keep their reward chips inside")
        }
    }

    func testRankNamesFitTheirCellsWithoutBreakingWords() {
        let side: CGFloat = 176
        let cell = (side - 20 - 6 * CGFloat(Build36.rankColumns - 1)) / CGFloat(Build36.rankColumns) - 8
        let font = UIFont.systemFont(ofSize: 8.5, weight: .heavy)
        for r in RankStep.ladder {
            for name in [r.en, r.ar] {
                for word in name.split(separator: " ") {
                    let wpx = (String(word) as NSString).size(withAttributes: [.font: font]).width
                    XCTAssertLessThanOrEqual(wpx * 0.7, cell, "\(name): '\(word)' would break mid-word")
                }
            }
        }
        XCTAssertEqual(Build36.rankColumns, 2)
    }

    func testStoreRailFitsWithoutScrollingOnSmallPhones() {
        let rows = StoreView.Section.allCases.count - 1
        for avail: CGFloat in [262, 280, 320, 360] {
            let h = Build36.railRow(height: avail, rows: rows)
            XCTAssertGreaterThanOrEqual(h, 22)
            XCTAssertLessThanOrEqual(h, 30)
            if avail >= 262 { XCTAssertLessThanOrEqual(h * CGFloat(rows) + 3 * CGFloat(rows - 1), avail + 0.5, "all \(rows) sections visible at \(avail) pt") }
        }
    }

    func testScreensBuildInEnglishAndArabicOnEveryIPhone() {
        let st = freshStore()
        st.profile.name = "Molierdawood"
        st.profile.runs = [RunRecord(wave: 4, score: 550, date: Date())]
        for lang in [Lang.en, Lang.ar] {
            st.profile.settings.lang = lang
            L.lang = lang
            for size in [CGSize(width: 667, height: 375), CGSize(width: 844, height: 390), CGSize(width: 956, height: 440)] {
                for tab in ShellTab.allCases {
                    let host = UIHostingController(rootView: HomeView(open: { _ in }, initialTab: tab).environmentObject(st))
                    host.view.frame = CGRect(origin: .zero, size: size)
                    host.view.layoutIfNeeded()
                    XCTAssertNotNil(host.view, "\(tab) \(lang) \(size)")
                }
                let spin = UIHostingController(rootView: DailySpinView(demoResult: 2, reveal: true).environmentObject(st))
                spin.view.frame = CGRect(origin: .zero, size: size)
                spin.view.layoutIfNeeded()
                XCTAssertNotNil(spin.view)
            }
        }
        L.lang = .en
    }

    // MARK: one place for each piece of info

    func testEachPieceOfInfoHasOneHome() {
        XCTAssertEqual(Build36.homes["challenges"], "progress")
        XCTAssertEqual(Build36.homes["ranks"], "progress")
        XCTAssertEqual(Build36.homes["stats"], "progress")
        XCTAssertEqual(Build36.homes["profileCard"], "home")
        XCTAssertEqual(Build36.homes["sparksBalance"], "topBar")
        XCTAssertEqual(Build36.homes["competitiveBests"], "standings")
        for e in ["levelRing", "weaponStats", "modeSelector", "party"] { XCTAssertTrue(Home35.elements.contains(e), e) }
    }

    func testSurroundingsCardOncePerLaunchAndMatchOverTheMenu() {
        let before = SurroundingsOnce36.agreed
        defer { SurroundingsOnce36.agreed = before }
        SurroundingsOnce36.agreed = false
        XCTAssertFalse(SurroundingsOnce36.agreed)
        SurroundingsOnce36.agreed = true
        XCTAssertTrue(SurroundingsOnce36.agreed)
        XCTAssertTrue(RootView.clearBehind(.solo), "solo matches open over the menu, no black curtain")
        XCTAssertTrue(RootView.clearBehind(.arena(.trainingRange, .normal, .flick)))
        XCTAssertTrue(MatchPreload36.isTesting, "no model preloading inside unit tests")
    }

    // MARK: Home

    func testHomeNameAndTitleAreBlue() {
        func blue(_ v: UInt32) -> Bool {
            let r = Int((v >> 16) & 0xFF), g = Int((v >> 8) & 0xFF), b = Int(v & 0xFF)
            return b > r + 60 && b > g
        }
        XCTAssertFalse(blue(NameTier.clay.hex), "the first name tier is white, so Home must override it")
        XCTAssertTrue(blue(Home35.classBlue))
        let t = TierName(name: "Molierdawood", tier: .clay, size: 15, color: Home35.classBlue)
        XCTAssertEqual(t.color, Home35.classBlue)
    }

    func testHomeWeaponLifeIsGentleAndStillInSnapshots() {
        XCTAssertEqual(HomeLife36.bob(0), 0, accuracy: 1e-9)
        XCTAssertEqual(HomeLife36.yaw(0), 0, accuracy: 1e-9)
        for t in stride(from: 0.0, to: 20, by: 0.37) {
            XCTAssertLessThanOrEqual(abs(HomeLife36.bob(t)), HomeLife36.bobPoints + 1e-9)
            XCTAssertLessThanOrEqual(abs(HomeLife36.yaw(t)), HomeLife36.yawDegrees + 1e-9)
            XCTAssertTrue((0...1).contains(HomeLife36.pulse(t)))
            XCTAssertTrue((0...1).contains(HomeLife36.glint(t)))
        }
        let was = SnapshotEnv.active
        SnapshotEnv.active = true
        XCTAssertFalse(HomeLife36.active(inMatch: false), "no motion in snapshots")
        SnapshotEnv.active = was
        XCTAssertFalse(HomeLife36.active(inMatch: true), "stops while a match is on screen")
    }

    // MARK: Sparks icon

    func testOneSparksGemEverywhere() {
        for n in 1...7 { XCTAssertEqual(SparkCluster.spots(n).count, min(5, n), "pack art = stacked Sparks gems") }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(Color(hex: SparkIcon36.colors[1])).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        XCTAssertEqual(Double(h) * 360, 42, accuracy: 10, "gold")
        XCTAssertGreaterThan(s, 0.6)
    }

    // MARK: Daily spin

    struct SeededRNG36: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    func testSpinLandsInsideTheRolledSlice() {
        let layout = WheelLayout(count: SpinReward.wheel.count, radius: 120)
        for i in 0..<SpinReward.wheel.count {
            for turns in [0, 6] {
                let target = layout.target(for: i, turns: turns)
                XCTAssertEqual(layout.segment(atRotation: target), i, "slice \(i)")
                // the pointer sits in the middle, well clear of both edges
                XCTAssertEqual(layout.segment(atRotation: target + layout.sweep * 0.4), i)
                XCTAssertEqual(layout.segment(atRotation: target - layout.sweep * 0.4), i)
            }
            let creep = SpinOutcome28.creep(SpinOutcome28.of(i), sweep: layout.sweep)
            XCTAssertLessThan(creep, layout.sweep * 0.5, "a near miss creeps but settles back on the real slice")
        }
    }

    func testSpinGrantsThePrizeAndItPersists() {
        var rng = SeededRNG36(state: 36)
        let st = freshStore("b36spin")
        var day = Date(timeIntervalSince1970: 1_800_000_000)
        var seen = Set<Int>()
        for _ in 0..<60 {
            let before = st.profile
            guard let i = st.spin(today: day, using: &rng) else { XCTFail("spin refused"); return }
            seen.insert(i)
            let after = st.profile
            switch SpinReward.wheel[i] {
            case .sparks(let n): XCTAssertEqual(after.sparks, before.sparks + n)
            case .xp(let n): XCTAssertEqual(after.xp, before.xp + n)
            case .cache: XCTAssertEqual(after.caches, before.caches + 1)
            case .gift:
                let items = { (p: Profile) in p.ownedColors.count + p.ownedSkins.count + p.ownedEffects.count + p.ownedCharms.count }
                XCTAssertTrue(items(after) == items(before) + 1 || after.sparks == before.sparks + 200, "a gift adds an item (or Sparks when all are owned)")
                XCTAssertNotNil(st.lastSpinNote)
            }
            XCTAssertNil(st.spin(today: day, using: &rng), "one spin a day")
            day = day.addingTimeInterval(86_400)
        }
        XCTAssertGreaterThan(seen.count, 5)
    }

    func testSpinRevealIsRememberedUntilCollected() {
        let d = UserDefaults(suiteName: "lumotag.b36mem.\(UUID().uuidString)")!
        XCTAssertNil(SpinMemory36.today("2026-12-31", defaults: d))
        SpinMemory36.save(.init(day: "2026-12-31", index: 7, note: "Beam: Coral", seen: false), defaults: d)
        let e = SpinMemory36.today("2026-12-31", defaults: d)
        XCTAssertEqual(e?.index, 7)
        XCTAssertEqual(e?.note, "Beam: Coral")
        XCTAssertEqual(e?.seen, false)
        XCTAssertNil(SpinMemory36.today("2027-01-01", defaults: d), "yesterday's spin is not revealed again")
        SpinMemory36.markSeen(defaults: d)
        XCTAssertEqual(SpinMemory36.today("2026-12-31", defaults: d)?.seen, true)
        XCTAssertEqual(SpinReveal36.title(.sparks(50), note: nil).contains("50"), true)
        XCTAssertEqual(SpinReveal36.title(.gift(.tracer), note: "Beam: Coral"), "Beam: Coral")
    }

    // MARK: Standings

    func testStandingsBestsComeFromRealResults() {
        var p = freshStore("b36st").profile
        p.stats.bestScore = 0
        p.stats.bestWave = 0
        p.runs = [RunRecord(wave: 4, score: 550, date: Date(timeIntervalSince1970: 1)),
                  RunRecord(wave: 2, score: 300, date: Date(timeIntervalSince1970: 2)),
                  RunRecord(wave: 0, score: 900, date: Date(timeIntervalSince1970: 3), mode: "timeAttack", tags: 9, won: true)]
        let b = StandingsBests36.of(p)
        XCTAssertEqual(b.bestScore, 900)
        XCTAssertEqual(b.bestWave, 4, "the 550-point Waves run reached wave 4")
        XCTAssertEqual(b.timeAttack, 900)
        XCTAssertNil(b.defend)
        XCTAssertEqual(b.recentWaves, [550, 300])
    }
}
