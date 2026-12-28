import Foundation

enum DroneKind: String, Codable, CaseIterable {
    case mote, dart, bastion, stinger, seeker
    var baseHP: Int { switch self { case .mote: return 20; case .dart: return 16; case .bastion: return 70; case .stinger: return 32; case .seeker: return 26 } }
    var speed: Float { switch self { case .mote: return 0.35; case .dart: return 1.25; case .bastion: return 0.22; case .stinger: return 0.45; case .seeker: return 0.55 } }
    /// seconds between energy orbs (0 = never fires)
    var fireEvery: Double { switch self { case .mote: return 4.5; case .dart: return 0; case .bastion: return 3.2; case .stinger: return 1.8; case .seeker: return 0 } }
    var radius: Float { switch self { case .mote: return 0.13; case .dart: return 0.10; case .bastion: return 0.2; case .stinger: return 0.13; case .seeker: return 0.12 } }
    var points: Int { switch self { case .mote: return 10; case .dart: return 15; case .bastion: return 35; case .stinger: return 20; case .seeker: return 18 } }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .mote: return ar ? "كشّاف" : L.tr("Scout")
        case .dart: return ar ? "سهم" : L.tr("Dart")
        case .bastion: return ar ? "حصن" : L.tr("Bastion")
        case .stinger: return ar ? "لسّاع" : L.tr("Stinger")
        case .seeker: return ar ? "مطارد" : L.tr("Seeker")
        }
    }
    var hex: UInt32 { switch self { case .mote: return 0x3DF5FF; case .dart: return 0xB6FF3B; case .bastion: return 0x8A7CFF; case .stinger: return 0xFF4FD8; case .seeker: return 0xFFB547 } }
}

enum BossKind: String, Codable, CaseIterable {
    case prismCore, twinComets, orbitMother, eclipse, glacierEye
    var en: String { switch self { case .prismCore: return "Lamassu Guardian"; case .twinComets: return "Twin Stars"; case .orbitMother: return "Moon of Ur"; case .eclipse: return "Winged Bull"; case .glacierEye: return "Eye of the Marshes" } }
    var ar: String { switch self { case .prismCore: return "حارس اللاماسو"; case .twinComets: return "النجمتان"; case .orbitMother: return "قمر أور"; case .eclipse: return "الثور المجنح"; case .glacierEye: return "عين الأهوار" } }
    var name: String { L.lang == .ar ? ar : L.tr(en) }
    var hex: UInt32 { switch self { case .prismCore: return 0xFF4FD8; case .twinComets: return 0xFFB547; case .orbitMother: return 0x8A7CFF; case .eclipse: return 0xFF7A6B; case .glacierEye: return 0x3DF5FF } }
    var baseHP: Int { switch self { case .prismCore: return 420; case .twinComets: return 360; case .orbitMother: return 520; case .eclipse: return 600; case .glacierEye: return 680 } }
    var fireEvery: Double { switch self { case .prismCore: return 1.4; case .twinComets: return 1.0; case .orbitMother: return 1.6; case .eclipse: return 1.2; case .glacierEye: return 0.9 } }
}

/// Run-long upgrades picked after each boss.
enum SoloPerk: String, Codable, CaseIterable, Identifiable {
    case mend, rapid, pierce, burst, buddy, stun, focus
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .mend: return "cross.circle.fill"; case .rapid: return "hare.fill"; case .pierce: return "arrow.right.to.line"
        case .burst: return "burst.fill"; case .buddy: return "circle.hexagongrid.fill"; case .stun: return "bolt.badge.clock.fill"; case .focus: return "scope"
        }
    }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .mend: return ar ? "ترميم" : L.tr("Mend")
        case .rapid: return ar ? "سرعة" : L.tr("Rapid")
        case .pierce: return ar ? "اختراق" : L.tr("Pierce")
        case .burst: return ar ? "انفجار ضوئي" : L.tr("Light Burst")
        case .buddy: return ar ? "رفيق درون" : L.tr("Buddy Drone")
        case .stun: return ar ? "صعقة" : L.tr("Static")
        case .focus: return ar ? "تركيز النواة" : L.tr("Core Focus")
        }
    }
    var detail: String {
        let ar = L.lang == .ar
        switch self {
        case .mend: return ar ? "+40 درع الآن و+10 أقصى" : L.tr("+40 shield now, +10 max")
        case .rapid: return ar ? "الإطلاق أسرع 15٪" : L.tr("Beams 15% faster")
        case .pierce: return ar ? "الشعاع يعبر للدرون اللي وراه" : L.tr("Beams pass to the next drone")
        case .burst: return ar ? "الدرون المطفي يضرب اللي جنبه" : L.tr("Cleared drones splash nearby")
        case .buddy: return ar ? "درون صديق يساعدك" : L.tr("A friendly drone helps out")
        case .stun: return ar ? "كل 5 إصابات توقف الدرون" : L.tr("Every 5th hit freezes a drone")
        case .focus: return ar ? "إصابة النواة ×2" : L.tr("Core hits deal ×2")
        }
    }
}

struct DroneSpec: Equatable {
    var kind: DroneKind
    var hp: Int
}

