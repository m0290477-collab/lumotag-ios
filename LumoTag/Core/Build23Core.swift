import Foundation
import CoreGraphics
import simd

// MARK: - Build 23: instant trigger (COD / PUBG-style fire controls)

/// The fire button's state as the game sees it.
///
/// Build 22 and earlier only had a level ("is the finger down?") that the game read once per AR frame (30 fps).
/// A quick tap could start and end between two frames, so the game never saw it and nothing fired; the player had
/// to keep holding until a frame caught the press. Now a press is an *edge*: touch-down asks for a shot at once
/// (outside the frame loop) and leaves a pull latched, so even a tap shorter than a frame fires one round. The
/// latch stays until a round actually leaves the gun (fire-rate cooldown or weapon switch can delay it a little).
struct TriggerLatch: Equatable {
    private(set) var down = false
    /// A press that has not produced a shot yet.
    private(set) var pending = false
    /// Presses so far (used by tests / the FPS meter).
    private(set) var presses = 0

    /// Finger touched the button. Returns true when this is a new press (fire now).
    @discardableResult
    mutating func press() -> Bool {
        guard !down else { return false }
        down = true
        pending = true
        presses += 1
        return true
    }

    mutating func release() { down = false }

    /// A round left the gun for this press.
    mutating func consumed() { pending = false }

    /// Hard reset (pause, results, safety block).
    mutating func cancel() { down = false; pending = false }

    /// Should the game try to fire this tick?
    /// - auto weapons: while held, or a tap that has not fired yet
    /// - semi / burst: only the pending pull (one round, or one burst, per press)
    func wantsShot(isAuto: Bool) -> Bool { pending || (isAuto && down) }
}

/// Settings › Controls › Fire mode.
enum FireMode: String, Codable, CaseIterable, Identifiable {
    /// Fires by itself while the crosshair is on a drone (like COD Mobile "Simple mode").
    case simple
    /// Manual: you press FIRE (default).
    case advanced
    var id: String { rawValue }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .simple: return ar ? "بسيط (رمي تلقائي)" : L.tr("Simple (auto-fire)")
        case .advanced: return ar ? "متقدّم (يدوي)" : L.tr("Advanced (manual)")
        }
    }
}

enum SimpleFireRule {
    /// Simple mode fires only while fighting, on a target, not blocked by the people-safety check, and never in
    /// the online race or party (always manual there so it stays fair).
    static func shouldFire(mode: FireMode, onTarget: Bool, fighting: Bool, safetyBlocked: Bool, competitive: Bool) -> Bool {
        mode == .simple && onTarget && fighting && !safetyBlocked && !competitive
    }
}

/// Crosshair bloom: grows with every shot of sustained fire, shrinks back when you stop. ADS keeps it tight.
struct CrosshairBloom: Equatable {
    private(set) var value: Double = 0
    static let maxValue: Double = 4
    /// Recovery per second while the trigger is held / after release.
    static let recoverHeld: Double = 3
    static let recoverReleased: Double = 9

    mutating func fired(recoil: Double) { value = min(Self.maxValue, value + max(0, recoil)) }
    mutating func update(dt: Double, holding: Bool) {
        value = max(0, value - dt * (holding ? Self.recoverHeld : Self.recoverReleased))
    }
    /// Extra cone in radians for this bloom (ADS = 40 %).
    func cone(base: Double, aiming: Bool) -> Double {
        (aiming ? base * 0.4 : base) + value * (aiming ? 0.0015 : 0.004)
    }
    mutating func reset() { value = 0 }
}

// MARK: - Scopes / zoom

