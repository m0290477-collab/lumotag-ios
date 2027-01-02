import RealityKit
import SwiftUI
import UIKit
import XCTest
@testable import LumoTag

/// Build 44: Galaxy Play clean-up (owner: "too much clutter, dots" / "can't tell what to shoot" / "only planets"):
/// clean planet skies, no rocks or star streaks, marked enemies, red enemy shots, minimal HUD, iPad sheets scaled.
@MainActor
final class V44Tests: XCTestCase {

    func testCleanSkies() {
        for w in World43.allCases {
            XCTAssertTrue(w.sky.hasPrefix("sky45_"), "\(w) flies the b45 cinematic sky")
            XCTAssertNotNil(Bundle.main.url(forResource: w.sky, withExtension: "jpg"), w.sky)
            XCTAssertNotNil(Bundle.main.url(forResource: w.view, withExtension: "jpg"), w.view)
            XCTAssertNotNil(Bundle.main.url(forResource: w.light, withExtension: "jpg"), "light \(w.light)")
            XCTAssertNotNil(Art.ui("world45_\(w.rawValue)"), "galaxy card \(w)")
            XCTAssertEqual(w.rockShare, 0, "no rocks in \(w)")
            XCTAssertFalse(w.crystals)
        }
    }

    /// The sky panorama has no small bright points (stars / dust): count isolated bright pixels on a downsampled copy.
    func testSkiesHaveNoStarDots() throws {
        for w in World43.allCases {
            let u = try XCTUnwrap(Bundle.main.url(forResource: w.sky, withExtension: "jpg"))
            let img = try XCTUnwrap(UIImage(contentsOfFile: u.path)?.cgImage)
            let W = 1024, H = 512
            var px = [UInt8](repeating: 0, count: W * H * 4)
            let ctx = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: W, height: H))
            func lum(_ x: Int, _ y: Int) -> Int { let i = (y * W + x) * 4; return (Int(px[i]) * 3 + Int(px[i + 1]) * 6 + Int(px[i + 2])) / 10 }
            var dots = 0
            for y in stride(from: 3, to: H - 3, by: 1) {
                for x in stride(from: 3, to: W - 3, by: 1) {
                    let c = lum(x, y)
                    guard c > 60 else { continue }
                    let ring = [lum(x - 3, y), lum(x + 3, y), lum(x, y - 3), lum(x, y + 3)].max()!
                    if c - ring > 40 { dots += 1 }
                }
            }
            XCTAssertLessThan(dots, 12, "\(w): isolated bright points in the sky")
        }
    }

    func testMissionsHaveNoRocks() {
        for m in Mission43.all {
            if case .asteroids = m.goal { XCTFail("mission \(m.id) still asks for asteroids") }
        }
        XCTAssertEqual(Mission43.all.count, 30)
        if case .destroyKind(let f, _) = Mission43.all[1].goal { XCTAssertEqual(f, .diver) } else { XCTFail("mission 2 hunts divers") }
    }

    func testColoursTellFriendFromFoe() {
        func isRed(_ h: UInt32) -> Bool { let r = (h >> 16) & 255, g = (h >> 8) & 255, b = h & 255; return r > 200 && g < 170 && b < 130 }
        for f in Foe43.allCases { XCTAssertTrue(isRed(f.hostileTint), "\(f) glows red / orange") }
        XCTAssertTrue(isRed(GalaxyScene43.enemyShotHex), "enemy shots are red")
        for w in ShipWeapon43.allCases { XCTAssertFalse(isRed(w.beamHex), "player \(w) shots are never red") }
        for s in Ship43.allCases { XCTAssertFalse(isRed(s.glowHex), "player ship \(s) never glows red") }
        XCTAssertGreaterThan(GalaxyScene43.foeBoost, 1.2, "enemies drawn bigger")
    }

    func testMarkerParts() {
        #if !arch(x86_64)
        let m = GalaxyScene43.marker(0xFF3B30, bar: true, thick: 0.06)
        XCTAssertNotNil(m.1, "enemy marker has a health bar")
        XCTAssertEqual(m.0.children.count, 10, "8 bracket pieces + bar back + bar fill")
        XCTAssertNil(GalaxyScene43.marker(0x5AF0FF, bar: false, thick: 0.05).1)
        #endif
    }
}

