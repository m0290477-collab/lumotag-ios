import ARKit
import QuartzCore
import RealityKit
import SwiftUI

/// Build 24 state for the training and robot modes (kept in one value so SoloGame only grows by one property).
struct Arena24State {
    /// Build 25: the floor weapon the Pick up button names (aimed at / standing next to).
    var aimedPickup: Int? = nil
    var start: Double = 0
    var end: Double = 0
    var hits = 0
    var reactions: [Double] = []
    var kills = 0
    var weakSpots = 0
    var mine = 0               // team score (TDM), control % (zone), captures, ladder step, rounds won
    var theirs = 0             // enemy team score / their control / rounds lost
    var mineF: Double = 0
    var theirsF: Double = 0
    var wave = 0
    var round = 0
    var respawnUntil: Double = 0
    var allyShot = false
    var allies: [Entity] = []
    var allyTimer: Double = 2
    var enemyAllyTimer: Double = 7
    var zone: SIMD3<Float>? = nil
    var zoneEntity: Entity? = nil
    var base: SIMD3<Float>? = nil
    var baseEntity: Entity? = nil
    var corePos: SIMD3<Float>? = nil
    var coreEntity: Entity? = nil
    var carrying = false
    var pickups: [FloorWeapon] = []
    var trialWeapon: String? = nil
    var nextReflex: Double = 0
    var spawnDelay: Double = 0
    var robotIndex = 0
    var nextRetarget: Double = 0
    var finished = false
    var won = false
    var longest: Double = 0
    var long75 = 0
    var weaponKills: [String: Int] = [:]

    struct FloorWeapon {
        let blaster: Blaster
        let root: Entity
        var pos: SIMD3<Float>
        var readyAt: Double = 0
    }
}

extension SoloGame {
    // MARK: - Start

    func beginArena(_ pose: ArenaCore.Pose) {
        guard let m = arenaMode else { return }
        core.portal.close()
        b24 = Arena24State()
        b24.start = now
        b24.end = now + m.defaultSeconds
        practiceEnd = 0
        hud.arenaTitle = m.title
        hud.banner = m == .aimDrills ? "\(m.title) · \(drill.name)" : m.title
        state = .intro(1.2)
        SFX.shared.play(.go)
        switch m {
        case .trainingRange:
            for i in 0..<3 { addTrainingTarget(pose, hit: i) }
            placeFloorWeapons(pose, count: 3)
        case .aimDrills:
            b24.nextReflex = now + 1.4
            if drill != .reflex { addDrillTarget(pose) }
        case .botsTDM:
            spawnAllies(pose)
            queueRobots(ArenaRules.tdmTargetAlive(botDifficulty))
            placeFloorWeapons(pose, count: 2)
        case .weaponLadder:
            setTrialWeapon(ArenaRules.ladderWeapons()[0], announce: false)
            queueRobots(3)
        case .zoneControl:
            let fwd = flatFwd(pose)
            let fy = core.floorY ?? (pose.pos.y - 1.35)
            let d = Arena25.objectiveDistance   // build 25: ≥ 4 m (was 2.4 m: robots circling it came inside 2.5 m and jittered)
            let z = SIMD3<Float>(pose.pos.x + fwd.x * d, fy, pose.pos.z + fwd.z * d)
            let pad = DroneFactory.floorPad(color: UIColor(hex: 0x7B5CFF), radius: ArenaRules.zoneRadius)
            pad.position = z + SIMD3<Float>(0, 0.01, 0)
            core.root.addChild(pad)
            b24.zone = z
            b24.zoneEntity = pad
            queueRobots(3)
        case .captureCore:
            let fwd = flatFwd(pose)
            let fy = core.floorY ?? (pose.pos.y - 1.35)
            let d = Arena25.objectiveDistance + 0.5
            b24.base = SIMD3<Float>(pose.pos.x, fy, pose.pos.z)
            let basePad = DroneFactory.floorPad(color: UIColor(hex: 0x3DF5FF), radius: 0.6)
            basePad.position = b24.base! + SIMD3<Float>(0, 0.01, 0)
            core.root.addChild(basePad)
            b24.baseEntity = basePad
            let cp = SIMD3<Float>(pose.pos.x + fwd.x * d, fy, pose.pos.z + fwd.z * d)
            let c = DroneFactory.defenceCore()
            DroneFactory.flashCore(c, frac: 0)
            c.position = cp
            core.root.addChild(c)
            b24.corePos = cp
            b24.coreEntity = c
            queueRobots(3)
        case .survival:
            b24.wave = 0
            nextSurvivalWave()
            placeFloorWeapons(pose, count: 3)
        case .sniperDuel:
            for _ in 0..<2 { spawnFarRobot(pose) }
        case .oneShot:
            b24.round = 0
            nextOneShotRound()
        }
        if m.usesRobots { spawnTimer = 0.8 }
    }

