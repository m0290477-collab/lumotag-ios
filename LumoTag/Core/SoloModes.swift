import Foundation

/// The solo modes: classic Waves plus the round-4 modes. Pure rules (unit-tested); SoloGame plays them in AR.
enum SoloModeKind: String, Codable, CaseIterable, Identifiable {
    case waves, defend, timeAttack, bossRush
    var id: String { rawValue }

    var title: String {
        let ar = L.lang == .ar
        switch self {
        case .waves: return ar ? "أمواج بابل" : L.tr("Waves of Babylon")
        case .defend: return ar ? "احمِ الزقورة" : L.tr("Defend the Ziggurat")
        case .timeAttack: return ar ? "سباق الوقت" : L.tr("Time Attack")
        case .bossRush: return ar ? "حراس البوابة" : L.tr("Gate Guardians")
        }
    }

    var subtitle: String {
        let ar = L.lang == .ar
        switch self {
        case .waves: return ar ? "موجات بلا نهاية وزعيم كل 5 موجات" : L.tr("Endless waves, a boss every 5")
        case .defend: return ar ? "الدرونات تهجم على نواة بالأرض. احميها 6 موجات" : L.tr("Drones dive at a core on your floor. Hold 6 waves")
        case .timeAttack: return ar ? "اطفي أكثر عدد بـ 90 ثانية" : L.tr("Tag as many as you can in 90 s")
        case .bossRush: return ar ? "5 زعماء ورا بعض، أسرع وقت" : L.tr("5 bosses back to back, best time wins")
        }
    }

    var symbol: String {
        switch self {
        case .waves: return "water.waves"
        case .defend: return "shield.lefthalf.filled"
        case .timeAttack: return "timer"
        case .bossRush: return "flame.fill"
        }
    }

    var hex: UInt32 {
        switch self {
        case .waves: return 0xFF8A3D
        case .defend: return 0x3DF5FF
        case .timeAttack: return 0xB6FF3B
        case .bossRush: return 0xFF4FD8
        }
    }

    /// What the reward card on the mode menu says (everything is earned in play).
    var rewardLine: String {
        let ar = L.lang == .ar
        switch self {
        case .waves: return ar ? "خبرة + شرارات + صندوق لكل زعيم" : L.tr("XP + Sparks + a cache per boss")
        case .defend: return ar ? "فوز = 150 خبرة + 60 شرارة + صندوق" : L.tr("Win: +150 XP, +60 Sparks, a cache")
        case .timeAttack: return ar ? "ميدالية ذهبية = 100 شرارة + صندوق" : L.tr("Gold medal: +100 Sparks, a cache")
        case .bossRush: return ar ? "كل زعيم 70 خبرة، الفوز صندوقين" : L.tr("70 XP per boss, 2 caches for a clear")
        }
    }
}

/// Time Attack: 90 seconds, a steady stream of drones, score and medals by tags.
enum TimeAttackRules {
    static let duration: Double = 90
    static let maxAlive = 6
    /// A hit you take costs this many seconds (there's no shield to lose in this mode).
    static let hitPenalty: Double = 2
    static let medalTags = [12, 22, 34]          // bronze, silver, gold

    static func medal(tags: Int) -> Int { medalTags.filter { tags >= $0 }.count }

    /// Which drone to send next (the mix gets faster as the clock runs down).
    static func nextKind(elapsed: Double, roll: Double) -> DroneKind {
        let late = elapsed > 45
        switch roll {
        case ..<0.35: return .mote
        case ..<0.6: return .dart
        case ..<0.8: return late ? .seeker : .mote
        case ..<0.93: return .stinger
        default: return late ? .bastion : .dart
        }
    }

    static func hp(_ k: DroneKind, elapsed: Double) -> Int { Int(Double(k.baseHP) * (1 + elapsed / 90 * 0.6)) }
}

/// Defend the Core: a light core sits on the floor; drones dive at it. Survive 6 waves.
enum DefendRules {
    static let waves = 6
    static let coreHP = 100

    static func plan(wave n: Int) -> [DroneSpec] {
        let count = min(4 + n * 2, 16)
        let scale = 1 + 0.15 * Double(max(0, n - 1))
        return (0..<count).map { i in
            let k: DroneKind
            switch (n, i % 4) {
            case (1, _): k = .mote
            case (2, 0): k = .dart
            case (_, 0): k = .dart
            case (_, 1): k = n >= 3 ? .seeker : .mote
            case (_, 2): k = n >= 4 ? .bastion : .mote
            default: k = n >= 5 ? .stinger : .mote
            }
            return DroneSpec(kind: k, hp: Int(Double(k.baseHP) * scale))
        }
    }

    /// Core damage when a drone reaches it.
    static func coreDamage(_ k: DroneKind) -> Int {
        switch k {
        case .mote: return 8
        case .dart: return 6
        case .bastion: return 18
        case .stinger: return 10
        case .seeker: return 14
        }
    }

    /// How fast each kind closes on the core (m/s).
    static func approachSpeed(_ k: DroneKind, wave: Int) -> Float {
        let base: Float
        switch k {
        case .mote: base = 0.22
        case .dart: base = 0.4
        case .bastion: base = 0.14
        case .stinger: base = 0.2
        case .seeker: base = 0.32
        }
        return base * (1 + 0.06 * Float(max(0, wave - 1)))
    }
}

/// Boss Rush: every boss once, escorts with each, a shield top-up between fights, timed.
enum BossRushRules {
    static let order: [BossKind] = [.prismCore, .twinComets, .orbitMother, .eclipse, .glacierEye]
    static let mendBetween = 25
    static func hp(index i: Int) -> Int { Int(Double(order[i].baseHP) * (1 + 0.18 * Double(i))) }
    static func escorts(index i: Int) -> [DroneSpec] {
        let k: DroneKind = i < 2 ? .mote : (i < 4 ? .stinger : .seeker)
        return (0..<(2 + i / 2)).map { _ in DroneSpec(kind: k, hp: k.baseHP + 6 * i) }
    }
}

/// The end of a mode run, for rewards and standings.
struct ModeOutcome: Equatable {
    var mode: SoloModeKind
    var score: Int
    var won: Bool
    var waves = 0          // defend: waves held
    var tags = 0
    var bosses = 0
    var seconds: Double = 0   // boss rush: clear time
    var coreLeft = 0          // defend: core integrity left

    var medal: Int { mode == .timeAttack ? TimeAttackRules.medal(tags: tags) : 0 }

    /// Rewards (all earned; nothing to buy).
    var award: ProfileStore.Award {
        switch mode {
        case .waves:
            return ProfileStore.Award(xp: 20 + waves * 18 + bosses * 60, sparks: 10 + score / 40, caches: bosses)
        case .defend:
            return ProfileStore.Award(xp: 40 + waves * 25 + (won ? 150 : 0), sparks: 20 + score / 40 + (won ? 60 : 0), caches: won ? 1 : 0)
        case .timeAttack:
            return ProfileStore.Award(xp: 30 + tags * 6, sparks: 10 + tags * 3 + [0, 20, 50, 100][medal], caches: medal >= 3 ? 1 : 0)
        case .bossRush:
            return ProfileStore.Award(xp: 60 + bosses * 70 + (won ? 200 : 0), sparks: 30 + bosses * 25, caches: (bosses >= 3 ? 1 : 0) + (won ? 1 : 0))
        }
    }

    /// The number the standings sort by (higher is better): boss rush clears rank by speed.
    var rankValue: Int {
        switch mode {
        case .bossRush: return won ? 100_000 - Int(seconds.rounded()) : bosses * 1000 + score / 100
        default: return score
        }
    }
}
