import RealityKit
import SwiftUI
import UIKit
import XCTest
@testable import LumoTag

/// Build 43: full Galaxy Play (cockpit, 4 modes, 30 missions, 5 bosses x 3 phases, 7 enemies, 6 ships, 13 screens),
/// realistic AR enemies, sculpted suits with baked atlases, Galaxy Game Center boards.
@MainActor
final class V43Tests: XCTestCase {

    private func x(_ f: (inout Extras43) -> Void = { _ in }) -> Extras43 { var e = Extras43(); f(&e); return e }

    func testCatalogSizes() {
        XCTAssertEqual(GalaxyMode43.allCases.count, 4)
        XCTAssertEqual(World43.allCases.count, 5)
        XCTAssertEqual(Foe43.allCases.count, 7)
        XCTAssertEqual(Boss43.allCases.count, 5)
        XCTAssertEqual(Ship43.allCases.count, 6)
        XCTAssertEqual(ShipWeapon43.allCases.count, 3)
        XCTAssertEqual(Mission43.all.count, 30)
        XCTAssertEqual(Set(Mission43.all.map { $0.id }).count, 30)
        XCTAssertEqual(Mission43.all.filter { $0.isBoss }.count, 5, "each galaxy ends with its boss")
        XCTAssertEqual(Achievement43.all.count, 20)
        XCTAssertEqual(Set(Achievement43.all.map { $0.id }).count, 20)
        XCTAssertEqual(Daily43.today().count, 3)
        XCTAssertEqual(Set(Daily43.today().map { $0.key }).count, 3)
        for w in World43.allCases { XCTAssertNotNil(Bundle.main.url(forResource: w.sky, withExtension: "jpg"), w.sky) }
        let modes = GalaxyMode43.allCases.map { $0.gameMode }
        XCTAssertEqual(modes, GameMode.galaxyModes, "same four saved modes as build 42")
        for m in GalaxyMode43.allCases { XCTAssertEqual(GalaxyMode43.from(m.gameMode), m) }
        XCTAssertEqual(GameMode.tunnel.board, "babylon.lb.galaxy.endless")
        XCTAssertNotNil(GameMode.astro.board)
    }

    func testModelsPresent() throws {
        for s in Ship43.allCases { XCTAssertGreaterThan(try LMesh.load(s.model).triangleCount, 1_500, s.rawValue) }
        for f in Foe43.allCases {
            let m = try LMesh.load(f.model)
            XCTAssertGreaterThan(m.triangleCount, 300, f.rawValue)
            XCTAssertTrue(m.parts.contains { $0.role == "core" || $0.role == "glow" }, "\(f) has a glowing sensor")
        }
        XCTAssertTrue(Set(try LMesh.load("foe43_raider").parts.compactMap { $0.piece }).isSuperset(of: ["rotor0", "rotor1", "rotor2", "rotor3"]), "AR scout rotors")
        XCTAssertTrue(Set(try LMesh.load("foe43_bulwark").parts.compactMap { $0.piece }).isSuperset(of: ["legL", "legR", "pod"]), "AR walker legs")
        XCTAssertTrue(try LMesh.load("foe43_aegis").parts.contains { $0.piece == "shield" }, "shield bubble")
        for b in Boss43.allCases where b != .etemen {
            let pieces = Set(try LMesh.load(b.model).parts.compactMap { $0.piece })
            XCTAssertTrue(pieces.isSuperset(of: ["wp0", "wp1", "wp2"]), "\(b) weak points")
        }
        XCTAssertGreaterThan(try LMesh.load("cockpit43").triangleCount, 800)
        for s in Ship43.allCases { XCTAssertNotNil(Art.ui(s.portrait), "hangar portrait \(s)") }
        for b in Boss43.allCases { XCTAssertNotNil(Art.ui("boss43p_\(b.rawValue)"), "boss portrait \(b)") }
        #if !arch(x86_64)
        XCTAssertNotNil(Realism43.ship(.marduk))
        XCTAssertNotNil(Realism43.foe(.aegis)?.0.findEntity(named: "shield"))
        XCTAssertNotNil(Realism43.boss(.anzu)?.findEntity(named: "wp2"))
        XCTAssertNotNil(Realism43.cockpit(glow: 0x6FD3FF))
        XCTAssertNotNil(Realism43.arFoe(.kamikaze)?.0.findEntity(named: "core"))
        XCTAssertNotNil(Realism43.arScout()?.0.findEntity(named: "rotor0"))
        #endif
    }