    func flatFwd(_ pose: ArenaCore.Pose) -> SIMD3<Float> {
        simd_normalize(SIMD3<Float>(pose.fwd.x, 0, pose.fwd.z) + SIMD3<Float>(0.0001, 0, 0))
    }

    // MARK: - Frame

    func arenaFrame(_ dt: Float, _ pose: ArenaCore.Pose) {
        guard let m = arenaMode else { return }
        if case .warmup = state { return }
        if state == .over { return }
        if m.usesRobots {
            soloFrame(dt, pose)
            if state == .over { return }
        } else {
            practiceFrame(dt, pose)
            moveTargets(pose)
        }
        updateFloorWeapons(pose)
        let left = max(0, b24.end - now)
        hud.timeLeft = Int(ceil(left))
        hud.respawnIn = b24.respawnUntil > now ? Int(ceil(b24.respawnUntil - now)) : nil
        guard state == .fighting else { return }
        switch m {
        case .trainingRange:
            hud.arenaLine = trainingLine()
            if left <= 0 { endArena(won: true) }
        case .aimDrills:
            drillFrame(pose)
            hud.arenaLine = "\(drill.name) · \(b24.hits)"
            if left <= 0 { endArena(won: true) }
        case .botsTDM:
            alliesFrame(pose, dt: dt)
            refillRobots(ArenaRules.tdmTargetAlive(botDifficulty), dt: dt)
            hud.arenaLine = (L.lang == .ar ? "فريقك " : L.tr("YOU ")) + "\(b24.mine) – \(b24.theirs)" + (L.lang == .ar ? " روبوتات" : L.tr(" BOTS"))
            hud.arenaFrac = Double(b24.mine) / Double(ArenaRules.tdmTarget)
            hud.arenaFracB = Double(b24.theirs) / Double(ArenaRules.tdmTarget)
            if b24.mine >= ArenaRules.tdmTarget { endArena(won: true) }
            else if b24.theirs >= ArenaRules.tdmTarget { endArena(won: false) }
            else if left <= 0 { endArena(won: b24.mine > b24.theirs) }
        case .weaponLadder:
            refillRobots(3, dt: dt)
            let total = ArenaRules.ladderWeapons().count
            hud.arenaLine = (L.lang == .ar ? "السلّم " : L.tr("Ladder ")) + "\(min(b24.mine + 1, total))/\(total) · \(loadout.current.name)"
            hud.arenaFrac = Double(b24.mine) / Double(total)
            if left <= 0 { endArena(won: false) }
        case .zoneControl:
            zoneFrame(pose, dt: dt)
            refillRobots(3, dt: dt)
            hud.arenaLine = (L.lang == .ar ? "سيطرتك " : L.tr("You ")) + "\(Int(b24.mineF))% · " + (L.lang == .ar ? "الروبوتات " : L.tr("Bots ")) + "\(Int(b24.theirsF))%"
            hud.arenaFrac = b24.mineF / 100
            hud.arenaFracB = b24.theirsF / 100
            if b24.mineF >= 100 { endArena(won: true) }
            else if b24.theirsF >= 100 { endArena(won: false) }
            else if left <= 0 { endArena(won: b24.mineF > b24.theirsF) }
        case .captureCore:
            captureFrame(pose)
            refillRobots(3, dt: dt)
            hud.arenaLine = (L.lang == .ar ? "خطفت " : L.tr("Captures ")) + "\(b24.mine)/\(ArenaRules.captureTarget)" + (b24.carrying ? (L.lang == .ar ? " · ارجع لقاعدتك!" : L.tr(" · bring it home!")) : "")
            hud.arenaFrac = Double(b24.mine) / Double(ArenaRules.captureTarget)
            if b24.mine >= ArenaRules.captureTarget { endArena(won: true) } else if left <= 0 { endArena(won: false) }
        case .survival:
            if drones.isEmpty && spawnQueue.isEmpty {
                b24.spawnDelay -= Double(dt)
                if b24.spawnDelay <= 0 { nextSurvivalWave() }
            }
            hud.arenaLine = (L.lang == .ar ? "الموجة " : L.tr("Wave ")) + "\(b24.wave) · " + (L.lang == .ar ? "إسقاطات " : L.tr("Takedowns ")) + "\(b24.kills)"
        case .sniperDuel:
            sniperFrame(pose)
            hud.arenaLine = (L.lang == .ar ? "قنّاصة " : L.tr("Snipers ")) + "\(b24.kills)/8"
            hud.arenaFrac = Double(b24.kills) / 8
            if b24.kills >= 8 { endArena(won: true) } else if left <= 0 { endArena(won: false) }
        case .oneShot:
            hud.arenaLine = (L.lang == .ar ? "الجولة " : L.tr("Round ")) + "\(min(b24.round, ArenaRules.oneShotRounds))/\(ArenaRules.oneShotRounds) · \(b24.mine)–\(b24.theirs)"
            if drones.isEmpty && spawnQueue.isEmpty && b24.spawnDelay <= 0 && b24.respawnUntil <= now {
                b24.mine += 1
                banner(L.lang == .ar ? "ربحت الجولة" : L.tr("ROUND WON"), color: 0x5BE36B)
                afterOneShotRound()
            } else if b24.spawnDelay > 0 {
                b24.spawnDelay -= Double(dt)
                if b24.spawnDelay <= 0 { nextOneShotRound() }
            }
            if left <= 0 { endArena(won: b24.mine > b24.theirs) }
        }
    }

