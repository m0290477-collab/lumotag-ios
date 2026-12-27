import Foundation
import RealityKit
import UIKit

/// Build 25: the carried gadget in robot / drone modes. Light effects only (rings, glows, beams), no blood.
struct GadgetState25 {
    var gadget: Gadget?
    var charges = 0
    var lastUsed: Double?
    var ready = false
    /// pulse orb in flight
    var orb: Entity?
    var orbFrom = SIMD3<Float>.zero
    var orbTo = SIMD3<Float>.zero
    var orbT: Float = -1
    /// trap beacon on the floor
    var trap: Entity?
    var trapPos = SIMD3<Float>.zero
    var trapUntil: Double = 0
    var trapTick: Double = 0
    /// radar reveal
    var radarUntil: Double = 0
    /// sentry drone
    var sentry: Entity?
    var sentryUntil: Double = 0
    var sentryNext: Double = 0
    var sentryAngle: Float = 0
    /// pre-match reminder shown once per run
    var reminded = false
}

extension SoloGame {
    var gadgetsAllowed: Bool { GadgetRules.allowed(kind: kind, arena: arenaMode, online: OnlineSession.current != nil) }

    /// Called every frame from `frame`: sets the gadget up once, runs its effects, keeps the HUD fields current.
    func gadgetFrame(_ dt: Float, _ pose: ArenaCore.Pose) {
        if !gadget25.reminded, case .warmup = state {
            gadget25.reminded = true
            toast(MatchReminder25.title, MatchReminder25.detail)
        }
        guard gadgetsAllowed else {
            if hud.gadget != nil { hud.gadget = nil }
            return
        }
        if !gadget25.ready {
            gadget25.ready = true
            let g = store.gadget ?? GadgetRules.starter
            gadget25.gadget = g
            gadget25.charges = GadgetRules.charges(g)
        }
        stepPulse(dt, pose)
        stepTrap(pose)
        stepSentry(dt, pose)
        guard let g = gadget25.gadget else { return }
        let wait = (GadgetRules.wait(lastUsed: gadget25.lastUsed, now: now, gadget: g) * 20).rounded() / 20
        if hud.gadget != g.rawValue { hud.gadget = g.rawValue }
        if hud.gadgetCharges != gadget25.charges { hud.gadgetCharges = gadget25.charges }
        if hud.gadgetWait != wait { hud.gadgetWait = wait }
        let on = now < gadget25.radarUntil || now < gadget25.trapUntil || now < gadget25.sentryUntil || gadget25.orbT >= 0
        if hud.gadgetOn != on { hud.gadgetOn = on }
    }

    /// The gadget ring on the HUD.
    func useGadget() {
        guard inPlay, !paused, gadgetsAllowed, let g = gadget25.gadget else { return }
        guard gadget25.charges > 0, GadgetRules.ready(lastUsed: gadget25.lastUsed, now: now, gadget: g) else {
            SFX.shared.play(.empty, volume: 0.5); return
        }
        gadget25.charges -= 1
        gadget25.lastUsed = now
        let pose = core.pose()
        let c = UIColor(hex: g.hex)
        Haptics.shared.heavy()
        popup(g.name.uppercased(), at: nil, color: g.hex, big: false)
        switch g {
        case .pulse:
            let fwd = flatFwd(pose)
            gadget25.orbFrom = pose.pos + fwd * 0.3 - SIMD3<Float>(0, 0.15, 0)
            gadget25.orbTo = pose.pos + fwd * GadgetRules.throwDistance - SIMD3<Float>(0, 0.9, 0)
            if let fy = core.floorY { gadget25.orbTo.y = fy + 0.1 }
            let e = gadgetOrb(c, radius: 0.05)
            e.position = gadget25.orbFrom
            core.root.addChild(e)
            gadget25.orb?.removeFromParent()
            gadget25.orb = e
            gadget25.orbT = 0
            SFX.shared.play(.whoosh, volume: 0.7)
        case .shieldDisc:
            shieldEnd = now + GadgetRules.duration(.shieldDisc)
            SFX.shared.play(.powerup)
        case .trap:
            var p = pose.pos + flatFwd(pose) * 2.5
            p.y = (core.floorY ?? (pose.pos.y - 1.3)) + 0.03
            gadget25.trap?.removeFromParent()
            let e = gadgetBeacon(c)
            e.position = p
            core.root.addChild(e)
            gadget25.trap = e
            gadget25.trapPos = p
            gadget25.trapUntil = now + GadgetRules.duration(.trap)
            gadget25.trapTick = now
            SFX.shared.play(.orb, volume: 0.8)
        case .radar:
            gadget25.radarUntil = now + GadgetRules.duration(.radar)
            var p = pose.pos; p.y = (core.floorY ?? (pose.pos.y - 1.3)) + 0.04
            _ = core.sprite("fx_ring", at: p, size: 0.6, color: c, alpha: 0.8, life: 0.9, grow: 9)
            SFX.shared.play(.ring, volume: 0.8)
            updateTags25(pose)
        case .canister:
            engine.heal(GadgetRules.canisterHeal)
            loadout.refill()
            syncWeaponHUD()
            core.lightFlash(at: pose.pos + pose.fwd * 0.4, color: c, intensity: 20000, radius: 1.5, life: 0.35)
            SFX.shared.play(.powerup)
        case .sentry:
            gadget25.sentry?.removeFromParent()
            let e = gadgetSentry(c)
            e.position = pose.pos + pose.right * GadgetRules.sentryOrbit + SIMD3<Float>(0, 0.2, 0)
            core.root.addChild(e)
            gadget25.sentry = e
            gadget25.sentryUntil = now + GadgetRules.duration(.sentry)
            gadget25.sentryNext = now + 0.4
            SFX.shared.play(.whoosh, volume: 0.6)
        }
        flushHUD(force: true)
    }

