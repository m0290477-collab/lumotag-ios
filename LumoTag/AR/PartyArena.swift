import ARKit
import QuartzCore
import Combine
import RealityKit
import SwiftUI

/// The party match view-model: shared AR world (ARKit collaboration over MultipeerConnectivity), beacons over
/// linked phones, optional printed badges, and the local blaster. Build 18: hits land on the real players: each
/// rival's body is placed from their phone's shared AR pose, and on-device Vision must see a person under the
/// crosshair for the shot to count (bystanders, mirrors, yourself, teammates and knocked-out players never score).
/// The beacon over each phone and the printed badge stay as fallbacks.
final class PartyArena: ObservableObject {
    struct HUD: Equatable {
        var rounds = 0
        var mag = 0
        var reload: Double? = nil
        var weaponName = ""
        var weaponModel = ""
        var otherModel = ""
        var aiming = false
        var zoom: Double = 1
        var scope = false
        var spread: Double = 0
        var blips: [RadarBlip] = []
        var lockedOn: String? = nil      // player id under the reticle
        var linked = 0
        var hitPulse = 0
        var hurtPulse = 0
        var killPulse = 0            // build 21: red X on a knock-out
        var hurtAmount: Double = 0.7 // build 21: edge flash strength of the last hit
        var tracking: String? = nil
        var overchargeLeft = 0
        var usedCores: [PowerCore] = []
        // game feel
        var popups: [ScorePopup] = []
        var damage: [DamageMark] = []
        var streak: StreakCall? = nil
        var shake = 0
        var letterbox = false
        // build 18
        var gearLeft: [GearKind] = GearKind.allCases
        var flashUntil: Double = 0
        var tooDark = false
        var headshotPulse = 0
    }

    private final class Target {
        let playerID: String
        let anchorEntity: AnchorEntity
        let beacon: Entity
        let ring: Entity
        let label: ModelEntity
        var isBadge: Bool
        var lastShield = -1
        init(playerID: String, anchorEntity: AnchorEntity, beacon: Entity, ring: Entity, label: ModelEntity, isBadge: Bool) {
            self.playerID = playerID; self.anchorEntity = anchorEntity; self.beacon = beacon; self.ring = ring; self.label = label; self.isBadge = isBadge
        }
    }

    /// Not @Published: changes reach SwiftUI through `flushHUD()` (throttled).
    private(set) var hud = HUD()

    // HUD publishing (build 7): `hud` is mutated freely by game code, but SwiftUI hears about it at most 30 times a
    // second (20 when the phone is hot), never once per bullet / hit / popup.
    private var sentHUD = HUD()
    private var hudThrottle = PublishThrottle(hz: 30)
    private func flushHUD(force: Bool = false) {
        guard hud != sentHUD else { return }
        hudThrottle.interval = Perf30.hudInterval(level: core.perf.level)
        guard hudThrottle.ready(CACurrentMediaTime(), force: force) else { return }
        sentHUD = hud
        objectWillChange.send()
    }
    let core: ArenaCore
    let party: PartyController
    private let store: ProfileStore
    private var targets: [UUID: Target] = [:]     // ARAnchor id -> target
    private(set) var loadout: Loadout
    private var pressConsumed = false
    private var spreadHeat: Double = 0
    private var lastRadar: Double = 0
    private var wasReloading = false
    private var cancellables: Set<AnyCancellable> = []
    private var lastLockCheck: Double = 0
    private var lastShieldOf: [String: Int] = [:]
    private var combo = ComboTracker()
    private var lastFeed: [String] = []
    private var lastShooterAtMe: String?
    private var fxID = 0
    private var finalShown = false
    // build 18
    private let sense = PersonSense()
    private var smokes: [(anchor: AnchorEntity, centre: SIMD3<Float>, until: Double)] = []
    private var lastLightCheck: Double = 0
    /// XP before this match (results XP bar / unlock reveal).
    let xpBefore: Int

