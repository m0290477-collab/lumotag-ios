import XCTest
import simd
@testable import LumoTag

/// Build 25: camera format / frame rate, spawn distances and caps, Sparks-only store + restore mapping, tester-mode
/// gating, the original sci-fi gear (no realistic firearm assets), gadgets, cache odds and the HUD gadget ring.
final class Build25Tests: XCTestCase {
    private func freshStore() -> ProfileStore {
        ProfileStore(defaults: UserDefaults(suiteName: "lumotag.b25.\(UUID().uuidString)")!)
    }

    // MARK: camera

    func testCameraNeverDigitallyZoomed() {
        XCTAssertEqual(CameraZoom25.target(minAvailable: 1, maxAvailable: 10), 1)
        XCTAssertEqual(CameraZoom25.target(minAvailable: 0.5, maxAvailable: 10), 1)
        XCTAssertTrue(CameraZoom25.isZoomed(current: 1.3, minAvailable: 1))
        XCTAssertFalse(CameraZoom25.isZoomed(current: 1.0, minAvailable: 1))
        XCTAssertEqual(CameraZoom25.migrate(.fill, fromVersion: 24), .wide)
        XCTAssertEqual(CameraZoom25.migrate(.fill, fromVersion: 25), .fill)
        XCTAssertEqual(CameraZoom25.migrate(.wide, fromVersion: 10), .wide)
    }

    func testFrameRateAndRenderScale() {
        XCTAssertEqual(Camera25.renderScale, 1.0)
        XCTAssertEqual(Camera25.frameRate(setting: 30, auto: true, capable: true, thermalNominal: true, saver: false), 60)
        XCTAssertEqual(Camera25.frameRate(setting: 30, auto: true, capable: true, thermalNominal: false, saver: false), 30)
        XCTAssertEqual(Camera25.frameRate(setting: 60, auto: true, capable: false, thermalNominal: true, saver: false), 30)
        XCTAssertEqual(Camera25.frameRate(setting: 60, auto: false, capable: true, thermalNominal: true, saver: true), 30)
        XCTAssertEqual(Camera25.frameRate(setting: 60, auto: false, capable: true, thermalNominal: true, saver: false), 60)
        XCTAssertTrue(DeviceClass25.isA15OrNewer("iPhone14,2"))
        XCTAssertFalse(DeviceClass25.isA15OrNewer("iPhone12,1"))
    }

    // MARK: spawn distances and caps

    func testSpawnDistances() {
        for u in stride(from: Float(0), through: 1, by: 0.25) {
            let r = Spawn25.radius(unit: u, roomFree: nil)
            XCTAssertGreaterThanOrEqual(r, Spawn25.preferredMin)
            XCTAssertLessThanOrEqual(r, Spawn25.preferredMax)
        }
        // a small room never brings them closer than 5 m
        XCTAssertGreaterThanOrEqual(Spawn25.radius(unit: 0.5, roomFree: 3), Spawn25.spawnMin)
        XCTAssertGreaterThanOrEqual(Spawn25.hold(boss: false), 3.5)
        XCTAssertGreaterThanOrEqual(Spawn25.hold(boss: true), Spawn25.hold(boss: false))
        XCTAssertEqual(Spawn25.maxAlive(.easy), 2)
        XCTAssertEqual(Spawn25.maxAlive(.normal), 3)
        XCTAssertEqual(Spawn25.maxAlive(nil), 3)
        XCTAssertFalse(Spawn25.mayRelease(alive: 3, difficulty: .normal, bossAlive: false))
        XCTAssertTrue(Spawn25.mayRelease(alive: 1, difficulty: .easy, bossAlive: false))
    }

