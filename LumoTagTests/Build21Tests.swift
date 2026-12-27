import XCTest
import SwiftUI
import simd
@testable import LumoTag

final class Build21Tests: XCTestCase {
    private func store(_ suite: String = UUID().uuidString) -> ProfileStore {
        ProfileStore(defaults: UserDefaults(suiteName: "lumotag.b21.\(suite)")!)
    }

    /// Every item the Store can show (free, Pro, looks, and the Pro set finishes).
    private var allItems: [StoreItem] {
        var a = StoreCatalog.finishes + StoreCatalog.tracers + StoreCatalog.effects + StoreCatalog.charms
        a += StoreCatalog.proSets + StoreCatalog.proEffects + StoreCatalog.proCharms
        for k in LookKind.allCases { a += StoreCatalog.looks(k) }
        a += WeaponSkin.all.filter { $0.isPro }.map { StoreItem(kind: .finish($0)) }
        a += ProCatalog.finishes.map { StoreItem(kind: .finish($0)) }
        a += ProCatalog.tracers.map { StoreItem(kind: .tracer($0)) }
        return a
    }

    // MARK: 1) every item maps to its own asset (owner: "all effects have errors")

    func testEveryCatalogueItemTryConfigUsesItsOwnAsset() {
        XCTAssertGreaterThan(allItems.count, 60)
        let s = store()
        for it in allItems {
            let c = TryConfig.make(it)
            XCTAssertTrue(c.resolves, "config for \(it.id) points at a missing asset")
            XCTAssertNotNil(c.ownAsset, "\(it.id) maps to nothing")
            XCTAssertNotEqual(c, TryConfig(mode: c.mode), "\(it.id) would show the default scene")
            let spec = StudioPreview.spec(c, store: s)
            switch it.kind {
            case .finish(let f):
                XCTAssertEqual(c.mode, .inspect, it.id); XCTAssertEqual(c.ownAsset, f.id); XCTAssertEqual(spec.finish?.id, f.id)
            case .tracer(let t):
                XCTAssertEqual(c.mode, .range, it.id); XCTAssertEqual(c.ownAsset, t.id); XCTAssertEqual(spec.tracer.id, t.id)
            case .effect(let e):
                XCTAssertEqual(c.mode, .range, it.id); XCTAssertEqual(c.ownAsset, e.rawValue); XCTAssertEqual(spec.effect, e)
            case .proEffect(let p):
                XCTAssertEqual(c.mode, .range, it.id); XCTAssertEqual(c.ownAsset, p.effectID)
                XCTAssertEqual(spec.proEffect?.key, p.key); XCTAssertEqual(spec.tracer.id, p.tracerID)
            case .proSet(let p):
                XCTAssertEqual(c.mode, .range, it.id)
                XCTAssertEqual(spec.finish?.id, p.finishID); XCTAssertEqual(spec.tracer.id, p.tracerID)
                XCTAssertEqual(spec.proEffect?.key, p.key); XCTAssertEqual(spec.charm?.id, p.charmID)
            case .charm(let ch):
                XCTAssertEqual(c.mode, .closeUp, it.id); XCTAssertEqual(c.ownAsset, ch.id); XCTAssertEqual(spec.charm?.id, ch.id)
            case .look(let l):
                XCTAssertEqual(c.mode, .card, it.id); XCTAssertEqual(c.ownAsset, l.id); XCTAssertEqual(spec.look?.id, l.id)
            }
        }
    }

    func testTryModesPerCategory() {
        XCTAssertEqual(TryMode.mode(for: StoreCatalog.charms[0]), .closeUp)
        XCTAssertEqual(TryMode.mode(for: StoreCatalog.proCharms[0]), .closeUp)
        XCTAssertEqual(TryMode.mode(for: StoreCatalog.finishes[1]), .inspect)
        XCTAssertEqual(TryMode.mode(for: StoreCatalog.tracers[3]), .range)
        XCTAssertEqual(TryMode.mode(for: StoreCatalog.effects[3]), .range)
        XCTAssertEqual(TryMode.mode(for: StoreCatalog.looks(.background)[0]), .card)
        XCTAssertTrue(TryMode.range.timed)
        XCTAssertFalse(TryMode.closeUp.timed)
    }

    // MARK: 2) Try it never grants, countdown never shows a huge value

