import XCTest
import SwiftUI
import simd
@testable import LumoTag

final class Build22Tests: XCTestCase {

    // MARK: 1) every charm / medal has its own real artwork (owner: Winged Bull showed a generic black shield)

    func testEveryCharmHasItsOwnDistinctArt() {
        let charms = ProCatalog.allCharms
        XCTAssertEqual(charms.count, 26)
        var sigs: [String: String] = [:]
        for c in charms {
            let art = EmblemArt.id(for: c)
            guard let d = EmblemArt.design(art) else { XCTFail("\(c.id) has no artwork"); continue }
            XCTAssertFalse(d.fills.isEmpty, "\(c.id) has an empty silhouette")
            XCTAssertGreaterThan(d.bounds.width, 0.8, "\(c.id) art too small")
            XCTAssertGreaterThan(d.bounds.height, 0.8, "\(c.id) art too small")
            XCTAssertTrue(EmblemArt.charmIDs.contains(art), "\(c.id) art id \(art) not in the charm list")
            if let other = sigs[d.signature] { XCTFail("\(c.id) has the same art as \(other)") }
            sigs[d.signature] = c.id
        }
        XCTAssertEqual(Set(charms.map { EmblemArt.id(for: $0) }).count, 26, "two charms share an art id")
    }

    func testWingedBullIsALamassuNotAShield() {
        let bull = ProCatalog.charm(id: "wingedbull")!
        XCTAssertEqual(EmblemArt.id(for: bull), "wingedbull")
        let d = EmblemArt.design("wingedbull")!
        // body, four legs, chest, neck, head, beard, crown, crown rim, wing, tail, tuft
        XCTAssertGreaterThanOrEqual(d.fills.count, 14)
        XCTAssertGreaterThanOrEqual(d.lines.count, 8, "feathers / beard / horns are engraved")
        // wider than tall (a walking animal), wing reaches higher than the crown
        XCTAssertGreaterThan(d.bounds.width, d.bounds.height * 0.8)
        XCTAssertLessThan(d.fills.flatMap { $0 }.map(\.y).min()!, -0.85, "the wing tip rises above the crown")
    }

    /// No SF Symbol placeholder left anywhere a catalogue item draws its picture: charms, hit effects, Pro effects and
    /// avatars all resolve to a drawn design; finishes / tracers / frames / backgrounds were already drawn.
    func testCatalogueHasNoPlaceholderArt() {
        var checked = 0
        var items = StoreCatalog.charms + StoreCatalog.proCharms + StoreCatalog.effects + StoreCatalog.proEffects + StoreCatalog.looks(.avatar)
        items += StoreCatalog.proSets
        for it in items {
            switch it.kind {
            case .charm(let c): XCTAssertTrue(EmblemArt.has(EmblemArt.id(for: c)), it.id); checked += 1
            case .effect(let e): XCTAssertTrue(EmblemArt.has(EmblemArt.id(for: e)), it.id); checked += 1
            case .proEffect(let p): XCTAssertTrue(EmblemArt.has(EmblemArt.id(fx: p)), it.id); checked += 1
            case .proSet(let p):
                // the set's charm (shown in Try it's parts strip and on the gun)
                XCTAssertTrue(EmblemArt.has(EmblemArt.id(for: ProCatalog.charm(p))), it.id); checked += 1
            case .look(let l):
                guard let art = EmblemArt.id(avatar: l) else { XCTFail("avatar \(l.id) has no art id"); continue }
                XCTAssertTrue(EmblemArt.has(art), l.id); checked += 1
            default: break
            }
        }
        XCTAssertEqual(checked, 6 + 10 + 4 + 10 + LookCatalog.avatars.count + 10)
        // every effect / fx / avatar design differs from the others of its kind
        let eff = TagEffect.allCases.map { EmblemArt.design(EmblemArt.id(for: $0))!.signature }
        XCTAssertEqual(Set(eff).count, eff.count)
        let fx = ProCatalog.fx.map { EmblemArt.design(EmblemArt.id(fx: $0))!.signature }
        XCTAssertEqual(Set(fx).count, fx.count)
        let av = LookCatalog.avatars.compactMap { EmblemArt.id(avatar: $0) }
        XCTAssertEqual(Set(av).count, av.count)
    }

    func testCharmMeshesAreValidAndCoverTheSilhouette() {
        for art in EmblemArt.charmIDs {
            let d = EmblemArt.design(art)!
            let m = EmblemMesh.extrude(d, scale: 0.01, depth: 0.003)
            XCTAssertFalse(m.indices.isEmpty, art)
            XCTAssertEqual(m.indices.count % 3, 0, art)
            XCTAssertEqual(m.positions.count, m.normals.count, art)
            XCTAssertTrue(m.indices.allSatisfy { Int($0) < m.positions.count }, art)
            XCTAssertTrue(m.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, art)
            // the triangles of each piece cover the piece's area (ear clipping lost nothing)
            for poly in d.fills {
                var area: CGFloat = 0
                for i in poly.indices { let a = poly[i], b = poly[(i + 1) % poly.count]; area += a.x * b.y - b.x * a.y }
                area = abs(area) / 2
                let t = EmblemMesh.triangulate(poly)
                var tri: CGFloat = 0
                var k = 0
                while k + 2 < t.count {
                    let a = poly[t[k]], b = poly[t[k + 1]], c = poly[t[k + 2]]
                    tri += abs((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)) / 2
                    k += 3
                }
                XCTAssertEqual(tri, area, accuracy: max(0.002, area * 0.02), "\(art) piece not fully triangulated")
            }
        }
    }