    // MARK: - Robots

    func queueRobots(_ n: Int) {
        for _ in 0..<max(0, n) {
            let hp = arenaMode == .oneShot ? 1 : botDifficulty.hp + (arenaMode == .survival ? b24.wave * 10 : 0)
            spawnQueue.append((DroneSpec(kind: .stinger, hp: hp), nil, hp))
        }
    }

    /// Keep `alive` enemies in the room (a killed robot comes back after a short pause).
    func refillRobots(_ alive: Int, dt: Float) {
        if drones.count + spawnQueue.count < alive {
            b24.spawnDelay -= Double(dt)
            if b24.spawnDelay <= 0 {
                queueRobots(1)
                b24.spawnDelay = 1.6
            }
        }
    }

    /// Called by `spawn` for every unit in a robot mode: label, rate of fire, damage for the difficulty.
    func arenaDecorate(_ d: Drone) {
        b24.robotIndex += 1
        d.label = BotNames.name(b24.robotIndex, ally: false)
        d.fireOverride = arenaMode == .oneShot ? 1.6 : botDifficulty.fireEvery
        d.damageOverride = arenaMode == .oneShot ? 1 : botDifficulty.damage
        if arenaMode == .zoneControl, let z = b24.zone {
            d.center = z
            d.radius = Arena25.orbitRadius(objective: z, player: core.pose().pos, unit: Float.random(in: 0...1))
            d.targetRadius = d.radius
        }
        if arenaMode == .captureCore, let c = b24.corePos {
            d.center = c
            d.radius = Arena25.orbitRadius(objective: c, player: core.pose().pos, unit: Float.random(in: 0...1))
        }
    }

    func arenaKilled(_ d: Drone, at pos: SIMD3<Float>, crit: Bool, from origin: SIMD3<Float>) {
        guard let m = arenaMode else { return }
        let byAlly = b24.allyShot
        let dist = Double(simd_distance(pos, origin))
        if !byAlly {
            b24.kills += 1
            if crit { b24.weakSpots += 1 }
            b24.longest = max(b24.longest, dist)
            if dist >= 75 { b24.long75 += 1 }
            b24.weaponKills[loadout.current.id, default: 0] += 1
        }
        switch m {
        case .botsTDM:
            b24.mine += 1
        case .weaponLadder where !byAlly:
            b24.mine += 1
            let list = ArenaRules.ladderWeapons()
            if b24.mine >= list.count { endArena(won: true) } else { setTrialWeapon(list[b24.mine], announce: true) }
        default: break
        }
    }

    /// Shield gone (or any hit in One shot).
    func arenaKnocked() {
        guard let m = arenaMode, state != .over else { return }
        trigger = false
        burstLeft = 0
        hud.hurtPulse += 1
        switch m {
        case .survival, .sniperDuel:
            endArena(won: false)
        case .oneShot:
            guard b24.respawnUntil <= now else { return }
            b24.theirs += 1
            banner(L.lang == .ar ? "خسرت الجولة" : L.tr("ROUND LOST"), color: 0xFF4A4A, sound: .lose)
            clearRobots()
            afterOneShotRound()
        default:
            guard b24.respawnUntil <= now else { return }
            if m == .botsTDM { b24.theirs += 1 }
            if m == .captureCore && b24.carrying { dropCore() }
            b24.respawnUntil = now + ArenaRules.respawnSeconds
            orbs.forEach { releaseOrb($0.entity) }
            orbs.removeAll()
            engine.respawn()
            banner(L.lang == .ar ? "انطفيت — ترجع بعد 3" : L.tr("DOWN — back in 3"), color: 0xFF4A4A, sound: .lose)
        }
    }

    func clearRobots() {
        for d in drones { d.parts.root.removeFromParent() }
        drones.removeAll()
        spawnQueue.removeAll()
        orbs.forEach { releaseOrb($0.entity) }
        orbs.removeAll()
    }

    // MARK: Team vs bots: robot allies

