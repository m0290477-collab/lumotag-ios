import RealityKit
import SwiftUI
import UIKit
import XCTest
@testable import LumoTag

/// Build 42 (owner 2027-01-01 00:15-00:50 PST): realistic suits, realistic Galaxy Play, four Galaxy modes.
@MainActor
final class V42Tests: XCTestCase {

    // MARK: suits

    func testSuitCatalogLoads() throws {
        XCTAssertEqual(Realism42.suitIDs.count, 17)
        XCTAssertEqual(Suits41.items.count, 17)
        for id in Realism42.suitIDs {
            XCTAssertNotNil(Realism42.palettes[id], "palette \(id)")
            let m = try LMesh.load(Realism42.modelName(id))
            XCTAssertEqual(m.kind, "suit", id)
            let roles = Set(m.parts.map { $0.role })
            XCTAssertTrue(roles.contains("armor"), "\(id) armour")
            XCTAssertTrue(roles.contains("under"), "\(id) under-suit")
            XCTAssertTrue(roles.contains("glow"), "\(id) light seams")
            XCTAssertGreaterThan(m.triangleCount, 15_000, "\(id) is a detailed mesh, not primitives")
            XCTAssertLessThan(m.triangleCount, 100_000, "\(id) stays phone friendly (one operator on screen)")
            for p in m.parts where p.role != "glow" && p.role != "visor" {
                XCTAssertEqual(p.uvs.count, p.positions.count, "\(id) \(p.role) has UVs for its PBR maps")
            }
            XCTAssertGreaterThan(simd_length((m.gripL ?? m.grip) - m.grip), 0.2, "\(id) two hands on the rifle")
            let height = m.bboxMax.y - m.bboxMin.y
            XCTAssertTrue(height > 1.4 && height < 2.2, "\(id) human scale (\(height) m)")
            XCTAssertNotNil(Art.ui(Realism42.cardName(id)), "\(id) card portrait")
        }
    }

    func testSuitIDsRoundTrip() {
        for (i, c) in Suits41.items.enumerated() {
            XCTAssertEqual(Suits41.id(for: Suits41.rows[i].spec), c.id)
        }
        XCTAssertEqual(Suits41.items.first { $0.id == "suit.12" }?.nameEN, "Babylon Gold")
        XCTAssertEqual(Suits41.items.first { $0.id == "suit.5" }?.nameEN, "Ember Warden")
        XCTAssertEqual(Suits41.items.first { $0.id == "suit.6" }?.nameEN, "Ghost Lynx")
        XCTAssertEqual(Suits41.items.first { $0.id == "suit.9" }?.nameEN, "Nova Vanguard")
        // rarer suits look richer: legendary/mythic ones pulse
        XCTAssertTrue(Realism42.pulses("suit.12"))
        XCTAssertFalse(Realism42.pulses("suit.default"))
    }

    func testSuitEntityBuilds() throws {
        #if arch(x86_64)
        throw XCTSkip("RealityKit needs an Apple-silicon Simulator or a real iPhone")
        #else
        guard let built = Realism42.suit("suit.12") else { return XCTFail("suit entity") }
        XCTAssertEqual(built.0.name, "body")
        XCTAssertGreaterThanOrEqual(built.0.children.count, 4)
        XCTAssertNotNil(Realism42.tex("tex42_metal_n", .normal), "normal map")
        XCTAssertNotNil(Realism42.tex("tex42_metal_r", .raw), "roughness map")
        XCTAssertNotNil(Bundle.main.url(forResource: "env42_studio", withExtension: "jpg"), "image based light panorama")
        #endif
    }

    // MARK: Galaxy Play

    func testGalaxyFourModes() {
        XCTAssertEqual(GameMode.galaxyModes, [.astro, .trial, .station, .tunnel])
        XCTAssertEqual(GameMode.modes(.galaxy), GameMode.galaxyModes)
        let titles = GameMode.galaxyModes.map { m -> String in L.current = .en; return m.title }
        XCTAssertEqual(titles, ["SURVIVAL", "MISSION", "BOSS BATTLE", "ENDLESS GALAXY"])
    }