    func testTryItNeverGrantsAndCountdownIsClamped() {
        let s = store()
        let before = s.profile
        for it in allItems {
            var t = TryItSession(itemID: it.id, started: 1_000)
            t.shots += 3
            XCTAssertLessThanOrEqual(t.left(now: 0), TryItSession.seconds, "a clock read before start must not show > 10 s")
            XCTAssertEqual(t.left(now: 1_000), TryItSession.seconds)
            XCTAssertTrue(t.over(now: 1_000 + TryItSession.seconds))
            _ = TryConfig.make(it)
            _ = StudioPreview.spec(TryConfig.make(it), store: s)
        }
        XCTAssertEqual(s.profile.ownedSkins, before.ownedSkins)
        XCTAssertEqual(s.profile.ownedColors, before.ownedColors)
        XCTAssertEqual(s.profile.ownedCharms, before.ownedCharms)
        XCTAssertEqual(s.profile.ownedLooks, before.ownedLooks)
        XCTAssertEqual(s.profile.ownedEffects, before.ownedEffects)
        XCTAssertEqual(s.profile.sparks, before.sparks)
    }

    // MARK: 3) daily offers: only buyable now, no look-alike names

    func testOffersHaveNoLockedItemsAndNoLookAlikeNames() {
        for level in [1, 6, 14, 30] {
            let s = store()
            s.profile.xp = (1..<level).reduce(0) { $0 + Progression.cost(for: $1) }
            for day in ["2026-12-26", "2026-12-27", "2026-12-28", "2027-01-05"] {
                let picks = LiveOps.picks(day: day, store: s)
                XCTAssertLessThanOrEqual(picks.count, LiveOps.picksCount)
                for o in picks {
                    let st = s.state(of: o.item)
                    XCTAssertTrue(OfferRule.buyableNow(st), "\(o.item.id) offered but state is \(st) at level \(level)")
                    if case .locked = st { XCTFail("locked item offered") }
                    if case .needs = st { XCTFail("goal item offered") }
                }
                for (i, a) in picks.enumerated() { for b in picks.dropFirst(i + 1) { XCTAssertFalse(OfferRule.nameClash(a.item.name, b.item.name), "\(a.item.name) / \(b.item.name)") } }
            }
        }
        XCTAssertTrue(OfferRule.nameClash("Lapis", "Lapis Tile"))
        XCTAssertFalse(OfferRule.nameClash("Pearl", "Nebula"))
        XCTAssertFalse(OfferRule.buyableNow(.locked(14)))
        XCTAssertFalse(OfferRule.buyableNow(.needs("x")))
        XCTAssertTrue(OfferRule.buyableNow(.buy(228)))
    }

    // MARK: 4) need-more label

    func testNeedMoreLabel() {
        XCTAssertEqual(SparkRule.needMore(price: 228, balance: 168), 60)
        XCTAssertEqual(SparkRule.needLabel(price: 228, balance: 168, ar: false), "Need ✦60 more")
        XCTAssertEqual(SparkRule.needLabel(price: 228, balance: 168, ar: true), "تحتاج ✦60 زيادة")
        XCTAssertNil(SparkRule.needLabel(price: 100, balance: 168, ar: false))
        XCTAssertNil(SparkRule.needLabel(price: 168, balance: 168, ar: false))
    }

    // MARK: 5) charm on the weapon

    func testCharmSlotAndPendulum() {
        let mn = SIMD3<Float>(-0.03, -0.1, -0.4), mx = SIMD3<Float>(0.03, 0.08, 0.3)
        let p = CharmMount.point(min: mn, max: mx)
        XCTAssertLessThanOrEqual(p.x, mn.x)
        XCTAssertTrue(p.y > mn.y && p.y < mx.y)
        XCTAssertTrue(p.z > (mn.z + mx.z) / 2 && p.z < mx.z, "behind the middle, toward the stock")
        var s = CharmPendulum()
        s.step(dt: 1.0 / 60, push: [3, 2])
        XCTAssertGreaterThan(s.energy, 0)
        let e0 = s.energy
        for _ in 0..<600 { s.step(dt: 1.0 / 60) }
        XCTAssertLessThan(s.energy, e0 * 0.05, "the swing settles")
        for _ in 0..<200 { s.step(dt: 1.0 / 60, push: [50, -50]) }
        XCTAssertLessThanOrEqual(abs(s.side), CharmPendulum.limit)
        XCTAssertLessThanOrEqual(abs(s.fore), CharmPendulum.limit)
    }

