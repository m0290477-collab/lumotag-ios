import AVFoundation
import RealityKit
import SwiftUI

// Build 28 match features: kill-streak abilities (every 10 kills a different super power), in-match callouts with
// directional arrows and voice, the first-time callout training and the emote wheel. Solo / robot / drone modes only
// (never the same-room party or online, where they would not be fair).

/// An off-screen enemy for the edge arrows / glow (angle: radians, 0 = ahead, + = right).
struct ThreatArrow28: Equatable, Identifiable {
    var id: Int
    var angle: Double
    var near: Bool
}

struct HUD28: Equatable {
    var streakFrac: Double = 0
    var kills = 0
    var ability: Ability28? = nil
    var abilityFrac: Double = 0
    var abilityLeft = 0
    var pending = false
    /// Bumped on every activation (the cinematic flash keys off it).
    var activation = 0
    var activated: Ability28? = nil
    var callout: Callout28? = nil
    var calloutID = 0
    var threats: [ThreatArrow28] = []
    var training = false
}

struct Build28State {
    var streak = KillStreak28()
    var gate = CalloutGate28()
    var lastScan: Double = 0
    var chainDepth = 0
    var orbitalLeft = 0
    var orbitalNext: Double = 0
    var swarmNext: Double = 0
    var blackHole: SIMD3<Float>? = nil
    var blackHoleTick: Double = 0
    var lastHUDLeft = -1
}

extension SoloGame {
    /// Abilities count in solo, defend, time attack, boss rush and the robot / drone arena — never in practice,
    /// treasure or the online race.
    var abilitiesAllowed: Bool {
        guard OnlineSession.current == nil else { return false }
        if arenaMode != nil { return arenaMode?.usesRobots ?? false }
        return kind != .practice && kind != .treasure
    }

    // MARK: kills / death / cleanup

    func b28Killed(at pos: SIMD3<Float>, pose: ArenaCore.Pose) {
        guard abilitiesAllowed, state != .over else { return }
        // chain lightning: a kill arcs to the two nearest drones (limited depth so it can never loop)
        if b28.streak.active == .chainLightning && b28.chainDepth < 3 {
            b28.chainDepth += 1
            let near = drones.filter { $0.hp > 0 && $0.spawnT >= 0.6 }
                .sorted { simd_distance($0.position, pos) < simd_distance($1.position, pos) }.prefix(2)
            for dr in near where simd_distance(dr.position, pos) < 6 {
                let mid = (pos + dr.position) / 2 + SIMD3<Float>(Float.random(in: -0.15...0.15), 0.2, Float.random(in: -0.15...0.15))
                let c = UIColor(hex: Ability28.chainLightning.hex)
                core.beam(from: pos, to: mid, color: c, width: 0.012, life: 0.16)
                core.beam(from: mid, to: dr.position, color: c, width: 0.012, life: 0.16)
                core.impact(at: dr.position, color: c)
                damage(dr, max(20, dr.maxHP / 2), pose: pose, sound: false)
            }
            b28.chainDepth -= 1
        }
        let before = b28.streak.granted
        if let a = b28.streak.kill(roll: Double.random(in: 0..<1)) { activate(a, pose: pose) }
        if b28.streak.granted == before && b28.streak.kills == KillStreak28.every - 3 {
            popup(L.lang == .ar ? "3 للقدرة!" : L.tr("3 TO SUPER!"), at: nil, color: 0xFFE14A, big: false)
        }
        syncB28HUD()
    }

    /// The player went down: the streak resets and any ability ends.
    func b28Down() {
        if b28.streak.active != nil { endAbilityEffects() }
        b28.streak.playerDown()
        syncB28HUD()
    }

    /// Match over / leave / restart: nothing carries over, every effect is removed.
    func b28Cleanup() {
        endAbilityEffects()
        b28.streak.clear()
        hud.b28 = HUD28()
    }

    private func endAbilityEffects() {
        b28.blackHole = nil
        b28.orbitalLeft = 0
        if powerEnd[.rapid] != nil && b28.streak.active == .overdrive { powerEnd[.rapid] = now; powerEnd[.double] = now }
        if b28.streak.active == .timeSlow { powerEnd[.slowmo] = now }
    }

    // MARK: activation

