import XCTest
import SwiftUI
import UIKit
import simd
@testable import LumoTag

/// Build 33: Obsidian & Gold on every screen (owner's pick 2026-12-30) and the support-hand pose fixes.
/// (The build-33 gate was removed in build 34.)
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

    // (build 34: the gate tests are gone with the gate; see Build34Tests)

    // MARK: support hands

    func testSupportHandsStillBakedForEveryTwoHandedWeapon() throws {
        for key in ["w_ar", "w_smg", "w_lmg", "w_launcher", "w_beamc", "w_shotgun"] {
            let m = try LMesh.load(Hands32.model(key))
            let l = try XCTUnwrap(m.parts.first { $0.name == "hand_l" }, key)
            XCTAssertGreaterThan(l.indices.count / 3, 1500, key)
        }
    }
}