    func spawnAllies(_ pose: ArenaCore.Pose) {
        for i in 0..<2 {
            let p = DroneFactory.robot(ally: true)
            core.root.addChild(p.root)
            b24.allies.append(p.root)
            p.root.position = allySpot(pose, index: i, halfHeight: p.halfHeight)
        }
    }

    func allySpot(_ pose: ArenaCore.Pose, index i: Int, halfHeight: Float) -> SIMD3<Float> {
        let fwd = flatFwd(pose)
        let right = simd_normalize(simd_cross(fwd, SIMD3<Float>(0, 1, 0)))
        let fy = core.floorY ?? (pose.pos.y - 1.35)
        let side: Float = i == 0 ? -1 : 1
        // build 25: allies stand ≥ 2.5 m away, ~55° to each side and a little ahead (were 1.6 m beside you)
        let off = Arena25.allyOffset(side: side)
        var p = pose.pos + right * off.x + fwd * off.y
        p.y = fy + halfHeight
        return p
    }

    func alliesFrame(_ pose: ArenaCore.Pose, dt: Float) {
        for (i, a) in b24.allies.enumerated() {
            let target = allySpot(pose, index: i, halfHeight: a.position.y - (core.floorY ?? (pose.pos.y - 1.35)))
            a.position += (target - a.position) * min(1, dt * 1.5)
            if let e = drones.first {
                a.look(at: SIMD3<Float>(e.position.x, a.position.y, e.position.z), from: a.position, relativeTo: core.root)
            }
        }
        b24.allyTimer -= Double(dt)
        if b24.allyTimer <= 0, !b24.allies.isEmpty, let target = drones.filter({ $0.spawnT >= 1 }).randomElement() {
            b24.allyTimer = Double.random(in: 2.2...3.6) / max(0.6, botDifficulty.reward)
            let a = b24.allies[Int.random(in: 0..<b24.allies.count)]
            let from = a.position + SIMD3<Float>(0, 0.25, 0)
            core.beam(from: from, to: target.position, color: UIColor(hex: 0x3DF5FF), width: 0.008)
            b24.allyShot = true
            damage(target, max(10, botDifficulty.hp / 3), pose: pose, sound: false)
            b24.allyShot = false
        }
        // enemy robots knock an ally now and then (their team scores)
        b24.enemyAllyTimer -= Double(dt)
        if b24.enemyAllyTimer <= 0, !b24.allies.isEmpty, let shooter = drones.filter({ $0.spawnT >= 1 }).randomElement() {
            b24.enemyAllyTimer = Double.random(in: 7...11) / botDifficulty.reward
            let a = b24.allies[Int.random(in: 0..<b24.allies.count)]
            core.beam(from: shooter.position, to: a.position, color: UIColor(hex: 0xFF3B3B), width: 0.008)
            core.burst(at: a.position, color: UIColor(hex: 0x3DF5FF), count: 10)
            b24.theirs += 1
            popup(L.lang == .ar ? "روبوت حليف انطفى" : L.tr("ALLY BOT DOWN"), at: a.position, color: 0xFF4A4A, big: false)
        }
    }

    // MARK: Weapon ladder / floor weapons

    /// Puts `b` in the main slot for this match only (nothing is unlocked or bought).
    func setTrialWeapon(_ b: Blaster, announce: Bool) {
        let sec = loadout.weapons.count > 1 ? loadout.weapons[1] : b
        let secTune = loadout.tunes.count > 1 ? loadout.tunes[1] : 0
        loadout = Loadout(primary: b, secondary: sec, tunes: [0, secTune])
        core.weapon.cancelReload()
        core.weapon.set(b, skin: store.skin(for: b), animated: true)
        b24.trialWeapon = b.id
        applyZoom()
        syncWeaponHUD()
        if announce {
            banner(b.name.uppercased(), sub: L.lang == .ar ? "سلاح جديد" : L.tr("NEW WEAPON"), color: 0xFFC13D, sound: .perk)
            Haptics.shared.success()
        }
    }

    func placeFloorWeapons(_ pose: ArenaCore.Pose, count: Int) {
        let fy = core.floorY ?? (pose.pos.y - 1.35)
        let fwd = flatFwd(pose)
        let facing = atan2(fwd.z, fwd.x)
        let choices = pickupPool.isEmpty ? Blaster.all.filter { $0.id != loadout.current.id }.shuffled() : pickupPool
        for i in 0..<min(count, choices.count) {
            let ang = facing + Float(i - count / 2) * 0.9 + Float.random(in: -0.2...0.2)
            let r = Arena25.padDistance(roomFree: arena?.free(atAngle: ang), unit: Float.random(in: 0...1))   // build 25: ≥ 2.5 m
            let p = SIMD3<Float>(pose.pos.x + cos(ang) * r, fy, pose.pos.z + sin(ang) * r)
            let root = Entity()
            root.addChild(DroneFactory.floorPad(color: UIColor(hex: 0xFFC13D), radius: 0.32))
            if let holo = DroneFactory.weaponHologram(choices[i], skin: store.skin(for: choices[i])) {
                holo.scale = SIMD3<Float>(repeating: 2.2)
                holo.position.y = 0.22
                root.addChild(holo)
            }
            root.position = p
            core.root.addChild(root)
            b24.pickups.append(Arena24State.FloorWeapon(blaster: choices[i], root: root, pos: p))
        }
    }