    func testProgressionAndUnlocks() {
        var e = x()
        XCTAssertTrue(e.unlocked(World43.tigris))
        XCTAssertFalse(e.unlocked(World43.ishtar))
        XCTAssertTrue(e.unlocked(Mission43.all[0]))
        XCTAssertFalse(e.unlocked(Mission43.all[1]))
        e.stars[0] = 2
        XCTAssertTrue(e.unlocked(Mission43.all[1]))
        XCTAssertFalse(e.unlocked(Boss43.anzu))
        e.bosses = [0]
        XCTAssertTrue(e.unlocked(World43.ishtar))
        XCTAssertTrue(e.unlocked(Mission43.all[6]))
        XCTAssertEqual(Mission43.stars(cleared: true, healthLeft: 0.9), 3)
        XCTAssertEqual(Mission43.stars(cleared: true, healthLeft: 0.6), 2)
        XCTAssertEqual(Mission43.stars(cleared: true, healthLeft: 0.1), 1)
        XCTAssertEqual(Mission43.stars(cleared: false, healthLeft: 1), 0)
    }

    func testShopping() {
        var e = x { $0.credits = 7_000 }
        XCTAssertEqual(e.buy(.anzu, playerLevel: 1), .credits(2_000))
        XCTAssertNil(e.buy(.lamassu, playerLevel: 1))
        XCTAssertEqual(e.credits, 1_000)
        XCTAssertEqual(e.ship, "lamassu")
        XCTAssertEqual(e.buy(.lamassu, playerLevel: 1), .owned)
        e.credits = 99_999
        XCTAssertEqual(e.buy(.marduk, playerLevel: 5), .level(20))
        XCTAssertNil(e.upgrade(ShipWeapon43.beam))
        XCTAssertEqual(e.level(ShipWeapon43.beam), 1)
        for _ in 0..<4 { XCTAssertNil(e.upgrade(ShipWeapon43.plasma)) }
        XCTAssertEqual(e.level(ShipWeapon43.plasma), 5)
        XCTAssertEqual(e.upgrade(ShipWeapon43.plasma), .owned)
        XCTAssertNil(e.upgrade(Upgrade43.hull))
        XCTAssertEqual(e.level(Upgrade43.hull), 2)
        XCTAssertNil(e.buySkin(.lamassu, 1))
        XCTAssertEqual(e.skin(.lamassu), 1)
        XCTAssertGreaterThan(ShipWeapon43.plasma.damage(level: 5), ShipWeapon43.plasma.damage(level: 1))
    }

    func testSaveRoundTrip() throws {
        var p = Profile()
        p.x43.credits = 1_234
        p.x43.stars = [0: 3, 1: 1]
        p.x43.bosses = [0]
        p.x43.ships = ["shedu", "enki"]
        p.x43.ship = "enki"
        let d = try JSONEncoder().encode(p)
        let back = try JSONDecoder().decode(Profile.self, from: d)
        XCTAssertEqual(back.x43, p.x43)
        // an older save without x43 decodes with defaults
        let old = try JSONDecoder().decode(Profile.self, from: Data("{\"name\":\"A\"}".utf8))
        XCTAssertEqual(old.x43.ship, "shedu")
        XCTAssertEqual(old.x43.level(ShipWeapon43.plasma), 1)
    }

    func testSurvivalWaves() {
        let l = GalaxyLogic43(.make(.survival, world: .tigris, x: x(), level: 1))
        XCTAssertEqual(l.wave, 1)
        for _ in 0..<l.waveSize(1) { l.hit(.raider, killed: true) }
        XCTAssertEqual(l.wave, 2)
        XCTAssertGreaterThan(l.score, 0)
        XCTAssertGreaterThan(l.pulse, 0, "kills charge the Gravity Pulse")
    }

    func testShieldAndDamage() {
        let l = GalaxyLogic43(.make(.endless, world: .tigris, x: x(), level: 1))
        let full = l.hullMax
        XCTAssertTrue(l.raiseShield())
        l.damage(40)
        XCTAssertEqual(l.hull, full, "a raised shield blocks everything")
        XCTAssertEqual(l.blocked, 1)
        XCTAssertFalse(l.raiseShield(), "cooldown")
        l.tick(GalaxyLogic43.shieldTime + 0.6)
        l.damage(40)
        XCTAssertLessThan(l.hull, full)
        l.damage(10_000)
        XCTAssertTrue(l.over)
        XCTAssertFalse(l.victory)
    }

    func testGravityPulse() {
        let l = GalaxyLogic43(.make(.endless, world: .tigris, x: x(), level: 1))
        XCTAssertNil(l.usePulse())
        for _ in 0..<20 { l.hit(.swift, killed: true) }
        XCTAssertTrue(l.pulseReady)
        XCTAssertNotNil(l.usePulse())
        XCTAssertFalse(l.pulseReady)
        XCTAssertEqual(l.pulsesUsed, 1)
    }

