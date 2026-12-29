import XCTest
import simd
@testable import LumoTag

/// Build 27: the 14-weapon Babylon arsenal (archetype rules, balance band, every weapon different, slab meshes),
/// the first-launch language picker, all 16 languages selectable and translated, closer/bigger enemies.
final class Build27Tests: XCTestCase {

    // MARK: arsenal

    func testFourteenWeaponsEachItsOwnArchetype() {
        XCTAssertEqual(Blaster.all.count, 26)   // build 28: 14 + 12 new
        XCTAssertEqual(Set(Blaster.all.map(\.id)).count, 26)
        XCTAssertEqual(Set(Blaster.all.map(\.arch)), Set(Archetype27.allCases))
        XCTAssertEqual(Set(Blaster.all.map(\.en)).count, 26)
        XCTAssertEqual(Set(Blaster.all.map(\.ar)).count, 26)
        XCTAssertEqual(Set(Blaster.all.map(\.sound)).count, 26, "every weapon has its own voice")
        // ids from older builds still resolve, so saves, upgrades and loadouts carry over
        for id in ["ar", "p9", "smg", "shotgun", "magnum", "ak", "sniper", "launcher", "tempest", "lmg"] { XCTAssertTrue(Blaster.exists(id), id) }
        for a in Archetype27.allCases {
            XCTAssertFalse(a.label.isEmpty, a.rawValue)
            XCTAssertFalse(a.line.isEmpty, a.rawValue)
        }
    }

    func testEveryWeaponLooksDifferent() {
        var keys = Set<String>(), accents = Set<UInt32>(), signatures = Set<String>()
        for b in Blaster.all {
            guard let d = GearCatalog.design(b.gearKey) else { XCTFail("no design for \(b.id)"); continue }
            keys.insert(b.gearKey)
            accents.insert(d.accent)
            signatures.insert("\(d.parts.count)-\(d.parts.filter { $0.t == "slab" }.count)")
            // chunky stylised hard surface: built from beveled side-profile slabs, not thin tubes
            XCTAssertGreaterThanOrEqual(d.parts.filter { $0.t == "slab" }.count, 2, b.id)
            XCTAssertTrue(d.parts.contains { $0.m == "glow" || $0.m == "core" }, b.id)
        }
        XCTAssertEqual(keys.count, 26, "each weapon has its own model")
        XCTAssertEqual(accents.count, 26, "each weapon has its own colour")
        XCTAssertEqual(signatures.count, 26, "each weapon has its own build")
    }

    func testSlabPartsHaveAProfile() {
        for b in Blaster.all {
            guard let d = GearCatalog.design(b.gearKey) else { continue }
            for p in d.parts where p.t == "slab" {
                XCTAssertNotNil(p.q, b.id)
                XCTAssertGreaterThanOrEqual(p.q?.count ?? 0, 6, "a slab needs at least 3 profile points: \(b.id)")
                XCTAssertEqual((p.q?.count ?? 0) % 2, 0, b.id)
                XCTAssertGreaterThan(p.s.first ?? 0, 0, "slab width: \(b.id)")
            }
        }
    }

    func testBalanceBand() {
        let all = Blaster.all.map { ($0.id, Arsenal27.dps($0)) }
        for (id, v) in all {
            XCTAssertGreaterThan(v, 15, "too weak: \(id)")
            XCTAssertLessThan(v, 125, "too strong: \(id)")
        }
        let sorted = all.map(\.1).sorted()
        let median = sorted[sorted.count / 2]
        for b in Blaster.all where b.unlockLevel <= 1 {
            XCTAssertLessThan(Arsenal27.dps(b), median * 1.8, "starter too strong: \(b.id)")
        }
    }

    func testChargeAndPierce() {
        XCTAssertEqual(Arsenal27.chargePower(0), 0.35, accuracy: 1e-9)
        XCTAssertEqual(Arsenal27.chargePower(1), 1.0, accuracy: 1e-9)
        XCTAssertEqual(Arsenal27.chargePower(5), 1.0, accuracy: 1e-9)
        XCTAssertTrue(Archetype27.railgun.charges)
        XCTAssertTrue(Archetype27.bow.charges)
        XCTAssertFalse(Archetype27.blaster.charges)
        XCTAssertGreaterThan(Arsenal27.pierce(.railgun), Arsenal27.pierce(.bow))
        XCTAssertEqual(Arsenal27.pierce(.blaster), 0)
    }

    func testRicochetNeverRepeatsAndStaysInRange() {
        let c: [(id: Int, pos: SIMD3<Float>)] = [(0, [0, 0, -5]), (1, [1, 0, -5]), (2, [2, 0, -5]), (3, [20, 0, -5])]
        let r = Arsenal27.ricochet(from: [0, 0, -5], first: 0, candidates: c)
        XCTAssertEqual(r, [1, 2])
        XCTAssertFalse(r.contains(0))
        XCTAssertFalse(r.contains(3), "out of range")
    }