/// Scope zoom steps: red dot 1x, 2x, 4x, 8x (sniper).
enum ScopeZoom {
    static let steps: [Double] = [1, 2, 4, 8]
    /// Highest step a weapon allows: sniper 8x, a fitted 4x scope 4x, everything else 2x.
    static func maxStep(sniper: Bool, scope4x: Bool) -> Double { sniper ? 8 : (scope4x ? 4 : 2) }
    static func allowed(sniper: Bool, scope4x: Bool) -> [Double] { steps.filter { $0 <= maxStep(sniper: sniper, scope4x: scope4x) } }
    /// Next step when the zoom chip is tapped (wraps to 1x).
    static func next(after z: Double, sniper: Bool, scope4x: Bool) -> Double {
        let a = allowed(sniper: sniper, scope4x: scope4x)
        guard let i = a.firstIndex(where: { abs($0 - z) < 0.01 }) else { return a.first ?? 1 }
        return a[(i + 1) % a.count]
    }
    /// Clamp a pinch / slider value to the weapon's range (1...max).
    static func clamp(_ z: Double, sniper: Bool, scope4x: Bool) -> Double { min(maxStep(sniper: sniper, scope4x: scope4x), max(1, z)) }
    /// Default when you aim: sniper opens on 4x, a 4x scope on 4x, others red dot 1x.
    static func defaultStep(sniper: Bool, scope4x: Bool) -> Double { sniper || scope4x ? 4 : 1 }
    /// Field of view (degrees) for a magnification: narrower lens, tan(fov/2) / zoom.
    static func fov(base: Double, zoom: Double) -> Double {
        let z = max(1, zoom)
        let half = base * .pi / 360
        return atan(tan(half) / z) * 360 / .pi
    }
    /// Scope sway (metres-equivalent jitter scale): more at high zoom, steadier while holding still (ADS).
    static func sway(zoom: Double, ads: Bool) -> Double { (zoom <= 1 ? 0 : 0.0006 * zoom) * (ads ? 0.5 : 1) }
    /// Label like "4x".
    static func label(_ z: Double) -> String { z <= 1 ? "1x" : "\(Int(z.rounded()))x" }
}

// MARK: - Range finder / ballistics

enum RangeFinder {
    /// Straight-line distance in metres.
    static func distance(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { simd_length(b - a) }
    /// Readout under the crosshair: "12 m"; nil when there is nothing under it.
    static func readout(_ d: Float?) -> String? {
        guard let d, d.isFinite, d > 0 else { return nil }
        return d < 10 ? String(format: "%.1f m", d) : "\(Int(d.rounded())) m"
    }
}

enum Ballistics {
    static let gravity: Double = 9.81
    /// Muzzle speed (m/s) per class (game-feel values, not real guns). Party beams stay instant.
    static func speed(_ c: WeaponClass) -> Double {
        switch c {
        case .pistol: return 320
        case .smg: return 340
        case .rifle: return 620
        case .shotgun: return 260
        case .sniper: return 900
        case .launcher: return 80
        }
    }
    /// Flight time to a distance.
    static func flightTime(_ d: Double, _ c: WeaponClass) -> Double { max(0, d) / speed(c) }
    /// How far the round falls (metres) over a distance. Energy rounds are light: 35 % of real gravity.
    static func drop(_ d: Double, _ c: WeaponClass) -> Double {
        let t = flightTime(d, c)
        return 0.5 * gravity * 0.35 * t * t
    }
    /// Damage multiplier by distance: full up to the weapon's range, then falls to a floor.
    static func falloff(_ d: Double, _ c: WeaponClass) -> Double {
        let (full, zero, floor): (Double, Double, Double)
        switch c {
        case .pistol: (full, zero, floor) = (15, 45, 0.45)
        case .smg: (full, zero, floor) = (12, 40, 0.4)
        case .rifle: (full, zero, floor) = (35, 110, 0.6)
        case .shotgun: (full, zero, floor) = (6, 20, 0.15)
        case .sniper: (full, zero, floor) = (120, 200, 0.9)
        case .launcher: (full, zero, floor) = (60, 120, 0.7)
        }
        if d <= full { return 1 }
        if d >= zero { return floor }
        return 1 - (1 - floor) * (d - full) / (zero - full)
    }
    /// Weak-spot bonus grows past 25 m (long precise shots pay more).
    static func weakSpotBonus(_ d: Double) -> Double { d < 25 ? 1.5 : min(2.2, 1.5 + (d - 25) / 100) }
}

enum LongShotRule {
    static let minDistance: Float = 20
    /// Bonus score/XP for a long-shot kill (1 per metre, capped).
    static func bonus(_ d: Float) -> Int { d < minDistance ? 0 : min(150, Int(d.rounded())) }
    static func banner(_ d: Float) -> String? {
        guard d >= minDistance else { return nil }
        let m = Int(d.rounded())
        return L.lang == .ar ? "رمية بعيدة \(m) م" : L.trf("LONG SHOT {0} m", "\(m)")
    }
}

/// Long Range challenge: rift targets at 50 / 75 / 100 m, 60 s.
enum LongRangeRules {
    static let distances: [Float] = [50, 75, 100]
    static let seconds: Double = 60
    static func distance(forHit n: Int) -> Float { distances[((n % distances.count) + distances.count) % distances.count] }
    /// Target scale so a 100 m target is small at 1x and clear at 4x/8x.
    static func scale(_ d: Float) -> Float { max(1, d / 12) }
    static func points(_ d: Float) -> Int { Int(d) }
}

// MARK: - Thermal policy (pure mapping, tested)

enum ThermalLevel: Int, Comparable {
    case nominal, fair, serious, critical
    static func < (a: ThermalLevel, b: ThermalLevel) -> Bool { a.rawValue < b.rawValue }
    init(_ s: ProcessInfo.ThermalState) {
        switch s {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: self = .serious
        }
    }
}

struct ThermalPolicy: Equatable {
    var fpsCap: Int
    var particleScale: Double
    var heavyEffects: Bool
    var farTargetCap: Int
    /// What the match may use for this heat level and the player's frame-rate / battery choices.
    static func make(_ t: ThermalLevel, wantedFPS: Int, batterySaver: Bool) -> ThermalPolicy {
        let want = wantedFPS >= 60 ? 60 : 30
        switch t {
        case .nominal: return ThermalPolicy(fpsCap: batterySaver ? 30 : want, particleScale: batterySaver ? 0.5 : 1, heavyEffects: !batterySaver, farTargetCap: 6)
        case .fair: return ThermalPolicy(fpsCap: 30, particleScale: batterySaver ? 0.5 : 0.75, heavyEffects: false, farTargetCap: 4)
        case .serious: return ThermalPolicy(fpsCap: 30, particleScale: 0.4, heavyEffects: false, farTargetCap: 3)
        case .critical: return ThermalPolicy(fpsCap: 30, particleScale: 0.25, heavyEffects: false, farTargetCap: 2)
        }
    }
}

// MARK: - Fair play / abuse guards

/// Players you blocked on this phone (kept locally, nothing is sent anywhere).
enum BlockList {
    private static let key = "lumo.blocked.v23"
    static var all: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
        set { UserDefaults.standard.set(Array(newValue).sorted().prefix(500).map { $0 }, forKey: key) }
    }
    static func isBlocked(_ id: String) -> Bool { all.contains(id) }
    static func block(_ id: String) { var s = all; s.insert(id); all = s }
    static func unblock(_ id: String) { var s = all; s.remove(id); all = s }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}


