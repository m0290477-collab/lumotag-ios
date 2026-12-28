import CryptoKit
import Foundation
import Security
import simd

// Build 21: pure rules (unit-tested) for the Store fixes, Try it, the red hit feedback, the 3D charm, and the
// protection work: save-file seal, score caps, party packet checks and soft tamper heuristics.

// MARK: - Store offers / Sparks

enum OfferRule {
    /// A daily pick must be buyable now with Sparks: never locked by level, never waiting on a goal, never owned/Pro.
    static func buyableNow(_ st: ItemState) -> Bool {
        if case .buy = st { return true }
        return false
    }

    /// Lower-case words of 3+ letters (Arabic letters count as letters too).
    static func words(_ s: String) -> Set<String> {
        Set(s.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count >= 3 })
    }

    /// Two names that share a word read like the same thing on one shelf ("Lapis" tracer vs "Lapis Tile" frame).
    static func nameClash(_ a: String, _ b: String) -> Bool { !words(a).isDisjoint(with: words(b)) }
}

enum SparkRule {
    static func needMore(price: Int, balance: Int) -> Int { max(0, price - balance) }

    /// "Need ✦60 more" when the balance is short, nil when it is enough.
    static func needLabel(price: Int, balance: Int, ar: Bool) -> String? {
        let n = needMore(price: price, balance: balance)
        guard n > 0 else { return nil }
        return ar ? "تحتاج ✦\(n) زيادة" : L.trf("Need ✦{0} more", "\(n)")
    }
}

// MARK: - Try it

/// What "Try it" opens for each kind of item.
enum TryMode: String {
    /// Finish: inspect the weapon (turn it, fire it to see it kick).
    case inspect
    /// Charm: close-up of the charm hanging from the weapon's charm slot, swinging as the gun turns / recoils.
    case closeUp
    /// Tracers and hit effects (and Pro effects / sets): a small lit range with drones to shoot.
    case range
    /// Frames / backgrounds / avatars: the player card.
    case card

    static func mode(for it: StoreItem) -> TryMode {
        switch it.kind {
        case .finish: return .inspect
        case .charm: return .closeUp
        case .tracer, .effect, .proEffect, .proSet: return .range
        case .look: return .card
        }
    }
    /// Only the range has a time limit; inspecting / looking has nothing to use up.
    var timed: Bool { self == .range }
}

// MARK: - 3D charm on the weapon

enum CharmMount {
    /// The charm slot in weapon-model space: on the left side (the side the camera sees in first person), behind the
    /// trigger, a little above the middle. Weapons point down -z, so the back is +z.
    static func point(min a: SIMD3<Float>, max b: SIMD3<Float>) -> SIMD3<Float> {
        let len = b.z - a.z, h = b.y - a.y
        return SIMD3<Float>(a.x - 0.002 * len, a.y + 0.55 * h, a.z + 0.70 * len)
    }
    /// Charm plate radius for a weapon of this length (model units).
    static func radius(length: Float) -> Float { max(0.008, length * 0.055) }
}

/// A damped two-axis pendulum for the hanging charm: `side` swings across the gun, `fore` along it.
struct CharmPendulum {
    var side: Float = 0, sideV: Float = 0
    var fore: Float = 0, foreV: Float = 0
    static let stiffness: Float = 34
    static let damping: Float = 2.6
    static let limit: Float = 1.15

    /// `push` is an angular velocity kick (radians/s) from the gun turning, swaying or recoiling.
    mutating func step(dt: Float, push: SIMD2<Float> = .zero) {
        let t = min(dt, 1.0 / 20)
        sideV += push.x + (-Self.stiffness * side - Self.damping * sideV) * t
        foreV += push.y + (-Self.stiffness * fore - Self.damping * foreV) * t
        side = max(-Self.limit, min(Self.limit, side + sideV * t))
        fore = max(-Self.limit, min(Self.limit, fore + foreV * t))
    }
    var energy: Float { side * side + fore * fore + (sideV * sideV + foreV * foreV) / Self.stiffness }
}

// MARK: - Red hit feedback (PUBG-style light, never blood)

enum HurtLook {
    /// Screen-edge red (UI light only).
    static let redHex: UInt32 = 0xFF2A2A
    /// Edge flash strength for one hit: bigger hits light the edges more (0.35 ... 1).
    static func flash(damage: Int, maxHP: Int) -> Double {
        guard maxHP > 0 else { return 0.35 }
        return min(1, max(0.35, 0.35 + 1.6 * Double(max(0, damage)) / Double(maxHP)))
    }
    /// Low health: a faint red edge stays on under 30%.
    static func lowEdge(hpFrac f: Double) -> Double { (f > 0 && f < 0.3) ? 0.18 + (0.3 - f) * 0.8 : 0 }
    /// How long the damage direction arc stays (seconds).
    static let arcLife: Double = 0.6
}