    func testSmartLauncherBladeAndMaulTargets() {
        let c: [(id: Int, pos: SIMD3<Float>)] = [(0, [0, 0, -5]), (1, [0.5, 0, -5]), (2, [0, 0, 5]), (3, [0, 0, -3])]
        let s = Arsenal27.smartTargets(origin: .zero, fwd: [0, 0, -1], candidates: c)
        XCTAssertEqual(s.count, Arsenal27.smartRockets)
        XCTAssertFalse(s.contains(2), "behind you")
        XCTAssertTrue(Arsenal27.smartTargets(origin: .zero, fwd: [0, 0, -1], candidates: [(2, [0, 0, 5])]).isEmpty)
        let bl = Arsenal27.bladeHits(origin: .zero, fwd: [0, 0, -1], candidates: c)
        XCTAssertTrue(bl.contains(3)); XCTAssertFalse(bl.contains(2))
        let m = Arsenal27.maulHits(origin: .zero, dir: [0, 0, -1], candidates: c)
        XCTAssertTrue(m.contains(0)); XCTAssertTrue(m.contains(3)); XCTAssertFalse(m.contains(2))
    }

    // MARK: enemies

    func testEnemiesCloserAndBigger() {
        XCTAssertEqual(Enemy27.scale, 1.3, accuracy: 0.001)
        for u: Float in [0, 0.5, 1] {
            let r = Spawn25.radius(unit: u, roomFree: nil)
            XCTAssertGreaterThanOrEqual(r, 5); XCTAssertLessThanOrEqual(r, 8)
            let b = Spawn25.band(unit: u)
            XCTAssertGreaterThanOrEqual(b, 4); XCTAssertLessThanOrEqual(b, 7)
        }
        XCTAssertGreaterThanOrEqual(Spawn25.hold(boss: false), 4)
        XCTAssertGreaterThanOrEqual(Spawn25.radius(unit: 0.5, roomFree: 2), 5, "never closer than 5 m on spawn")
    }

    // MARK: languages

    func testLanguagePickerComesFirstAndOnlyOnce() {
        var s = Settings()
        s.langChosen = false
        // under UI tests the picker is skipped; in the app it shows until a language is chosen
        if !AppEnv.uiTest { XCTAssertTrue(FirstLanguagePicker.needed(s)) }
        s.langChosen = true
        XCTAssertFalse(FirstLanguagePicker.needed(s))
        for l in Lang.allCases { XCTAssertFalse(FirstLanguagePicker.title(l).isEmpty, l.rawValue) }
        XCTAssertEqual(Set(Lang.allCases.map { FirstLanguagePicker.title($0) }).count, 16)
    }

    func testEveryLanguageSelectableAndPlayable() {
        XCTAssertEqual(Lang.selectable.count, 16)
        for l in Lang.allCases { XCTAssertTrue(l.available, l.rawValue); XCTAssertEqual(l.playable, l) }
    }

    func testTranslationsShipForAllFourteenAddedLanguages() {
        let saved = L.lang
        defer { L.lang = saved }
        let added = Lang.allCases.filter { $0 != .en && $0 != .ar }
        XCTAssertEqual(added.count, 14)
        let keyWords = ["Settings", "Store", "Armory", "Home", "Play", "Start", "Back", "Resume", "Restart", "Leave", "Language",
                        "Sound", "Controls", "Graphics", "Account", "Help", "Privacy", "Buy", "Equip", "Locked", "Wave", "Score", "Victory"]
        for l in added {
            XCTAssertNotNil(L.extra[l.rawValue], "no table for \(l.rawValue)")
            XCTAssertGreaterThan(L.extra[l.rawValue]?.count ?? 0, 250, "too few strings for \(l.rawValue)")
            for word in keyWords {
                // the game shows some of these in capitals ("PLAY", "VICTORY") or before a value ("Buy ✦…")
                let w = [word, word.uppercased(), word + " "].first { L.extra[l.rawValue]?[$0] != nil } ?? word
                XCTAssertTrue(L.translated(w, in: l), "\(w) untranslated in \(l.rawValue)")
                L.lang = l
                // the table entry is what shows (some words are the same in that language: "Start" in German, "Score" in French)
                XCTAssertEqual(L.tr(w), L.extra[l.rawValue]?[w], "\(w) in \(l.rawValue)")
            }
        }
        // placeholders survive translation
        L.lang = .de
        XCTAssertTrue(L.trf("Wave {0}/{1}", "3", "5").contains("3"))
        XCTAssertTrue(L.trf("Wave {0}/{1}", "3", "5").contains("5"))
        // English stays English, untranslated text falls back to English
        L.lang = .ja
        XCTAssertEqual(L.tr("zz-not-a-key"), "zz-not-a-key")
    }

    func testKoreanJunkFiltered() {
        // the offline MT turned short words into nonsense (e.g. Settings -> "podcast"); the glossary wins
        XCTAssertEqual(L.extra["ko"]?["Settings"], "설정")
        XCTAssertEqual(L.extra["de"]?["Settings"], "Einstellungen")
        XCTAssertEqual(L.extra["ja"]?["Store"], "ストア")
    }
}
