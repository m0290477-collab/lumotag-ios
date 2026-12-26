import XCTest
import CoreGraphics
import simd
@testable import LumoTag

final class Build18Tests: XCTestCase {
    private func cards(_ n: Int, teams: Bool = false) -> [PlayerCard] {
        (0..<n).map { i in
            PlayerCard(id: "p\(i)", name: "P\(i)", colorID: "cyan", blasterID: "ar", tune: 0, cores: [],
                       team: teams ? i % 2 : 0, arSession: nil, isHost: i == 0)
        }
    }

    // MARK: squad rules (500 HP, elimination)

    func testSquadRulesAre500HPAndElimination() {
        let r = MatchRules.squad(.teams)
        XCTAssertEqual(r.startShield, 500)
        XCTAssertFalse(r.respawn)
        XCTAssertEqual(r.damageScale, 5)
        XCTAssertEqual(MatchRules().damageScale, 1, "old rules unchanged")
    }

    func testSquadDamageScalesAndRocketCap() {
        var e = MatchEngine(rules: MatchRules.squad(.ffa), cards: cards(2), now: 0)
        XCTAssertEqual(e.applyHit(from: "p0", to: "p1", damage: 13, at: 1), .hit(remaining: 500 - 65))
        // a launcher rocket (60 points) is capped at 190 HP: three rockets knock a full player out
        var r = MatchEngine(rules: MatchRules.squad(.ffa), cards: cards(3), now: 0)
        XCTAssertEqual(r.applyHit(from: "p0", to: "p1", damage: 60, at: 1), .hit(remaining: 310))
        XCTAssertEqual(r.applyHit(from: "p0", to: "p1", damage: 60, at: 2), .hit(remaining: 120))
        XCTAssertEqual(r.applyHit(from: "p0", to: "p1", damage: 60, at: 3), .tagged)
    }

    func testTeamEliminationEndsWhenATeamIsOut() {
        var e = MatchEngine(rules: MatchRules.squad(.teams), cards: cards(4, teams: true), now: 0)
        var t = 1.0
        for target in ["p1", "p3"] {
            var out = HitOutcome.ignored("")
            while out != .tagged { out = e.applyHit(from: "p0", to: target, damage: 80, at: t); t += 0.2 }
            XCTAssertTrue(e.player(target)?.isOut == true, "knocked out, no respawn")
            XCTAssertNil(e.player(target)?.recoverAt)
        }
        XCTAssertTrue(e.over)
        XCTAssertEqual(e.winningTeam, 0)
        XCTAssertEqual(Set(e.winners), ["p0", "p2"])
        // knocked-out players never take more damage
        XCTAssertEqual(e.applyHit(from: "p2", to: "p1", damage: 10, at: t + 1), .ignored("over"))
    }

    func testTeamsRespawnSwitchKeepsTheOldRule() {
        var r = MatchRules.squad(.teams)
        r.respawn = true
        var e = MatchEngine(rules: r, cards: cards(4, teams: true), now: 0)
        var t = 1.0
        var out = HitOutcome.ignored("")
        while out != .tagged { out = e.applyHit(from: "p0", to: "p1", damage: 80, at: t); t += 0.2 }
        XCTAssertNotNil(e.player("p1")?.recoverAt)
        XCTAssertFalse(e.player("p1")?.isOut ?? true)
    }

    func testOneGrenadeCanTagTwoRivalsAtOnce() {
        var e = MatchEngine(rules: MatchRules.squad(.ffa), cards: cards(3), now: 0)
        XCTAssertEqual(e.applyHit(from: "p0", to: "p1", damage: GearRules.grenadeDamage, at: 1), .hit(remaining: 350))
        XCTAssertEqual(e.applyHit(from: "p0", to: "p2", damage: GearRules.grenadeDamage, at: 1), .hit(remaining: 350))
        XCTAssertEqual(e.applyHit(from: "p0", to: "p2", damage: 5, at: 1.01), .ignored("too-fast"))
    }

    func testEliminationTimeOutGoesToMostStanding() {
        var r = MatchRules.squad(.teams)
        r.timeLimit = 30
        var e = MatchEngine(rules: r, cards: cards(4, teams: true), now: 0)
        _ = e.applyHit(from: "p1", to: "p0", damage: 80, at: 1)
        e.advance(to: 31)
        XCTAssertTrue(e.over)
        XCTAssertEqual(e.winningTeam, 1, "same players standing, more HP left")
    }