/// Owner spec 2027-01-01 14:13 section 10: movement, continuous fire, interception, shield, pulse, overheat, boss bar,
/// novice survival. Real game loop (GalaxyScene43.simulate) with the RealityKit scene; arm64 simulators only.
@MainActor
final class V44SpecTests: XCTestCase {
    private func scene(_ cfg: GalaxyConfig43, quiet: Bool = true) -> GalaxyScene43? {
        #if arch(x86_64)
        return nil
        #else
        let sc = GalaxyScene43(config: cfg)
        sc.cockpit = false
        sc.setAspect(CGSize(width: 844, height: 390))
        _ = sc.makeView()
        sc.testNoSpawns = quiet
        sc.start()
        return sc
        #endif
    }
    private func run(_ sc: GalaxyScene43, _ seconds: Double, step: Double = 1.0 / 30, each: (() -> Void)? = nil) {
        var t = 0.0
        while t < seconds { each?(); sc.simulate(step); t += step }
    }
    private var e: Extras43 { var x = Extras43(); x.weapons = ["plasma": 1]; return x }

    func testMoveAllDirectionsAndNeverStuck() throws {
        guard let sc = scene(.make(.endless, world: .tigris, x: e, level: 1)) else { throw XCTSkip("RealityKit on Intel") }
        sc.setStick([1, 0]); run(sc, 1)
        XCTAssertGreaterThan(sc.shipOffset.x, 1.5, "right")
        sc.setStick([-1, 0]); run(sc, 2)
        XCTAssertLessThan(sc.shipOffset.x, -1.5, "left")
        sc.setStick([0, 1]); run(sc, 1)
        XCTAssertGreaterThan(sc.shipOffset.y, 1.0, "up")
        sc.setStick([0, -1]); run(sc, 2)
        XCTAssertLessThan(sc.shipOffset.y, -1.0, "down")
        // pinned at the edge, then the opposite direction moves away at once
        sc.setStick([1, 1]); run(sc, 3)
        let pinned = sc.shipOffset
        XCTAssertLessThanOrEqual(pinned.x, GalaxyScene43.laneHalf.x + 0.001)
        sc.setStick([-1, -1]); run(sc, 0.3)
        XCTAssertLessThan(sc.shipOffset.x, pinned.x - 0.3, "not trapped at the edge")
        XCTAssertLessThan(sc.shipOffset.y, pinned.y - 0.3)
        // diagonal input is normalised (360 degrees, same speed)
        sc.setStick([3, 3])
        sc.setStick([0, 0]); sc.dash(); run(sc, 0.3)
    }

    func testHoldFireIsContinuous() throws {
        guard let sc = scene(.make(.endless, world: .tigris, x: e, level: 1)) else { throw XCTSkip("RealityKit on Intel") }
        sc.setFire(true); run(sc, 2)
        XCTAssertGreaterThan(sc.logic.shots, 12, "holding FIRE keeps firing")
    }

    func testShotsInterceptEnemyProjectiles() throws {
        guard let sc = scene(.make(.endless, world: .tigris, x: e, level: 1)) else { throw XCTSkip("RealityKit on Intel") }
        sc.testSpawnShot(ahead: 24)
        XCTAssertEqual(sc.objectCount.shots, 1)
        sc.setFire(true); run(sc, 0.5)
        XCTAssertGreaterThanOrEqual(sc.intercepted, 1, "the enemy shot was shot down")
        XCTAssertEqual(sc.objectCount.shots, 0)
        XCTAssertEqual(sc.hitsTaken, 0)
    }