    /// Build 23: edge-triggered fire (see TriggerLatch): first beam on touch-down, a quick tap always fires once.
    private(set) var latch = TriggerLatch()
    var trigger: Bool {
        get { latch.down }
        set { if newValue { setTrigger(true) } else { latch.cancel(); pressConsumed = false } }
    }
    func setTrigger(_ down: Bool) {
        if down {
            guard latch.press() else { return }
            pressConsumed = false
            if party.phase == .playing { tryFire(core.pose()) }
        } else {
            latch.release()
            if !latch.pending { pressConsumed = false }
        }
    }

    init(party: PartyController, store: ProfileStore) {
        self.party = party
        self.store = store
        self.xpBefore = store.profile.xp
        let fair = party.start?.rules.fairPlay == true
        let p = fair ? Blaster.base : store.blaster
        let s2 = fair ? Blaster.sidearm : store.secondary
        ModelLibrary.preload([p.model, s2.model])
        loadout = Loadout(primary: p, secondary: s2, tunes: fair ? [0, 0] : [store.tune(p.id), store.tune(s2.id)])
        core = ArenaCore()
        core.onFrame = { [weak self] dt in self?.frame(dt) }
        core.onCollabData = { [weak party] cd in
            guard let data = ArenaCore.encode(cd) else { return }
            DispatchQueue.main.async { party?.sendCollab(data, reliable: cd.priority == .critical) }
        }
        core.onAnchorsAdded = { [weak self] in self?.added($0) }
        core.onAnchorsUpdated = { [weak self] in self?.updated($0) }
        core.onAnchorsRemoved = { [weak self] in self?.removed($0) }
        core.onTracking = { [weak self] s in
            guard let self else { return }
            self.hud.tracking = TrackingHint(s).text(ar: L.lang == .ar)
        }
        party.onCollab = { [weak self] d in self?.core.receiveCollab(d) }
        party.onRemoteBeam = { [weak self] shooter, target in self?.remoteBeam(shooter: shooter, target: target) }
        party.onRemoteGear = { [weak self] who, kind, p in self?.gearLanded(kind, at: p, by: who) }
        party.$snapshot.sink { [weak self] s in self?.snapshotChanged(s) }.store(in: &cancellables)
        core.tagEffect = TagEffect(rawValue: store.profile.tagEffect) ?? .spark
        core.proEffect = store.ownsProContent(store.profile.tagEffect) ? ProCatalog.effect(store.profile.tagEffect) : nil
        // build 21: the equipped charm hangs on the weapon in matches
        core.weapon.charm = ProCatalog.charm(id: store.profile.charmID).flatMap { store.ownsCharm($0) ? $0 : nil }
        core.weapon.beamColor = myColor
        // build 25: play-with-friends uses the original light-tag arena gear (no realistic arsenal against people)
        core.weapon.lightTag = true
        core.weapon.charm = nil
        core.prewarmFX(colors: [myColor])
        core.weapon.set(loadout.current, skin: fairSkin(loadout.current), animated: false)
        syncHUD()
    }

    private var fair: Bool { party.start?.rules.fairPlay == true }
    private func fairSkin(_ b: Blaster) -> WeaponSkin? { fair ? nil : store.skin(for: b) }
    private var blaster: Blaster { loadout.current }
    private var myColor: UIColor { BeamColor.by(party.myCard?.colorID ?? store.profile.colorID).ui }
    var cores: [PowerCore] { party.start?.rules.fairPlay == true ? [] : (party.myCard?.cores ?? []) }

    func start() {
        var refs = Set<ARReferenceImage>()
        for p in party.start?.players ?? [] where p.id != party.myID {
            let img = BadgeMaker.image(playerID: p.id, name: p.name, color: p.color.ui, size: 512)
            if let cg = img.cgImage {
                let r = ARReferenceImage(cg, orientation: .up, physicalWidth: BadgeMaker.physicalWidth)
                r.name = "badge:" + p.id
                refs.insert(r)
            }
        }
        core.runAR(collaboration: true, images: refs)
        if core.isAR { party.announceARSession(core.sessionID) }
        Music.shared.play(.match)
        // build 25: short safety reminder before play
        banner(MatchReminder25.title, sub: MatchReminder25.detail, color: 0x3DF5FF, sound: .tap)
    }

