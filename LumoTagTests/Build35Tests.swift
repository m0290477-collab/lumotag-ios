import XCTest
import SwiftUI
import UIKit
import CoreHaptics
import RealityKit
@testable import LumoTag

/// Build 35: the whole game like the owner's d1 mockup (2026-12-30: "why isn't the game like the designs", "weapons
/// should look like the weapons in the pictures", "I don't want anything virtual"): decluttered Home, glossy obsidian +
/// gold weapons lit by the room, contact shadows on the real floor, stronger Core Haptics; the camera stays clear.
@MainActor
final class Build35Tests: XCTestCase {

    // MARK: Home like d1

    func testHomeHasTheMockupElementsAndAProgressTab() {
        for e in ["wordmark", "profileCard", "weaponStage", "pedestal", "playButton", "cuneiform"] {
            XCTAssertTrue(Home35.elements.contains(e), e)
        }
        XCTAssertTrue(ShellTab.allCases.contains(.progress), "challenges / stats moved to their own tab")
        XCTAssertEqual(ShellTab.allCases.first, .home)
        XCTAssertFalse(ShellTab.progress.title.isEmpty)
        XCTAssertNotEqual(ShellTab.progress.title, "tab.progress", "the tab has a real title")
    }

    func testHomeBuildsInEnglishAndArabic() {
        let st = ProfileStore(defaults: UserDefaults(suiteName: "lumotag.b35.\(UUID().uuidString)")!)
        for lang in [Lang.en, Lang.ar] {
            st.profile.settings.lang = lang
            let v = HomeView(open: { _ in }, initialTab: .home).environmentObject(st)
            let host = UIHostingController(rootView: v)
            host.view.frame = CGRect(x: 0, y: 0, width: 852, height: 393)
            host.view.layoutIfNeeded()
            XCTAssertNotNil(host.view)
            let p = UIHostingController(rootView: HomeView(open: { _ in }, initialTab: .progress).environmentObject(st))
            p.view.frame = CGRect(x: 0, y: 0, width: 667, height: 375)
            p.view.layoutIfNeeded()
            XCTAssertNotNil(p.view)
        }
    }

    func testPlayerNameAndWeaponClassStayBlue() {
        func blue(_ v: UInt32) -> Bool {
            let r = Int((v >> 16) & 0xFF), g = Int((v >> 8) & 0xFF), b = Int(v & 0xFF)
            return b > r + 60 && b > g
        }
        XCTAssertTrue(blue(Home35.classBlue), "weapon class on Home is blue (owner rule), not gold")
        XCTAssertTrue(blue(NameTier.river.hex), "the player's name tier colour is blue, untouched")
        XCTAssertFalse(blue(Obsidian33.gold))
    }

    // MARK: obsidian + gold weapons

    func testWeaponFinishIsGlossyObsidianAndPolishedGold() {
        XCTAssertTrue(Obsidian35.on)
        for k in ["shell", "pearl", "panel", "graphite", "dark", "paint", "lapis", "dome"] {
            guard let l = Obsidian35.lacquer[k] else { XCTFail("no lacquer for \(k)"); continue }
            XCTAssertLessThanOrEqual(l.v, 0.08, "\(k) is black")
            XCTAssertLessThanOrEqual(l.rough, 0.3, "\(k) is glossy")
        }
        XCTAssertEqual(Obsidian35.goldKeys, ["gold", "trim", "steel"])
        XCTAssertLessThanOrEqual(Obsidian35.goldRoughness, 0.25)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        Obsidian35.gold.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        XCTAssertEqual(Double(h) * 360, 40, accuracy: 10, "gold hue")
        XCTAssertGreaterThan(b, 0.9)
        Obsidian35.light.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        XCTAssertEqual(Double(h) * 360, 36, accuracy: 10, "energy parts glow warm gold")
    }

    func testPBRMaterialsAreGlossyWithClearcoat() throws {
        #if arch(x86_64)
        throw XCTSkip("RealityKit materials need an Apple-silicon Simulator or a real iPhone")
        #else
        let m = Obsidian35.lacquerMaterial(Obsidian35.lacquer["shell"]!)
        XCTAssertLessThan(m.roughness.scale, 0.2)
        XCTAssertEqual(m.clearcoat.scale, 1)
        let g = Obsidian35.goldMaterial()
        XCTAssertEqual(g.metallic.scale, 1)
        XCTAssertLessThanOrEqual(g.roughness.scale, 0.25)
        #endif
    }