    func updateFloorWeapons(_ pose: ArenaCore.Pose) {
        guard !b24.pickups.isEmpty else { hud.pickupName = nil; return }
        var nearest: (Int, Float)? = nil
        for i in b24.pickups.indices {
            let w = b24.pickups[i]
            let ready = w.readyAt <= now
            w.root.isEnabled = ready
            guard ready else { continue }
            if let holo = w.root.findEntity(named: "holo") {
                holo.orientation = simd_quatf(angle: Float(now) * 1.2, axis: [0, 1, 0])
            }
            let flat = SIMD2<Float>(w.pos.x - pose.pos.x, w.pos.z - pose.pos.z)
            let d = simd_length(flat)
            if d < ArenaRules.pickupRadius { pickUp(i); return }
            // build 25: the Pick up button shows only while you aim right at a pickup (≤ 0.35 m off the centre ray,
            // ≤ 6 m) or stand next to one (≤ 1.2 m); the button takes exactly that one
            let to = w.pos + SIMD3<Float>(0, 0.2, 0) - pose.pos
            let along = simd_dot(to, pose.fwd)
            let off = simd_length(to - pose.fwd * along)
            if Arena25.offersPickup(along: along, off: off, flat: d) {
                let score = Arena25.pickupScore(off: off, flat: d)
                if nearest == nil || score < nearest!.1 { nearest = (i, score) }
            }
        }
        b24.aimedPickup = nearest?.0
        hud.pickupName = nearest.map { b24.pickups[$0.0].blaster.name }
    }

    /// HUD "Pick up" button: takes the floor weapon you are looking at / standing near.
    func pickUpWeapon() {
        // build 25: the one the button names (was: the nearest within 9 m, which could be a different weapon)
        if let i = b24.aimedPickup, b24.pickups.indices.contains(i), b24.pickups[i].readyAt <= now { pickUp(i) }
    }

    func pickUp(_ i: Int) {
        guard b24.pickups.indices.contains(i) else { return }
        let w = b24.pickups[i]
        setTrialWeapon(w.blaster, announce: false)
        b24.pickups[i].readyAt = now + ArenaRules.pickupRespawn
        core.burst(at: w.pos + SIMD3<Float>(0, 0.2, 0), color: UIColor(hex: 0xFFC13D), count: 16)
        SFX.shared.play(.perk)
        Haptics.shared.success()
        popup((L.lang == .ar ? "شلت " : L.tr("PICKED UP ")) + w.blaster.name, at: w.pos, color: 0xFFC13D, big: true)
        hud.pickupName = nil
    }

    // MARK: Zone / capture

    func zoneFrame(_ pose: ArenaCore.Pose, dt: Float) {
        guard let z = b24.zone else { return }
        let you = simd_length(SIMD2<Float>(pose.pos.x - z.x, pose.pos.z - z.z)) < ArenaRules.zoneRadius
        let inside = drones.filter { simd_length(SIMD2<Float>($0.position.x - z.x, $0.position.z - z.z)) < ArenaRules.zoneRadius }.count
        let step = ArenaRules.zoneStep(you: you, robots: inside, dt: Double(dt))
        b24.mineF = min(100, b24.mineF + step.mine)
        b24.theirsF = min(100, b24.theirsF + step.theirs)
        // robots walk in and out of the zone
        if now >= b24.nextRetarget {
            b24.nextRetarget = now + 3.5
            for d in drones { d.targetRadius = Arena25.zoneTarget(objective: z, player: pose.pos, unit: Float.random(in: 0...1)) }
        }
        for d in drones {
            if let t = d.targetRadius { d.radius += (t - d.radius) * min(1, dt * 0.5) }
        }
        if let s = b24.zoneEntity?.findEntity(named: "spin") {
            s.orientation = simd_quatf(angle: Float(now) * (you ? 1.4 : 0.4), axis: [0, 1, 0])
        }
    }