    // MARK: controls

    func toggleAim() {
        hud.aiming.toggle()
        core.weapon.aiming = hud.aiming
        applyZoom()
        Haptics.shared.tap()
    }

    private func applyZoom() {
        hud.zoom = hud.aiming ? blaster.zoom : 1
        hud.scope = hud.aiming && blaster.cls == .sniper
        core.weapon.hidden = hud.scope
        // sniper: magnified lens of the camera (party beacons stay on their own anchors, so only the lens zooms)
        core.setScope(hud.scope, zoom: blaster.zoom)
    }

    func reload() {
        if loadout.startReload(now: now) {
            core.weapon.startReload(duration: blaster.reload(tune: loadout.currentTune))
        }
        syncHUD()
    }

    func switchWeapon() {
        guard loadout.switchWeapon(now: now) else { return }
        core.weapon.cancelReload()
        core.weapon.set(loadout.current, skin: fairSkin(loadout.current), animated: true)
        SFX.shared.play(.tap)
        applyZoom()
        syncHUD()
    }

    private func syncHUD() {
        hud.rounds = loadout.rounds
        hud.mag = blaster.mag
        hud.weaponName = blaster.name
        hud.weaponModel = blaster.gearKey
        hud.otherModel = loadout.other.gearKey
    }

    func stop() {
        trigger = false
        core.pause()
        core.onFrame = nil
        party.onCollab = nil
        party.onRemoteBeam = nil
        party.onRemoteGear = nil
        for sm in smokes { core.view.scene.removeAnchor(sm.anchor) }
        smokes.removeAll()
    }

    func look(dx: Float, dy: Float) { core.look(dx: dx, dy: dy) }

    // MARK: anchors -> beacons

    private func added(_ anchors: [ARAnchor]) {
        for a in anchors {
            if let p = a as? ARParticipantAnchor, let sid = p.sessionIdentifier?.uuidString {
                let pid = party.sessionToPlayer[sid]
                addTarget(anchor: a, playerID: pid ?? "session:" + sid, badge: false)
            } else if let img = a as? ARImageAnchor, let name = img.referenceImage.name, name.hasPrefix("badge:") {
                addTarget(anchor: a, playerID: String(name.dropFirst(6)), badge: true)
            }
        }
        recountLinked()
    }

    private func updated(_ anchors: [ARAnchor]) {
        for a in anchors {
            guard let t = targets[a.identifier] else { continue }
            if let img = a as? ARImageAnchor { t.anchorEntity.isEnabled = img.isTracked }
            if t.playerID.hasPrefix("session:"), let p = a as? ARParticipantAnchor, let sid = p.sessionIdentifier?.uuidString,
               let pid = party.sessionToPlayer[sid] {
                // session id became known after the anchor appeared: rebuild with the right name/color
                removeTarget(a.identifier)
                addTarget(anchor: a, playerID: pid, badge: false)
            }
        }
        recountLinked()
    }

    private func removed(_ anchors: [ARAnchor]) {
        for a in anchors { removeTarget(a.identifier) }
        recountLinked()
    }

    private func addTarget(anchor: ARAnchor, playerID: String, badge: Bool) {
        guard targets[anchor.identifier] == nil else { return }
        let card = party.card(playerID)
        let color = card?.color.ui ?? UIColor(white: 0.8, alpha: 1)
        let (beacon, ring, label) = DroneFactory.beacon(color: color, name: card?.name ?? "…")
        let ae = AnchorEntity(anchor: anchor)
        if badge {
            beacon.position = [0, 0.02, 0]
            beacon.scale = SIMD3<Float>(repeating: 0.8)
        } else {
            beacon.position = [0, 0.06, 0]   // just above the other phone
        }
        ae.addChild(beacon)
        if !badge, let c = card, let holo = DroneFactory.weaponHologram(c.blaster, skin: c.skinID.map { WeaponSkin.by($0) }) {
            holo.position = [0, 0.3, 0]
            beacon.addChild(holo)
        }
        core.view.scene.addAnchor(ae)
        targets[anchor.identifier] = Target(playerID: playerID, anchorEntity: ae, beacon: beacon, ring: ring, label: label, isBadge: badge)
        if !badge { SFX.shared.play(.ring, volume: 0.6) }
    }