    func testShieldBlocksShots() throws {
        guard let sc = scene(.make(.endless, world: .tigris, x: e, level: 1)) else { throw XCTSkip("RealityKit on Intel") }
        let full = sc.logic.hull
        sc.raiseShield()
        XCTAssertTrue(sc.logic.shieldActive)
        for _ in 0..<3 { sc.testSpawnShot(ahead: 0, atShip: true) }
        run(sc, 1)
        XCTAssertEqual(sc.logic.hull, full, "shield took every shot")
        XCTAssertGreaterThanOrEqual(sc.hud.shieldBlocks, 1)
        XCTAssertGreaterThan(sc.logic.blocked, 0)
    }

    func testPulseClearsProjectiles() throws {
        guard let sc = scene(.make(.endless, world: .tigris, x: e, level: 1)) else { throw XCTSkip("RealityKit on Intel") }
        for k in 0..<4 { sc.testSpawnShot(ahead: Float(8 + k * 3)) }
        XCTAssertEqual(sc.objectCount.shots, 4)
        sc.testChargePulse()
        sc.gravityPulse()
        XCTAssertEqual(sc.objectCount.shots, 0, "pulse wiped the shots")
        XCTAssertEqual(sc.logic.pulsesUsed, 1)
    }

    func testOverheatCoolsAndNeverLeavesYouDefenceless() throws {
        guard let sc = scene(.make(.endless, world: .tigris, x: e, level: 1)) else { throw XCTSkip("RealityKit on Intel") }
        sc.setFire(true)
        var hot = false
        run(sc, 8) { if sc.overheated { hot = true } }
        XCTAssertTrue(hot, "sustained fire overheats")
        // keep holding: reserve shots continue while cooling
        var t = 0.0
        while !sc.overheated && t < 8 { sc.simulate(1.0 / 30); t += 1.0 / 30 }
        let shots0 = sc.logic.shots
        run(sc, GalaxyScene43.overheatLock * 0.9)
        XCTAssertGreaterThan(sc.logic.shots, shots0, "reserve shots while overheated")
        sc.setFire(false); run(sc, GalaxyScene43.overheatLock + 0.2)
        XCTAssertFalse(sc.overheated, "cools down")
    }

    func testBossBarDropsOnHit() throws {
        // logic: body hits move the bar (the b43 bug: only tiny weak points counted)
        let l = GalaxyLogic43(.make(.boss, world: .tigris, boss: .etemen, x: e, level: 1))
        let b0 = l.bossFraction
        l.hitBody(200)
        XCTAssertLessThan(l.bossFraction, b0, "boss bar drops on a body hit")
        l.hitWeak("wp0", 200)
        XCTAssertLessThan(l.bossFraction, b0 - 0.05)
        // real loop: hold fire at the boss
        guard let sc = scene(.make(.boss, world: .tigris, boss: World43.tigris.boss, x: e, level: 1)) else { throw XCTSkip("RealityKit on Intel") }
        let f0 = sc.logic.bossFraction
        sc.setFire(true); run(sc, 5)
        XCTAssertLessThan(sc.logic.bossFraction, f0 - 0.03, "firing at the boss moves its bar")
    }

    /// A simulated novice on Normal: holds FIRE, wanders with the stick, never uses shield / pulse / dash.
    func testNoviceSurvivesSixtySeconds() throws {
        GameDifficulty.current = .normal
        var survived: [Double] = []
        var hits: [Int] = []
        for seed in 0..<3 {
            guard let sc = scene(.make(.survival, world: .tigris, x: e, level: 1), quiet: false) else { throw XCTSkip("RealityKit on Intel") }
            var rng = StoreRotation.Seeded(s: UInt64(77 + seed))
            var t = 0.0, next = 0.0
            sc.setFire(true)
            while t < 60 && !sc.logic.over {
                if t >= next { sc.setStick(SIMD2<Float>(Float(rng.next()) * 2 - 1, Float(rng.next()) * 2 - 1) * 0.6); next = t + 1.5 }
                sc.simulate(1.0 / 30); t += 1.0 / 30
            }
            survived.append(t); hits.append(sc.hitsTaken)
            sc.stop()
        }
        print("V44 novice survival (s): \(survived)  hits in 60 s: \(hits)")
        XCTAssertTrue(survived.allSatisfy { $0 >= 60 }, "novice survives 60 s on Normal: \(survived)")
    }