    func activate(_ a: Ability28, pose: ArenaCore.Pose) {
        let c = UIColor(hex: a.hex)
        hud.b28.activation += 1
        hud.b28.activated = a
        hud.shake += 1
        banner(a.name, sub: a.line, color: a.hex, sound: .abilityOn)
        Haptics.shared.heavy()
        core.lightFlash(at: pose.pos + pose.fwd * 1.2, color: c, intensity: 90_000, radius: 4, life: 0.5)
        core.burst(at: pose.pos + pose.fwd * 1.4, color: c, count: 30, speed: 2.2)
        switch a {
        case .timeSlow:
            powerEnd[.slowmo] = now + a.duration
            startSlowmo(0.6)
        case .plasmaNova:
            let centre = pose.pos
            for k in 0..<3 {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(k) * 0.12) { [weak self] in
                    _ = self?.core.sprite("fx_ring", at: centre + pose.fwd * 0.6, size: 1.2 + Float(k) * 1.4, color: c, alpha: 0.9, life: 0.6, grow: 4)
                }
            }
            for dr in drones where dr.hp > 0 && simd_distance(dr.position, centre) < 8 {
                core.explosion(at: dr.position, color: c, big: false, wreck: false)
                damage(dr, dr.boss != nil ? 260 : 9_999, pose: pose, sound: false)
            }
            SFX.shared.play(.explosionBig)
        case .orbitalStrike:
            b28.orbitalLeft = 6
            b28.orbitalNext = now + 0.35
        case .homingSwarm:
            b28.swarmNext = now + 0.2
        case .blackHole:
            b28.blackHole = pose.pos + pose.fwd * 3.5 + pose.up * 0.1
            b28.blackHoleTick = now
            SFX.shared.play(.portal, volume: 0.8)
        case .overdrive:
            powerEnd[.rapid] = now + a.duration
            powerEnd[.double] = now + a.duration
        case .shieldAura:
            shieldEnd = max(shieldEnd, now + a.duration)
        case .chainLightning:
            break
        }
        syncB28HUD()
        flushHUD(force: true)
    }

    // MARK: per frame

    func build28Frame(_ dt: Float, _ pose: ArenaCore.Pose) {
        if state == .over || hud.over {
            if b28.streak.active != nil || b28.streak.kills > 0 || b28.blackHole != nil { b28Cleanup() }
            return
        }
        if abilitiesAllowed {
            let r = b28.streak.tick(Double(dt), roll: Double.random(in: 0..<1))
            if let ended = r.ended {
                if ended == .blackHole { b28.blackHole = nil }
                if ended == .orbitalStrike { b28.orbitalLeft = 0 }
                popup(L.lang == .ar ? "خلصت القدرة" : L.tr("SUPER ENDED"), at: nil, color: 0xBBBBBB, big: false)
            }
            if let g = r.granted { activate(g, pose: pose) }
            abilityFrame(pose)
            syncB28HUD()
        }
        if GameConfig.settings.callouts28, state == .fighting, now - b28.lastScan > 0.25 {
            b28.lastScan = now
            calloutScan(pose)
        }
    }

    private func abilityFrame(_ pose: ArenaCore.Pose) {
        guard let a = b28.streak.active else { return }
        let c = UIColor(hex: a.hex)
        switch a {
        case .orbitalStrike:
            if b28.orbitalLeft > 0 && now >= b28.orbitalNext {
                b28.orbitalLeft -= 1
                b28.orbitalNext = now + 0.65
                if let dr = drones.filter({ $0.hp > 0 && $0.spawnT >= 0.6 }).randomElement() {
                    let top = dr.position + SIMD3<Float>(0, 9, 0)
                    core.beam(from: top, to: dr.position, color: c, width: 0.06, life: 0.35)
                    core.sprite("fx_ring", at: dr.position, size: 0.8, color: c, alpha: 1, life: 0.4, grow: 2.5)
                    core.explosion(at: dr.position, color: c, big: true, wreck: false)
                    SFX.shared.play(.explosionBig, volume: 0.8)
                    damage(dr, dr.boss != nil ? 220 : 9_999, pose: pose, sound: false)
                }
            }
        case .homingSwarm:
            if now >= b28.swarmNext {
                b28.swarmNext = now + 0.9
                let muzzle = core.muzzle(pose)
                let targets = drones.filter { $0.hp > 0 && $0.spawnT >= 0.6 }
                    .sorted { simd_distance($0.position, pose.pos) < simd_distance($1.position, pose.pos) }.prefix(3)
                for (k, dr) in targets.enumerated() {
                    DispatchQueue.main.asyncAfter(deadline: .now() + Double(k) * 0.08) { [weak self] in
                        guard let self, dr.hp > 0, dr.parts.root.parent != nil else { return }
                        let side = SIMD3<Float>(Float(k - 1) * 0.25, 0.3, 0)
                        let mid = (muzzle + dr.position) / 2 + side
                        self.core.beam(from: muzzle, to: mid, color: c, width: 0.008, life: 0.14)
                        self.core.beam(from: mid, to: dr.position, color: c, width: 0.008, life: 0.14)
                        self.core.explosion(at: dr.position, color: c, big: false, wreck: false)
                        self.damage(dr, max(30, dr.maxHP / 3), pose: pose, sound: k == 0)
                    }
                }
                if !targets.isEmpty { SFX.shared.play(.shotSwarm, volume: 0.7) }
            }
        case .blackHole:
            guard let bh = b28.blackHole else { return }
            if Int(now * 10) % 3 == 0 { core.sprite("fx_ring", at: bh, size: 0.7, color: c, alpha: 0.8, life: 0.35, grow: 0.3) }
            for dr in drones where dr.hp > 0 && simd_distance(dr.position, bh) < 6 {
                dr.stunUntil = max(dr.stunUntil, now + 0.25)
                dr.parts.root.position += (bh - dr.position) * 0.08
            }
            if now - b28.blackHoleTick > 0.5 {
                b28.blackHoleTick = now
                for dr in drones where dr.hp > 0 && simd_distance(dr.position, bh) < 1.2 {
                    damage(dr, dr.boss != nil ? 30 : 60, pose: pose, sound: false)
                }
            }
        default:
            break
        }
    }

    func syncB28HUD() {
        var h = hud.b28
        h.streakFrac = b28.streak.progress
        h.kills = b28.streak.kills
        h.ability = b28.streak.active
        h.abilityFrac = (b28.streak.timerFrac * 40).rounded() / 40
        h.abilityLeft = Int(ceil(max(0, b28.streak.left)))
        h.pending = b28.streak.pending
        hud.b28 = h
    }

    // MARK: callouts

    private func calloutScan(_ pose: ArenaCore.Pose) {
        var threats: [(angle: Double, distance: Float)] = []
        var arrows: [ThreatArrow28] = []
        for d in drones where d.hp > 0 && d.spawnT >= 0.6 {
            let v = d.position - pose.pos
            let flat = SIMD3<Float>(v.x, 0, v.z)
            let fwd = simd_normalize(SIMD3<Float>(pose.fwd.x, 0, pose.fwd.z) + SIMD3<Float>(0, 0, 0.0001))
            let right = simd_normalize(SIMD3<Float>(pose.right.x, 0, pose.right.z) + SIMD3<Float>(0.0001, 0, 0))
            let a = atan2(Double(simd_dot(flat, right)), Double(simd_dot(flat, fwd)))
            let dist = simd_length(v)
            threats.append((a, dist))
            if abs(a) > 0.55 && arrows.count < 4 { arrows.append(ThreatArrow28(id: d.uid, angle: a, near: dist < 4.5)) }
        }
        hud.b28.threats = arrows
        guard let c = Callout28.pick(threats: threats), b28.gate.allow(c, now: now) else { return }
        hud.b28.calloutID += 1
        hud.b28.callout = c
        let id = hud.b28.calloutID
        SFX.shared.play(.calloutPing, volume: 0.7)
        if c == .behind { Haptics.shared.warning() }
        if GameConfig.settings.voiceCallouts28 { CalloutVoice28.shared.say(c.spoken, arabic: L.lang == .ar) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            guard let self, self.hud.b28.calloutID == id else { return }
            self.hud.b28.callout = nil
        }
    }

    // MARK: training / emotes

    func finishTraining28() {
        Training28.markSeen()
        hud.b28.training = false
        holding = false
        flushHUD(force: true)
    }

    func playEmote(_ e: Emote28) {
        guard state != .over, !paused else { return }
        core.weapon.play(emote: e)
        Haptics.shared.tap()
    }
}

/// Spoken callouts: Apple's on-device speech voices (English / Arabic). Nothing is recorded or sent.
final class CalloutVoice28 {
    static let shared = CalloutVoice28()
    private let synth = AVSpeechSynthesizer()
    func say(_ text: String, arabic: Bool) {
        guard !AppEnv.uiTest, SFX.shared.enabled, SFX.shared.voiceLevel > 0.01 else { return }
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: arabic ? "ar-SA" : "en-US")
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.08
        u.volume = min(1, max(0.1, SFX.shared.voiceLevel))
        synth.speak(u)
    }
}