    private func removeTarget(_ id: UUID) {
        guard let t = targets.removeValue(forKey: id) else { return }
        core.view.scene.removeAnchor(t.anchorEntity)
    }

    private func recountLinked() {
        let ids = Set(targets.values.filter { !$0.playerID.hasPrefix("session:") }.map(\.playerID))
        if hud.linked != ids.count { hud.linked = ids.count }
    }

    // MARK: loop

    private var now: Double { core.time }

    private func frame(_ dt: Float) {
        let pose = core.pose()
        loadout.update(now: now)
        if party.phase == .playing && latch.wantsShot(isAuto: blaster.isAuto) { tryFire(pose) }
        spreadHeat = max(0, spreadHeat - Double(dt) * (latch.down ? CrosshairBloom.recoverHeld : CrosshairBloom.recoverReleased))
        var h = hud
        h.rounds = loadout.rounds
        h.mag = blaster.mag
        let r = loadout.reloadProgress(now: now)
        h.reload = r.map { (($0 * 20).rounded()) / 20 }
        wasReloading = r != nil
        h.spread = (spreadHeat * 4).rounded() / 4
        if now - lastRadar > 0.1 {
            lastRadar = now
            var blips: [RadarBlip] = []
            for t in targets.values where t.anchorEntity.isEnabled && !t.playerID.hasPrefix("session:") {
                let (x, y) = RadarView.project(t.beacon.position(relativeTo: nil), from: pose, range: 8)
                blips.append(RadarBlip(id: t.playerID + (t.isBadge ? "b" : ""), x: (x * 30).rounded() / 30, y: (y * 30).rounded() / 30,
                                       kind: party.isRival(t.playerID) ? .rival : .mate))
            }
            h.blips = blips.sorted { $0.id < $1.id }
        }
        for t in targets.values {
            t.ring.orientation = t.ring.orientation * simd_quatf(angle: dt * 1.8, axis: [0, 1, 0])
            if let holo = t.beacon.findEntity(named: "holo") {
                holo.orientation = holo.orientation * simd_quatf(angle: dt * 1.2, axis: [0, 1, 0])
            }
            if let lh = t.beacon.findEntity(named: "label") {
                let wp = lh.position(relativeTo: nil)
                lh.look(at: wp + (wp - pose.pos), from: wp, relativeTo: nil)
            }
        }
        if now - lastLockCheck > 0.05 {
            lastLockCheck = now
            h.lockedOn = resolve(origin: pose.pos, dir: pose.fwd)?.id
        }
        if now - lastLightCheck > 1 {
            lastLightCheck = now
            if core.isAR { h.tooDark = LightRule.tooDark(PersonSense.ambient(core.view)) }
            let t = CACurrentMediaTime()
            for sm in smokes where sm.until < t { core.view.scene.removeAnchor(sm.anchor) }
            smokes.removeAll { $0.until < t }
        }
        hud = h
        flushHUD()
    }

    private func myState() -> MatchPlayer? { party.snapshot?.players.first { $0.id == party.myID } }

    private var canAct: Bool {
        guard party.phase == .playing, let me = myState() else { return party.phase == .playing && party.snapshot == nil }
        return !me.isOut && me.recoverAt == nil
    }

    struct RayHit { var id: String; var dist: Float; var badge: Bool; var head: Bool }