    // MARK: 6) red hit feedback

    func testRedHurtAndHitMarker() {
        XCTAssertEqual(HurtLook.redHex, 0xFF2A2A)
        XCTAssertLessThan(HurtLook.flash(damage: 5, maxHP: 100), HurtLook.flash(damage: 40, maxHP: 100))
        XCTAssertEqual(HurtLook.flash(damage: 500, maxHP: 100), 1)
        XCTAssertEqual(HurtLook.flash(damage: 0, maxHP: 100), 0.35)
        XCTAssertEqual(HurtLook.lowEdge(hpFrac: 0.5), 0)
        XCTAssertGreaterThan(HurtLook.lowEdge(hpFrac: 0.2), 0)
        XCTAssertEqual(HurtLook.lowEdge(hpFrac: 0), 0)
        XCTAssertEqual(HurtLook.arcLife, 0.6, accuracy: 0.01)
        XCTAssertEqual(HitMarkLook.color(kill: false), 0xFFFFFF)
        XCTAssertEqual(HitMarkLook.color(kill: true), 0xFF3030)
        XCTAssertEqual(HitMarkLook.numberColor(crit: true), 0xFF4040)
        XCTAssertTrue(Profile().settings.damageNumbers, "damage numbers on by default, toggle in Settings")
    }

    // MARK: 7) save seal + clock

    func testSaveSealDetectsEditedSave() throws {
        let suite = UUID().uuidString
        let d = UserDefaults(suiteName: "lumotag.b21.\(suite)")!
        let s = ProfileStore(defaults: d)
        s.profile.sparks = 500
        XCTAssertNotNil(d.string(forKey: "lumotag.profile.v1.seal"))
        XCTAssertEqual(ProfileStore(defaults: d).lastSealVerdict, .ok)
        // edit the save outside the game (more Sparks), keep the old seal
        var raw = try XCTUnwrap(d.data(forKey: "lumotag.profile.v1"))
        var p = try JSONDecoder().decode(Profile.self, from: raw)
        p.sparks = 999_999
        raw = try JSONEncoder().encode(p)
        d.set(raw, forKey: "lumotag.profile.v1")
        let t = ProfileStore(defaults: d)
        XCTAssertEqual(t.lastSealVerdict, .tampered)
        XCTAssertEqual(t.profile.sparks, 999_999, "nothing is taken away; only ranking stops")
        // an old (build 20) save has no seal: accepted
        d.removeObject(forKey: "lumotag.profile.v1.seal")
        XCTAssertEqual(ProfileStore(defaults: d).lastSealVerdict, .unsigned)
        // a fresh device key (restored backup) is never called tampering
        XCTAssertEqual(SaveSeal.check(data: raw, signature: "abc", key: SaveSeal.newKey(), keyIsNew: true), .unsigned)
        let k = SaveSeal.newKey()
        XCTAssertEqual(SaveSeal.check(data: raw, signature: SaveSeal.sign(raw, key: k), key: k, keyIsNew: false), .ok)
    }

    func testClockRollbackRule() {
        XCTAssertFalse(ClockRule.rolledBack(now: 1_000_000, highWater: 1_000_000))
        XCTAssertFalse(ClockRule.rolledBack(now: 1_000_000 - 300, highWater: 1_000_000), "small drift is fine")
        XCTAssertTrue(ClockRule.rolledBack(now: 1_000_000 - 86_400, highWater: 1_000_000))
    }

    // MARK: 8) score caps

    func testScoreCaps() {
        XCTAssertTrue(ScoreCaps.ok(mode: .waves, score: 15_000, wave: 16, seconds: 900))
        XCTAssertFalse(ScoreCaps.ok(mode: .waves, score: 4_000_000, wave: 2, seconds: 3_600))
        XCTAssertFalse(ScoreCaps.ok(mode: .waves, score: -1, wave: 2, seconds: 60))
        XCTAssertFalse(ScoreCaps.ok(mode: .timeAttack, score: ScoreCaps.absolute + 1, wave: 0, seconds: 4 * 3600))
        XCTAssertLessThan(ScoreCaps.waveCap(1), ScoreCaps.waveCap(20))
    }

    // MARK: 9) party packets

