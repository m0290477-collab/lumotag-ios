import XCTest
@testable import LumoTag

/// Build 40: one live save (no silent downgrade), number formats that never wrap, play time, mastery, achievements,
/// no made-up players, catalogue growth, stable room code, account deletion.
@MainActor
final class V40Tests: XCTestCase {
    private func freshStore() -> (ProfileStore, UserDefaults) {
        let d = UserDefaults(suiteName: "babylon.t40.\(UUID().uuidString)")!
        return (ProfileStore(defaults: d), d)
    }

    func testCompactNumbers() {
        XCTAssertEqual(950.compact, "950")
        XCTAssertEqual(8_100.compact, "8,100")
        XCTAssertEqual(27_000.compact, "27K")
        XCTAssertEqual(27_500.compact, "27.5K")
        XCTAssertEqual(180_000.compact, "180K")
        XCTAssertEqual(1_250_000.compact, "1.2M")
        XCTAssertEqual(300_000_000.compact, "300M")
        XCTAssertEqual((-45_000).compact, "-45K")
        for n in [0, 9, 999, 9_999, 10_000, 99_999, 100_000, 999_999, 1_000_000, 45_000_000] {
            XCTAssertLessThanOrEqual(n.compact.count, 6, "\(n) -> \(n.compact)")
        }
    }

    func testPlayTimeText() {
        XCTAssertEqual(Profile.timeText(0), "0m")
        XCTAssertEqual(Profile.timeText(30), "<1m")
        XCTAssertEqual(Profile.timeText(12 * 60), "12m")
        XCTAssertEqual(Profile.timeText(3_600 + 20 * 60), "1h 20m")
        XCTAssertEqual(Profile.timeText(26 * 3_600), "26h")
        XCTAssertEqual(Profile.timeText(.nan), "0m")
    }