    /// Removes every gadget entity (match end / leaving).
    func gadgetCleanup() {
        gadget25.orb?.removeFromParent(); gadget25.orb = nil; gadget25.orbT = -1
        gadget25.trap?.removeFromParent(); gadget25.trap = nil; gadget25.trapUntil = 0
        gadget25.sentry?.removeFromParent(); gadget25.sentry = nil; gadget25.sentryUntil = 0
        gadget25.radarUntil = 0
    }

    var radarRevealing: Bool { now < gadget25.radarUntil }

    // MARK: effects

    private func stepPulse(_ dt: Float, _ pose: ArenaCore.Pose) {
        guard gadget25.orbT >= 0, let e = gadget25.orb else { return }
        gadget25.orbT += dt / 0.5
        let t = min(1, gadget25.orbT)
        var p = gadget25.orbFrom + (gadget25.orbTo - gadget25.orbFrom) * t
        p.y += sin(t * .pi) * 0.45
        e.position = p
        guard t >= 1 else { return }
        e.removeFromParent()
        gadget25.orb = nil
        gadget25.orbT = -1
        let c = UIColor(hex: Gadget.pulse.hex)
        let at = gadget25.orbTo
        _ = core.sprite("fx_ring", at: at + SIMD3<Float>(0, 0.02, 0), size: 0.4, color: c, alpha: 0.9, life: 0.5, grow: GadgetRules.pulseRadius * 5)
        _ = core.sprite("fx_glow", at: at + SIMD3<Float>(0, 0.25, 0), size: 0.6, color: c, alpha: 0.7, life: 0.3, grow: 2.5)
        core.burst(at: at + SIMD3<Float>(0, 0.1, 0), color: c, count: 18, speed: 2.2)
        core.lightFlash(at: at + SIMD3<Float>(0, 0.4, 0), color: c, intensity: 50000, radius: 3, life: 0.3)
        SFX.shared.play(.explosion, volume: 0.8)
        Haptics.shared.heavy()
        for d in drones where d.hp > 0 {
            let dist = Arena25.flat(d.position, at)
            let dmg = GadgetRules.pulseDamage(distance: dist)
            if dmg > 0 { damage(d, dmg, pose: pose, sound: false) }
        }
    }

    private func stepTrap(_ pose: ArenaCore.Pose) {
        guard let e = gadget25.trap else { return }
        if now >= gadget25.trapUntil {
            e.removeFromParent(); gadget25.trap = nil
            return
        }
        e.orientation = simd_quatf(angle: Float(now) * 1.8, axis: [0, 1, 0])
        guard now - gadget25.trapTick >= 0.5 else { return }
        gadget25.trapTick = now
        let c = UIColor(hex: Gadget.trap.hex)
        _ = core.sprite("fx_ring", at: gadget25.trapPos + SIMD3<Float>(0, 0.01, 0), size: 0.3, color: c, alpha: 0.6, life: 0.5, grow: GadgetRules.trapRadius * 6)
        for d in drones where d.hp > 0 && Arena25.flat(d.position, gadget25.trapPos) <= GadgetRules.trapRadius {
            d.stunUntil = max(d.stunUntil, now + Double(GadgetRules.trapSlow))
            core.beam(from: gadget25.trapPos + SIMD3<Float>(0, 0.08, 0), to: d.position, color: c, width: 0.008, life: 0.08)
            damage(d, GadgetRules.trapDPS / 2, pose: pose, sound: false)
        }
    }