    /// Build 18: a rival's body, from their phone's shared AR pose (participant anchors only).
    private func body(_ t: Target, assist: Float = 1) -> BodyCapsule? {
        guard !t.isBadge else { return nil }
        let m = t.anchorEntity.transformMatrix(relativeTo: nil)
        let pos = SIMD3<Float>(m.columns.3.x, m.columns.3.y, m.columns.3.z)
        let fwd = -SIMD3<Float>(m.columns.2.x, m.columns.2.y, m.columns.2.z)
        return BodyCapsule.from(phone: pos, cameraFwd: fwd, assist: assist)
    }

    /// Live rivals (in the round, not knocked out).
    private var liveRivals: [String] {
        (party.start?.players ?? []).map(\.id).filter { id in
            guard id != party.myID, party.isRival(id) else { return false }
            if let st = party.snapshot?.players.first(where: { $0.id == id }) { return !st.isOut && st.recoverAt == nil }
            return true
        }
    }

    /// Nearest rival body / beacon / badge along the ray (smoke in the way blocks it).
    private func resolve(origin: SIMD3<Float>, dir: SIMD3<Float>) -> RayHit? {
        var best: RayHit? = nil
        let assist = blaster.assist * (hud.aiming ? 0.85 : 1)
        for t in targets.values where t.anchorEntity.isEnabled && !t.playerID.hasPrefix("session:") {
            guard party.isRival(t.playerID), t.playerID != party.myID else { continue }
            if let st = party.snapshot?.players.first(where: { $0.id == t.playerID }), st.isOut || st.recoverAt != nil { continue }
            let c = t.beacon.position(relativeTo: nil)
            let radius: Float = (t.isBadge ? 0.16 : 0.3) * assist
            if let d = ArenaCore.rayHit(origin: origin, dir: dir, center: c, radius: radius, maxDist: 25), d < (best?.dist ?? .infinity) {
                best = RayHit(id: t.playerID, dist: d, badge: t.isBadge, head: false)
            }
            if let b = body(t, assist: assist), let d = b.hit(origin: origin, dir: dir), d < (best?.dist ?? .infinity) {
                best = RayHit(id: t.playerID, dist: d, badge: false, head: b.heightFraction(origin: origin, dir: dir, at: d) < 0.2)
            }
        }
        if let b = best {
            let t = CACurrentMediaTime()
            for sm in smokes where sm.until > t {
                if let d = ArenaCore.rayHit(origin: origin, dir: dir, center: sm.centre, radius: GearRules.smokeRadius, maxDist: 25), d < b.dist { return nil }
            }
        }
        return best
    }

