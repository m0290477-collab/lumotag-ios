import XCTest
import SwiftUI
import UIKit
import simd
@testable import LumoTag

/// Build 33: Obsidian & Gold on every screen (owner's pick 2026-12-30), the obsidian gate that opens in the room at
/// match start, and the support-hand pose fixes.
@MainActor
final class Build33Tests: XCTestCase {

    // MARK: one gold accent, obsidian stone everywhere

    func testOneGoldAccentReplacesTheOldPalettes() {
        let gold = Color(hex: Obsidian33.gold)
        XCTAssertEqual(Theme.cyan, gold)
        XCTAssertEqual(Theme.teal, gold)
        XCTAssertEqual(Theme.gold, gold)
        XCTAssertEqual(Premium30.accent, gold)
        XCTAssertEqual(Theme.play, gold, "PLAY is the gold plate now, not build 8's green")
        XCTAssertEqual(Sunset29.teal, Obsidian33.gold)
        XCTAssertEqual(Sunset29.gold, Obsidian33.gold)
        XCTAssertEqual(PortalScene.accent("home"), gold)
        XCTAssertEqual(PortalScene.accent("store"), Color(hex: Sunset29.amber))
        XCTAssertEqual(Obsidian33.modeTint, gold, "every mode uses the one accent")
        // nothing warm-sunset or blue is left in the shared stone colours
        for v in [Sunset29.panelTop, Sunset29.panelBottom, Obsidian33.stone, Obsidian33.ink] {
            let r = Double((v >> 16) & 0xFF), g = Double((v >> 8) & 0xFF), b = Double(v & 0xFF)
            XCTAssertLessThan(max(r, g, b), 40, String(format: "%06X is not near-black", v))
            XCTAssertLessThan(max(r, g, b) - min(r, g, b), 8, String(format: "%06X is tinted", v))
        }
    }

    func testObsidianBackdropReplacesTheSunset() {
        XCTAssertNotNil(MenuArt26.ui("obsidian33_bg"))
        XCTAssertNil(MenuArt26.ui("sunset29_bg"), "the build-29 sunset picture is gone from the app")
        XCTAssertEqual(SunsetBackdrop29.veil("home"), 0.22)        // the old helper keeps its numbers
        XCTAssertGreaterThan(ObsidianBackdrop33.veil("settings"), ObsidianBackdrop33.veil("home"), "dense screens get a deeper veil")
    }

    func testBackdropPictureIsDarkStone() throws {
        let img = try XCTUnwrap(MenuArt26.ui("obsidian33_bg"))
        let (mean, blueShare) = stats(img)
        XCTAssertLessThan(mean, 0.30, "the backdrop is near-black stone")
        XCTAssertLessThan(blueShare, 0.05)
    }

    func testLaunchPictureAndEmblemAreObsidianAndGold() throws {
        let launch = try XCTUnwrap(UIImage(named: "LaunchBackdrop"))
        XCTAssertLessThan(stats(launch).mean, 0.25, "launch picture is black stone (was bright blue)")
        let emblem = try XCTUnwrap(UIImage(named: "LamassuEmblem"))
        XCTAssertLessThan(stats(emblem).blueShare, 0.03, "the medallion's cyan glow is gold now")
    }