    func testWireGuard() {
        var g = WireGuard()
        XCTAssertTrue(g.allowBeam(shooter: "a", target: "b", damage: 20, shot: 1, now: 0))
        XCTAssertFalse(g.allowBeam(shooter: "a", target: "b", damage: 20, shot: 1, now: 0.2), "replayed shot")
        XCTAssertFalse(g.allowBeam(shooter: "a", target: "a", damage: 20, shot: 2, now: 0.3), "self hit")
        XCTAssertFalse(g.allowBeam(shooter: "a", target: "b", damage: MatchEngine.maxBeamDamage + 1, shot: 3, now: 0.4))
        XCTAssertFalse(g.allowBeam(shooter: "a", target: "b", damage: -5, shot: 4, now: 0.5))
        var accepted = 0
        for i in 0..<60 where g.allowBeam(shooter: "c", target: nil, damage: 10, shot: i + 1, now: 5 + Double(i) * 0.01) { accepted += 1 }
        XCTAssertLessThanOrEqual(accepted, WireGuard.maxShotsPerSecond, "fire-rate cap")
        g.forget("a")
        XCTAssertTrue(g.allowBeam(shooter: "a", target: "b", damage: 20, shot: 1, now: 10), "rejoined player starts over")
        XCTAssertTrue(g.allowGear(player: "a", x: 1, y: 0, z: -2))
        XCTAssertFalse(g.allowGear(player: "a", x: .nan, y: 0, z: 0))
        XCTAssertFalse(g.allowGear(player: "a", x: 500, y: 0, z: 0))
        XCTAssertTrue(g.allowGear(player: "a", x: 0, y: 0, z: 0))
        XCTAssertTrue(g.allowGear(player: "a", x: 0, y: 0, z: 0))
        XCTAssertFalse(g.allowGear(player: "a", x: 0, y: 0, z: 0), "one of each gear per match")
        g.reset()
        XCTAssertTrue(g.allowGear(player: "a", x: 0, y: 0, z: 0))
    }

    // MARK: 10) soft tamper heuristics

    func testTamperHeuristicsArePureAndSoft() {
        XCTAssertFalse(TamperCheck.suspicious(existing: [], env: [:]))
        XCTAssertTrue(TamperCheck.suspicious(existing: ["/var/jb"], env: [:]))
        XCTAssertTrue(TamperCheck.suspicious(existing: [], env: ["DYLD_INSERT_LIBRARIES": "/x.dylib"]))
        XCTAssertFalse(TamperCheck.run(), "the Simulator is never flagged")
        let g = SaveGuard()
        XCTAssertFalse(g.rankingBlocked)
        g.deviceSuspicious = true
        XCTAssertTrue(g.rankingBlocked)
    }

    // MARK: 11) party card looks (older phones still decode)

    func testPlayerCardLooksAreOptionalOnTheWire() throws {
        let old = #"{"id":"a","name":"A","colorID":"cyan","blasterID":"ar","tune":0,"cores":[],"team":0,"isHost":false}"#
        let c = try JSONDecoder().decode(PlayerCard.self, from: Data(old.utf8))
        XCTAssertNil(c.frameID); XCTAssertNil(c.bgID); XCTAssertNil(c.avatarID)
        var n = c
        n.frameID = "fr_lapis"; n.bgID = "bg_zig"; n.avatarID = "av_lion"
        let back = try JSONDecoder().decode(PlayerCard.self, from: JSONEncoder().encode(n))
        XCTAssertEqual(back.frameID, "fr_lapis")
        XCTAssertEqual(back, n)
        let s = store()
        s.profile.ownedLooks = ["fr_lapis"]
        s.profile.frameID = "fr_lapis"
        XCTAssertEqual(s.card().frameID, "fr_lapis")
        XCTAssertNil(s.card().bgID)
    }

    // MARK: 12) equipped background drives the menu backdrop

    func testEquippedBackgroundReachesMenus() throws {
        let mb = MenuBackground.shared
        let l = try XCTUnwrap(LookCatalog.list(.background).first { !$0.isPro })
        mb.sync(l)
        XCTAssertEqual(mb.current?.id, l.id)
        let p = try XCTUnwrap(LookCatalog.list(.background).first { $0.isPro })
        mb.preview = p
        XCTAssertEqual(mb.current?.id, p.id, "Try it preview wins while open")
        mb.preview = nil
        mb.sync(nil)
        XCTAssertNil(mb.current)
    }
}