    func testRulesDecodeOlderJSONWithoutRespawn() throws {
        let json = #"{"mode":"teams","fairPlay":true,"timeLimit":180,"teamTarget":5,"startShield":100,"recoverSeconds":5}"#
        let r = try JSONDecoder().decode(MatchRules.self, from: Data(json.utf8))
        XCTAssertEqual(r.mode, .teams)
        XCTAssertTrue(r.fairPlay)
        XCTAssertTrue(r.respawn)
        let back = try JSONDecoder().decode(MatchRules.self, from: JSONEncoder().encode(MatchRules.squad(.ffa)))
        XCTAssertEqual(back, MatchRules.squad(.ffa))
    }

    func testGearWireRoundTrip() {
        let w = Wire.gear(player: "p1", kind: .smoke, x: 1, y: -1.2, z: 2.5)
        XCTAssertEqual(Wire.decode(w.encoded()), w)
    }

    // MARK: hitting real people

    func testBodyCapsuleSitsBehindThePhoneAndIsHit() {
        // rival 3 m in front of us, their camera looking back at us (-Z towards us = +Z fwd)
        let b = BodyCapsule.from(phone: SIMD3<Float>(0, 0, -3), cameraFwd: SIMD3<Float>(0, 0, 1))
        XCTAssertLessThan(b.centre.z, -3, "body is behind their phone")
        let d = b.hit(origin: .zero, dir: SIMD3<Float>(0, -0.15, -1))
        XCTAssertNotNil(d)
        XCTAssertNil(b.hit(origin: .zero, dir: SIMD3<Float>(0.6, 0, -1)), "aiming well to the side misses")
        XCTAssertNil(b.hit(origin: .zero, dir: SIMD3<Float>(0, 0, 1)), "behind us misses")
        if let d { XCTAssertLessThan(b.heightFraction(origin: .zero, dir: SIMD3<Float>(0, -0.15, -1), at: d), 0.5) }
    }

    func testCrosshairSightAndHeadBand() {
        let c = CGPoint(x: 0.5, y: 0.5)
        XCTAssertEqual(SquadHitRule.sight(crosshair: c, boxes: []), .none)
        XCTAssertEqual(SquadHitRule.sight(crosshair: c, boxes: [CGRect(x: 0.4, y: 0.2, width: 0.2, height: 0.7)]), .body(head: false))
        XCTAssertEqual(SquadHitRule.sight(crosshair: c, boxes: [CGRect(x: 0.4, y: 0.45, width: 0.2, height: 0.5)]), .body(head: true))
        XCTAssertEqual(SquadHitRule.sight(crosshair: c, boxes: [CGRect(x: 0.7, y: 0.2, width: 0.2, height: 0.7)]), .none)
    }

    func testOnlyARealRivalUnderTheCrosshairScores() {
        // the complaint: shooting a bystander, a mirror or yourself hurt the enemy
        XCTAssertNil(SquadHitRule.resolve(sight: .none, geometric: "p1", geometricIsBadge: false, liveRivals: ["p1"], linked: 1),
                     "camera sees nobody: no hit even if the ray crossed a rival position")
        XCTAssertNil(SquadHitRule.resolve(sight: .body(head: false), geometric: nil, geometricIsBadge: false, liveRivals: ["p1", "p2"], linked: 2),
                     "a person who is not at a rival's position (bystander / reflection / teammate) never scores")
        XCTAssertEqual(SquadHitRule.resolve(sight: .body(head: false), geometric: "p2", geometricIsBadge: false, liveRivals: ["p1", "p2"], linked: 2), "p2")
        XCTAssertEqual(SquadHitRule.resolve(sight: .body(head: false), geometric: nil, geometricIsBadge: false, liveRivals: ["p1"], linked: 0), "p1",
                       "1v1 before linking: the person on screen is the one rival")
        XCTAssertNil(SquadHitRule.resolve(sight: .body(head: false), geometric: nil, geometricIsBadge: false, liveRivals: [], linked: 0),
                     "no live rival (all knocked out): nothing")
        XCTAssertEqual(SquadHitRule.resolve(sight: .none, geometric: "p3", geometricIsBadge: true, liveRivals: ["p3"], linked: 1), "p3", "printed badge")
        XCTAssertEqual(SquadHitRule.resolve(sight: .unavailable, geometric: "p1", geometricIsBadge: false, liveRivals: ["p1"], linked: 1), "p1")
        XCTAssertEqual(SquadHitRule.damage(20, sight: .body(head: true), bodyHead: false), 30)
        XCTAssertEqual(SquadHitRule.damage(20, sight: .body(head: false), bodyHead: false), 20)
    }

