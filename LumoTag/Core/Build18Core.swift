import ARKit
import CoreGraphics
import simd
import Foundation

// Build 18: bug-hunt round (owner: "the game has a lot of errors"). Pure rules behind the fixes, kept here so
// they can be unit-tested without a camera.

// MARK: - AR tracking hint (what the player should do, per reason)

/// The tracking states the match reacts to, without ARKit types (so tests can build them).
enum TrackingHint: Equatable {
    case ok
    case initializing
    case moveSlower
    case moreDetail
    case relocalizing
    case cameraPaused

    init(_ s: ARCamera.TrackingState) {
        switch s {
        case .normal: self = .ok
        case .notAvailable: self = .cameraPaused
        case .limited(let r):
            switch r {
            case .initializing: self = .initializing
            case .excessiveMotion: self = .moveSlower
            case .insufficientFeatures: self = .moreDetail
            case .relocalizing: self = .relocalizing
            @unknown default: self = .initializing
            }
        @unknown default: self = .initializing
        }
    }

    /// The short pill shown under the wave panel; nil when tracking is fine.
    func text(ar: Bool) -> String? {
        switch self {
        case .ok: return nil
        case .initializing: return ar ? "تحرك على مهل — التتبع دا يجهز" : L.tr("Move slowly — tracking is warming up")
        case .moveSlower: return ar ? "هدّي الحركة شوية" : L.tr("Slow down a little")
        case .moreDetail: return ar ? "وجّه الكاميرا على مكان مضوي فيه أثاث أو تفاصيل" : L.tr("Point at a lit spot with furniture or detail")
        case .relocalizing: return ar ? "ثبّت الجهاز، دا نرجع مكانك" : L.tr("Hold still — finding your spot again")
        case .cameraPaused: return ar ? "الكاميرا واكفة" : L.tr("Camera paused")
        }
    }

    /// Drones hold their fire while the player cannot see the room (camera stopped or ARKit is finding its place
    /// again), so nobody gets shot by things they cannot see.
    var holdsEnemyFire: Bool { self == .cameraPaused || self == .relocalizing }
}

// MARK: - Game Center sign-in

enum GCSignInRule {
    /// What a tap on "Sign in" does. GameKit shows its sheet only once per launch: after the player closes it (or
    /// when Game Center is off on the iPhone) a tap can only explain where to sign in.
    enum Action: Equatable { case present, startAuth, explain, none }
    static func action(started: Bool, signedIn: Bool, hasLoginSheet: Bool) -> Action {
        if signedIn { return .none }
        if !started { return .startAuth }
        return hasLoginSheet ? .present : .explain
    }
    static func hint(ar: Bool) -> String {
        ar ? "افتح تطبيق الإعدادات › Game Center وسجّل دخولك، وبعدين ارجع للعبة." :
             L.tr("Open the Settings app › Game Center and sign in, then come back to the game.")
    }
}

// MARK: - Short-lived messages (store / shop / restore)

enum MessageRule {
    /// Store and shop messages ("Got Saqr", "Purchases restored") clear themselves after this many seconds instead
    /// of staying on screen forever.
    static let showFor: Double = 3.5
}

// MARK: - Pause menu

enum PauseRule {
    /// Restart from the pause menu: solo modes only (the online race has one shared clock).
    static func canRestart(online: Bool, over: Bool) -> Bool { !online && !over }
}

// MARK: - Squad gear (grenade / flash / smoke)

/// Build 18 gear: one of each per squad match, free. Thrown to the floor under the aim point (never left floating).
enum GearKind: String, Codable, CaseIterable, Identifiable {
    case grenade, flash, smoke
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .grenade: return "burst.fill"
        case .flash: return "sun.max.fill"
        case .smoke: return "cloud.fill"
        }
    }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .grenade: return ar ? "قنبلة ضوء" : L.tr("Light grenade")
        case .flash: return ar ? "وميض" : L.tr("Flash")
        case .smoke: return ar ? "دخان" : L.tr("Smoke")
        }
    }
}