    func testSpawnAnglesSpreadInFront() {
        var yaws: [Float] = []
        for i in 0..<3 { yaws.append(Spawn25.angle(facing: 0, existing: yaws, pick: Float(i) * 0.37)) }
        for a in yaws { XCTAssertLessThanOrEqual(abs(a), Spawn25.frontArc + 0.001) }
        for i in 0..<yaws.count { for j in (i + 1)..<yaws.count { XCTAssertGreaterThanOrEqual(abs(yaws[i] - yaws[j]), Spawn25.minGap - 0.001) } }
    }

    // MARK: store: money buys Spark packs only; old purchases still restore

    func testOnlySparkPacksAreSoldForMoney() {
        XCTAssertEqual(Set(SparkStore25.forSale), Set([PurchaseIDs.sparks500, PurchaseIDs.sparks1200, PurchaseIDs.sparks3000] + SparkPacks28.newPacks))
        for p in ProCatalog.products { XCTAssertFalse(SparkStore25.sellable(p), p) }
        for p in [PurchaseIDs.midnight, PurchaseIDs.inferno, PurchaseIDs.founder] { XCTAssertFalse(SparkStore25.sellable(p), p) }
    }

    func testSparkPrices() {
        for s in ProCatalog.sets { XCTAssertEqual(SparkStore25.price(product: s.product), 3_500) }
        for f in ProCatalog.fx { XCTAssertEqual(SparkStore25.price(product: f.product), 1_800) }
        for c in ProCatalog.charms { XCTAssertEqual(SparkStore25.price(product: c.product), 1_200) }
        XCTAssertEqual(SparkStore25.price(product: PurchaseIDs.midnight), 1_200)
        XCTAssertEqual(SparkStore25.price(product: PurchaseIDs.inferno), 1_800)
        XCTAssertEqual(SparkStore25.price(product: PurchaseIDs.founder), 3_000)
    }

    func testOldMoneyPurchaseStillUnlocksItsContent() {
        let saved = ProCatalog.owns
        defer { ProCatalog.owns = saved }
        guard let set = ProCatalog.sets.first else { return XCTFail("no sets") }
        ProCatalog.owns = { $0 == set.product }
        XCTAssertTrue(ProCatalog.ownsContent("pro_" + set.key))
        if let other = ProCatalog.sets.dropFirst().first { XCTAssertFalse(ProCatalog.ownsContent("pro_" + other.key)) }
    }

    func testRenamedCashFinishesHaveNoRealWorldMilitaryNames() {
        for id in [PurchaseIDs.midnight, PurchaseIDs.inferno] {
            for lang in [Lang.en, Lang.ar] {
                L.lang = lang
                let t = PurchaseIDs.title(id).lowercased()
                XCTAssertFalse(t.contains("ops") || t.contains("skins") || t.contains("الجحيم") || t.contains("العمليات"), t)
            }
        }
        L.lang = .en
    }

    // MARK: tester mode

    func testTesterModeNeverOnInStoreCopies() {
        XCTAssertFalse(TesterMode.allowed(env: .production, debug: true))
        XCTAssertFalse(TesterMode.allowed(env: .production, debug: false))
        XCTAssertTrue(TesterMode.allowed(env: .sandbox, debug: false))
        // tests always see the real game
        XCTAssertFalse(TesterMode.available)
        XCTAssertFalse(TesterMode.active)
        XCTAssertEqual(ProgressReset25.testerTaps, 7)
        #if TESTFLIGHT_TOOLS
        XCTAssertTrue(TesterMode.compiledIn)
        #else
        XCTAssertFalse(TesterMode.compiledIn)
        #endif
    }

    // MARK: gear: original sci-fi designs only

    func testEveryWeaponHasAnOriginalGearDesign() {
        XCTAssertFalse(GearCatalog.all.isEmpty, "gear_designs.json did not decode")
        for b in Blaster.all {
            // build 26: arsenal v3 (own design per weapon, incl. Zawbaa / Barad), fewer but bigger shapes
            guard let d = GearCatalog.design(b.gearKey) else { XCTFail("no gear for \(b.gearKey)"); continue }
            XCTAssertEqual(d.id, b.gearKey)
            XCTAssertGreaterThanOrEqual(d.parts.count, 14, b.gearKey)
            let kinds = Set(d.parts.map(\.t))
            // build 27: chunky stylised hard surface, built from beveled side-profile slabs
            XCTAssertTrue(kinds.contains("slab"), b.gearKey)
        }
    }

