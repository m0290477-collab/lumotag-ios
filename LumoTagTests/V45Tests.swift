import RealityKit
import SwiftUI
import UIKit
import XCTest
@testable import LumoTag

/// Build 45 (owner 17:10-17:15): the Home operator's weapon grip is solved from the suit's own arm rig and the weapon's
/// grip sockets (GripRig45), the suit atlases no longer bleed black into the armour, and Galaxy Play has cinematic skies.
@MainActor
final class V45Tests: XCTestCase {
    private var allWeapons: [Weapon] { Catalog.weapons + Arsenal41.weapons }

    func testEverySuitShipsAGripRig() {
        for id in Realism42.suitIDs {
            guard let r = GripRig45.rig(id) else { return XCTFail("no grip rig for \(id)") }
            XCTAssertGreaterThan(r.recs.count, 5000, id)
            XCTAssertGreaterThan(r.L.length, 0.08, id); XCTAssertLessThan(r.L.length, 0.25, id)
            XCTAssertLessThan(abs(r.L.S.x + r.R.S.x), 0.02, "shoulders symmetric \(id)")
            guard let m = try? LMesh.load(Realism43.suitModel(id)) else { return XCTFail("suit mesh \(id)") }
            for rc in r.recs.prefix(4000) {
                XCTAssertLessThan(rc.part, m.parts.count); XCTAssertLessThan(rc.v, m.parts[rc.part].positions.count)
                XCTAssertLessThanOrEqual(rc.w0 + rc.w1, 1.001)
            }
        }
    }

    /// The Swift solver stays close to the Blender prototype that produced the owner's preview frames (within 6 cm: the
    /// Swift solver measures the handle socket on the shipped weapon mesh, the prototype on its export; the Swift
    /// result is the one the RealityKit frames check, and testEverySuitHoldsEveryWeapon holds its geometry).
    func testSolverMatchesPrototype() throws {
        #if arch(x86_64)
        throw XCTSkip("RealityKit engine (MeshResource) crashes with SIGFPE on the Intel CI Simulator; checked on the arm runner")
        #endif
        let cases: [(String, String, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, Int, SIMD3<Float>)] = [
            ("suit.default", "vex", [-0.05, 1.09, 0.38], [-0.09, 1.0877, 0.318], [0.0152, 1.163, 0.4785], 45450, [-0.0326, 1.0764, 0.3597]),
            ("suit.default", "storm", [-0.0807, 1.1068, 0.3158], [-0.1155, 1.103, 0.282], [-0.014, 1.1412, 0.4527], 45450, [-0.0597, 1.0866, 0.3243]),
            ("suit.5", "duals", [-0.02, 1.13, 0.42], [-0.0565, 1.1266, 0.3349], [0.0158, 1.076, 0.3467], 48562, [0.0015, 1.1139, 0.3824]),
        ]
        for (sid, wid, T, wR, wL, vi, vp) in cases {
            guard let rig = GripRig45.rig(sid), let wm = Models.mesh("w_" + Catalog.weapon(wid).model)?.0,
                  let suit = try? LMesh.load(Realism43.suitModel(sid)) else { return XCTFail(sid + wid) }
            let p = GripRig45.solve(rig, weapon: wm)
            let t = SIMD3<Float>(p.weapon.columns.3.x, p.weapon.columns.3.y, p.weapon.columns.3.z)
            XCTAssertLessThan(simd_distance(t, T), 0.06, "weapon place \(sid) \(wid) \(t)")
            XCTAssertLessThan(simd_distance(p.R.Wt, wR), 0.06, "right wrist \(sid) \(wid) \(p.R.Wt)")
            XCTAssertLessThan(simd_distance(p.L.Wt, wL), 0.06, "left wrist \(sid) \(wid) \(p.L.Wt)")
            let parts = GripRig45.skin(rig, suit: suit, pose: p)
            XCTAssertLessThan(simd_distance(parts[0].positions[vi], vp), 0.06, "skinned hand vertex \(sid) \(wid) \(parts[0].positions[vi])")
        }
    }

