import XCTest
import SwiftUI
@testable import LumoTag

final class Build24Tests: XCTestCase {
    private func freshStore() -> ProfileStore {
        ProfileStore(defaults: UserDefaults(suiteName: "lumotag.b24.\(UUID().uuidString)")!)
    }

    // MARK: HUD layout (owner: fire buttons floated in the middle of the screen)

    static let screens: [(String, CGSize, UIEdgeInsetsLike)] = [
        ("SE", CGSize(width: 667, height: 375), .se),
        ("16e", CGSize(width: 844, height: 390), .sixteenE),
        ("17ProMax", CGSize(width: 956, height: 440), .proMax),
        ("iPadMini", CGSize(width: 1133, height: 744), UIEdgeInsetsLike(top: 0, left: 0, bottom: 20, right: 0)),
        ("iPad11", CGSize(width: 1210, height: 834), UIEdgeInsetsLike(top: 0, left: 0, bottom: 20, right: 0)),
        ("iPad13", CGSize(width: 1376, height: 1032), UIEdgeInsetsLike(top: 0, left: 0, bottom: 20, right: 0)),
    ]

    func testNoControlInTheMiddleOrOnAnotherOnAnyDevice() {
        var checked = 0
        for (name, size, ins) in Self.screens {
            for lefty in [false, true] {
                for leftFire in [true, false] {
                    for treasure in [false, true] {
                        for fs in [0.7, 1.0, 1.4] {
                            for hs in [0.75, 1.0, 1.25] {
                                for ox in [-1.0, 0, 1] {
                                    for oy in [-1.0, 0, 1] {
                                        let l = HUDLayout.make(screen: size, insets: ins, lefty: lefty, leftFire: leftFire, treasure: treasure,
                                                               fireScale: fs, offsetX: ox, offsetY: oy, hudScale: hs)
                                        let p = l.problems(screen: size)
                                        XCTAssertTrue(p.isEmpty, "\(name) lefty=\(lefty) leftFire=\(leftFire) fs=\(fs) hs=\(hs) off=(\(ox),\(oy)): \(p)")
                                        checked += 1
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(checked, 1000)
    }

    func testFireButtonsSitInTheThumbZones() {
        let size = CGSize(width: 956, height: 440)
        let l = HUDLayout.make(screen: size, insets: .proMax, lefty: false, leftFire: true, treasure: false, fireScale: 1, offsetX: 0, offsetY: 0)
        XCTAssertGreaterThan(l.fireRight.midX, size.width * 0.75, "main FIRE on the right")
        XCTAssertGreaterThan(l.fireRight.midY, size.height * 0.45, "main FIRE in the lower half")
        XCTAssertLessThan(l.fireLeft!.midX, size.width * 0.25, "left FIRE on the left")
        XCTAssertGreaterThan(l.fireLeft!.midY, size.height * 0.5)
        XCTAssertGreaterThanOrEqual(l.fireRight.width, 88)
        // reload right beside the ammo / weapon cluster
        XCTAssertLessThan(abs(l.reload.maxX - l.switchRow.minX), 14)
        // zoom chip directly above AIM
        XCTAssertLessThan(l.zoom.maxY, l.aim.minY)
        XCTAssertEqual(l.zoom.midX, l.aim.midX, accuracy: 0.5)
        // left-handed mirrors it
        let m = HUDLayout.make(screen: size, insets: .proMax, lefty: true, leftFire: true, treasure: false, fireScale: 1, offsetX: 0, offsetY: 0)
        XCTAssertLessThan(m.fireRight.midX, size.width * 0.25)
    }

    // MARK: Progression (very hard, years for the top)

    func testEarlyLevelsUnchangedAndCapIs100() {
        XCTAssertEqual(Progression.cost(for: 5), 200 + 4 * 120)
        XCTAssertEqual(Progression.level(for: 200).level, 2)
        XCTAssertEqual(Progression.level(for: Int.max / 4).level, Progression.maxLevel)
        XCTAssertGreaterThan(Double(Progression.cost(for: 70)), Double(Progression.cost(for: 59)) * 1.5)
    }

    func testTimeToEachTierAtThirtyMinutesADay() {
        var lines: [String] = []
        var last = -1
        for t in NameTier.allCases {
            let d = ProgressSim.days(to: t)
            lines.append("\(t): \(d) days (\(String(format: "%.1f", Double(d) / 365)) y)")
            XCTAssertGreaterThanOrEqual(d, last, "tiers get later")
            last = d
        }
        print("TIER-SIM " + lines.joined(separator: " | "))
        XCTAssertLessThanOrEqual(ProgressSim.days(to: .reed), 3, "first colour within a couple of days")
        XCTAssertLessThanOrEqual(ProgressSim.days(to: .river), 14)
        XCTAssertGreaterThanOrEqual(ProgressSim.days(to: .ziggurat), 90, "gold takes months")
        XCTAssertGreaterThanOrEqual(ProgressSim.days(to: .lapis), 300)
        XCTAssertGreaterThanOrEqual(ProgressSim.days(to: .gilgamesh), 365, "top tiers take years")
        XCTAssertGreaterThanOrEqual(ProgressSim.days(to: .eternal), 2 * 365)
        // the first match pays a level straight away
        XCTAssertLessThanOrEqual(Progression.cost(for: 1), 200)
    }

    func testTopTiersNeedAchievementsNotJustLevel() {
        var c = Career()
        XCTAssertFalse(NameTier.meets(.gilgamesh, level: 100, career: c), "level alone is not enough")
        c.kills = 10_000; c.longShots75 = 1000; c.bestWinStreak = 50
        XCTAssertTrue(NameTier.meets(.gilgamesh, level: 65, career: c))
        XCTAssertFalse(NameTier.meets(.eternal, level: 100, career: c))
        XCTAssertEqual(NameTier.best(level: 1, career: Career(), tester: false), .clay)
        XCTAssertEqual(NameTier.best(level: 12, career: Career(), tester: false), .river)
        XCTAssertEqual(NameTier.unlocked(level: 1, career: Career(), tester: true).count, NameTier.allCases.count)
    }

    func testPickedTierOnlyIfUnlocked() {
        var c = Career()
        c.nameTier = NameTier.lapis.rawValue
        XCTAssertEqual(NameTier.shown(level: 12, career: c, tester: false), .river)
        c.nameTier = NameTier.reed.rawValue
        XCTAssertEqual(NameTier.shown(level: 12, career: c, tester: false), .reed)
    }

    func testMasteryAndWealthLeague() {
        XCTAssertEqual(Mastery.of(kills: 0), .unranked)
        XCTAssertEqual(Mastery.of(kills: 50), .bronze)
        XCTAssertEqual(Mastery.of(kills: 1000), .gold)
        XCTAssertEqual(Mastery.of(kills: 3000), .lapis)
        XCTAssertEqual(WealthLeague.of(earned: 0), .bronze)
        XCTAssertEqual(WealthLeague.of(earned: 999_999), .diamond)
        XCTAssertEqual(WealthLeague.of(earned: 1_000_000), .millionaire)
        XCTAssertEqual(Collector.percent(owned: 5, total: 10), 50)
        XCTAssertEqual(Collector.percent(owned: 1, total: 0), 0)
    }

    func testBoughtSparksNeverCountAsEarned() {
        let s = freshStore()
        s.profile.sparks += 100
        XCTAssertEqual(s.profile.career.sparksEarned, 100)
        ProfileStore.grantingPurchase = true
        s.profile.sparks += 500
        ProfileStore.grantingPurchase = false
        XCTAssertEqual(s.profile.career.sparksEarned, 100)
        s.profile.sparks -= 50
        XCTAssertEqual(s.profile.career.sparksEarned, 100)
    }

    func testCareerDecodesFromOldSavesAndClamps() throws {
        let p = try JSONDecoder().decode(Profile.self, from: Data("{\"xp\": 10}".utf8))
        XCTAssertEqual(p.career, Career())
        let c = try JSONDecoder().decode(Career.self, from: Data("{\"kills\": -5, \"longestShot\": 99999}".utf8))
        XCTAssertEqual(c.kills, 0)
        XCTAssertEqual(c.longestShot, 1000)
    }

    func testCareerFinishKeepsTenAndStreaks() {
        var c = Career()
        for i in 0..<14 { c.finish(mode: "botsTDM", won: i != 5, score: i, seconds: 60) }
        XCTAssertEqual(c.recent.count, Career.recentCap)
        XCTAssertEqual(c.winStreak, 8)
        XCTAssertEqual(c.bestWinStreak, 8)
        XCTAssertEqual(c.playSeconds, 14 * 60)
    }

    func testSeasonTrackIsLongAndPaysFreeRewardsOnly() {
        let s = freshStore()
        s.rollSeason(Date())
        XCTAssertEqual(s.seasonTier, 0)
        s.profile.xp += SeasonTrack.xpPerTier * 3
        XCTAssertEqual(s.seasonTier, 3)
        let paid = s.claimSeason()
        XCTAssertEqual(paid, (1...3).map { SeasonTrack.reward($0).sparks }.reduce(0, +))
        XCTAssertEqual(s.claimSeason(), 0, "claimed once")
        XCTAssertGreaterThanOrEqual(SeasonTrack.tiers * SeasonTrack.xpPerTier / ProgressSim.xpPerDay, 100, "a season takes 100+ days of play")
    }

    // MARK: Tester mode (TestFlight / sandbox only)

    func testTesterModeIsOffInTheAppStoreVersion() {
        XCTAssertFalse(TesterMode.allowed(env: .production, debug: false))
        XCTAssertFalse(TesterMode.allowed(env: .production, debug: true), "an App Store receipt wins over a debug flag")
        XCTAssertFalse(TesterMode.allowed(env: .unknown, debug: false))
        XCTAssertTrue(TesterMode.allowed(env: .sandbox, debug: false), "TestFlight")
        XCTAssertTrue(TesterMode.allowed(env: .xcode, debug: false))
        XCTAssertFalse(TesterMode.active, "never active under unit tests")
    }

    // MARK: Delete account & data

    func testAccountWipeRemovesGameKeysOnly() {
        let d = UserDefaults(suiteName: "lumotag.wipe.\(UUID().uuidString)")!
        d.set(1, forKey: "lumotag.profile.v1")
        d.set(1, forKey: "lumo.blocked.v23")
        d.set(1, forKey: "babylon.ageGate.v1")
        d.set(1, forKey: "someone.else")
        AccountWipe.wipe(defaults: d, deep: false)
        XCTAssertNil(d.object(forKey: "lumotag.profile.v1"))
        XCTAssertNil(d.object(forKey: "lumo.blocked.v23"))
        XCTAssertNil(d.object(forKey: "babylon.ageGate.v1"))
        XCTAssertNotNil(d.object(forKey: "someone.else"))
    }

    // MARK: Modes

    func testModeGroupsAndRobotOnlyLabels() {
        XCTAssertEqual(ArenaMode.allCases.filter { $0.group == .training }.count, 2)
        XCTAssertEqual(ArenaMode.allCases.filter { $0.group == .bots }.count, 7)
        for m in ArenaMode.allCases {
            XCTAssertFalse(m.title.isEmpty); XCTAssertFalse(m.subtitle.isEmpty); XCTAssertGreaterThanOrEqual(m.rules.count, 3)
        }
        L.lang = .en
        XCTAssertTrue(BotNames.name(3, ally: false).hasPrefix("BOT "))
        L.lang = .ar
        XCTAssertTrue(BotNames.name(3, ally: true).hasPrefix("روبوت "))
        L.lang = .en
    }

    func testTrainingGivesNoXPAndBotsReducedXP() {
        let t = ArenaRules.reward(mode: .trainingRange, difficulty: .legend, won: true, kills: 99, score: 99_999)
        XCTAssertEqual(t.xp, 0)
        let easy = ArenaRules.reward(mode: .botsTDM, difficulty: .easy, won: true, kills: 20, score: 0)
        let hard = ArenaRules.reward(mode: .botsTDM, difficulty: .hard, won: true, kills: 20, score: 0)
        XCTAssertLessThan(easy.xp, hard.xp)
        XCTAssertLessThan(hard.xp, 120, "bot matches give less XP than a party win")
        XCTAssertFalse(BotDifficulty.elite.unlocked(botWins: 0, tester: false))
        XCTAssertTrue(BotDifficulty.elite.unlocked(botWins: 3, tester: false))
        XCTAssertFalse(BotDifficulty.legend.unlocked(botWins: 9, tester: false))
    }

    func testRangeAndZoneAndLadderRules() {
        XCTAssertEqual(ArenaRules.rangeDistance(hit: 0), 5)
        XCTAssertEqual(ArenaRules.rangeDistance(hit: 100), 100)
        XCTAssertEqual(ArenaRules.zoneStep(you: true, robots: 0, dt: 1).mine, ArenaRules.zoneRate)
        XCTAssertEqual(ArenaRules.zoneStep(you: true, robots: 2, dt: 1).mine, 0, "contested")
        XCTAssertGreaterThan(ArenaRules.zoneStep(you: false, robots: 1, dt: 1).theirs, 0)
        XCTAssertGreaterThanOrEqual(ArenaRules.ladderWeapons().count, 6)
        XCTAssertGreaterThan(ArenaRules.trainingScore(hits: 10, shots: 10, avgReaction: 0.5), ArenaRules.trainingScore(hits: 10, shots: 20, avgReaction: 1.5))
        XCTAssertLessThanOrEqual(ArenaRules.survivalCount(wave: 50, cap: 4), 4)
    }

    func testRecordArenaUpdatesCareerAndBest() {
        let s = freshStore()
        let xp0 = s.profile.xp
        let r = ArenaRecord(mode: .trainingRange, key: "trainingRange", won: true, score: 1234, kills: 0, weakSpots: 0, longest: 82,
                            long75: 2, seconds: 90, weaponKills: [:], difficulty: .normal, fired: 20, landed: 15)
        s.recordArena(r)
        XCTAssertEqual(s.profile.xp, xp0, "training: no XP")
        XCTAssertEqual(s.profile.career.arenaBest["trainingRange"], 1234)
        XCTAssertEqual(s.profile.career.longShots75, 2)
        let b = ArenaRecord(mode: .botsTDM, key: "botsTDM", won: true, score: 2000, kills: 12, weakSpots: 3, longest: 6,
                            long75: 0, seconds: 200, weaponKills: ["ar": 12], difficulty: .hard, fired: 50, landed: 30)
        s.recordArena(b)
        XCTAssertGreaterThan(s.profile.xp, xp0)
        XCTAssertEqual(s.profile.career.kills, 12)
        XCTAssertEqual(s.profile.career.botWins, 1)
        XCTAssertEqual(s.profile.career.weaponKills["ar"], 12)
        XCTAssertEqual(s.profile.career.recent.last?.mode, "botsTDM")
    }

    func testPlayerCardTierIsOptionalAndClamped() throws {
        let old = #"{"id":"a","name":"A","colorID":"cyan","blasterID":"ar","tune":0,"cores":[],"team":0,"isHost":false}"#
        let c = try JSONDecoder().decode(PlayerCard.self, from: Data(old.utf8))
        XCTAssertNil(c.tier)
        XCTAssertEqual(c.nameTier, .clay)
        XCTAssertEqual(NameTier.clamp(99), .eternal)
        XCTAssertEqual(NameTier.clamp(-3), .clay)
        let s = freshStore()
        XCTAssertEqual(s.card().tier, NameTier.clay.rawValue)
    }

    func testRespawnBringsTheEngineBack() {
        var e = SoloEngine(seed: 1)
        XCTAssertTrue(e.takeHit(1000))
        e.respawn()
        XCTAssertEqual(e.shield, e.maxShield)
        XCTAssertFalse(e.takeHit(1))
    }
}