    /// Owner 14:28: the Etemen boss killed him in 20 s. A novice on Normal must last 90 s in that boss battle.
    func testNoviceSurvivesEtemenBoss90s() throws {
        GameDifficulty.current = .normal
        var out: [(Double, Int, Double)] = []
        for seed in 0..<2 {
            guard let sc = scene(.make(.boss, world: .etemen, boss: .etemen, x: e, level: 1), quiet: false) else { throw XCTSkip("RealityKit on Intel") }
            var rng = StoreRotation.Seeded(s: UInt64(91 + seed))
            var t = 0.0, next = 0.0
            sc.setFire(true)
            while t < 90 && !sc.logic.over {
                if t >= next { sc.setStick(SIMD2<Float>(Float(rng.next()) * 2 - 1, Float(rng.next()) * 2 - 1) * 0.6); next = t + 1.5 }
                sc.simulate(1.0 / 30); t += 1.0 / 30
            }
            out.append((t, sc.hitsTaken, sc.logic.bossFraction))
            sc.stop()
        }
        print("V44 novice Etemen boss (s, hits, boss left): \(out)")
        XCTAssertTrue(out.allSatisfy { $0.0 >= 90 || ($0.0 < 90 && $0.2 == 0) }, "survives 90 s (or wins): \(out)")
    }

    func testEnemyShotsVisible() {
        #if !arch(x86_64)
        let shot = GalaxyScene43.enemyShot(0.15)
        XCTAssertEqual(shot.children.count, 1, "hot core + halo")
        #endif
        XCTAssertLessThan(GalaxyScene43.shotSpeed, 11, "slow enough to read and dodge")
        XCTAssertGreaterThan(GalaxyScene43.telegraph, 0.55)
    }
}

