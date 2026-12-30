import XCTest
import UIKit
import simd
@testable import LumoTag

/// Build 32: gloved first-person arms hold every weapon (owner: the gear floated with no hands).
@MainActor
final class Build32Tests: XCTestCase {

    private func arms(_ key: String) throws -> LMesh { try LMesh.load(Hands32.model(key)) }
    private func part(_ m: LMesh, _ name: String) -> LMesh.Part? { m.parts.first { $0.name == name } }

    // MARK: every weapon has its arms, with the parts the animation needs

    func testEveryWeaponHasGlovedArms() throws {
        XCTAssertGreaterThanOrEqual(Blaster.all.count, 26)
        for b in Blaster.all {
            let key = b.gearKey
            XCTAssertNotNil(GearCatalog.design(key)?.muzzle, b.id)
            XCTAssertTrue(Hands32.available(key), "no arms for \(b.id)")
            let m = try arms(key)
            XCTAssertEqual(m.kind, "hands", b.id)
            let hold = Hands32.hold(key)
            guard let r = part(m, "hand_r") else { XCTFail("right arm \(b.id)"); continue }
            XCTAssertGreaterThan(r.indices.count / 3, 1500, b.id)
            XCTAssertEqual(part(m, "hand_l") != nil, Hands32.hasSupport(hold), "support arm \(b.id) \(hold)")
            if Hands32.hasTrigger(hold) {
                guard let i0 = part(m, "idx_0"), let i1 = part(m, "idx_1") else { XCTFail("trigger finger \(b.id)"); continue }
                XCTAssertEqual(i0.positions.count, i1.positions.count, b.id)
                XCTAssertEqual(i0.indices, i1.indices, b.id)
                // the squeezed pose really moves the fingertip
                let moved = zip(i0.positions, i1.positions).map { simd_distance($0, $1) }.max() ?? 0
                XCTAssertGreaterThan(moved, 0.004, b.id)
            }
            for p in m.parts {
                XCTAssertEqual(p.material.texture, "hands_albedo", b.id)
                XCTAssertEqual(p.material.normalMap, "hands_normal", b.id)
                XCTAssertEqual(p.material.aoMap, "hao_" + key, b.id)
            }
            XCTAssertNotNil(Bundle.main.url(forResource: "hao_" + key, withExtension: "png"), b.id)
        }
    }

    func testHoldTableMatchesTheArsenal() {
        for k in Hands32.holds.keys { XCTAssertNotNil(GearCatalog.design(k), k) }
        XCTAssertEqual(Hands32.hold("w_p9"), .cup)
        XCTAssertEqual(Hands32.hold("w_ar"), .foreEnd)
        XCTAssertEqual(Hands32.hold("w_tempest"), .bow)
        XCTAssertFalse(Hands32.hasSupport(.sword))
        XCTAssertFalse(Hands32.hasTrigger(.gauntlet))
    }

    // MARK: anchored like a real FPS viewmodel

    func testArmsHoldTheGearAndLeaveThroughTheBottomEdge() throws {
        let clear = CGRect(x: 0.44, y: 0.40, width: 0.12, height: 0.20)   // the crosshair's clear zone (build 26b)
        for b in Blaster.all {
            let key = b.gearKey
            guard let d = GearCatalog.design(key) else { continue }
            let m = try arms(key)
            // the right hand touches the gear (inside its box, grown by 2 cm)
            let (gmin, gmax) = Viewmodel26.bounds(d)
            if let r = part(m, "hand_r") {
                let near = r.positions.contains { p in
                    let q = p + r.pivot
                    return all(q .> gmin - 0.02) && all(q .< gmax + 0.02)
                }
                XCTAssertTrue(near, "right hand off the gear: \(b.id)")
            }
            for aspect: Float in [2.164, 2.0, 1.778] {
                for ads: Float in [0, 1] {
                    let pl = Viewmodel26.place(d, aspect: aspect, ads: ads)
                    for name in ["hand_r", "hand_l"] {
                        guard let p = part(m, name) else { continue }
                        var onScreen = 0, below = 0, inClear = 0
                        for v in p.positions {
                            guard let s = Viewmodel26.project(pl.apply(v + p.pivot), aspect: aspect) else { continue }
                            if s.y > 1 { below += 1 }
                            if s.x > 0, s.x < 1, s.y > 0, s.y < 1 { onScreen += 1 }
                            if clear.contains(s) { inClear += 1 }
                        }
                        let tag = "\(b.id) \(name) aspect \(aspect) ads \(ads)"
                        XCTAssertGreaterThan(onScreen, 50, "arm not visible: " + tag)
                        XCTAssertGreaterThan(below, 50, "forearm does not leave through the bottom: " + tag)
                        XCTAssertEqual(inClear, 0, "arm over the crosshair: " + tag)
                    }
                }
            }
        }
    }

    // MARK: cache: built once per weapon, re-used on every switch

    func testArmsAreBuiltOncePerWeapon() {
        let c = Hands32Cache<NSObject>()
        let a1 = c.get("w_ar") { NSObject() }
        let b1 = c.get("w_p9") { NSObject() }
        let a2 = c.get("w_ar") { NSObject() }
        XCTAssertTrue(a1 === a2)
        XCTAssertFalse(a1 === b1)
        XCTAssertEqual(c.builds, 2)
        XCTAssertNil(c.get("missing") { nil })
        XCTAssertEqual(c.count, 2)
        for _ in 0..<20 { _ = c.get("w_p9") { NSObject() } }
        XCTAssertEqual(c.builds, 2)
    }

