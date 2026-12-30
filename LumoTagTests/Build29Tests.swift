import XCTest
import SwiftUI
import simd
@testable import LumoTag

/// Build 29: the weapon you pick is the weapon you see; hits match the visible enemy; the HUD layout never resets.
@MainActor
final class Build29Tests: XCTestCase {

    // MARK: weapon model = selected weapon (owner: "they don't show the same weapons")

    func testAllWeaponsHaveTheirOwnModelEverywhere() {
        XCTAssertEqual(Blaster.all.count, 26)
        var keys = Set<String>()
        var pictures = Set<Data>()
        for b in Blaster.all {
            let key = WeaponShowcase.modelKey(for: b)
            XCTAssertEqual(key, "w_" + b.id, "stage model for \(b.id)")
            XCTAssertEqual(b.stageKey, key, b.id)
            XCTAssertEqual(b.gearKey, key, "match viewmodel / HUD key for \(b.id)")
            XCTAssertTrue(b.hasOwnDesign, "\(b.id) has no design of its own")
            if b.id != "ar" { XCTAssertNotEqual(key, "w_ar", "\(b.id) fell back to the default blaster") }
            XCTAssertNotNil(UIImage(named: "gthumb_" + key), "thumbnail \(key)")
            let img = StageArt29.image(key)
            XCTAssertNotNil(img, "stage picture \(key)")
            if let d = img?.pngData() { pictures.insert(d) }
            keys.insert(key)
        }
        XCTAssertEqual(keys.count, 26, "two weapons share one model")
        XCTAssertEqual(pictures.count, 26, "two weapons share one stage picture")
    }

    func testStageUsesTheSameModelInEveryState() {
        // Battery saver used to switch the Armory to a picture of the base model; the Armory stays 3D now and every
        // static path draws the same key.
        XCTAssertFalse(WeaponShowcase.useStatic(no3D: false, paused: false, inMatchPaused: false, saver: true, inspect: false, closeUp: false, charm: false, live: true))
        XCTAssertTrue(WeaponShowcase.useStatic(no3D: false, paused: false, inMatchPaused: false, saver: true, inspect: false, closeUp: false, charm: false, live: false))
        XCTAssertFalse(WeaponShowcase.useStatic(no3D: false, paused: false, inMatchPaused: false, saver: true, inspect: true, closeUp: false, charm: false, live: false))
        for b in Blaster.all {
            // a modded copy (attachments fitted) still resolves to its own design
            let c = b.modded(Attachment.allCases.filter { $0.fits(b) }.prefix(2).map { $0 })
            XCTAssertEqual(WeaponShowcase.modelKey(for: c), "w_" + b.id, b.id)
        }
    }

    func testUpgradePartsAttachToEachWeaponsOwnDesign() {
        for b in Blaster.all {
            guard let d = GearCatalog.design(b.stageKey) else { return XCTFail(b.id) }
            XCTAssertEqual(d.muzzle?.count, 3, "\(b.id) design has no emitter point for Lv parts")
            let m = SIMD3<Float>(d.muzzle?[0] ?? 0, d.muzzle?[1] ?? 0, d.muzzle?[2] ?? 0)
            var last = 0
            for tune in 1...4 {
                let parts = UpgradeLook28.parts(tune: tune, muzzle: m, length: d.len ?? 0.4)
                XCTAssertGreaterThan(parts.count, last, "\(b.id) Lv\(tune + 1) adds nothing")
                last = parts.count
                for p in parts { XCTAssertTrue(p.pos.x.isFinite && p.pos.y.isFinite && p.pos.z.isFinite) }
            }
        }
    }

    func testSkinRowIsInUnlockOrder() {
        let free = WeaponSkin.unlockOrder.filter { $0.product == nil && !$0.isPro }.map(\.unlockLevel)
        XCTAssertEqual(free, free.sorted(), "finish row must go up by level: \(free)")
        XCTAssertEqual(WeaponSkin.unlockOrder.first?.id, "factory")
        XCTAssertEqual(Set(WeaponSkin.unlockOrder.map(\.id)), Set(WeaponSkin.catalogue.map(\.id)))
    }

    func testEveryWeaponDescribesItself() {
        for lang in [Lang.en, Lang.ar] {
            L.lang = lang
            for b in Blaster.all {
                XCTAssertFalse(b.kindLine.isEmpty, b.id)
                XCTAssertFalse(b.archLabel.isEmpty, b.id)
            }
            XCTAssertNotEqual(Blaster.by("arc").kindLine, Archetype27.disc.line, "arc thrower showed the disc text")
            XCTAssertNotEqual(Blaster.by("arc").archLabel, Blaster.by("magnum").archLabel)
        }
        L.lang = .en
    }

    // MARK: hits = what you see (owner: "I shoot some of them and they don't get damaged")