    func captureFrame(_ pose: ArenaCore.Pose) {
        guard let base = b24.base, let cp = b24.corePos, let ce = b24.coreEntity else { return }
        let flat = { (a: SIMD3<Float>, b: SIMD3<Float>) -> Float in simd_length(SIMD2<Float>(a.x - b.x, a.z - b.z)) }
        if b24.carrying {
            var p = pose.pos + flatFwd(pose) * 0.45
            p.y = pose.pos.y - 0.55
            ce.position = p
            if flat(pose.pos, base) < ArenaRules.captureRadius {
                b24.mine += 1
                b24.carrying = false
                ce.position = cp
                banner(L.lang == .ar ? "خطفت النواة!" : L.tr("CORE CAPTURED!"), sub: "\(b24.mine)/\(ArenaRules.captureTarget)", color: 0x3DF5FF, sound: .win)
                Haptics.shared.success()
            }
        } else if b24.respawnUntil <= now && flat(pose.pos, cp) < ArenaRules.captureRadius {
            b24.carrying = true
            banner(L.lang == .ar ? "عندك النواة" : L.tr("YOU HAVE THE CORE"), sub: L.lang == .ar ? "ارجع لقاعدتك" : L.tr("Bring it home"), color: 0xFF4F7B, sound: .streak)
            Haptics.shared.heavy()
        }
        if let s = ce.findEntity(named: "spin") { s.orientation = simd_quatf(angle: Float(now) * 1.2, axis: [0, 1, 0]) }
    }

    func dropCore() {
        b24.carrying = false
        if let cp = b24.corePos { b24.coreEntity?.position = cp }
        popup(L.lang == .ar ? "النواة رجعت" : L.tr("CORE RETURNED"), at: nil, color: 0xFF4A4A, big: true)
    }

    // MARK: Survival / one shot / sniper duel

    func nextSurvivalWave() {
        b24.wave += 1
        let cap = ThermalPolicy.make(ThermalLevel(ProcessInfo.processInfo.thermalState), wantedFPS: GameConfig.settings.frameRate,
                                     batterySaver: PowerSaver25.now).farTargetCap >= 3 ? 6 : 4
        queueRobots(ArenaRules.survivalCount(wave: b24.wave, cap: cap))
        b24.spawnDelay = 2.0
        engine.heal(10)
        banner((L.lang == .ar ? "الموجة " : L.tr("WAVE ")) + "\(b24.wave)", color: 0xD7263D, sound: .wave)
    }

    func nextOneShotRound() {
        b24.round += 1
        engine.respawn()
        queueRobots(3)
        spawnTimer = 0.5
        banner((L.lang == .ar ? "الجولة " : L.tr("ROUND ")) + "\(b24.round)", color: 0xFFE066, sound: .wave)
    }

    func afterOneShotRound() {
        if b24.round >= ArenaRules.oneShotRounds || b24.mine * 2 > ArenaRules.oneShotRounds || b24.theirs * 2 > ArenaRules.oneShotRounds {
            endArena(won: b24.mine > b24.theirs)
        } else {
            b24.spawnDelay = 2.0
            b24.respawnUntil = now + 2.0
        }
    }

    func spawnFarRobot(_ pose: ArenaCore.Pose) {
        let d = Float.random(in: 50...100)
        let facing = atan2(pose.fwd.z, pose.fwd.x)
        let th = facing + Float.random(in: -0.5...0.5)
        let size = Arena25.robotSize * LongRangeRules.scale(d)
        let parts = DroneFactory.robot(ally: false, size: size)
        let unit = Drone(parts: parts, kind: .stinger, boss: nil, uid: nextUID, hp: max(1, botDifficulty.hp / 2), theta: th, radius: d,
                         height: 0, omega: Float.random(in: -0.004...0.004), fire: 999)
        nextUID += 1
        b24.robotIndex += 1
        unit.label = BotNames.name(b24.robotIndex, ally: false)
        unit.fireOverride = 0
        unit.spawnT = 0.01
        unit.chargeUntil = now + Double.random(in: 3...6)
        unit.parts.root.scale = SIMD3<Float>(repeating: 0.01)
        unit.parts.root.position = orbitPos(unit)
        unit.lastPos = unit.parts.root.position
        core.root.addChild(unit.parts.root)
        drones.append(unit)
    }

    /// Far sniper robots glow red while they charge; if one is still standing when the charge ends, it hits you.
    func sniperFrame(_ pose: ArenaCore.Pose) {
        for d in drones where d.chargeUntil > 0 {
            let left = d.chargeUntil - now
            d.parts.hitGlow?.isEnabled = left < ArenaRules.sniperCharge && Int(now * 8) % 2 == 0
            if left <= 0 {
                d.chargeUntil = now + Double.random(in: 4...7) / botDifficulty.reward
                core.beam(from: d.position, to: pose.pos - pose.up * 0.2, color: UIColor(hex: 0xFF3B3B), width: 0.01)
                engineHurt(botDifficulty.damage * 3, from: d.position, pose: pose)
                if state == .over { return }
            }
        }
        if drones.count < 2 { spawnFarRobot(pose) }
    }

    // MARK: - Training targets

