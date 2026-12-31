import XCTest
import UIKit
import RealityKit
@testable import LumoTag

/// Build 34: the build-33 gate is gone. Owner tested build 33 on an iPhone (2026-12-30): "شيل هذا الي يطلع باب…
/// مخربط الكاميرة كلها" (the gate that appears messes up the whole camera). A match starts straight into the clean
/// camera view with the normal short countdown; nothing big is drawn into the room or over the camera image.
@MainActor
final class Build34Tests: XCTestCase {

    func testCameraStaysClear() {
        XCTAssertFalse(CameraClear34.gate, "no entry gate / portal in the room")
        XCTAssertFalse(CameraClear34.letterbox, "no black bars over the camera (countdown, slow motion)")
        XCTAssertFalse(CameraClear34.floorRing, "no glowing ring on the floor at GO")
        XCTAssertFalse(CameraClear34.playIris, "PLAY goes straight to the match, no full-screen iris")
    }

    func testNoGateCodeOrTexturesLeft() {
        XCTAssertNil(NSClassFromString("LumoTag.PortalFX"), "the gate entity class is removed")
        for t in ["portal_ring", "portal_vortex"] {
            XCTAssertNil(Bundle.main.url(forResource: t, withExtension: "png"), t)
        }
        XCTAssertFalse(ModelLibrary.fxTextures.contains { $0.hasPrefix("portal") }, "no portal texture is warmed or drawn")
        // the cinematic edge darkening is opt-in only (Settings), never on by default
        XCTAssertFalse(Settings().cinematic)
    }

    func testMatchHUDHasNoGateState() {
        let hud = SoloGame.HUD()
        let labels = Mirror(reflecting: hud).children.compactMap { $0.label?.lowercased() }
        XCTAssertFalse(labels.contains { $0.contains("portal") }, "no gate intro / Skip state in the match HUD")
        XCTAssertFalse(hud.letterbox)
    }

    func testTrainingHintNoLongerMentionsAPortal() {
        for s in Training28.steps {
            XCTAssertFalse(s.hintEN.lowercased().contains("portal"), s.hintEN)
            XCTAssertFalse(s.hintAR.contains("البوابة"), s.hintAR)
        }
    }

    func testArenaHasNoPortalNodeAndNoFloorRing() throws {
        #if arch(x86_64)
        throw XCTSkip("RealityKit needs an Apple-silicon Simulator or a real iPhone")
        #else
        let core = ArenaCore(preferAR: false)
        let labels = Mirror(reflecting: core).children.compactMap { $0.label?.lowercased() }
        XCTAssertFalse(labels.contains { $0.contains("portal") }, "ArenaCore holds no gate")
        core.placeFloorMarker(near: .zero)
        var names: [String] = []
        func walk(_ e: Entity) { names.append(e.name.lowercased()); e.children.forEach(walk) }
        walk(core.root)
        XCTAssertFalse(names.contains { $0.contains("portal") }, "no gate node in the scene")
        let anchor = try XCTUnwrap(core.root.findEntity(named: "floorAnchor"))
        XCTAssertTrue(anchor.children.isEmpty, "the floor anchor draws nothing")
        #endif
    }
}