    // MARK: gear

    func testGearLandsOnTheFloorNotInTheAir() {
        let p = GearRules.landing(origin: SIMD3<Float>(0, 1.4, 0), dir: SIMD3<Float>(0, 0.5, -1), distance: nil, floorY: 0)
        XCTAssertEqual(p.y, 0.05, accuracy: 0.001)
        let far = GearRules.landing(origin: .zero, dir: SIMD3<Float>(0, 0, -1), distance: 30, floorY: nil)
        XCTAssertLessThanOrEqual(simd_length(SIMD2<Float>(far.x, far.z)), GearRules.maxThrow + 0.01)
    }

    func testGrenadeNeverHurtsTheThrowerAndFlashNeedsToFaceIt() {
        let bodies: [(id: String, centre: SIMD3<Float>)] = [("me", SIMD3<Float>(0, 0.8, 0)), ("p1", SIMD3<Float>(1, 0.8, 0)), ("p2", SIMD3<Float>(4, 0.8, 0))]
        XCTAssertEqual(GearRules.grenadeVictims(at: SIMD3<Float>(0.3, 0, 0), bodies: bodies, thrower: "me"), ["p1"])
        XCTAssertTrue(GearRules.blinds(burst: SIMD3<Float>(0, 0, -3), pos: .zero, fwd: SIMD3<Float>(0, 0, -1)))
        XCTAssertFalse(GearRules.blinds(burst: SIMD3<Float>(0, 0, -3), pos: .zero, fwd: SIMD3<Float>(0, 0, 1)), "looking away")
        XCTAssertFalse(GearRules.blinds(burst: SIMD3<Float>(0, 0, -9), pos: .zero, fwd: SIMD3<Float>(0, 0, -1)), "too far")
    }

    // MARK: bug fixes

    func testTrackingHintsPerReason() {
        XCTAssertNil(TrackingHint.ok.text(ar: false))
        XCTAssertNotEqual(TrackingHint.moveSlower.text(ar: true), TrackingHint.moreDetail.text(ar: true))
        XCTAssertTrue(TrackingHint.cameraPaused.holdsEnemyFire)
        XCTAssertTrue(TrackingHint.relocalizing.holdsEnemyFire)
        XCTAssertFalse(TrackingHint.moreDetail.holdsEnemyFire, "dark rooms do not freeze the game")
    }

    func testGameCenterSignInIsNeverADeadButton() {
        XCTAssertEqual(GCSignInRule.action(started: false, signedIn: false, hasLoginSheet: false), .startAuth)
        XCTAssertEqual(GCSignInRule.action(started: true, signedIn: false, hasLoginSheet: true), .present)
        XCTAssertEqual(GCSignInRule.action(started: true, signedIn: false, hasLoginSheet: false), .explain)
        XCTAssertEqual(GCSignInRule.action(started: true, signedIn: true, hasLoginSheet: false), .none)
        XCTAssertFalse(GCSignInRule.hint(ar: true).isEmpty)
    }

    func testLowLightAndPauseRules() {
        XCTAssertTrue(LightRule.tooDark(60))
        XCTAssertFalse(LightRule.tooDark(900))
        XCTAssertFalse(LightRule.tooDark(nil))
        XCTAssertTrue(PauseRule.canRestart(online: false, over: false))
        XCTAssertFalse(PauseRule.canRestart(online: true, over: false))
    }

    func testSquadRulesLineInBothLanguages() {
        let old = L.lang
        defer { L.lang = old }
        for l in [Lang.en, Lang.ar] {
            L.lang = l
            XCTAssertTrue(SquadCopy.rulesLine(.squad(.ffa)).contains("500"))
            XCTAssertFalse(SquadCopy.rulesLine(.squad(.teams)).isEmpty)
        }
    }
}