    func addTrainingTarget(_ pose: ArenaCore.Pose, hit n: Int) {
        let d = ArenaRules.rangeDistance(hit: n)
        let facing = atan2(pose.fwd.z, pose.fwd.x)
        let spread: Float = d > 20 ? 0.45 : 1.0
        let th = facing + Float.random(in: -spread...spread)
        let colors = BeamColor.all
        let e = DroneFactory.ring(color: colors[(n + rings.count) % colors.count].ui)
        let lift: Float = d > 20 ? d * Float.random(in: 0.02...0.06) : Float.random(in: -0.3...0.5)
        let c = SIMD3<Float>(origin.x + cos(th) * d, origin.y + lift, origin.z + sin(th) * d)
        e.position = c
        e.scale = SIMD3<Float>(repeating: 0.01)
        core.root.addChild(e)
        let sz: Float = d > 20 ? LongRangeRules.scale(d) : 1
        let farD: Float = d >= LongShotRule.minDistance ? d : 0
        var r = Ring(entity: e, phase: 0, size: sz, distance: farD)
        r.born = now
        r.center = c
        if ArenaRules.rangeMoves(hit: n) {
            let side = simd_normalize(simd_cross(SIMD3<Float>(cos(th), 0, sin(th)), SIMD3<Float>(0, 1, 0)))
            r.sway = side * min(4, 0.6 + d * 0.04)
            r.swayHz = 0.5
        }
        rings.append(r)
    }

    func addDrillTarget(_ pose: ArenaCore.Pose) {
        let facing = atan2(pose.fwd.z, pose.fwd.x)
        let th = facing + Float.random(in: -1.0...1.0)
        let d: Float = Float.random(in: 3.2...4.6)
        let e = DroneFactory.ring(color: UIColor(hex: drill == .tracking ? 0xFF4FD8 : 0x3DF5FF))
        let c = SIMD3<Float>(origin.x + cos(th) * d, origin.y + Float.random(in: -0.4...0.6), origin.z + sin(th) * d)
        e.position = c
        e.scale = SIMD3<Float>(repeating: 0.01)
        core.root.addChild(e)
        var r = Ring(entity: e, phase: 0, size: drill == .tracking ? 0.9 : 0.8)
        r.born = now
        r.center = c
        if drill == .tracking {
            let side = simd_normalize(simd_cross(SIMD3<Float>(cos(th), 0, sin(th)), SIMD3<Float>(0, 1, 0)))
            r.sway = side * 1.4 + SIMD3<Float>(0, 0.35, 0)
            r.swayHz = 0.35
        }
        if drill == .reflex { r.dieAt = now + 1.0 }
        rings.append(r)
    }

    func moveTargets(_ pose: ArenaCore.Pose) {
        for i in rings.indices where rings[i].swayHz > 0 {
            let t = Float(now - rings[i].born) * rings[i].swayHz * 2 * .pi
            rings[i].entity.position = rings[i].center + rings[i].sway * sin(t)
        }
    }

    func drillFrame(_ pose: ArenaCore.Pose) {
        // reflex: a target flashes up for one second after a random pause
        if drill == .reflex {
            var expired: [Int] = []
            for (i, r) in rings.enumerated() where r.dieAt > 0 && now >= r.dieAt { expired.append(i) }
            for i in expired.reversed() {
                rings[i].entity.removeFromParent()
                rings.remove(at: i)
                b24.nextReflex = now + Double.random(in: 0.6...1.8)
            }
            if rings.isEmpty && now >= b24.nextReflex { addDrillTarget(pose) }
        } else if rings.isEmpty {
            addDrillTarget(pose)
        }
    }

    /// A training / drill target was shot (called from the practice hit path).
    func arenaTargetHit(_ r: Ring, pose: ArenaCore.Pose) {
        b24.hits += 1
        b24.reactions.append(max(0, now - r.born))
        let dist = Double(simd_distance(r.entity.position, pose.pos))
        b24.longest = max(b24.longest, dist)
        if dist >= 75 { b24.long75 += 1 }
        switch arenaMode {
        case .trainingRange:
            addTrainingTarget(pose, hit: b24.hits + 2)
        case .aimDrills:
            if drill == .reflex { b24.nextReflex = now + Double.random(in: 0.6...1.8) } else { addDrillTarget(pose) }
        default: break
        }
    }

    func trainingLine() -> String {
        let shots = max(engine.beamsFired, b24.hits)
        let acc = shots > 0 ? b24.hits * 100 / shots : 0
        let avg = b24.reactions.isEmpty ? 0 : b24.reactions.reduce(0, +) / Double(b24.reactions.count)
        return (L.lang == .ar ? "إصابات " : L.tr("Hits ")) + "\(b24.hits) · \(acc)% · " + String(format: "%.2fs", avg)
    }