    private func tryFire(_ pose: ArenaCore.Pose) {
        guard canAct else { return }
        let b = blaster
        if !b.isAuto && !latch.pending { return }
        let wasRel = loadout.isReloading
        switch loadout.fire(now: now) {
        case .busy: return
        case .empty:
            pressConsumed = true
            latch.consumed()
            SFX.shared.play(.empty, volume: 0.8)
            Haptics.shared.dryFire()
            if !wasRel && loadout.isReloading {
                core.weapon.startReload(duration: b.reload(tune: loadout.currentTune))
            }
            return
        case .fired: break
        }
        pressConsumed = true
        latch.consumed()
        var dmg = Double(b.damage(tune: loadout.currentTune))
        if hud.overchargeLeft > 0 { dmg *= 1.5; hud.overchargeLeft -= 1 }
        let muzzle = core.muzzle(pose)
        let cone = hud.aiming ? b.spread * 0.4 : b.spread + Float(spreadHeat) * 0.004
        // every pellet is resolved against rival bodies / beacons / badges; total damage goes to the first rival hit
        var total = 0.0
        var target: RayHit? = nil
        for _ in 0..<max(1, b.pellets) {
            let dir = ArenaCore.jitter(pose.fwd, up: pose.up, right: pose.right, cone: b.pellets > 1 ? b.spread : cone)
            let hit = resolve(origin: pose.pos, dir: dir)
            let end = pose.pos + dir * (hit?.dist ?? 12)
            core.beam(from: muzzle, to: end, color: myColor, width: b.cls == .sniper || b.cls == .launcher ? 0.016 : 0.009)
            if let hit, target == nil || target?.id == hit.id {
                target = hit
                total += dmg
            }
        }
        core.weapon.fire()
        core.weapon.setLoaded(loadout.rounds > 0)
        spreadHeat = min(4, spreadHeat + Double(b.recoil))
        SFX.shared.play(named: b.sound, volume: b.isAuto ? 0.75 : 1)
        Haptics.shared.fire(b.cls, recoil: b.recoil)
        if loadout.rounds == 0, loadout.startReload(now: now) {
            core.weapon.startReload(duration: b.reload(tune: loadout.currentTune))
        }
        // build 18: the camera has to see a person under the crosshair (on-device Vision) for a body hit to count
        let shot = (target: target, total: total, origin: pose.pos, fwd: pose.fwd, launcher: b.cls == .launcher)
        let finish: (PersonSight) -> Void = { [weak self] seen in
            guard let self else { return }
            let sight: PersonSight = self.hud.tooDark ? .unavailable : seen
            let who = SquadHitRule.resolve(sight: sight, geometric: shot.target?.id, geometricIsBadge: shot.target?.badge ?? false,
                                           liveRivals: self.liveRivals, linked: self.hud.linked)
            var damage = Int(shot.total.rounded())
            if who != nil, damage == 0 { damage = Int(Double(b.damage(tune: self.loadout.currentTune)).rounded()) }
            damage = SquadHitRule.damage(damage, sight: sight, bodyHead: shot.target?.head ?? false)
            if who != nil {
                var at = shot.origin + shot.fwd * (shot.target?.dist ?? 3)
                // build 20: the energy burst never sits on a face: head hits flash at the shoulder line instead
                if case .body(let h) = sight, h || (shot.target?.head ?? false) { at.y -= 0.28 }
                // build 25: a hit on a person is a light flash on the vest area (team colour), never sparks or debris
                at.y -= ArenaGear25.vestDrop
                self.core.vestFlash(at: at, color: self.myColor)
                self.core.sprite("fx_ring", at: at, size: 0.22, color: ShotLook.halo(self.myColor), alpha: 0.8, life: 0.3, grow: 2.6)
                if shot.launcher {
                    self.core.explosion(at: at, color: self.myColor, big: true, wreck: false)
                    SFX.shared.play(.explosionBig)
                }
                self.hud.hitPulse += 1
                if case .body(let h) = sight, h || (shot.target?.head ?? false) { self.hud.headshotPulse += 1; self.popup(L.lang == .ar ? "راس! ×1.5" : L.tr("HEADSHOT ×1.5"), color: 0xFFE066, y: 0.7) }
                if GameConfig.settings.damageNumbers, damage > 0 {
                    var head = false
                    if case .body(let h) = sight, h || (shot.target?.head ?? false) { head = true }
                    self.popup("\(damage)", color: HitMarkLook.numberColor(crit: head))
                }
                self.combo.hit(now: self.now)
                SFX.shared.play(.impact, volume: 0.6)
                SFX.shared.play(.hitmark, volume: 0.55)
                Haptics.shared.hit()
            }
            self.party.localBeam(target: who, damage: damage)
        }
        if core.isAR && (target != nil || hud.linked == 0) {
            sense.check(view: core.view, done: finish)
        } else {
            finish(core.isAR ? .none : .unavailable)
        }
    }

    // MARK: - Gear (build 18): grenade / flash / smoke, one each per match

    func throwGear(_ kind: GearKind) {
        guard canAct, let i = hud.gearLeft.firstIndex(of: kind) else { return }
        hud.gearLeft.remove(at: i)
        let pose = core.pose()
        let aimed = resolve(origin: pose.pos, dir: pose.fwd)?.dist
        let p = GearRules.landing(origin: pose.pos, dir: pose.fwd, distance: aimed, floorY: core.floorY)
        gearLanded(kind, at: p, by: party.myID)
        party.throwGear(kind, at: p)
        if kind == .grenade {
            var bodies: [(id: String, centre: SIMD3<Float>)] = []
            for t in targets.values where !t.isBadge && !t.playerID.hasPrefix("session:") && liveRivals.contains(t.playerID) {
                if let b = body(t) { bodies.append((id: t.playerID, centre: b.centre)) }
            }
            for v in GearRules.grenadeVictims(at: p, bodies: bodies, thrower: party.myID) {
                party.localBeam(target: v, damage: GearRules.grenadeDamage)
                hud.hitPulse += 1
            }
        }
        Haptics.shared.tap()
        flushHUD(force: true)
    }