    /// Mean brightness and the share of clearly blue pixels (alpha-weighted), on a small copy.
    private func stats(_ img: UIImage) -> (mean: Double, blueShare: Double) {
        let n = 64
        var px = [UInt8](repeating: 0, count: n * n * 4)
        let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        if let cg = img.cgImage { ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n)) }
        var sum = 0.0, cnt = 0.0, blue = 0.0
        for i in 0..<(n * n) {
            let a = Double(px[i * 4 + 3]) / 255
            guard a > 0.2 else { continue }
            let r = Double(px[i * 4]) / 255 / a, g = Double(px[i * 4 + 1]) / 255 / a, b = Double(px[i * 4 + 2]) / 255 / a
            sum += (r + g + b) / 3; cnt += 1
            if b > r + 0.12 && b > g + 0.04 { blue += 1 }
        }
        return (cnt > 0 ? sum / cnt : 0, cnt > 0 ? blue / cnt : 0)
    }

    // MARK: the gate's opening sequence

    func testGateOpeningSequence() {
        typealias P = PortalIntro33
        XCTAssertEqual(P.duration, 2.6, accuracy: 0.001)
        XCTAssertLessThanOrEqual(P.duration, 3.0, "short: about 2-3 s")
        // floor sigil draws in first, the gate rises, then the doors open and light spills out
        XCTAssertLessThan(P.sigil(0).alpha, 0.05)
        XCTAssertGreaterThan(P.sigil(0.5).alpha, 0.95)
        XCTAssertLessThan(P.rise(0.2), 0.05)
        XCTAssertEqual(P.rise(1.4), 1, accuracy: 0.01)
        XCTAssertEqual(P.doors(1.0), 0, accuracy: 0.001)
        XCTAssertEqual(P.doors(1.95), 1, accuracy: 0.001)
        XCTAssertEqual(P.spill(1.1), 0, accuracy: 0.001)
        XCTAssertEqual(P.spill(2.0), 1, accuracy: 0.001)
        var last: Float = -1
        for i in 0...26 {
            let t = Double(i) * 0.1
            XCTAssertGreaterThanOrEqual(P.rise(t), last - 1e-6, "the gate only rises while opening")
            last = P.rise(t)
        }
        // enemies come through only once the doors are open
        XCTAssertFalse(P.canSpawn(1.5))
        XCTAssertTrue(P.canSpawn(1.9))
        XCTAssertFalse(P.done(2.5))
        XCTAssertTrue(P.done(2.6))
        // the gate opens inside the match warm-up (it starts 3.3 s before GO)
        XCTAssertLessThan(P.duration, 3.3)
    }

    func testGateStandsOnTheFloorAboutTwoMetresAhead() {
        typealias P = PortalIntro33
        XCTAssertEqual(P.distance(wall: nil), 2.0, accuracy: 0.001)
        XCTAssertEqual(P.distance(wall: 6), 2.0, accuracy: 0.001)
        XCTAssertEqual(P.distance(wall: 2.3), 1.7, accuracy: 0.001, "never inside a nearer wall")
        XCTAssertEqual(P.distance(wall: 0.8), 1.4, accuracy: 0.001, "never closer than 1.4 m")
        XCTAssertEqual(P.floorY(detected: -1.2, cameraY: 0.3), -1.2, accuracy: 0.001)
        XCTAssertEqual(P.floorY(detected: nil, cameraY: 0.3), -1.1, accuracy: 0.001, "fallback when no plane is found yet")
    }

    func testGateProportions() {
        let g = PortalGate33.self
        XCTAssertGreaterThan(g.outerR, g.innerR)
        XCTAssertEqual(g.top, g.spring + g.outerR, accuracy: 0.001)
        XCTAssertGreaterThan(g.top, 1.8, "a gate you could walk through")
        XCTAssertLessThan(g.top + 0.3, 2.4, "fits under a room ceiling")
        XCTAssertGreaterThan(g.depth, 0.2, "real depth, not a flat picture")
        XCTAssertLessThan(g.doorCenter.y, g.spring, "enemies come out of the doorway")
    }

    func testGateGeometryAndMaterialsBuild() throws {
        #if arch(x86_64)
        throw XCTSkip("RealityKit needs an Apple-silicon Simulator or a real iPhone")
        #else
        let m = PortalMesh33.build()
        let b = m.stone.bounds
        XCTAssertEqual(b.max.y, PortalGate33.top + 0.26, accuracy: 0.02)
        XCTAssertEqual(b.min.y, 0, accuracy: 0.01, "stands on the floor")
        XCTAssertGreaterThan(b.extents.z, 0.3)
        XCTAssertNotNil(PortalTexture33.make())
        XCTAssertNotNil(PortalTexture33.interior())
        let p = PortalFX()
        XCTAssertFalse(p.isOpen)
        p.open(at: .zero, normal: [0, 0, 1])
        XCTAssertTrue(p.introRunning)
        XCTAssertFalse(p.canSpawn)
        p.skipIntro()
        XCTAssertTrue(p.canSpawn)
        XCTAssertFalse(p.introRunning)
        #endif
    }

    // MARK: support hands

    func testSupportHandsStillBakedForEveryTwoHandedWeapon() throws {
        for key in ["w_ar", "w_smg", "w_lmg", "w_launcher", "w_beamc", "w_shotgun"] {
            let m = try LMesh.load(Hands32.model(key))
            let l = try XCTUnwrap(m.parts.first { $0.name == "hand_l" }, key)
            XCTAssertGreaterThan(l.indices.count / 3, 1500, key)
        }
    }
}