    // MARK: - End

    var arenaScore: Int {
        guard let m = arenaMode else { return 0 }
        switch m {
        case .trainingRange:
            let avg = b24.reactions.isEmpty ? 2 : b24.reactions.reduce(0, +) / Double(b24.reactions.count)
            return ArenaRules.trainingScore(hits: b24.hits, shots: max(engine.beamsFired, b24.hits), avgReaction: avg)
        case .aimDrills: return b24.hits
        case .botsTDM: return b24.mine * 100 + b24.kills * 25
        case .weaponLadder: return b24.mine * 100
        case .zoneControl: return Int(b24.mineF) * 10
        case .captureCore: return b24.mine * 500 + b24.kills * 20
        case .survival: return engine.score
        case .sniperDuel: return b24.kills * 150 + Int(b24.longest)
        case .oneShot: return b24.mine * 300 + b24.kills * 20
        }
    }

    var arenaBestKey: String {
        guard let m = arenaMode else { return "" }
        return m == .aimDrills ? "\(m.rawValue).\(drill.rawValue)" : m.rawValue
    }

    func endArena(won: Bool) {
        guard let m = arenaMode, state != .over, !b24.finished else { return }
        b24.finished = true
        b24.won = won
        state = .over
        trigger = false
        burstLeft = 0
        hud.over = true
        hud.banner = nil
        hud.pickupName = nil
        hud.aiming = false
        applyZoom()
        orbs.forEach { releaseOrb($0.entity) }
        orbs.removeAll()
        core.timeScale = 1
        core.post.slowmo = 0
        let score = arenaScore
        let rec = ArenaRecord(mode: m, key: arenaBestKey, won: won, score: score, kills: b24.kills, weakSpots: b24.weakSpots,
                              longest: b24.longest, long75: b24.long75, seconds: now - b24.start, weaponKills: b24.weaponKills,
                              difficulty: botDifficulty, fired: engine.beamsFired, landed: engine.hitsLanded)
        award = store.recordArena(rec)
        SFX.shared.play(won ? .win : .lose)
        Music.shared.play(.menu)
        flushHUD(force: true)
    }
}

/// One finished training / robot match (pure data for ProfileStore.recordArena).
struct ArenaRecord {
    var mode: ArenaMode
    var key: String
    var won: Bool
    var score: Int
    var kills: Int
    var weakSpots: Int
    var longest: Double
    var long75: Int
    var seconds: Double
    var weaponKills: [String: Int]
    var difficulty: BotDifficulty
    var fired: Int
    var landed: Int
}

extension ArenaRules {
    /// Enemies in the room at once in Team vs bots.
    static func tdmTargetAlive(_ d: BotDifficulty) -> Int { [2, 3, 3, 4, 4][d.rawValue] }
}

extension ProfileStore {
    /// Build 24: a training / robot match finished. Training gives no XP; robot matches give reduced XP.
    @discardableResult
    func recordArena(_ r: ArenaRecord) -> Award {
        let a = ArenaRules.reward(mode: r.mode, difficulty: r.difficulty, won: r.won, kills: r.kills, score: r.score)
        var p = profile
        var c = p.career
        for (w, n) in r.weaponKills where n > 0 { c.weaponKills[w, default: 0] += n }
        c.kills += max(0, r.kills)
        c.weakSpots += max(0, r.weakSpots)
        c.longestShot = max(c.longestShot, min(1000, r.longest))
        c.longShots75 += max(0, r.long75)
        if r.mode.usesRobots {
            c.finish(mode: r.mode.rawValue, won: r.won, score: r.score, seconds: r.seconds)
            if r.won && r.difficulty.rawValue >= BotDifficulty.hard.rawValue { c.botWins += 1 }
        } else {
            c.playSeconds += max(0, min(r.seconds, 3600))
        }
        c.arenaBest[r.key] = max(c.arenaBest[r.key] ?? 0, r.score)
        p.career = c
        p.stats.beamsFired += r.fired
        p.stats.beamsLanded += r.landed
        p.xp += a.xp
        p.sparks += a.sparks
        profile = p
        checkAchievements()
        return a
    }

    /// Build 24: classic solo / mode / party results feed the career too (kills, play time, streak, recent list).
    func recordCareer(mode: String, won: Bool, score: Int, kills: Int, seconds: Double, weapon: String) {
        var p = profile
        p.career.finish(mode: mode, won: won, score: score, seconds: seconds)
        p.career.kills += max(0, kills)
        if kills > 0 { p.career.weaponKills[weapon, default: 0] += kills }
        profile = p
    }
}

extension ProfileStore {
    /// Build 24: match time for the career card (any mode).
    func addPlayTime(_ seconds: Double) {
        guard seconds > 0 else { return }
        profile.career.playSeconds += min(seconds, 3600)
    }
}