    private func box(model: String, size: Float, boss: Bool, coreScale: Float) throws -> (SIMD3<Float>, SIMD3<Float>) {
        let m = try LMesh.load(model)
        let s = size * (boss ? HitBox29.bossScale : HitBox29.droneScale)
        let r = s * coreScale
        let eye = m.muzzle * s
        return (simd_min(m.bboxMin * s, eye - SIMD3<Float>(repeating: r * 0.5)), simd_max(m.bboxMax * s, eye + SIMD3<Float>(repeating: r * 0.5)))
    }

    func testRayAtCentreAndEdgesRegistersForEveryEnemyAt5_30_100m() throws {
        var enemies: [(String, String, Float, Bool, Float)] = []
        for k in DroneKind.allCases { let l = DroneFactory.look(k); enemies.append((k.rawValue, l.model, l.size, false, 0.075)) }
        for k in BossKind.allCases { let l = DroneFactory.look(k); enemies.append((k.rawValue, l.model, l.size, true, 0.07)) }
        enemies.append(("robot", "d_mech", Arena25.robotSize, false, 0.09))
        let o = SIMD3<Float>(0, 1.4, 0)
        for e in enemies {
            let (bmin, bmax) = try box(model: e.1, size: e.2, boss: e.3, coreScale: e.4)
            for dist: Float in [5, 30, 100] {
                for yaw: Float in [0, 0.7, 2.1] {
                    let q = simd_quatf(angle: yaw, axis: [0, 1, 0])
                    let c = SIMD3<Float>(0, 1.4, -dist)
                    let pad = HitBox29.pad(distance: dist)
                    // centre + 92 % of the way to each visible edge (the box corners projected toward the player)
                    var aims: [SIMD3<Float>] = [c + q.act((bmin + bmax) / 2)]
                    let mid = (bmin + bmax) / 2, half = (bmax - bmin) / 2
                    for ax in 0..<3 {
                        for sgn: Float in [-1, 1] {
                            var p = mid; p[ax] += sgn * half[ax] * 0.92
                            aims.append(c + q.act(p))
                        }
                    }
                    for a in aims {
                        let d = simd_normalize(a - o)
                        let t = HitBox29.ray(origin: o, dir: d, center: c, rotation: q, scale: 1, min: bmin, max: bmax, pad: pad)
                        XCTAssertNotNil(t, "\(e.0) at \(dist) m yaw \(yaw): aimed on the model but no hit")
                        if let t { XCTAssertLessThanOrEqual(t, Straight28.missLength, "\(e.0) beyond hitscan reach") }
                    }
                    // a clear miss stays a miss (2 m to the side)
                    let miss = simd_normalize(c + SIMD3<Float>(max(2, half.x * 4 + 1), 0, 0) - o)
                    XCTAssertNil(HitBox29.ray(origin: o, dir: miss, center: c, rotation: q, scale: 1, min: bmin, max: bmax, pad: pad), "\(e.0) at \(dist) m")
                }
            }
        }
    }

    func testTargetsAreBiggerAndHittableWhileAppearing() {
        XCTAssertGreaterThanOrEqual(HitBox29.droneScale, 1.6)
        XCTAssertGreaterThan(HitBox29.droneScale, Enemy27.scale)
        XCTAssertLessThanOrEqual(HitBox29.minSpawn, 0.2)
        // spawn / hold distances unchanged (build 15 "too close" fix stays)
        XCTAssertGreaterThanOrEqual(Spawn25.hold(boss: false), 3.5)
        // walls only stop shots at drones hiding behind real cover
        XCTAssertFalse(HitBox29.wallBlocks(hiding: false, wallDistance: 2, targetDistance: 6))
        XCTAssertTrue(HitBox29.wallBlocks(hiding: true, wallDistance: 2, targetDistance: 6))
        // blade / maul reach past the spawn band
        XCTAssertGreaterThanOrEqual(Arsenal27.bladeReach, 8)
        XCTAssertGreaterThanOrEqual(Arsenal27.maulRange, 8)
        XCTAssertFalse(Arsenal27.bladeHits(origin: .zero, fwd: [0, 0, -1], candidates: [(id: 1, pos: [0, 0, -6])]).isEmpty)
    }

    // MARK: first-person motion