    /// Every suit holds every weapon: both hands reach their grip sockets, the weapon points forward and a little down,
    /// the right palm is on the handle, and no vertex is thrown away from the body.
    func testEverySuitHoldsEveryWeapon() throws {
        #if arch(x86_64)
        throw XCTSkip("RealityKit engine (MeshResource) crashes with SIGFPE on the Intel CI Simulator; checked on the arm runner")
        #endif
        var models: [String: LMesh] = [:]
        for w in allWeapons { if models[w.model] == nil { models[w.model] = Models.mesh("w_" + w.model)?.0 } }
        XCTAssertEqual(models.count, 8)
        for id in Realism42.suitIDs {
            guard let rig = GripRig45.rig(id), let suit = try? LMesh.load(Realism43.suitModel(id)) else { return XCTFail(id) }
            for (name, wm) in models {
                let p = GripRig45.solve(rig, weapon: wm)
                XCTAssertLessThan(p.R.reach, 1.0, "\(id) \(name) right hand reaches the handle")
                XCTAssertLessThan(p.L.reach, 1.02, "\(id) \(name) left hand reaches the support grip")
                let fwd = -SIMD3<Float>(p.weapon.columns.2.x, p.weapon.columns.2.y, p.weapon.columns.2.z)
                XCTAssertGreaterThan(fwd.z, 0.9, "\(id) \(name) barrel forward")
                XCTAssertLessThan(fwd.y, 0.0, "\(id) \(name) muzzle slightly down (ready carry)")
                XCTAssertGreaterThan(fwd.y, -0.35, "\(id) \(name) not pointing at the floor")
                // the right wrist sits just behind/beside the handle socket (palm on the grip, not floating)
                XCTAssertLessThan(simd_distance(p.R.Wt, p.rightPalm), 0.09, "\(id) \(name) right palm on the handle")
                XCTAssertLessThan(simd_distance(p.L.Wt, p.leftPalm), 0.09, "\(id) \(name) left palm on the fore-end")
                // elbows below the shoulders, hands in front of the chest
                XCTAssertLessThan(p.R.E.y, rig.R.S.y); XCTAssertLessThan(p.L.E.y, rig.L.S.y)
                XCTAssertGreaterThan(p.R.Wt.z, 0.12); XCTAssertGreaterThan(p.L.Wt.z, 0.12)
                if name == "vex" || name == "lance" {
                    let parts = GripRig45.skin(rig, suit: suit, pose: p)
                    var far = 0
                    for (pi, part) in parts.enumerated() {
                        for (vi, q) in part.positions.enumerated() where !q.x.isFinite || simd_distance(q, suit.parts[pi].positions[vi]) > 1.0 { far += 1 }
                    }
                    XCTAssertEqual(far, 0, "\(id) \(name) no vertex thrown > 1 m or NaN")
                }
            }
        }
    }

    func testCinematicSkies() {
        for w in World43.allCases {
            XCTAssertTrue(w.sky.hasPrefix("sky45_"))
            XCTAssertNotNil(Bundle.main.url(forResource: w.sky, withExtension: "jpg"), w.sky)
            XCTAssertNotNil(Bundle.main.url(forResource: w.view, withExtension: "jpg"), w.view)
            XCTAssertNotNil(Bundle.main.url(forResource: w.stars, withExtension: "png"), w.stars)
            // not the b44 near-black sky: the forward view has real brightness and colour
            guard let img = Art.ui(w.view)?.cgImage, let data = img.dataProvider?.data, let b = CFDataGetBytePtr(data) else { return XCTFail(w.view) }
            let bpp = img.bitsPerPixel / 8, n = img.width * img.height
            var sum = 0.0
            for i in stride(from: 0, to: n, by: 97) { sum += Double(b[i * bpp]) + Double(b[i * bpp + 1]) + Double(b[i * bpp + 2]) }
            let mean = sum / Double((n + 96) / 97) / 3
            XCTAssertGreaterThan(mean, 22, "\(w) sky mean brightness \(mean)")
        }
    }
}

/// RealityKit frames of the Home operator holding weapons (front, both sides, the owner's turned view), and the
/// build-44 path at the same angles for before / after.
@MainActor
final class V45ZFramesTests: XCTestCase {
    private var outDir: URL? {
        guard let d = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], !d.isEmpty else { return nil }
        let u = URL(fileURLWithPath: d); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u
    }

    private func shoot(_ id: String, _ wid: String, yaw: Float, name: String, size: CGSize = CGSize(width: 642, height: 578)) {
        guard let dir = outDir else { return }
        let c = OperatorCoordinator()
        c.yaw = yaw
        c.dragging = true
        let v = OperatorStage3D.buildView(c, spec: Suits41.spec(id), suitID: id, weapon: Catalog.weapon(wid), skin: "factory", charm: nil)
        v.environment.background = .color(UIColor(red: 0.08, green: 0.1, blue: 0.12, alpha: 1))
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        if let ws = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first { window.windowScene = ws }
        let vc = UIViewController(); window.rootViewController = vc
        v.frame = vc.view.bounds; vc.view.addSubview(v); window.isHidden = false
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        let done = expectation(description: name)
        v.snapshot(saveToHDR: false) { img in
            if let img, let data = img.jpegData(compressionQuality: 0.9) { try? data.write(to: dir.appendingPathComponent(name + ".jpg")) }
            done.fulfill()
        }
        wait(for: [done], timeout: 40)
        // free the view's GPU resources before the next shot (after ~7 ARViews the snapshots started to stall)
        c.sub?.cancel(); c.sub = nil
        v.scene.anchors.removeAll()
        v.session.pause()
        v.removeFromSuperview()
        window.rootViewController = nil
        window.isHidden = true
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    }

    func testB_HomeGrip45() {
        guard outDir != nil else { return }
        #if arch(x86_64)
        return
        #endif
        let views: [(String, Float)] = [("front", 0), ("left", -.pi / 2), ("right", .pi / 2), ("q3", 0.9), ("owner", 1.35)]
        for (id, wid) in [("suit.default", "vex"), ("suit.default", "storm"), ("suit.12", "vex"), ("suit.5", "duals"), ("suit.9", "warden"), ("suit.1", "lance")] {
            for (vn, yaw) in views where (id == "suit.default" || vn != "owner") {
                shoot(id, wid, yaw: yaw, name: "rk45_home_\(Realism42.key(id))_\(wid)_\(vn)")
            }
        }
        // before: the build-44 baked pose (same angles, same textures)
        GripRig45.enabled = false
        defer { GripRig45.enabled = true }
        for wid in ["vex", "storm"] {
            for (vn, yaw) in views { shoot("suit.default", wid, yaw: yaw, name: "rk45_old_suit_default_\(wid)_\(vn)") }
        }
    }
}