    func testBossThreePhases() {
        for b in Boss43.allCases {
            let l = GalaxyLogic43(.make(.boss, world: b.world, boss: b, x: x(), level: 1))
            XCTAssertEqual(l.phase, 1)
            XCTAssertTrue(l.weakOpen("wp0")); XCTAssertTrue(l.weakOpen("wp1")); XCTAssertFalse(l.weakOpen("wp2"))
            XCTAssertNil(l.hitWeak("wp2", 50), "the core is closed in phase 1")
            var events: [GalaxyLogic43.BossEvent] = []
            var guardN = 0
            while !l.over && guardN < 10_000 {
                guardN += 1
                for w in Boss43.weakPoints(l.phase) where l.weakOpen(w) { if let e = l.hitWeak(w, 500), e != .hit { events.append(e) } }
            }
            XCTAssertTrue(l.victory, "\(b)")
            XCTAssertTrue(events.contains(.phase(2)) && events.contains(.phase(3)) && events.last == .defeated, "\(b) goes through 3 phases")
            XCTAssertGreaterThan(l.credits, b.reward - 1)
        }
    }

    func testMissionGoals() {
        let m0 = Mission43.all[0]   // destroy N
        let l = GalaxyLogic43(.make(.mission, world: m0.world, mission: m0, x: x(), level: 1))
        for _ in 0..<Int(m0.target) { l.hit(.raider, killed: true) }
        XCTAssertTrue(l.over && l.victory)
        let ast = Mission43.all[1]
        let l2 = GalaxyLogic43(.make(.mission, world: ast.world, mission: ast, x: x(), level: 1))
        for _ in 0..<Int(ast.target) { l2.hit(.diver, killed: true) }   // b44: mission 2 hunts divers (no rocks any more)
        XCTAssertTrue(l2.victory)
        let prot = Mission43.all[3]
        let l3 = GalaxyLogic43(.make(.mission, world: prot.world, mission: prot, x: x(), level: 1))
        l3.relayDamage(30)
        l3.tick(prot.target + 1)
        XCTAssertTrue(l3.victory, "relay survived the timer")
        let l4 = GalaxyLogic43(.make(.mission, world: prot.world, mission: prot, x: x(), level: 1))
        l4.relayDamage(200)
        XCTAssertTrue(l4.over && !l4.victory)
        let form = Mission43.all[2]
        let l5 = GalaxyLogic43(.make(.mission, world: form.world, mission: form, x: x(), level: 1))
        for _ in 0..<Int(form.target) { l5.formationCleared() }
        XCTAssertTrue(l5.victory)
    }

    func testApplyRunToSave() {
        var e = x()
        let m0 = Mission43.all[0]
        let l = GalaxyLogic43(.make(.mission, world: m0.world, mission: m0, x: e, level: 1))
        for _ in 0..<Int(m0.target) { l.hit(.raider, killed: true) }
        let got = e.apply(l)
        XCTAssertEqual(e.stars[0], 3)
        XCTAssertTrue(e.unlocked(Mission43.all[1]))
        XCTAssertTrue(got.contains { $0.id == "g.first" })
        XCTAssertGreaterThan(e.credits, m0.reward)
        XCTAssertEqual(e.daily["missions"], 1)
        // quitting gives nothing
        let q = GalaxyLogic43(.make(.endless, world: .tigris, x: e, level: 1))
        q.hit(.raider, killed: true)
        q.leave()
        XCTAssertEqual(q.credits, 0)
        XCTAssertFalse(q.result().ranked)
    }

    func testResultMapsToSavedModes() {
        let l = GalaxyLogic43(.make(.endless, world: .marduk, x: x(), level: 3))
        l.tick(10)
        l.damage(10_000)
        let r = l.result()
        XCTAssertEqual(r.mode, .tunnel)
        XCTAssertGreaterThan(r.score, 0)
        let q = GalaxyConfig43.quick(.station, x: x(), level: 1)
        XCTAssertEqual(q.mode, .boss)
        XCTAssertEqual(q.boss, .etemen)
    }

    func testSuitAtlases() throws {
        for id in Realism42.suitIDs {
            let m = try LMesh.load(Realism43.suitModel(id))
            XCTAssertLessThan(m.triangleCount, 100_000, id)
            XCTAssertNotNil(Art.ui(Realism42.cardName(id)), "\(id) card")
        }
    }
}