enum GearRules {
    static let perMatch = 1
    /// How far ahead of the player gear lands when nothing is aimed at (metres).
    static let throwRange: Float = 3.2
    static let maxThrow: Float = 7
    /// Grenade: weapon points per rival inside the blast (×5 in a squad = 150 HP), and its radius.
    static let grenadeDamage = 30
    static let grenadeRadius: Float = 1.6
    /// Flash: whites out a phone within this range that faces the burst; seconds.
    static let flashRange: Float = 4.5
    static let flashSeconds: Double = 2.2
    /// Smoke: a cloud this wide that blocks shots through it, for this long.
    static let smokeRadius: Float = 0.9
    static let smokeSeconds: Double = 9

    /// Where thrown gear lands: the aim point at `distance` (clamped), dropped to the floor (or 1.3 m below the
    /// phone when no floor is known) so it never hangs in the air.
    static func landing(origin: SIMD3<Float>, dir: SIMD3<Float>, distance: Float?, floorY: Float?) -> SIMD3<Float> {
        let d = min(maxThrow, max(1.2, distance ?? throwRange))
        var p = origin + simd_normalize(dir) * d
        p.y = (floorY ?? (origin.y - 1.3)) + 0.05
        return p
    }

    /// Does a flash at `burst` blind a phone at `pos` looking along `fwd`?
    static func blinds(burst: SIMD3<Float>, pos: SIMD3<Float>, fwd: SIMD3<Float>) -> Bool {
        let v = burst - pos
        let d = simd_length(v)
        guard d < flashRange else { return false }
        if d < 1.0 { return true }
        return simd_dot(simd_normalize(v), simd_normalize(fwd)) > 0.25
    }

    /// Rivals hurt by a grenade: their body centre within the blast radius. Never the thrower.
    static func grenadeVictims(at p: SIMD3<Float>, bodies: [(id: String, centre: SIMD3<Float>)], thrower: String) -> [String] {
        bodies.filter { $0.id != thrower && simd_distance(SIMD3<Float>($0.centre.x, p.y, $0.centre.z), p) <= grenadeRadius }.map { $0.id }
    }
}

// MARK: - Hitting real people (squad)

/// Build 18: a rival's body in the shared AR world, built from their phone's pose (ARParticipantAnchor). The phone is
/// held in front of the face, so the body sits a little behind the phone (opposite its camera) and reaches down.
struct BodyCapsule: Equatable {
    var top: SIMD3<Float>
    var bottom: SIMD3<Float>
    var radius: Float

    /// `phone` = phone position, `cameraFwd` = the way that phone's camera looks (world).
    static func from(phone: SIMD3<Float>, cameraFwd: SIMD3<Float>, assist: Float = 1) -> BodyCapsule {
        var back = -cameraFwd
        back.y = 0
        let n = simd_length(back)
        back = n > 0.001 ? back / n : SIMD3<Float>(0, 0, 0)
        let base = phone + back * 0.18
        return BodyCapsule(top: base + SIMD3<Float>(0, 0.16, 0), bottom: base - SIMD3<Float>(0, 1.25, 0), radius: 0.27 * assist)
    }

    var centre: SIMD3<Float> { (top + bottom) * 0.5 }

    /// Distance along the ray to the capsule, nil when the ray misses it.
    func hit(origin: SIMD3<Float>, dir: SIMD3<Float>, maxDist: Float = 25) -> Float? {
        let d = simd_normalize(dir)
        // closest points between the ray and the capsule's segment
        let u = bottom - top
        let w = origin - top
        let a = simd_dot(d, d), b = simd_dot(d, u), c = simd_dot(u, u), dd = simd_dot(d, w), e = simd_dot(u, w)
        let den = a * c - b * b
        var s: Float = 0, t: Float = 0
        if den > 1e-6 {
            s = (b * e - c * dd) / den
            t = (a * e - b * dd) / den
        } else {
            s = 0
            t = c > 0 ? e / c : 0
        }
        t = min(1, max(0, t))
        s = max(0, (simd_dot(top + u * t - origin, d)) / a)
        guard s <= maxDist else { return nil }
        let pr = origin + d * s, pq = top + u * t
        return simd_distance(pr, pq) <= radius ? s : nil
    }

