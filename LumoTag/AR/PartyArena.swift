import ARKit
import Combine
import RealityKit
import SwiftUI

/// The party match view-model: shared AR world (ARKit collaboration over MultipeerConnectivity), beacons over
/// linked phones, optional printed badges, and the local blaster. Hits are only ever resolved against those
/// beacons/badges, never against people.
final class PartyArena: ObservableObject {
    struct HUD: Equatable {
        var heat = 0
        var overheated = false
        var lockedOn: String? = nil      // player id under the reticle
        var linked = 0
        var hitPulse = 0
        var hurtPulse = 0
        var tracking: String? = nil
        var overchargeLeft = 0
        var usedCores: [PowerCore] = []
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

    @Published private(set) var hud = HUD()
    let core: ArenaCore
    let party: PartyController
    private let store: ProfileStore
    private var targets: [UUID: Target] = [:]     // ARAnchor id -> target
    private var heat = HeatGauge()
    private var lastShot: Double = -10
    private var pressConsumed = false
    private var cancellables: Set<AnyCancellable> = []
    private var lastLockCheck: Double = 0
    private var lastShieldOf: [String: Int] = [:]

    var trigger = false { didSet { if !trigger { pressConsumed = false } } }
    var focus = false

    init(party: PartyController, store: ProfileStore) {
        self.party = party
        self.store = store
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
            if case .normal = s { self.hud.tracking = nil } else { self.hud.tracking = L.t("ar.limited") }
        }
        party.onCollab = { [weak self] d in self?.core.receiveCollab(d) }
        party.onRemoteBeam = { [weak self] shooter, target in self?.remoteBeam(shooter: shooter, target: target) }
        party.$snapshot.sink { [weak self] s in self?.snapshotChanged(s) }.store(in: &cancellables)
    }

    private var blaster: Blaster {
        party.start?.rules.fairPlay == true ? Blaster.base : Blaster.by(party.myCard?.blasterID ?? "spark")
    }
    private var tune: Int { party.start?.rules.fairPlay == true ? 0 : (party.myCard?.tune ?? 0) }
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
    }

    func stop() {
        core.pause()
        core.onFrame = nil
        party.onCollab = nil
        party.onRemoteBeam = nil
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
        heat.update(now: now, dt: Double(dt))
        let pose = core.pose()
        if party.phase == .playing && trigger { tryFire(pose) }
        var h = hud
        h.heat = Int(heat.value / 2) * 2
        h.overheated = heat.overheated
        for t in targets.values {
            t.ring.orientation = t.ring.orientation * simd_quatf(angle: dt * 1.8, axis: [0, 1, 0])
            if let lh = t.beacon.findEntity(named: "label") {
                let wp = lh.position(relativeTo: nil)
                lh.look(at: wp + (wp - pose.pos), from: wp, relativeTo: nil)
            }
        }
        if now - lastLockCheck > 0.05 {
            lastLockCheck = now
            h.lockedOn = resolve(origin: pose.pos, dir: pose.fwd)?.0
        }
        if h != hud { hud = h }
    }

    private func myState() -> MatchPlayer? { party.snapshot?.players.first { $0.id == party.myID } }

    private var canAct: Bool {
        guard party.phase == .playing, let me = myState() else { return party.phase == .playing && party.snapshot == nil }
        return !me.isOut && me.recoverAt == nil
    }

    /// Nearest rival beacon/badge along the ray.
    private func resolve(origin: SIMD3<Float>, dir: SIMD3<Float>) -> (String, Float)? {
        var best: (String, Float)? = nil
        let assist = blaster.assist * (focus ? 0.8 : 1)
        for t in targets.values where t.anchorEntity.isEnabled && !t.playerID.hasPrefix("session:") {
            guard party.isRival(t.playerID), t.playerID != party.myID else { continue }
            if let st = party.snapshot?.players.first(where: { $0.id == t.playerID }), st.isOut || st.recoverAt != nil { continue }
            let c = t.beacon.position(relativeTo: nil)
            let radius: Float = (t.isBadge ? 0.16 : 0.3) * assist
            if let d = ArenaCore.rayHit(origin: origin, dir: dir, center: c, radius: radius, maxDist: 25), d < (best?.1 ?? .infinity) {
                best = (t.playerID, d)
            }
        }
        return best
    }

    private func tryFire(_ pose: ArenaCore.Pose) {
        guard canAct else { return }
        if blaster.style != .auto && pressConsumed { return }
        let interval = blaster.interval * (focus ? 1.2 : 1)
        guard now - lastShot >= interval else { return }
        guard heat.shoot(heat: blaster.heat(tune: tune), now: now) else {
            if !pressConsumed { SFX.shared.play(.overheat); Haptics.shared.warning() }
            pressConsumed = true
            return
        }
        lastShot = now
        pressConsumed = true
        var dmg = Double(blaster.damage(tune: tune)) * (focus ? 1.2 : 1)
        if hud.overchargeLeft > 0 { dmg *= 1.5; hud.overchargeLeft -= 1 }
        let hit = resolve(origin: pose.pos, dir: pose.fwd)
        let end = pose.pos + pose.fwd * (hit?.1 ?? 12)
        core.beam(from: core.muzzle(pose), to: end, color: myColor, width: blaster.style == .charge ? 0.022 : 0.012)
        SFX.shared.play(blaster.style == .charge ? .beamHeavy : .beam, volume: blaster.style == .auto ? 0.55 : 0.85)
        Haptics.shared.fire()
        if let hit {
            core.burst(at: end, color: myColor, count: 10, speed: 0.9, size: 0.012)
            hud.hitPulse += 1
            SFX.shared.play(.hit, volume: 0.7)
            Haptics.shared.hit()
        }
        party.localBeam(target: hit?.0, damage: Int(dmg.rounded()))
    }

    func useCore(_ c: PowerCore) {
        guard canAct, cores.contains(c), !hud.usedCores.contains(c) else { return }
        hud.usedCores.append(c)
        switch c {
        case .coolant: heat.vent()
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
        guard let from, let to else { return }
        core.beam(from: from, to: to, color: BeamColor.by(party.card(shooter)?.colorID ?? "cyan").ui, width: 0.01)
    }

    private func snapshotChanged(_ s: MatchSnapshot?) {
        guard let s else { return }
        for p in s.players {
            let old = lastShieldOf[p.id]
            lastShieldOf[p.id] = p.shield
            if p.id == party.myID, let old, p.shield < old {
                hud.hurtPulse += 1
                SFX.shared.play(.hurt, volume: 0.7)
                Haptics.shared.heavy()
            }
            // dim beacons of players who are out/recharging
            for t in targets.values where t.playerID == p.id {
                let down = p.isOut || p.recoverAt != nil
                t.beacon.scale = down ? SIMD3<Float>(repeating: 0.45) : SIMD3<Float>(repeating: t.isBadge ? 0.8 : 1)
            }
        }
    }
}