    func testRecoilEveryWeaponKicksAndSettlesWithoutSnapping() {
        for b in Blaster.all {
            let p = Recoil29.profile(b)
            XCTAssertGreaterThan(p.back, 0, b.id); XCTAssertGreaterThan(p.pitch, 0, b.id)
            XCTAssertLessThan(p.back, 0.06, "\(b.id) kicks too far")
            var x: Float = 0, v: Float = p.back * 16
            var peak: Float = 0, minX: Float = 0
            for _ in 0..<60 { (x, v) = Recoil29.spring(x, v, target: 0, omega: 16, dt: 1 / 60); peak = max(peak, x); minX = min(minX, x) }
            XCTAssertGreaterThan(peak, 0, b.id)
            XCTAssertLessThan(abs(x), peak * 0.02, "\(b.id) has not settled after 1 s")
            XCTAssertGreaterThan(minX, -peak * 0.05, "\(b.id) overshoots (snaps back past rest)")
        }
        // the draw spring reaches 1 smoothly
        var r: Float = 0, rv: Float = 0
        for _ in 0..<40 { (r, rv) = Recoil29.spring(r, rv, target: 1, omega: 11, dt: 1 / 60) }
        XCTAssertGreaterThan(r, 0.97); XCTAssertLessThanOrEqual(r, 1.001)
    }

    // MARK: HUD layout persists across modes, matches and relaunch

    func testHUDLayoutPersistsAcrossEveryModeAndRelaunch() {
        let suite = "lumotag.b29.hud.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let screen = CGSize(width: 956, height: 440)
        let ins = (top: CGFloat(0), left: CGFloat(62), bottom: CGFloat(20), right: CGFloat(62))
        var tweaks: [String: HUDTweak28] = [:]
        tweaks[HUDLayout28.key(.fire, screen: screen)] = HUDTweak28(cx: 0.55, cy: 0.5, scale: 1.3, opacity: 0.8)
        tweaks[HUDLayout28.key(.aim, screen: screen)] = HUDTweak28(cx: 0.2, cy: 0.4, scale: 0.9, opacity: 1)
        do {
            let s = ProfileStore(defaults: defaults)
            s.profile.settings.hudLayout28 = tweaks
            s.profile.settings.adsHold = true
            s.profile.settings.aimAssist = .low
            s.profile.settings.minimalRadar = true
            s.profile.settings.callouts28 = false
            s.profile.settings.damageNumbers = false
            s.profile.settings.crosshair = .chevron
        }
        // relaunch (a new store reading the same save) and an app update (save re-encoded / decoded)
        let s2 = ProfileStore(defaults: defaults)
        XCTAssertEqual(s2.profile.settings.hudLayout28, tweaks)
        let data = try! JSONEncoder().encode(s2.profile)
        let back = try! JSONDecoder().decode(Profile.self, from: data)
        XCTAssertEqual(back.settings.hudLayout28, tweaks)
        XCTAssertTrue(back.settings.adsHold); XCTAssertEqual(back.settings.aimAssist, .low)
        XCTAssertTrue(back.settings.minimalRadar); XCTAssertFalse(back.settings.callouts28)
        XCTAssertFalse(back.settings.damageNumbers); XCTAssertEqual(back.settings.crosshair, .chevron)
        // every mode builds its HUD with its own options; the saved fire / aim spots must win in all of them
        let safe = HUDLayout28.safeRect(screen: screen, insets: ins)
        let variants: [(String, Bool, Bool, CGFloat)] = [("solo", false, false, 0), ("treasure", true, false, 0), ("robots", false, true, 0),
                                                         ("bars", false, false, 90), ("practice", false, false, 0), ("longRange", false, false, 0)]
        for v in variants {
            let l0 = MinimalHUDLayout.make(screen: screen, insets: ins, treasure: v.1, bars: v.3, gadget: v.2)
            let l = HUDLayout28.tweaked(l0, screen: screen, safe: safe, tweaks: HUDLayout28.resolved(s2.profile.settings.hudLayout28, screen: screen))
            XCTAssertEqual(l.fire.midX, 0.55 * screen.width, accuracy: 1, v.0)
            XCTAssertEqual(l.fire.midY, 0.5 * screen.height, accuracy: 1, v.0)
            XCTAssertEqual(l.fire.width, l0.fire.width * 1.3, accuracy: 0.5, v.0)
            XCTAssertEqual(l.aim.midX, 0.2 * screen.width, accuracy: 1, v.0)
        }
        // party (friends) mode now uses the same saved layout
        XCTAssertTrue(HUDLayout28.hasLayout(s2.profile.settings.hudLayout28, screen: screen))
        // a screen measured a few points differently (editor vs match) still finds it
        let near = CGSize(width: 954, height: 438)
        XCTAssertTrue(HUDLayout28.hasLayout(s2.profile.settings.hudLayout28, screen: near))
        XCTAssertNotNil(HUDLayout28.resolved(s2.profile.settings.hudLayout28, screen: near)[HUDLayout28.key(.fire, screen: near)])
        // a different device does not borrow it
        XCTAssertFalse(HUDLayout28.hasLayout(s2.profile.settings.hudLayout28, screen: CGSize(width: 844, height: 390)))
        defaults.removePersistentDomain(forName: suite)
    }
}