    func testNoRealisticWeaponArtShips() {
        for w in ["ar", "p9", "smg", "shotgun", "magnum", "ak", "sniper", "launcher"] {
            for k in ["albedo", "normal", "albedo_2k", "normal_2k"] {
                XCTAssertNil(Bundle.main.url(forResource: "wt_\(w)_\(k)", withExtension: "jpg"), w + k)
            }
            XCTAssertNil(Bundle.main.url(forResource: "thumb_w_\(w)", withExtension: "png"), w)
            XCTAssertNotNil(Bundle.main.url(forResource: "gthumb_w_\(w)", withExtension: "png"), w)
            // the fit file carries only size / muzzle / grip: one tiny triangle, no geometry
            if let m = try? LMesh.load("w_\(w)") {
                let verts = m.parts.reduce(0) { $0 + $1.positions.count }
                XCTAssertLessThanOrEqual(verts, 3, w)
            }
        }
        XCTAssertEqual(ShotStyle25.solo, .energy)
        XCTAssertEqual(ShotStyle25.party, .energy)
    }

    func testClassNamesAreFictional() {
        for lang in [Lang.en, Lang.ar] {
            L.lang = lang
            for c in WeaponClass.allCases {
                let n = c.name.lowercased()
                for bad in ["pistol", "rifle", "shotgun", "sniper", "smg", "مسدس", "بندقية", "شوزن", "قنّاص", "رشاش"] {
                    XCTAssertFalse(n.contains(bad), n)
                }
            }
            for a in Attachment.allCases { XCTAssertFalse(a.name.lowercased().contains("suppressor") || a.name.contains("كاتم"), a.name) }
        }
        L.lang = .en
    }

    // MARK: gadgets

    func testGadgetBalance() {
        XCTAssertEqual(GadgetRules.price(GadgetRules.starter), 0)
        for g in Gadget.allCases where g != GadgetRules.starter { XCTAssertGreaterThan(GadgetRules.price(g), 0) }
        XCTAssertEqual(GadgetRules.pulseDamage(distance: 0), GadgetRules.pulseMax)
        XCTAssertEqual(GadgetRules.pulseDamage(distance: GadgetRules.pulseRadius), GadgetRules.pulseMin)
        XCTAssertEqual(GadgetRules.pulseDamage(distance: GadgetRules.pulseRadius + 0.1), 0)
        XCTAssertTrue(GadgetRules.ready(lastUsed: nil, now: 5, gadget: .pulse))
        XCTAssertFalse(GadgetRules.ready(lastUsed: 0, now: 3, gadget: .pulse))
        XCTAssertTrue(GadgetRules.ready(lastUsed: 0, now: GadgetRules.cooldown(.pulse), gadget: .pulse))
        XCTAssertEqual(GadgetRules.wait(lastUsed: nil, now: 1, gadget: .radar), 0)
        XCTAssertGreaterThan(GadgetRules.charges(.pulse), 0)
        XCTAssertFalse(GadgetRules.allowed(kind: .solo, arena: nil, online: true))
        XCTAssertFalse(GadgetRules.allowed(kind: .practice, arena: nil, online: false))
        XCTAssertTrue(GadgetRules.allowed(kind: .solo, arena: nil, online: false))
        XCTAssertFalse(GadgetRules.allowed(kind: .solo, arena: .trainingRange, online: false))
        XCTAssertTrue(GadgetRules.allowed(kind: .solo, arena: .botsTDM, online: false))
        for lang in [Lang.en, Lang.ar] {
            L.lang = lang
            for g in Gadget.allCases {
                XCTAssertFalse(g.name.isEmpty); XCTAssertFalse(g.detail.isEmpty)
                XCTAssertFalse(g.detail.lowercased().contains("blood") || g.detail.contains("دم "), g.detail)
            }
        }
        L.lang = .en
    }