enum HitMarkLook {
    static let white: UInt32 = 0xFFFFFF
    static let kill: UInt32 = 0xFF3030
    static func color(kill: Bool) -> UInt32 { kill ? Self.kill : Self.white }
    /// Damage number colour: white, red for a weak-point (core) / head hit.
    static func numberColor(crit: Bool) -> UInt32 { crit ? 0xFF4040 : 0xFFFFFF }
}

// MARK: - Save-file seal (HMAC-SHA256)

enum SaveSeal {
    enum Verdict: Equatable { case ok, unsigned, tampered }

    static func sign(_ data: Data, key: Data) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: data, using: SymmetricKey(data: key))
        return Data(mac).map { String(format: "%02x", $0) }.joined()
    }

    /// `keyIsNew`: the key was just created (first launch with build 21, or a restored backup on a new iPhone where
    /// the device-only key does not come along). Then a signature mismatch is not tampering.
    static func check(data: Data, signature: String?, key: Data, keyIsNew: Bool) -> Verdict {
        guard let s = signature, !s.isEmpty else { return .unsigned }
        if keyIsNew { return .unsigned }
        return sign(data, key: key) == s ? .ok : .tampered
    }

    static func newKey() -> Data {
        var b = [UInt8](repeating: 0, count: 32)
        if SecRandomCopyBytes(kSecRandomDefault, b.count, &b) != errSecSuccess {
            for i in b.indices { b[i] = UInt8.random(in: 0...255) }
        }
        return Data(b)
    }
}

/// Soft protection state: nothing is ever taken away from the player. A tampered save or a modified device only
/// stops scores from going to the Game Center leaderboards.
final class SaveGuard {
    static let shared = SaveGuard()
    var tampered = false
    var deviceSuspicious = false
    var rankingBlocked: Bool { tampered || deviceSuspicious || TesterMode.active }   // build 24: nothing from tester mode reaches Game Center
}

// MARK: - Clock (highest time ever seen, kept in the Keychain so deleting the save does not reset it)

enum ClockRule {
    /// More than 10 minutes earlier than the latest time this phone has shown = the clock was turned back.
    static let slack: Double = 600
    static func rolledBack(now: Double, highWater: Double) -> Bool { now + slack < highWater }
}

// MARK: - Game Center score caps (client side; leaderboards themselves are unchanged)

enum ScoreCaps {
    static let absolute = 5_000_000
    /// Most points a run that reached `wave` can hold (generous: late waves are worth more).
    static func waveCap(_ wave: Int) -> Int {
        let w = Double(max(0, min(ScoreSanity.maxWave, wave)) + 1)
        return Int(6_000 * pow(w, 1.6)) + 25_000
    }
    static func ok(mode: SoloModeKind, score: Int, wave: Int, seconds: Double) -> Bool {
        guard score >= 0, score <= absolute, ScoreSanity.plausible(score: score, seconds: seconds, wave: wave) else { return false }
        switch mode {
        case .waves, .defend: return score <= waveCap(wave)
        case .timeAttack, .bossRush: return true
        }
    }
}

// MARK: - Party packet checks (host and guests)

struct WireGuard {
    static let maxShotsPerSecond = 20
    static let maxGearPerMatch = 3
    static let worldLimit: Float = 60
    private var lastShot: [String: Int] = [:]
    private var shotTimes: [String: [Double]] = [:]
    private var gear: [String: Int] = [:]

    mutating func reset() { lastShot = [:]; shotTimes = [:]; gear = [:] }
    /// A player joined again (their shot counter starts over).
    mutating func forget(_ player: String) { lastShot[player] = nil; shotTimes[player] = nil }

    /// A beam is accepted once per shot number (no replays), never at yourself, inside the damage range, and at a
    /// rate no real weapon can beat.
    mutating func allowBeam(shooter: String, target: String?, damage: Int, shot: Int, now: Double) -> Bool {
        guard !shooter.isEmpty, shot > (lastShot[shooter] ?? 0) else { return false }
        if let t = target, t == shooter { return false }
        guard damage >= 0, damage <= MatchEngine.maxBeamDamage else { return false }
        var times = (shotTimes[shooter] ?? []).filter { now - $0 < 1 }
        guard times.count < Self.maxShotsPerSecond else { return false }
        times.append(now)
        shotTimes[shooter] = times
        lastShot[shooter] = shot
        return true
    }

