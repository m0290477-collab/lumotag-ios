import XCTest
import SwiftUI
import simd
@testable import LumoTag

/// Build 30: performance first (fewer draw calls, lighter HUD publishing, no animated menu layers, perf log) and a
/// realistic look (merged PBR gear with detail maps, real finishes, room lighting).
@MainActor
final class Build30Tests: XCTestCase {

    // MARK: performance budget: gear draw calls

    func testEveryWeaponMergesIntoFewEntities() {
        var oldTotal = 0, newTotal = 0
        XCTAssertEqual(GearCatalog.all.count, 26)
        for (id, d) in GearCatalog.all.sorted(by: { $0.key < $1.key }) {
            let pl = Real30.plan(d)
            oldTotal += pl.oldEntities
            newTotal += pl.entities
            // printed for the build report (frame budget proxy: one draw per entity-material)
            print("PERF30 gear \(id) entities \(pl.oldEntities) -> \(pl.entities) tris \(pl.triangles)")
            XCTAssertLessThanOrEqual(pl.entities, 18, "\(id) too many draw calls")
            XCTAssertLessThan(pl.entities, pl.oldEntities, id)
            XCTAssertLessThanOrEqual(pl.triangles, 12_000, "\(id) too many triangles")
        }
        print("PERF30 gear total entities \(oldTotal) -> \(newTotal)")
        XCTAssertLessThan(Double(newTotal), Double(oldTotal) * 0.45)
    }

    func testMergingKeepsEveryTriangle() {
        for (id, d) in GearCatalog.all {
            var sum = 0
            for p in d.parts where p.p.count == 3 && p.s.count == 3 {
                sum += (GearMesh.partBuilder(p.t, p.s, p.q)?.idx.count ?? 0) / 3
            }
            XCTAssertEqual(Real30.plan(d).triangles, sum, id)
        }
    }

    func testMergedMaterialKeysAllExist() {
        let known: Set<String> = ["shell", "panel", "gold", "lapis", "glow", "core", "crystal", "eglass", "tip", "dome", "pearl",
                                  "graphite", "trim", "paint", "steel", "dark"]
        for (id, d) in GearCatalog.all {
            let pl = Real30.plan(d)
            for k in pl.merged.keys { XCTAssertTrue(known.contains(k), "\(id) uses unknown material \(k)") }
            for a in pl.animated { XCTAssertTrue(known.contains(a.1), "\(id) animated part uses \(a.1)") }
        }
    }

    func testBigLightPartsBecomeEnergyGlass() {
        XCTAssertEqual(Real30.materialKey("core", extent: 0.1), "eglass")
        XCTAssertEqual(Real30.materialKey("glow", extent: 0.01), "glow")
        XCTAssertEqual(Real30.materialKey("trim", extent: 0.5), "trim")
    }

    // MARK: geometry (back-face culling needs outward winding)

    func testChamferBoxIsClosedAndOutward() {
        let b = GearMesh.chamferBoxB([0.1, 0.04, 0.2])!
        XCTAssertEqual(b.idx.count / 3, 6 * 2 + 12 * 2 + 8)
        XCTAssertEqual(Real30.inwardCount(b.idx, b.pos, b.nrm), 0)
        for n in b.nrm { XCTAssertEqual(simd_length(n), 1, accuracy: 1e-4) }
        // chamfer keeps the outer size
        let xs = b.pos.map { $0.x }, zs = b.pos.map { $0.z }
        XCTAssertEqual(xs.max()! - xs.min()!, 0.1, accuracy: 1e-5)
        XCTAssertEqual(zs.max()! - zs.min()!, 0.2, accuracy: 1e-5)
    }

    func testOutwardFixesFlippedTriangles() {
        let pos: [SIMD3<Float>] = [[0, 0, 0], [1, 0, 0], [0, 1, 0]]
        let nrm: [SIMD3<Float>] = Array(repeating: [0, 0, 1], count: 3)
        XCTAssertEqual(Real30.inwardCount([0, 2, 1], pos, nrm), 1)
        let fixed = Real30.outward([0, 2, 1], pos, nrm)
        XCTAssertEqual(Real30.inwardCount(fixed, pos, nrm), 0)
        XCTAssertEqual(Set(fixed), Set([0, 1, 2]))
    }

    func testAllPrimitivesWindOutwardAfterFix() {
        for (id, d) in GearCatalog.all {
            for (k, b) in Real30.plan(d).merged {
                let fixed = Real30.outward(b.idx, b.pos, b.nrm)
                XCTAssertEqual(Real30.inwardCount(fixed, b.pos, b.nrm), 0, "\(id) \(k)")
            }
        }
    }