struct WavePlan: Equatable {
    var number: Int
    var drones: [DroneSpec]
    var boss: BossKind?
    var bossHP: Int
    var isSurge: Bool
}

/// Pure rules for Solo: wave makeup, scaling, perks, scoring.
struct SoloEngine {
    private(set) var wave = 0
    private(set) var score = 0
    private(set) var shield = 100
    private(set) var maxShield = 100
    private(set) var perks: [SoloPerk: Int] = [:]
    private(set) var dronesCleared = 0
    private(set) var bossesBeaten = 0
    private(set) var hitsLanded = 0
    private(set) var beamsFired = 0
    private(set) var isOver = false
    private var bossOrder: [BossKind]

    init(seed: UInt64 = 7) {
        var g = SeededRandom(seed: seed)
        bossOrder = BossKind.allCases.shuffled(using: &g)
    }

    /// Build 23: carry on a run iOS ended in the background: the next wave is the saved one, with its score and shield.
    mutating func restore(wave w: Int, score sc: Int, shield sh: Int) {
        wave = max(0, w - 1)
        score = max(0, sc)
        shield = min(maxShield, max(1, sh))
    }

    static func isBossWave(_ n: Int) -> Bool { n > 0 && n % 5 == 0 }

    func plan(for n: Int) -> WavePlan {
        let scale = 1.0 + 0.12 * Double(max(0, n - 1))
        let isSurge = n > 25
        var drones: [DroneSpec] = []
        let count = min(3 + n, 14)
        for i in 0..<count {
            let kind: DroneKind
            switch (n, i % 5) {
            case (1...2, _): kind = .mote
            case (3...4, let r): kind = r == 0 ? .dart : .mote
            case (_, 0): kind = .dart
            case (_, 1): kind = n >= 6 ? .stinger : .mote
            case (_, 2): kind = n >= 7 ? .bastion : .dart
            case (_, 3): kind = n >= 8 ? .seeker : .mote
            default: kind = .mote
            }
            drones.append(DroneSpec(kind: kind, hp: Int(Double(kind.baseHP) * scale * (isSurge ? 1.4 : 1))))
        }
        if Self.isBossWave(n) {
            let boss = bossOrder[((n / 5) - 1) % bossOrder.count]
            let bossHP = Int(Double(boss.baseHP) * (1 + 0.25 * Double(n / 5 - 1)))
            return WavePlan(number: n, drones: Array(drones.prefix(3)), boss: boss, bossHP: bossHP, isSurge: isSurge)
        }
        return WavePlan(number: n, drones: drones, boss: nil, bossHP: 0, isSurge: isSurge)
    }

    mutating func nextWave() -> WavePlan {
        wave += 1
        return plan(for: wave)
    }

    func level(_ p: SoloPerk) -> Int { perks[p, default: 0] }

    var fireRateMultiplier: Double { pow(0.85, Double(level(.rapid))) }
    var damageMultiplier: Double { 1.0 }
    var coreMultiplier: Double { level(.focus) > 0 ? 2.0 + 0.5 * Double(level(.focus) - 1) : 1.5 }
    var stunEvery: Int { level(.stun) == 0 ? 0 : max(3, 6 - level(.stun)) }

    /// Three distinct perks to offer, deterministic for a given wave.
    func offer(seed: UInt64) -> [SoloPerk] {
        var g = SeededRandom(seed: seed &+ UInt64(wave) &* 7919)
        return Array(SoloPerk.allCases.shuffled(using: &g).prefix(3))
    }

    mutating func pick(_ perk: SoloPerk) {
        perks[perk, default: 0] += 1
        if perk == .mend {
            maxShield += 10
            shield = min(maxShield, shield + 40)
        }
    }

    mutating func fired() { beamsFired += 1 }

    mutating func droneHit() { hitsLanded += 1 }

    mutating func droneCleared(_ kind: DroneKind) {
        dronesCleared += 1
        score += kind.points * max(1, wave)
    }

    mutating func bossCleared() {
        bossesBeaten += 1
        score += 250 * max(1, wave / 5)
    }

    mutating func orbPopped() { score += 2 }

    /// Combo multipliers and mission rewards.
    mutating func bonus(_ points: Int) { score += max(0, points) }

    /// Shield power-up.
    mutating func heal(_ amount: Int) { shield = min(maxShield, shield + max(0, amount)) }

    /// Player takes an energy orb. Returns true when the run ends.
    @discardableResult
    mutating func takeHit(_ amount: Int) -> Bool {
        guard !isOver else { return true }
        shield = max(0, shield - amount)
        if shield == 0 { isOver = true }
        return isOver
    }

    mutating func waveClearedBonus() { shield = min(maxShield, shield + 8) }

    /// Build 24 (robot modes with respawn): full shield and back in the match.
    mutating func respawn() { shield = maxShield; isOver = false }
    /// Build 24 (one-shot rounds): the shield is a single hit.
    mutating func setShield(_ v: Int) { shield = max(0, min(maxShield, v)); isOver = shield == 0 }

    var accuracy: Double { beamsFired == 0 ? 0 : Double(hitsLanded) / Double(beamsFired) }
}

/// Small deterministic RNG (SplitMix64) so waves/perks are testable.
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