    /// Fraction 0 (head) ... 1 (feet) along the body where the ray passes; < 0.2 counts as a head shot.
    func heightFraction(origin: SIMD3<Float>, dir: SIMD3<Float>, at s: Float) -> Float {
        let p = origin + simd_normalize(dir) * s
        let span = top.y - bottom.y
        return span > 0 ? min(1, max(0, (top.y - p.y) / span)) : 0.5
    }
}

/// What the camera saw at the crosshair when the shot was fired (on-device Vision, nothing stored).
enum PersonSight: Equatable {
    case unavailable          // simulator, no frame yet, Vision failed: geometry decides alone
    case none                 // the camera saw nobody under the crosshair
    case body(head: Bool)     // a person is under the crosshair (head = the top band of their box)
}

enum SquadHitRule {
    static let headshotMultiplier = 1.5
    /// The crosshair (normalized view point) inside a person box (normalized view rect, origin top-left), with a
    /// small margin; head = the top 20% of the box.
    static func sight(crosshair: CGPoint, boxes: [CGRect], margin: CGFloat = 0.03) -> PersonSight {
        for b in boxes {
            let r = b.insetBy(dx: -margin, dy: -margin)
            if r.contains(crosshair) {
                let head = crosshair.y < b.minY + b.height * 0.2
                return .body(head: head)
            }
        }
        return .none
    }

    /// Who the shot tags. `geometric` = rival whose body / beacon / badge the ray hit (nearest), `liveRivals` =
    /// rivals still in the round, `linked` = how many rivals have a known position in the AR world.
    /// A person under the crosshair is required whenever the camera could tell (so a bystander, a mirror, yourself,
    /// a teammate or a knocked-out player never scores); a printed badge counts on its own (it is a target, not a
    /// person). With no positions linked yet and exactly one rival left, the person on screen must be that rival.
    static func resolve(sight: PersonSight, geometric: String?, geometricIsBadge: Bool, liveRivals: [String], linked: Int) -> String? {
        if geometricIsBadge, let g = geometric { return g }
        switch sight {
        case .unavailable:
            return geometric
        case .none:
            return nil
        case .body:
            if let g = geometric { return g }
            if linked == 0, liveRivals.count == 1 { return liveRivals[0] }
            return nil
        }
    }

    static func damage(_ base: Int, sight: PersonSight, bodyHead: Bool) -> Int {
        var head = bodyHead
        if case .body(let h) = sight { head = head || h }
        return head ? Int((Double(base) * headshotMultiplier).rounded()) : base
    }
}

// MARK: - Low light

enum LightRule {
    /// ARKit ambient intensity (lumen, ~1000 = normal room). Below this the camera struggles to see people.
    static let dark: CGFloat = 140
    static func tooDark(_ ambient: CGFloat?) -> Bool { (ambient ?? 1000) < dark }
}

// MARK: - Solo people safety

enum SoloSafetyRule {
    /// Seconds the trigger stays blocked after a person was seen under the crosshair in a solo mode.
    static let blockFor: Double = 0.9
    /// How often the solo safety check may run while the trigger is held (seconds).
    static let checkEvery: Double = 0.3
    /// Build 26: solo needs a surer detection (0.6) than party matches (0.35).
    static let minConfidence: Float = 0.6
    /// Build 26: a person box counts in solo only when it reaches well above the crosshair (a standing person),
    /// so the player's own lap or legs at the bottom of the view never hold the trigger.
    static func counts(_ box: CGRect) -> Bool { box.minY < 0.38 && box.height > 0.25 }
    /// The "don't aim at people" line shows at most once per this many seconds.
    static let noticeEvery: Double = 20
}