/// Names of other players (Game Center aliases, lobby names) as shown on this phone: cleaned by NameFilter.
enum PlayerName {
    static var fallback: String { L.lang == .ar ? "لاعب" : L.tr("Player") }
    static func shown(_ s: String) -> String { NameFilter.sanitised(s) ?? fallback }
}

enum AppBuild {
    #if DEBUG
    static let isDebug = true
    #else
    static let isDebug = false
    #endif
}

// MARK: - Build 23: leaving the app and coming back (owner: "it restarts after 1-5 minutes")

/// A solo run saved every time the app goes to the background. iOS may end a backgrounded app to free memory;
/// if that happened, Home offers "Resume match" (Waves) instead of losing the run.
struct SoloSnapshot: Codable, Equatable {
    var kind: String          // SoloGame.Kind name
    var longRange: Bool
    var wave: Int
    var score: Int
    var shield: Int
    var elapsed: Double
    var rounds: Int
    var savedAt: Double       // seconds since 1970

    /// Only Waves can carry on mid-run (same wave, score and shield); other modes start fresh.
    var resumable: Bool { kind == "solo" && wave >= 1 }
}

enum MatchResume {
    static let key = "lumo.matchSnapshot.v23"
    /// Older than this, the run is not offered again.
    static let maxAge: Double = 30 * 60

    static func save(_ s: SoloSnapshot, defaults: UserDefaults = .standard) {
        if let d = try? JSONEncoder().encode(s) { defaults.set(d, forKey: key) }
    }
    static func clear(defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }

    /// A valid, recent snapshot (bad or tampered values are dropped, never trusted).
    static func load(now: Double = Date().timeIntervalSince1970, defaults: UserDefaults = .standard) -> SoloSnapshot? {
        guard let d = defaults.data(forKey: key), let s = try? JSONDecoder().decode(SoloSnapshot.self, from: d) else { return nil }
        guard s.savedAt <= now + 60, now - s.savedAt <= maxAge,
              (0...200).contains(s.wave), (0...5_000_000).contains(s.score), (1...1000).contains(s.shield),
              s.elapsed.isFinite, s.elapsed >= 0, (0...500).contains(s.rounds) else {
            clear(defaults: defaults); return nil
        }
        return s
    }
}

/// The opening film: long only the very first time, short once a day after that, otherwise straight to Home.
enum IntroRule {
    static func dayKey(_ d: Date = Date(), calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
    static func shouldShow(seenEver: Bool, introSetting: Bool, lastDay: String?, today: String) -> Bool {
        if !seenEver { return true }
        return introSetting && lastDay != today
    }
}