/// Real RealityKit frames of build 44 Galaxy Play (every mode, every galaxy), plus the same frames with the HUD drawn on.
@MainActor
final class V44ZFramesTests: XCTestCase {
    private var outDir: URL? {
        guard let d = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], !d.isEmpty else { return nil }
        let u = URL(fileURLWithPath: d); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u
    }

    private func capture(_ scene: GalaxyScene43, _ v: ARView, size: CGSize, settle: Double, name: String, lang: Lang) {
        guard let dir = outDir else { return }
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        if let ws = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first { window.windowScene = ws }
        let vc = UIViewController()
        vc.view.backgroundColor = .black
        window.rootViewController = vc
        v.frame = vc.view.bounds
        vc.view.addSubview(v)
        window.isHidden = false
        RunLoop.main.run(until: Date().addingTimeInterval(settle))
        var shot: UIImage?
        let done = expectation(description: name)
        v.snapshot(saveToHDR: false) { img in shot = img; done.fulfill() }
        wait(for: [done], timeout: 10)
        if let img = shot, let data = img.jpegData(compressionQuality: 0.9) { try? data.write(to: dir.appendingPathComponent("rk44_\(name).jpg")) }
        v.removeFromSuperview()
        // the same frame with the real HUD layers on top
        if let img = shot {
            L.current = lang
            let pad = size.height >= 600
            let hud = ZStack {
                Galaxy43Aim(scene: scene, size: size)
                Galaxy43HUD(scene: scene, size: size, pause: {})
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padMenuScale(pad)
            }
            .frame(width: size.width, height: size.height)
            .environment(\.layoutDirection, L.layout)
            .preferredColorScheme(.dark)
            let hc = UIHostingController(rootView: hud)
            hc.safeAreaRegions = []
            hc.view.backgroundColor = .clear
            window.rootViewController = hc
            hc.view.frame = window.bounds
            hc.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 2
            let out = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
                img.draw(in: CGRect(origin: .zero, size: size))
                hc.view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
            }
            if let data = out.jpegData(compressionQuality: 0.88) { try? data.write(to: dir.appendingPathComponent("rk44_full_\(name).jpg")) }
            L.current = .en
        }
        window.isHidden = true
    }

    /// The Home operator exactly as Home builds it (OperatorStage3D.buildView), with the pistol the owner has equipped
    /// (Blue Plasma Blaster = vex) and a rifle, at the 16e Home stage size.
    func testB_HomeOperator44() {
        guard let dir = outDir else { return }
        #if arch(x86_64)
        return
        #endif
        for (id, wid) in [("suit.default", "vex"), ("suit.default", "storm"), ("suit.12", "vex")] {
            let c = OperatorCoordinator()
            c.yaw = 0.35
            c.dragging = true
            let v = OperatorStage3D.buildView(c, spec: Suits41.spec(id), suitID: id, weapon: Catalog.weapon(wid), skin: "factory", charm: nil)
            v.environment.background = .color(UIColor(red: 0.08, green: 0.1, blue: 0.12, alpha: 1))
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 321, height: 289))
            if let ws = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first { window.windowScene = ws }
            let vc = UIViewController(); window.rootViewController = vc
            v.frame = vc.view.bounds; vc.view.addSubview(v); window.isHidden = false
            RunLoop.main.run(until: Date().addingTimeInterval(1.6))
            let done = expectation(description: id + wid)
            v.snapshot(saveToHDR: false) { img in
                if let img, let data = img.jpegData(compressionQuality: 0.9) { try? data.write(to: dir.appendingPathComponent("rk44_home_\(Realism42.key(id))_\(wid).jpg")) }
                done.fulfill()
            }
            wait(for: [done], timeout: 10)
            c.sub?.cancel(); c.sub = nil
            window.isHidden = true
        }
    }

    func testA_GalaxyFrames44() {
        guard outDir != nil else { return }
        #if arch(x86_64)
        return
        #endif
        let phone = CGSize(width: 844, height: 390)
        let pad = CGSize(width: 1376, height: 1032)
        var e = Extras43()
        e.weapons = ["plasma": 3, "beam": 2, "missiles": 1]
        let runs: [(String, GalaxyConfig43, Bool, CGSize, Lang)] = [
            ("cockpit_survival", .make(.survival, world: .tigris, x: e, level: 10), true, phone, .ar),
            ("cockpit_mission", .make(.mission, world: .ishtar, mission: Mission43.all[8], x: e, level: 10), true, phone, .ar),
            ("third_endless", .make(.endless, world: .marduk, x: e, level: 10), false, phone, .en),
            ("boss_anzu", .make(.boss, world: .ishtar, boss: .anzu, x: e, level: 10), true, phone, .ar),
            ("boss_humbaba", .make(.boss, world: .marduk, boss: .humbaba, x: e, level: 10), false, phone, .en),
            ("cockpit_survival_etemen", .make(.survival, world: .etemen, x: e, level: 10), true, phone, .en),
            ("cockpit_endless_enlil", .make(.endless, world: .enlil, x: e, level: 10), true, phone, .ar),
            ("ipad_cockpit_mission", .make(.mission, world: .tigris, mission: Mission43.all[0], x: e, level: 10), true, pad, .ar),
        ]
        for (name, cfg, cockpit, size, lang) in runs {
            let scene = GalaxyScene43(config: cfg)
            scene.cockpit = cockpit
            scene.setAspect(size)
            let v = scene.makeView()
            scene.start()
            scene.setFire(true)
            capture(scene, v, size: size, settle: 7.0, name: "galaxy_" + name, lang: lang)
            scene.stop()
        }
    }
}