    func testGalaxyModesDistinct() {
        let modes = GameMode.galaxyModes
        let skies = modes.map { Realism42.skyName($0, day: 0) }
        XCTAssertEqual(Set(skies).count, modes.count, "each mode its own space")
        XCTAssertNotEqual(Realism42.skyName(.astro, day: 0), Realism42.skyName(.astro, day: 1), "Survival alternates environments")
        for s in Set(skies + ["sky42_nebula", "sky42_route"]) { XCTAssertNotNil(Bundle.main.url(forResource: s, withExtension: "jpg"), s) }
        let mixes = modes.map { Foes41.mix($0).map { "\($0.0.rawValue)\($0.1)" }.joined() }
        XCTAssertEqual(Set(mixes).count, modes.count, "own enemy mix per mode")
        let rules = modes.map { Foes41.twist($0) }
        XCTAssertEqual(Set(rules).count, modes.count)
        XCTAssertTrue(GalaxyLogic41(mode: .station).hasBoss)
        XCTAssertFalse(GalaxyLogic41(mode: .astro).hasBoss)
    }

    func testGalaxyModelsPresent() throws {
        let ship = try LMesh.load("ship42")
        XCTAssertGreaterThan(ship.triangleCount, 1_500)
        XCTAssertTrue(ship.parts.contains { $0.role == "glow" })
        let st = try LMesh.load("station42")
        let pieces = Set(st.parts.compactMap { $0.piece })
        XCTAssertTrue(pieces.isSuperset(of: ["ring0", "ring1", "core"]), "turning rings + core")
        for i in 0..<4 { XCTAssertGreaterThan(try LMesh.load("ast42_\(i)").triangleCount, 800, "asteroid \(i) is a real rock mesh") }
        XCTAssertTrue(try LMesh.load("tunnel42").parts.contains { $0.role == "plasma" })
        for i in 0..<2 { XCTAssertNoThrow(try LMesh.load("crystal42_\(i)")) }
        XCTAssertNotNil(Bundle.main.url(forResource: "sky42_station", withExtension: "jpg"), "station sky")
        #if !arch(x86_64)
        // RealityKit entities only on an Apple-silicon Simulator or a real iPhone (the Intel CI Simulator has no usable Metal engine)
        XCTAssertNotNil(Realism42.station()?.findEntity(named: "core"))
        XCTAssertNotNil(Realism42.asteroid(seed: 7))
        XCTAssertNotNil(Realism42.skySphere("sky42_station"))
        #endif
    }
}

/// Real RealityKit frames for the side-by-side compare (runs last alphabetically; skipped unless SNAPSHOT_DIR is set).
@MainActor
final class V42ZFramesTests: XCTestCase {
    // MARK: real RealityKit frames (skipped unless SNAPSHOT_DIR is set; never fails on rendering)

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
            if let img, let data = img.jpegData(compressionQuality: 0.88) { try? data.write(to: dir.appendingPathComponent("rk42_\(name).jpg")) }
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
        for m in [GameMode.astro, .station, .tunnel, .trial] {
            let scene = GalaxyScene41(mode: m, weapon: Catalog.weapon("storm"), level: 5)
            scene.tiltOn = false
            scene.setAspect(size)
            let v = scene.makeView()
            scene.start()
            scene.setFire(true)
            capture(v, size: size, settle: 3.0, name: "galaxy_" + m.rawValue)
            scene.stop()
        }
    }

    func testB_SuitFrames() {
        guard outDir != nil else { return }
        #if arch(x86_64)
        return
        #endif
        let size = CGSize(width: 844, height: 390)
        for id in ["suit.9", "suit.5", "suit.6", "suit.12"] {
            let c = OperatorCoordinator()
            c.yaw = 0.3
            c.dragging = true   // hold the turn still for the frame
            let v = OperatorStage3D.buildView(c, spec: Suits41.spec(id), suitID: id, weapon: Catalog.weapon("storm"), skin: "factory", charm: nil)
            capture(v, size: size, settle: 1.5, name: "suit_" + Realism42.key(id))
            c.sub?.cancel()
            c.sub = nil
        }
    }
}