    private func stepSentry(_ dt: Float, _ pose: ArenaCore.Pose) {
        guard let e = gadget25.sentry else { return }
        if now >= gadget25.sentryUntil {
            core.burst(at: e.position, color: UIColor(hex: Gadget.sentry.hex), count: 8, speed: 1)
            e.removeFromParent(); gadget25.sentry = nil
            return
        }
        gadget25.sentryAngle += dt * 0.9
        let a = gadget25.sentryAngle
        let flat = simd_normalize(SIMD3<Float>(pose.fwd.x, 0, pose.fwd.z) + 0.0001)
        let side = simd_normalize(SIMD3<Float>(pose.right.x, 0, pose.right.z) + 0.0001)
        let target = pose.pos + (side * cos(a) + flat * (0.35 + 0.3 * sin(a))) * GadgetRules.sentryOrbit + SIMD3<Float>(0, 0.22 + 0.04 * sin(a * 3), 0)
        e.position += (target - e.position) * min(1, dt * 4)
        e.orientation = simd_quatf(angle: Float(now) * 2.2, axis: [0, 1, 0])
        guard now >= gadget25.sentryNext else { return }
        gadget25.sentryNext = now + GadgetRules.sentryInterval
        let from = e.position
        guard let d = drones.filter({ $0.hp > 0 && $0.spawnT > 0.3 && simd_distance($0.position, from) <= GadgetRules.sentryRange })
            .min(by: { simd_distance($0.position, from) < simd_distance($1.position, from) }) else { return }
        let c = UIColor(hex: Gadget.sentry.hex)
        core.beam(from: from, to: d.position, color: c, width: 0.01, life: 0.08)
        core.impact(at: d.position, color: c)
        SFX.shared.play(.beam, volume: 0.35)
        damage(d, GadgetRules.sentryDamage, pose: pose, sound: false)
    }

    // MARK: models (own designs: simple glowing shapes, see gadgets_concept.png)

    private func gadgetOrb(_ c: UIColor, radius r: Float) -> Entity {
        let root = Entity()
        let shell = ModelEntity(mesh: FX.sphere(r), materials: [ArenaGearFactory.materials(c)["shell"]!])
        root.addChild(shell)
        let band = ModelEntity(mesh: GearMesh.cached("t", [r * 1.02, r * 0.12, 20], nil) { GearMesh.torus([r * 1.02, r * 0.12, 20]) }, materials: [FX.glow(c)])
        band.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        root.addChild(band)
        let ring = ModelEntity(mesh: GearMesh.cached("t", [r * 1.6, r * 0.06, 24], nil) { GearMesh.torus([r * 1.6, r * 0.06, 24]) }, materials: [FX.glow(c, alpha: 0.7)])
        root.addChild(ring)
        return root
    }

    private func gadgetBeacon(_ c: UIColor) -> Entity {
        let root = Entity()
        let m = ArenaGearFactory.materials(c)
        let base = ModelEntity(mesh: GearMesh.cached("y", [0.1, 0.04], nil) { GearMesh.cylY(0.1, 0.04) }, materials: [m["shell"]!])
        base.position.y = 0.02
        root.addChild(base)
        let top = ModelEntity(mesh: GearMesh.cached("y", [0.055, 0.05], nil) { GearMesh.cylY(0.055, 0.05) }, materials: [m["panel"]!])
        top.position.y = 0.065
        root.addChild(top)
        let light = ModelEntity(mesh: GearMesh.cached("y", [0.06, 0.012], nil) { GearMesh.cylY(0.06, 0.012) }, materials: [FX.glow(c)])
        light.position.y = 0.045
        root.addChild(light)
        let ring = ModelEntity(mesh: GearMesh.cached("t", [GadgetRules.trapRadius, 0.012, 48], nil) { GearMesh.torus([GadgetRules.trapRadius, 0.012, 48]) }, materials: [FX.glow(c, alpha: 0.75)])
        ring.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        ring.position.y = 0.01
        root.addChild(ring)
        return root
    }

    private func gadgetSentry(_ c: UIColor) -> Entity {
        let root = Entity()
        let m = ArenaGearFactory.materials(c)
        root.addChild(ModelEntity(mesh: FX.sphere(0.07), materials: [m["shell"]!]))
        let eye = ModelEntity(mesh: FX.sphere(0.022), materials: [FX.glow(c)])
        eye.position = [0, 0, -0.062]
        root.addChild(eye)
        let band = ModelEntity(mesh: GearMesh.cached("t", [0.072, 0.006, 28], nil) { GearMesh.torus([0.072, 0.006, 28]) }, materials: [FX.glow(c)])
        band.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        root.addChild(band)
        return root
    }
}