    func testOldSaveDecodesAndCountsHistoryTime() throws {
        var p = Profile()
        p.matches = 3
        p.history = [MatchRecord(mode: "waves", score: 100, kills: 5, accuracy: 50, wave: 3, victory: false, date: 1, seconds: 300, won: false),
                     MatchRecord(mode: "waves", score: 100, kills: 5, accuracy: 50, wave: 3, victory: false, date: 2, seconds: 120, won: false)]
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as? [String: Any])
        obj.removeValue(forKey: "x40")
        var x = try XCTUnwrap(obj["x"] as? [String: Any])
        x["seconds"] = 0
        obj["x"] = x
        let back = try JSONDecoder().decode(Profile.self, from: JSONSerialization.data(withJSONObject: obj))
        XCTAssertEqual(back.x.seconds, 420, accuracy: 0.001, "hours played no longer stays at 0")
        XCTAssertTrue(back.x40.timeFixed)
        XCTAssertTrue(back.x40.pins.isEmpty)
        // the repair runs once
        let again = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(back))
        XCTAssertEqual(again.x.seconds, 420, accuracy: 0.001)
    }

    func testRicherSaveIsNeverSilentlyReplaced() throws {
        let (s, d) = freshStore()
        s.update { p in p.matches = 12; p.sparks = 70_728; p.xp = 9_000; p.cos = ["avatar.4", "frame.3"]; p.name = "Molier" }
        XCTAssertFalse(s.profile.looksFresh)
        // something writes an empty save over it (the build-39 "LV 1 / 0 Sparks" home)
        let empty = try JSONEncoder().encode(Profile())
        d.set(empty, forKey: ProfileStore.key)
        let again = ProfileStore(defaults: d)
        XCTAssertEqual(again.profile.sparks, 70_728)
        XCTAssertEqual(again.profile.matches, 12)
        XCTAssertEqual(again.profile.name, "Molier")
        XCTAssertGreaterThan(again.profile.progressWeight, Profile().progressWeight)
    }

    func testDeleteAccountWipesEverything() {
        let (s, d) = freshStore()
        s.update { p in p.matches = 5; p.sparks = 9_000; p.cos = ["avatar.4"]; p.settings.lang = .ar; p.x40.pins = ["first"] }
        s.deleteAccount()
        XCTAssertEqual(s.profile.sparks, 0)
        XCTAssertEqual(s.profile.matches, 0)
        XCTAssertTrue(s.profile.cos.isEmpty)
        XCTAssertTrue(s.profile.x40.pins.isEmpty)
        XCTAssertEqual(s.profile.settings.lang, .ar, "the language stays")
        let again = ProfileStore(defaults: d)
        XCTAssertEqual(again.profile.sparks, 0, "the backup does not bring the deleted account back")
        XCTAssertEqual(again.profile.matches, 0)
        L.current = .en
    }

    func testMasteryAndModeStatsAfterMatch() {
        let (s, _) = freshStore()
        let r = MatchResult(mode: .waves, score: 2_400, shots: 50, hits: 40, kills: 35, wave: 6, seconds: 200, victory: true, sparks: 100, xp: 100, ranked: true)
        let sparks = s.profile.sparks, xp = s.profile.xp   // b46: mastery pays XP, not Sparks
        s.after40(r, weapon: "storm@2", wallSeconds: 260)
        XCTAssertEqual(s.profile.x40.weaponKills["storm"], 35, "tier variants count for the base weapon")
        XCTAssertEqual(s.profile.mastery("storm@3"), 2)
        XCTAssertEqual(s.profile.sparks, sparks)
        XCTAssertEqual(s.profile.xp, xp + Mastery40.reward(1) + Mastery40.reward(2))
        XCTAssertEqual(s.profile.shards, 0)
        XCTAssertEqual(s.profile.x40.modeScores["waves"], [2_400])
        XCTAssertEqual(s.profile.x40.modePlays["waves"], 1)
        XCTAssertEqual(s.profile.x.seconds, 60, accuracy: 0.001, "the time around the match clock counts too")
        // the same level is paid once
        let before = s.profile.sparks
        s.after40(MatchResult(mode: .waves, score: 10, shots: 1, hits: 0, kills: 0, wave: 1, seconds: 10, victory: false, sparks: 0, xp: 0, ranked: true),
                  weapon: "storm", wallSeconds: .infinity)
        XCTAssertLessThanOrEqual(s.profile.sparks - before, 5, "mastery level not paid twice")
        XCTAssertTrue(s.profile.x.seconds.isFinite)
        for _ in 0..<20 { s.after40(r, weapon: "vex", wallSeconds: 200) }
        XCTAssertEqual(s.profile.x40.modeScores["waves"]?.count, 12, "last 12 scores only")
        XCTAssertEqual(s.profile.favouriteWeapon, "vex")
        XCTAssertEqual(Mastery40.level(0), 0)
        XCTAssertEqual(Mastery40.level(1_000_000), Mastery40.kills.count)
        XCTAssertNil(Mastery40.next(1_000))
    }

    func testAchievementsAndPins() {
        XCTAssertGreaterThanOrEqual(Achievements40.all.count, 30)
        XCTAssertEqual(Set(Achievements40.all.map(\.id)).count, Achievements40.all.count)
        var p = Profile()
        XCTAssertTrue(Achievements40.unlocked(p).isEmpty, "a new player has no badges")
        p.matches = 1
        XCTAssertTrue(Achievements40.item("first")?.done(p) ?? false)
        let (s, _) = freshStore()
        for id in ["first", "m10", "k50", "w5"] { s.togglePin(id) }
        XCTAssertEqual(s.profile.x40.pins, ["m10", "k50", "w5"], "three pins at most, the oldest goes")
        s.togglePin("k50")
        XCTAssertEqual(s.profile.x40.pins, ["m10", "w5"])
    }

    func testNoMadeUpPlayers() {
        var p = Profile()
        p.name = "Molier"
        p.x.seasonXP = 3_000
        let rows = Season39.ranking(p)
        XCTAssertEqual(rows.filter { $0.me }.count, 1)
        for bad in ["Nabu", "Shamash", "Nova", "Zephyr", "Kraken", "Marduk", "NovaStrike"] {
            XCTAssertFalse(rows.contains { $0.name.contains(bad) }, bad)
        }
        let xs = rows.map { $0.xp }
        XCTAssertEqual(xs, xs.sorted(by: >))
    }

    func testCatalogueGrowth() {
        XCTAssertEqual(Set(Cosmetics.all.map(\.id)).count, Cosmetics.all.count, "ids unique")
        XCTAssertGreaterThanOrEqual(Cosmetics.list(.avatar).count, 40)
        XCTAssertGreaterThanOrEqual(Cosmetics.list(.frame).count, 24)
        XCTAssertGreaterThanOrEqual(Cosmetics.list(.banner).count, 30)
        XCTAssertGreaterThanOrEqual(Cosmetics.list(.card).count, 30)
        XCTAssertGreaterThanOrEqual(Cosmetics.list(.title).count, 50)
        for c in [Cosmetic.Cat.banner, .namecolor, .trail, .crosshair, .hud, .victory, .music] {
            XCTAssertNotNil(Cosmetics.item("\(c.rawValue).default"), "\(c)")
            XCTAssertGreaterThan(Cosmetics.list(c).filter(\.sellable).count, 0, "\(c) can be bought with Sparks")
        }
        for b in Bundle37.all { for i in b.items { XCTAssertNotNil(Cosmetics.item(i), i) } }
        XCTAssertTrue(Cosmetics.list(.title).allSatisfy { !$0.sellable }, "titles are earned, never sold")
        var q = Profile()
        q.kills = 12
        XCTAssertTrue(Cosmetics.earnedTitles(q).contains("title.44"))
        for t in Cosmetics.earnedTitles(q) { XCTAssertNotNil(Cosmetics.item(t), t) }
        XCTAssertEqual(Music40.track("music.2"), "music_calm2")
        XCTAssertEqual(Music40.track(nil), "music_menu")
        XCTAssertTrue(WeeklyMode40.pool.contains(WeeklyMode40.current()))
        XCTAssertEqual(Seed40.of("banner.12"), 12)
    }

    func testRoomCodeStable() {
        let (s, _) = freshStore()
        s.update { if $0.x40.roomCode.count != 4 { $0.x40.roomCode = "4701" } }
        s.update { if $0.x40.roomCode.count != 4 { $0.x40.roomCode = "1234" } }
        XCTAssertEqual(s.profile.x40.roomCode, "4701")
        XCTAssertFalse(s.profile.showsPhoto)
    }
}