    // MARK: 2) charm close-up frames the whole gun + charm on every iPhone (landscape)

    func testCharmCloseUpFitsGunAndCharmWithMargin() {
        // weapon boxes (metres) from pistol to sniper; the slot as CharmMount puts it
        let guns: [(SIMD3<Float>, SIMD3<Float>)] = [
            ([-0.02, -0.08, -0.11], [0.02, 0.07, 0.11]),   // pistol
            ([-0.03, -0.1, -0.3], [0.03, 0.1, 0.3]),       // smg
            ([-0.03, -0.12, -0.42], [0.03, 0.1, 0.42]),    // rifle
            ([-0.035, -0.12, -0.62], [0.035, 0.12, 0.62]), // sniper
        ]
        // screen aspects: 16e, 17, 17 Pro, 17 Pro Max (landscape), full-screen Try it and the Store panel
        let aspects: [Float] = [844.0 / 390, 874.0 / 402, 956.0 / 440, 932.0 / 430, 1.15]
        for (lo, hi) in guns {
            let len = hi.z - lo.z
            let r = CharmMount.radius(length: len)
            let slot = CharmMount.point(min: lo, max: hi)
            let box = CloseUpFit.box(gunMin: lo, gunMax: hi, slot: slot, radius: r)
            XCTAssertLessThan(box.0.y, slot.y - r * 3, "the charm hangs inside the framed box")
            let size = box.1 - box.0
            for a in aspects {
                let k = CloseUpFit.scale(size: size, fovY: 28, distance: 1.3, aspect: a)
                XCTAssertTrue(CloseUpFit.fits(size: size, k: k, fovY: 28, distance: 1.25, aspect: a, margin: 0.06), "len \(len) aspect \(a)")
                // and it is a close-up, not a speck: the gun takes at least 40% of the width or 40% of the height
                let visH = 2 * 1.25 * tan(28 * Float.pi / 360)
                XCTAssertTrue(size.z * k > visH * a * 0.4 || size.y * k > visH * 0.4, "too small: len \(len) aspect \(a)")
            }
        }
    }

    // MARK: 3) Try-it auto-aim: locks, leads, lands, damages, destroys, respawns

    private func flight(_ p: SIMD3<Float>) -> Double { Double(simd_length(p)) / (120 * 0.3) }

    func testAutoAimEveryRoundLandsAndDronesDie() {
        var sim = RangeSim()
        var shots = 0, hits = 0, kills = 0, misses = 0, respawns = 0
        var t = 0.0
        while t < TryItSession.seconds {
            for e in sim.step(1.0 / 30, fwd: [0, 0, -1], flight: flight) {
                switch e {
                case .shot: shots += 1
                case .hit(let i, let p, let kill):
                    hits += 1
                    if kill { kills += 1 }
                    XCTAssertLessThanOrEqual(simd_distance(p, sim.position(i, at: sim.clock)), RangeSim.radius + 0.05)
                case .miss: misses += 1
                case .respawn: respawns += 1
                }
            }
            t += 1.0 / 30
        }
        XCTAssertEqual(misses, 0, "a round went off target")
        XCTAssertEqual(sim.stats.shots, shots)
        XCTAssertEqual(sim.stats.hits, hits)
        XCTAssertEqual(sim.stats.kills, kills)
        XCTAssertGreaterThanOrEqual(hits, shots - RangeSim.hpPerDrone, "only the last rounds may still be flying")
        XCTAssertGreaterThanOrEqual(kills, 8, "drones must be destroyed several times in 15 s")
        XCTAssertGreaterThanOrEqual(respawns, kills - 3)
    }

    func testLeadAimHitsWhereNaiveAimWouldMiss() {
        var sim = RangeSim()
        sim.clock = 1.7
        let slow: (SIMD3<Float>) -> Double = { p in Double(simd_length(p)) / 1.5 }   // very slow round: ~1.7 s
        for i in sim.drones.indices {
            let l = sim.lead(i, flight: slow)
            XCTAssertLessThan(simd_distance(l.point, sim.position(i, at: l.arrive)), 0.02, "lead point is where the drone will be")
        }
        // the drone moves more than a hit radius in that time, so aiming at "now" would miss
        let now = sim.position(0, at: sim.clock)
        let later = sim.position(0, at: sim.lead(0, flight: slow).arrive)
        XCTAssertGreaterThan(simd_distance(now, later), RangeSim.radius * 0.5)
    }