    func testBoxUVUsesDominantAxis() {
        let uv = Real30.boxUV([[0.16, 0.32, 0.48], [0.16, 0.32, 0.48], [0.16, 0.32, 0.48]], [[1, 0, 0], [0, 1, 0], [0, 0, 1]])
        XCTAssertEqual(uv[0].x, 3, accuracy: 1e-4); XCTAssertEqual(uv[0].y, 2, accuracy: 1e-4)   // x-facing: (z, y)
        XCTAssertEqual(uv[1].x, 1, accuracy: 1e-4); XCTAssertEqual(uv[1].y, 3, accuracy: 1e-4)   // y-facing: (x, z)
        XCTAssertEqual(uv[2].x, 1, accuracy: 1e-4); XCTAssertEqual(uv[2].y, 2, accuracy: 1e-4)   // z-facing: (x, y)
    }

    func testDetailMapsShipInTheBundle() {
        XCTAssertNotNil(Bundle.main.url(forResource: "gd_normal", withExtension: "png"))
        XCTAssertNotNil(Bundle.main.url(forResource: "gd_rough", withExtension: "png"))
    }

    // MARK: real finishes instead of toy colours

    func testToyColoursBecomeRealFinishes() {
        func hsb(_ c: UIColor) -> (CGFloat, CGFloat, CGFloat) {
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            c.getHue(&h, saturation: &s, brightness: &b, alpha: &a); return (h, s, b)
        }
        let blue = UIColor(red: 0.15, green: 0.35, blue: 1, alpha: 1)
        let body = hsb(Real30.adjust(blue, .body))
        XCTAssertLessThan(body.1, 0.4, "body saturation")
        XCTAssertLessThan(body.2, 0.62, "body brightness")
        let white = hsb(Real30.adjust(.white, .body))
        XCTAssertLessThan(white.2, 0.65, "pure white body reads as ceramic, not paper")
        let energy = hsb(Real30.adjust(blue, .energy))
        XCTAssertEqual(energy.0, hsb(blue).0, accuracy: 0.01, "energy keeps its hue")
        XCTAssertGreaterThan(energy.1, 0.7)
    }

    // MARK: HUD / menus / perf log

    func testHUDPublishesAtTwentyHertz() {
        XCTAssertEqual(Perf30.hudInterval(level: 2), 1.0 / 20, accuracy: 1e-9)
        XCTAssertEqual(Perf30.hudInterval(level: 1), 1.0 / 20, accuracy: 1e-9)
        XCTAssertEqual(Perf30.hudInterval(level: 0), 1.0 / 15, accuracy: 1e-9)
    }

    func testMenusHaveNoDriftingParticles() {
        XCTAssertEqual(Sunset29.sandCount(saver: false, reduceMotion: false), 0)
        XCTAssertEqual(Sunset29.sandCount(saver: true, reduceMotion: true), 0)
    }

    func testFrameStats() {
        var s = Perf30.FrameStats(capacity: 100)
        for _ in 0..<90 { s.add(1.0 / 60) }
        for _ in 0..<10 { s.add(0.05) }
        XCTAssertEqual(s.percentile(0.5), 1.0 / 60, accuracy: 1e-6)
        XCTAssertEqual(s.worst, 0.05, accuracy: 1e-9)
        XCTAssertEqual(s.overBudget(1.0 / 60), 0.1, accuracy: 1e-9)
        XCTAssertEqual(s.overBudget(1.0 / 30), 0.1, accuracy: 1e-9)
        // ring buffer keeps the newest samples only
        for _ in 0..<100 { s.add(1.0 / 30) }
        XCTAssertEqual(s.samples.count, 100)
        XCTAssertEqual(s.worst, 1.0 / 30, accuracy: 1e-9)
        XCTAssertTrue(s.summary(budget: 1.0 / 30).contains("p95"))
        s.add(-1); s.add(5)   // ignored
        XCTAssertEqual(s.samples.count, 100)
    }

    func testProcessStartIsReadable() {
        let t = Perf30.processStart()
        XCTAssertNotNil(t)
        if let t { XCTAssertLessThan(Date().timeIntervalSince(t), 24 * 3600) }
    }

    func testRoomLightingRule() {
        XCTAssertTrue(Realism30.wantsEnvironment(level: 2, hot: false))
        XCTAssertTrue(Realism30.wantsEnvironment(level: 1, hot: false))
        XCTAssertFalse(Realism30.wantsEnvironment(level: 0, hot: false))
        XCTAssertFalse(Realism30.wantsEnvironment(level: 2, hot: true))
        XCTAssertLessThan(Realism30.keyLight, 900)
    }

    func testPremiumTypeWeights() {
        XCTAssertEqual(Premium30.weight(.black), .bold)
        XCTAssertEqual(Premium30.weight(.heavy), .bold)
        XCTAssertEqual(Premium30.weight(.bold), .semibold)
        XCTAssertEqual(Premium30.weight(.regular), .regular)
        XCTAssertLessThanOrEqual(Premium30.corner(22), 6)
        XCTAssertEqual(Premium30.corner(3), 3)
    }

    func testMatchLoadSkipsUnusedHands() {
        // every weapon has a v3 design, so no hands model is needed for any loadout
        for b in Blaster.all { XCTAssertNotNil(GearCatalog.design(ModelLibrary.gearFor(model: b.model, gear: b.gearKey))?.muzzle, b.id) }
    }
}