    func testBuyingAndEquippingGadgets() {
        let s = freshStore()
        XCTAssertTrue(s.ownsGadget(.pulse))
        XCTAssertEqual(s.gadget, .pulse)
        XCTAssertFalse(s.buyGadget(.radar), "locked below its level / no Sparks")
        var p = s.profile
        p.xp = Progression.totalXP(toLevel: 12)
        p.sparks = 5_000
        s.profile = p
        XCTAssertTrue(s.buyGadget(.radar))
        XCTAssertEqual(s.profile.sparks, 5_000 - GadgetRules.price(.radar))
        XCTAssertEqual(s.gadget, .radar)
        XCTAssertFalse(s.buyGadget(.radar), "already owned")
        s.equipGadget(.pulse)
        XCTAssertEqual(s.gadget, .pulse)
        s.equipGadget(.sentry)   // not owned: ignored
        XCTAssertEqual(s.gadget, .pulse)
        // saved and loaded again
        let data = try! JSONEncoder().encode(s.profile)
        let back = try! JSONDecoder().decode(Profile.self, from: data)
        XCTAssertEqual(back.ownedGadgets, ["radar"])
        XCTAssertEqual(back.gadgetID, "pulse")
    }

    // MARK: caches: odds shown before opening match the real rolls

    func testCacheOddsMatchTheRolls() {
        XCTAssertEqual(CacheOdds25.total(CacheOdds25.lines(missingColors: 3)), 100)
        XCTAssertEqual(CacheOdds25.total(CacheOdds25.lines(missingColors: 0)), 100)
        let s = freshStore()
        var p = s.profile; p.caches = 400; s.profile = p
        var g = SystemRandomNumberGenerator()
        var counts: [String: Int] = [:]
        for _ in 0..<400 {
            guard let r = s.openCache(using: &g) else { break }
            switch r {
            case .sparks(let v): counts["sparks", default: 0] += 1; XCTAssertTrue((60...180).contains(v))
            case .color: counts["color", default: 0] += 1
            case .xp(let x): counts["xp", default: 0] += 1; XCTAssertEqual(x, 150)
            }
        }
        XCTAssertEqual(counts.values.reduce(0, +), 400)
        XCTAssertGreaterThan(counts["sparks", default: 0], counts["xp", default: 0])
    }

    // MARK: HUD gadget ring

    func testGadgetRingDoesNotTouchOtherControls() {
        for (name, size, ins) in Build24Tests.screens {
            for lefty in [false, true] {
                let l = MinimalHUDLayout.make(screen: size, insets: (ins.top, ins.left, ins.bottom, ins.right), lefty: lefty, gadget: true)
                guard let g = l.gadget else { XCTFail("no gadget ring \(name)"); continue }
                XCTAssertGreaterThanOrEqual(g.width, 40, name)
                XCTAssertTrue(CGRect(origin: .zero, size: size).contains(g), name)
                for r in [l.pause, l.aim, l.fire, l.reload, l.zoom] { XCTAssertFalse(g.intersects(r), "\(name) lefty \(lefty)") }
                // stays out of FIRE's widened hit area
                XCTAssertFalse(g.intersects(l.fire.insetBy(dx: -12, dy: -12)), name)
            }
        }
        XCTAssertNil(MinimalHUDLayout.make(screen: CGSize(width: 844, height: 390), insets: (0, 47, 21, 47)).gadget)
    }

    func testMatchReminderTextBothLanguages() {
        for lang in [Lang.en, Lang.ar] {
            L.lang = lang
            XCTAssertFalse(MatchReminder25.title.isEmpty)
            XCTAssertFalse(MatchReminder25.detail.isEmpty)
        }
        L.lang = .en
    }
}