    mutating func allowGear(player: String, x: Float, y: Float, z: Float) -> Bool {
        guard x.isFinite, y.isFinite, z.isFinite, abs(x) <= Self.worldLimit, abs(y) <= Self.worldLimit, abs(z) <= Self.worldLimit else { return false }
        let n = (gear[player] ?? 0) + 1
        guard n <= Self.maxGearPerMatch else { return false }
        gear[player] = n
        return true
    }
}

// MARK: - Soft tamper heuristics (never blocks play)

enum TamperCheck {
    static let paths = ["/Applications/Cydia.app", "/Applications/Sileo.app", "/var/jb", "/usr/sbin/sshd", "/etc/apt",
                        "/private/var/lib/apt", "/usr/bin/ssh", "/Library/MobileSubstrate/MobileSubstrate.dylib"]

    /// Pure part (tested): any known path present, or an injected library in the environment.
    static func suspicious(existing: Set<String>, env: [String: String]) -> Bool {
        if !existing.isDisjoint(with: paths) { return true }
        if let d = env["DYLD_INSERT_LIBRARIES"], !d.isEmpty { return true }
        return false
    }

    static func run() -> Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        let fm = FileManager.default
        let found = Set(paths.filter { fm.fileExists(atPath: $0) })
        return suspicious(existing: found, env: ProcessInfo.processInfo.environment)
        #endif
    }
}

// MARK: - Keychain helpers for build 21 values

enum SecureValues {
    static let sealAccount = "save.seal.key"
    static let clockAccount = "clock.highwater"

    /// The device-only save key (created once). Returns the key and whether it was just created.
    static func sealKey() -> (Data, Bool) {
        if let d = Keychain.data(sealAccount), d.count == 32 { return (d, false) }
        let k = SaveSeal.newKey()
        Keychain.set(k, sealAccount)
        return (k, true)
    }

    static func clockHighWater() -> Double {
        guard let d = Keychain.data(clockAccount), let s = String(data: d, encoding: .utf8), let v = Double(s) else { return 0 }
        return v
    }
    static func noteClock(_ now: Double) {
        if now > clockHighWater() { Keychain.set(Data(String(now).utf8), clockAccount) }
    }
}

// MARK: - Try it / preview configuration (one source of truth, unit-tested for every catalogue item)

/// What a preview or "Try it" puts on screen for one item. Every field the item owns is filled from the item itself,
/// so no item can fall back to the default scene.
struct TryConfig: Equatable {
    var mode: TryMode
    var finishID: String? = nil
    var tracerID: String? = nil
    var effectID: String? = nil      // TagEffect raw value
    var proEffectID: String? = nil   // ProCatalog effect id
    var charmID: String? = nil
    var lookID: String? = nil

    static func make(_ it: StoreItem) -> TryConfig {
        switch it.kind {
        case .finish(let s): return TryConfig(mode: .inspect, finishID: s.id)
        case .tracer(let c): return TryConfig(mode: .range, tracerID: c.id)
        case .effect(let e): return TryConfig(mode: .range, effectID: e.rawValue)
        case .proEffect(let p): return TryConfig(mode: .range, tracerID: p.tracerID, proEffectID: p.effectID)
        case .proSet(let p):
            return TryConfig(mode: .range, finishID: p.finishID, tracerID: p.tracerID, proEffectID: p.effectID, charmID: ProCatalog.charm(p).id)
        case .charm(let c): return TryConfig(mode: .closeUp, charmID: c.id)
        case .look(let l): return TryConfig(mode: .card, lookID: l.id)
        }
    }

    /// The asset this item itself brings (what the test checks is wired), nil = nothing to show.
    var ownAsset: String? {
        switch mode {
        case .card: return lookID
        case .closeUp: return charmID
        case .inspect: return finishID
        case .range: return proEffectID ?? effectID ?? tracerID
        }
    }

    /// True when every id in the config resolves to a real catalogue entry.
    var resolves: Bool {
        if let f = finishID, WeaponSkin.by(f).id != f { return false }
        if let t = tracerID, BeamColor.by(t).id != t { return false }
        if let e = effectID, TagEffect(rawValue: e) == nil { return false }
        if let p = proEffectID, ProCatalog.effect(p) == nil { return false }
        if let c = charmID, ProCatalog.charm(id: c) == nil { return false }
        if let l = lookID, LookCatalog.by(l) == nil { return false }
        return true
    }
}