    /// Gear landed (ours or a rival's): draw it and apply its effect on this phone.
    private func gearLanded(_ kind: GearKind, at p: SIMD3<Float>, by who: String) {
        let color = BeamColor.by(party.card(who)?.colorID ?? "cyan").ui
        switch kind {
        case .grenade:
            core.explosion(at: p + SIMD3<Float>(0, 0.15, 0), color: color, big: true, wreck: false)
            SFX.shared.play(.explosionBig)
        case .flash:
            core.explosion(at: p + SIMD3<Float>(0, 0.4, 0), color: .white, big: false, wreck: false)
            let pose = core.pose()
            if GearRules.blinds(burst: p, pos: pose.pos, fwd: pose.fwd) {
                hud.flashUntil = CACurrentMediaTime() + GearRules.flashSeconds
                SFX.shared.play(.glare)
            }
        case .smoke:
            let r = GearRules.smokeRadius
            let cloud = ModelEntity(mesh: .generateSphere(radius: r),
                                    materials: [UnlitMaterial(color: UIColor(red: 0.35, green: 0.6, blue: 1, alpha: 0.55))])
            cloud.scale = SIMD3<Float>(1.3, 0.8, 1.3)
            let centre = p + SIMD3<Float>(0, r * 0.7, 0)
            let a = AnchorEntity(world: centre)
            a.addChild(cloud)
            core.view.scene.addAnchor(a)
            smokes.append((anchor: a, centre: centre, until: CACurrentMediaTime() + GearRules.smokeSeconds))
            SFX.shared.play(.whoosh, volume: 0.7)
        }
        flushHUD(force: true)
    }

    func useCore(_ c: PowerCore) {
        guard canAct, cores.contains(c), !hud.usedCores.contains(c) else { return }
        hud.usedCores.append(c)
        switch c {
        case .coolant: loadout.refill(); core.weapon.cancelReload()
        case .overcharge: hud.overchargeLeft = 5
        default: break
        }
        party.useCore(c)
        SFX.shared.play(.perk)
        Haptics.shared.success()
    }

    private func remoteBeam(shooter: String, target: String?) {
        guard let target else { return }
        let pose = core.pose()
        let from = targets.values.first { $0.playerID == shooter && !$0.isBadge }?.beacon.position(relativeTo: nil)
        let to: SIMD3<Float>? = target == party.myID ? pose.pos + pose.fwd * 0.3 - pose.up * 0.15
            : targets.values.first { $0.playerID == target }?.beacon.position(relativeTo: nil)
        if target == party.myID { lastShooterAtMe = shooter }
        guard let from, let to else { return }
        core.beam(from: from, to: to, color: BeamColor.by(party.card(shooter)?.colorID ?? "cyan").ui, width: 0.01)
    }

    // MARK: game feel