    func testMatchLoadWarmsTheArmsOfEveryHeldWeapon() {
        // the loading screen parses hg_<gear> for each weapon in the match (ModelLibrary.preloadAsync)
        for b in Blaster.all {
            let key = ModelLibrary.gearFor(model: b.model, gear: b.gearKey)
            XCTAssertNotNil(LMesh.url(Hands32.model(key)), b.id)
        }
    }

    // MARK: the hands do the reload, the gear never spins the arms around

    func testHandedReloadEndsWhereItStarts() {
        let holds: [Hands32.Hold] = [.cup, .vgrip, .foreEnd, .gauntlet, .bow, .sword]
        for h in holds {
            XCTAssertEqual(Hands32.reloadPose(h, 0), .zero, h.rawValue)
            XCTAssertEqual(Hands32.reloadPose(h, 1), .zero, h.rawValue)
            XCTAssertEqual(Hands32.supportOffset(h, 0).0, .zero, h.rawValue)
            XCTAssertEqual(Hands32.supportOffset(h, 1).0, .zero, h.rawValue)
            var maxTurn: Float = 0
            for i in 0...100 {
                let p = Hands32.reloadPose(h, Float(i) / 100, sign: -1, amp: 1.4)
                maxTurn = max(maxTurn, abs(p.roll), abs(p.pitch), abs(p.yaw))
            }
            XCTAssertLessThan(maxTurn, 0.85, "no full spins with hands on it: \(h)")
            if Hands32.hasSupport(h) {
                // the support hand leaves (out of view, under the bottom edge) and comes back to seat the cell
                XCTAssertLessThan(Hands32.supportOffset(h, 0.32).0.y, -0.15, h.rawValue)
                XCTAssertLessThan(simd_length(Hands32.supportOffset(h, 0.62).0), 0.12, h.rawValue)
            } else {
                XCTAssertEqual(Hands32.supportOffset(h, 0.5).0, .zero, h.rawValue)
            }
        }
    }

    func testReloadSoundsFollowTheHands() {
        for n in 0...6 {
            let t = Hands32.cueTimes(count: n)
            XCTAssertEqual(t.count, n)
            for (a, b) in zip(t, t.dropFirst()) { XCTAssertLessThan(a, b) }
            XCTAssertTrue(t.allSatisfy { $0 > 0 && $0 < 1 })
        }
        // every weapon's own foley is kept (only re-timed)
        for b in Blaster.all { XCTAssertFalse(Reload28.cues(Reload28.style(for: b.id)).isEmpty, b.id) }
    }

    func testSpinningEmotesTurnTheGearNotTheArms() {
        XCTAssertTrue(Hands32.spinsGear(.twirl))
        XCTAssertTrue(Hands32.spinsGear(.juggle))
        XCTAssertTrue(Hands32.spinsGear(.tossCatch))
        XCTAssertFalse(Hands32.spinsGear(.salute))
        XCTAssertFalse(Hands32.spinsGear(.aimPose))
    }

    // MARK: aiming brings the weapon toward the centre (never over the crosshair: Build26Tests)

    func testAimingBringsTheWeaponInward() {
        for b in Blaster.all {
            guard let d = GearCatalog.design(b.gearKey) else { continue }
            let hip = Viewmodel26.screenBox(d, aspect: 2.164, ads: 0)
            let ads = Viewmodel26.screenBox(d, aspect: 2.164, ads: 1)
            XCTAssertLessThan(ads.minX, hip.minX - 0.04, b.id)
            XCTAssertLessThan(ads.minY, hip.minY, b.id)
        }
    }

    // MARK: performance budget (build 30 gains kept)

    func testArmsStayLight() throws {
        var total = 0
        for b in Blaster.all {
            let key = b.gearKey
            let m = try arms(key)
            let tris = m.triangleCount
            XCTAssertLessThan(tris, 9500, b.id)
            XCTAssertLessThanOrEqual(m.parts.count, 4, b.id)          // at most 4 draw entities per arm set
            if let u = LMesh.url(Hands32.model(key)), let size = try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                XCTAssertLessThan(size, 400_000, b.id)
                total += size
            }
            if let u = Bundle.main.url(forResource: "hao_" + key, withExtension: "png"), let img = UIImage(contentsOfFile: u.path) {
                XCTAssertLessThanOrEqual(Double(img.size.width * img.scale), 256, b.id)
            }
        }
        XCTAssertLessThan(total, 8_000_000)
        // shared glove maps: albedo / normal at most 1024, roughness at most 512
        for (n, ext, mx) in [("hands_albedo", "jpg", 1024.0), ("hands_normal", "jpg", 1024.0), ("hands_rough", "png", 512.0)] {
            guard let u = Bundle.main.url(forResource: n, withExtension: ext), let img = UIImage(contentsOfFile: u.path) else { XCTFail(n); continue }
            XCTAssertLessThanOrEqual(Double(img.size.width * img.scale), mx, n)
        }
        XCTAssertEqual(Perf30.handsSuffix(0), "")
        XCTAssertEqual(Perf30.handsSuffix(4160), " · hands 4.2k tri")
    }
}