    func testSmoothBevelsKeepSizeAndOutwardWinding() {
        XCTAssertEqual(Real30.chamfer, 0.28, accuracy: 1e-6, "rounder edges")
        let b = GearMesh.chamferBoxB([0.1, 0.04, 0.2])!
        XCTAssertEqual(Real30.inwardCount(b.idx, b.pos, b.nrm), 0)
        // bevel vertices carry the normal of their flat face (smooth shading), so only 6 distinct normals exist
        var set = Set<String>()
        for n in b.nrm { set.insert("\(Int(n.x.rounded())),\(Int(n.y.rounded())),\(Int(n.z.rounded()))") }
        XCTAssertEqual(set.count, 6)
        let xs = b.pos.map { $0.x }
        XCTAssertEqual(xs.max()! - xs.min()!, 0.1, accuracy: 1e-5)
    }

    func testStagePicturesAreObsidianAndGold() throws {
        for key in ["w_ar", "w_p9", "w_tempest"] {
            let img = try XCTUnwrap(UIImage(named: "gstage_" + key), key)
            let n = 48
            var px = [UInt8](repeating: 0, count: n * n * 4)
            let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(img.cgImage!, in: CGRect(x: 0, y: 0, width: n, height: n))
            var cnt = 0.0, blue = 0.0, dark = 0.0
            for i in 0..<(n * n) where px[i * 4 + 3] > 200 {
                let r = Double(px[i * 4]), g = Double(px[i * 4 + 1]), b = Double(px[i * 4 + 2])
                cnt += 1
                if b > r + 25 { blue += 1 }
                if (r + g + b) / 3 < 70 { dark += 1 }
            }
            XCTAssertGreaterThan(cnt, 50, key)
            XCTAssertLessThan(blue / cnt, 0.05, "\(key): no blue-grey body left")
            XCTAssertGreaterThan(dark / cnt, 0.4, "\(key): mostly black obsidian")
        }
    }

    // MARK: realistic feel

    func testRoomMatchedLightAndContactShadows() {
        XCTAssertEqual(RoomLight35.intensity(base: 500, ambient: 1000), 500, accuracy: 0.01)
        XCTAssertLessThan(RoomLight35.intensity(base: 500, ambient: 200), 200)
        XCTAssertLessThanOrEqual(RoomLight35.intensity(base: 500, ambient: 5000), 700)
        let warm = RoomLight35.color(kelvin: 2700), cool = RoomLight35.color(kelvin: 6500)
        XCTAssertLessThan(warm.b, cool.b)
        XCTAssertGreaterThan(ContactShadow35.alpha(height: 0), ContactShadow35.alpha(height: 2), "darker near the floor")
        XCTAssertGreaterThan(ContactShadow35.alpha(height: 0), 0.4, "grounded robots get a shadow")
        XCTAssertEqual(ContactShadow35.alpha(height: 3.5), 0)
        XCTAssertGreaterThan(ContactShadow35.scale(height: 2, size: 1), ContactShadow35.scale(height: 0, size: 1))
    }

    func testCoreHapticsPatternsForShotsHitsDamageReload() throws {
        XCTAssertEqual(Set(Haptics.Feel35.allCases.map(\.rawValue)), ["hit", "kill", "damage", "reloadOut", "reloadIn"])
        for f in Haptics.Feel35.allCases {
            let ev = Haptics.feelEvents(f)
            XCTAssertFalse(ev.isEmpty, f.rawValue)
            XCTAssertNoThrow(try CHHapticPattern(events: ev, parameters: []), f.rawValue)
        }
        XCTAssertTrue(Haptics.feelEvents(.damage).contains { $0.type == .hapticContinuous }, "damage has a body rumble")
        for c in WeaponClass.allCases {
            let peak = Haptics.events(c).compactMap { e in e.eventParameters.first { $0.parameterID == .hapticIntensity }?.value }.max() ?? 0
            XCTAssertGreaterThanOrEqual(peak, 0.75, "\(c) shot is strong")
        }
        XCTAssertGreaterThanOrEqual(Haptics.control(0.1), 0.25)
        XCTAssertEqual(Haptics.control(1), 1)
    }

    // MARK: camera stays clear (build 34 rule)

    func testNoPortalOrOverlayCameBack() {
        XCTAssertFalse(CameraClear34.gate)
        XCTAssertFalse(CameraClear34.letterbox)
        XCTAssertFalse(CameraClear34.floorRing)
        XCTAssertFalse(CameraClear34.playIris)
        XCTAssertNil(NSClassFromString("LumoTag.PortalFX"))
        XCTAssertFalse(Settings().cinematic)
        XCTAssertFalse(SoloGame.HUD().letterbox)
    }
}