    private func banner(_ title: String, sub: String? = nil, color: UInt32 = 0xFFB547, sound: SFX.Sound = .streak) {
        fxID += 1
        let id = fxID
        hud.streak = StreakCall(id: id, title: title, sub: sub, color: color)
        SFX.shared.play(sound, volume: 0.85)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in if self?.hud.streak?.id == id { self?.hud.streak = nil } }
    }

    /// Build 22: `y` 0.7 puts the headshot call under the crosshair, clear of the KO banner above it.
    private func popup(_ text: String, color: UInt32, y: CGFloat = 0.4) {
        fxID += 1
        let id = fxID
        hud.popups.append(ScorePopup(id: id, text: text, color: color, x: 0.5 + CGFloat.random(in: -0.05...0.05), y: y, big: true))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in self?.hud.popups.removeAll { $0.id == id } }
    }

    /// New tag-feed lines: your tags build multi-tags and streaks; being tagged resets them. The match-ending tag
    /// gets a slow-motion "FINAL TAG" moment on the shooter's screen.
    private func feedChanged(_ s: MatchSnapshot) {
        let lines = s.feed
        // the feed is a rolling window: new lines are what follows the overlap with the previous window
        var overlap = 0
        for k in stride(from: min(lastFeed.count, lines.count), through: 0, by: -1) where Array(lastFeed.suffix(k)) == Array(lines.prefix(k)) {
            overlap = k
            break
        }
        for line in lines.dropFirst(overlap) {
            let parts = line.split(separator: ">").map(String.init)
            guard parts.count == 2 else { continue }
            if parts[0] == party.myID {
                let t = combo.tag(now: now)
                popup("+1 " + (L.lang == .ar ? "تاغ" : L.tr("TAG")) + " · " + (party.card(parts[1])?.name ?? ""), color: 0xB6FF3B)
                SFX.shared.play(.tagConfirm, volume: 0.8)
                if let n = ComboTracker.multiName(t.multi) { banner(n, color: t.multi >= 3 ? 0xFF4FD8 : 0xFFB547); hud.shake += 1 }
                else if let st = ComboTracker.streakName(t.streak) { banner(st, color: 0x3DF5FF) }
                else { banner("KO", sub: party.card(parts[1])?.name, color: 0xFFE066) }   // build 20: every knock-out gets its banner
                hud.killPulse += 1   // build 21: red X on the knock-out
            } else if parts[1] == party.myID {
                combo.hurt()
            }
        }
        lastFeed = lines
        if s.over, !finalShown, let last = lines.last, last.hasPrefix(party.myID + ">") {
            finalShown = true
            banner(L.lang == .ar ? "التاغ الأخير!" : L.tr("FINAL TAG"), sub: party.card(String(last.split(separator: ">").last ?? ""))?.name, color: 0xFF4FD8, sound: .slowmo)
            core.timeScale = 0.3
            core.post.slowmo = 1
            hud.letterbox = true
            Music.shared.duck(for: 1.6)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { [weak self] in
                self?.core.timeScale = 1
                self?.core.post.slowmo = 0
                self?.hud.letterbox = false
            }
        }
    }

    private func hurtFrom(_ shooter: String?) {
        hud.shake += 1
        core.post.hurt = 1
        core.weapon.shake(0.8)
        let pose = core.pose()
        guard let shooter, let src = targets.values.first(where: { $0.playerID == shooter && !$0.isBadge })?.beacon.position(relativeTo: nil) else { return }
        let v = src - pose.pos
        let ang = atan2(Double(simd_dot(v, pose.right)), Double(simd_dot(v, pose.fwd)))
        fxID += 1
        let id = fxID
        hud.damage.append(DamageMark(id: id, angle: ang))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in self?.hud.damage.removeAll { $0.id == id } }
    }

    private func snapshotChanged(_ s: MatchSnapshot?) {
        guard let s else { return }
        feedChanged(s)
        for p in s.players {
            let old = lastShieldOf[p.id]
            lastShieldOf[p.id] = p.shield
            if p.id == party.myID, let old, p.shield < old {
                hud.hurtAmount = HurtLook.flash(damage: old - p.shield, maxHP: max(1, party.start?.rules.startShield ?? 100))
                hud.hurtPulse += 1
                hurtFrom(lastShooterAtMe)
                SFX.shared.play(.taggedHit, volume: 0.9)
                Haptics.shared.tagged()
            }
            // dim beacons of players who are out/recharging
            for t in targets.values where t.playerID == p.id {
                let down = p.isOut || p.recoverAt != nil
                t.beacon.scale = down ? SIMD3<Float>(repeating: 0.45) : SIMD3<Float>(repeating: t.isBadge ? 0.8 : 1)
            }
        }
    }
}