    func testNoOverkillAndLockMovesOnAfterAKill() {
        var sim = RangeSim()
        var firstLock: Int?
        var killedFirst = false
        var lockAfter: Int?
        for _ in 0..<200 {
            let ev = sim.step(1.0 / 30, fwd: [0, 0, -1], flight: flight)
            if firstLock == nil { firstLock = sim.lock }
            for i in sim.drones.indices {
                XCTAssertLessThanOrEqual(sim.inFlight(i), max(0, sim.drones[i].hp), "more rounds in flight than the drone needs")
            }
            if ev.contains(where: { if case .hit(let i, _, true) = $0 { return i == firstLock }; return false }) { killedFirst = true }
            if killedFirst, lockAfter == nil, let l = sim.lock { lockAfter = l }
        }
        XCTAssertTrue(killedFirst)
        XCTAssertNotNil(lockAfter)
        XCTAssertNotEqual(lockAfter, firstLock, "after a kill the lock moves to another drone")
    }

    func testRespawnedDroneIsNotHitByOldRounds() {
        var sim = RangeSim()
        sim.drones[0].hp = 1
        _ = sim.fire(at: 0, flight: flight)
        _ = sim.fire(at: 0, flight: flight)  // a second round flying at a drone that will be dead
        sim.auto = false
        var hits = 0, misses = 0
        for _ in 0..<30 { for e in sim.step(1.0 / 30, fwd: [0, 0, -1], flight: flight) { if case .hit = e { hits += 1 }; if case .miss = e { misses += 1 } } }
        XCTAssertEqual(hits, 1)
        XCTAssertEqual(misses, 1)
        XCTAssertEqual(sim.stats.kills, 1)
    }

    func testAimMathPointsAtTarget() {
        let from = SIMD3<Float>(0, 0, 0)
        for to in [SIMD3<Float>(-0.8, -0.12, -2.5), [0.9, -0.28, -2.3], [0.1, 0.22, -3.0], [2, 1, 1]] {
            let a = AimMath.yawPitch(from: from, to: to)
            let f = AimMath.forward(yaw: a.yaw, pitch: a.pitch)
            XCTAssertGreaterThan(simd_dot(f, simd_normalize(to - from)), 0.9999)
        }
        // shortest way round the ±π seam
        let y = AimMath.approach(3.0, -3.0, rate: 100, dt: 1)
        XCTAssertGreaterThan(y, 3.0)
    }

    // MARK: 4) Try finished panel stats, 15 s

    func testTryStatsAndDuration() {
        XCTAssertEqual(TryItSession.seconds, 15)
        XCTAssertEqual(TryStats().accuracy, 0)
        XCTAssertEqual(TryStats(shots: 27, hits: 27, kills: 9).accuracy, 100)
        XCTAssertEqual(TryStats(shots: 3, hits: 2, kills: 0).accuracy, 67)
        var sim = RangeSim()
        var t = 0.0
        while t < TryItSession.seconds { _ = sim.step(0.05, fwd: [0, 0, -1], flight: flight); t += 0.05 }
        XCTAssertGreaterThan(sim.stats.hits, 20)
        XCTAssertGreaterThan(sim.stats.kills, 7)
        XCTAssertGreaterThan(sim.stats.accuracy, 90)
    }

    // MARK: 5) Pro set Try it shows every part, the charm included

    func testProSetTryShowsEveryPart() {
        let st = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.b22.\(UUID().uuidString)")!)
        for p in ProCatalog.sets {
            let c = TryConfig.make(StoreItem(kind: .proSet(p)))
            let spec = StudioPreview.spec(c, store: st)
            XCTAssertEqual(c.mode, .range)
            XCTAssertEqual(spec.finish?.id, p.finishID, p.key)
            XCTAssertEqual(spec.tracer.id, p.tracerID, p.key)
            XCTAssertNotNil(spec.proEffect, p.key)
            XCTAssertNotNil(spec.muzzle, p.key)
            XCTAssertEqual(spec.charm?.id, ProCatalog.charm(p).id, p.key)
            XCTAssertTrue(EmblemArt.has(EmblemArt.id(for: spec.charm!)), p.key)
        }
    }

    // MARK: 6) drawing works off the main 3D path (texture for the 3D charm faces)

    func testEmblemTextureRendersWithInkInside() throws {
        guard let cg = EmblemTexture.image(art: "wingedbull", hex: 0x8A7CFF, size: 64) else { return XCTFail("no image") }
        XCTAssertEqual(cg.width, 64)
        // centre row has opaque pixels, the corner is transparent
        let ctx = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 256, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 64, height: 64))
        let px = ctx.data!.assumingMemoryBound(to: UInt8.self)
        var opaque = 0
        for x in 0..<64 { if px[(32 * 64 + x) * 4 + 3] > 200 { opaque += 1 } }
        XCTAssertGreaterThan(opaque, 10)
        XCTAssertEqual(px[3], 0)
    }
}