/// Real RealityKit frames of build 43 (cockpit Galaxy Play, bosses, suits, AR enemies) for the compare sheets.
@MainActor
final class V43ZFramesTests: XCTestCase {
    private var outDir: URL? {
        guard let d = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], !d.isEmpty else { return nil }
        let u = URL(fileURLWithPath: d); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u
    }

    private func capture(_ v: ARView, size: CGSize, settle: Double, name: String) {
        guard let dir = outDir else { return }
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first { window.windowScene = scene }
        let vc = UIViewController()
        vc.view.backgroundColor = UIColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 1)
        window.rootViewController = vc
        v.frame = vc.view.bounds
        vc.view.addSubview(v)
        window.isHidden = false
        RunLoop.main.run(until: Date().addingTimeInterval(settle))
        let done = expectation(description: name)
        v.snapshot(saveToHDR: false) { img in
            if let img, let data = img.jpegData(compressionQuality: 0.9) { try? data.write(to: dir.appendingPathComponent("rk43_\(name).jpg")) }
            done.fulfill()
        }
        wait(for: [done], timeout: 10)
        v.removeFromSuperview()
        window.isHidden = true
    }

    func testA_GalaxyFrames() {
        guard outDir != nil else { return }
        #if arch(x86_64)
        return
        #endif
        let size = CGSize(width: 844, height: 390)
        var e = Extras43()
        e.weapons = ["plasma": 3, "beam": 2, "missiles": 1]
        let runs: [(String, GalaxyConfig43, Bool)] = [
            ("cockpit_survival", .make(.survival, world: .tigris, x: e, level: 10), true),
            ("cockpit_mission", .make(.mission, world: .ishtar, mission: Mission43.all[8], x: e, level: 10), true),
            ("third_endless", .make(.endless, world: .marduk, x: e, level: 10), false),
            ("boss_anzu", .make(.boss, world: .ishtar, boss: .anzu, x: e, level: 10), true),
            ("boss_humbaba", .make(.boss, world: .marduk, boss: .humbaba, x: e, level: 10), false),
        ]
        for (name, cfg, cockpit) in runs {
            let scene = GalaxyScene43(config: cfg)
            scene.cockpit = cockpit
            scene.setAspect(size)
            let v = scene.makeView()
            scene.start()
            scene.setFire(true)
            capture(v, size: size, settle: 7.0, name: "galaxy_" + name)
            scene.stop()
        }
    }

    func testB_SuitFrames() {
        guard outDir != nil else { return }
        #if arch(x86_64)
        return
        #endif
        let size = CGSize(width: 844, height: 390)
        // the Home stage at its real size on an iPhone 16e (0.38 x 844 by 0.74 x 390 pt)
        for id in ["suit.default", "suit.12"] {
            let c = OperatorCoordinator()
            c.yaw = 0.35
            c.dragging = true
            let v = OperatorStage3D.buildView(c, spec: Suits41.spec(id), suitID: id, weapon: Catalog.weapon("storm"), skin: "factory", charm: nil)
            v.environment.background = .color(UIColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 1))
            capture(v, size: CGSize(width: 321, height: 289), settle: 1.6, name: "home_" + Realism42.key(id))
            c.sub?.cancel()
            c.sub = nil
        }
        for id in ["suit.12", "suit.9", "suit.5", "suit.6", "suit.15", "suit.7"] {
            let c = OperatorCoordinator()
            c.yaw = 0.35
            c.dragging = true
            let v = OperatorStage3D.buildView(c, spec: Suits41.spec(id), suitID: id, weapon: Catalog.weapon("storm"), skin: "factory", charm: nil)
            v.environment.background = .color(UIColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 1))
            capture(v, size: size, settle: 1.6, name: "suit_" + Realism42.key(id))
            c.sub?.cancel()
            c.sub = nil
        }
    }

    func testC_ARFoeFrames() {
        guard outDir != nil else { return }
        #if arch(x86_64)
        return
        #endif
        let size = CGSize(width: 844, height: 390)
        let v = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        v.environment.background = .color(UIColor(red: 0.18, green: 0.19, blue: 0.2, alpha: 1))
        let a = AnchorEntity(world: .zero)
        let cam = PerspectiveCamera()
        cam.camera.fieldOfViewInDegrees = 40
        cam.look(at: [0, 0, 0], from: [0, 0.35, 2.6], relativeTo: nil)
        a.addChild(cam)
        Realism42.applyEnvironment("env42_studio", to: v, exponent: 0.7)
        let key = DirectionalLight(); key.light.intensity = 2_400; key.look(at: .zero, from: [1, 2, 2], relativeTo: nil); a.addChild(key)
        let kinds: [Foe41] = [.drone, .dart, .walker, .turret, .kamikaze, .shield]
        for (i, k) in kinds.enumerated() {
            guard let made = Realism43.arFoe(k) else { continue }
            made.0.position = [Float(i % 3) * 0.8 - 0.8, i < 3 ? 0.35 : -0.35, 0]
            made.0.scale = SIMD3<Float>(repeating: 1.4)
            made.0.orientation = simd_quatf(angle: 0.5, axis: [0, 1, 0])
            a.addChild(made.0)
        }
        v.scene.addAnchor(a)
        capture(v, size: size, settle: 1.5, name: "ar_foes")
    }
}
