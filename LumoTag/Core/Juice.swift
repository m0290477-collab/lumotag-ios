import Foundation

// Pure game-feel rules (unit-tested): combos, multi-tags and streaks, power-ups and run missions.

/// Hits in quick succession build a combo (score multiplier); tags close together make multi-tags
/// (double / triple ...); tags without getting hit make a streak.
struct ComboTracker: Equatable {
    static let comboWindow = 1.8
    static let multiWindow = 2.8
    private(set) var combo = 0
    private(set) var lastHit: Double = -100
    private(set) var multi = 0
    private(set) var lastTag: Double = -100
    private(set) var streak = 0
    private(set) var best = 0

    /// 1x ... 5x: +1 for every 5 hits in a row.
    var multiplier: Int { min(5, 1 + combo / 5) }

    /// 0...1 time left before the combo drops.
    func comboLeft(now: Double) -> Double { combo == 0 ? 0 : max(0, 1 - (now - lastHit) / Self.comboWindow) }

    mutating func update(now: Double) {
        if combo > 0 && now - lastHit > Self.comboWindow { combo = 0 }
        if multi > 0 && now - lastTag > Self.multiWindow { multi = 0 }
    }

    /// A landed hit. Returns the multiplier to apply.
    @discardableResult
    mutating func hit(now: Double) -> Int {
        update(now: now)
        combo += 1
        best = max(best, combo)
        lastHit = now
        return multiplier
    }

    /// A drone / rival tagged. Returns (multi-tag count, streak).
    @discardableResult
    mutating func tag(now: Double) -> (multi: Int, streak: Int) {
        update(now: now)
        multi += 1
        lastTag = now
        streak += 1
        return (multi, streak)
    }

    /// You got hit: combo and streak reset.
    mutating func hurt() {
        combo = 0
        streak = 0
    }

    static func multiName(_ n: Int) -> String? {
        let ar = L.lang == .ar
        switch n {
        case 2: return ar ? "دبل تاغ" : L.tr("DOUBLE TAG")
        case 3: return ar ? "تريبل تاغ" : L.tr("TRIPLE TAG")
        case 4: return ar ? "رباعية!" : L.tr("QUAD TAG")
        case 5...: return ar ? "ما ينوقف!" : L.tr("UNSTOPPABLE")
        default: return nil
        }
    }

    static func streakName(_ s: Int) -> String? {
        let ar = L.lang == .ar
        switch s {
        case 5: return ar ? "ولعت! 5 بدون إصابة" : L.tr("ON FIRE · 5 IN A ROW")
        case 10: return ar ? "أسطورة! 10 بدون إصابة" : L.tr("LEGENDARY · 10 IN A ROW")
        case 15: return ar ? "خارق! 15 بدون إصابة" : L.tr("GODLIKE · 15 IN A ROW")
        default: return s > 15 && s % 5 == 0 ? (ar ? "سلسلة \(s)" : L.trf("STREAK {0}", "\(s)")) : nil
        }
    }
}

/// Solo pickups that drop from destroyed drones. You shoot (or walk into) them to collect.
enum PowerUp: String, CaseIterable, Codable, Identifiable {
    case shield, rapid, double, slowmo
    var id: String { rawValue }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .shield: return ar ? "درع +30" : L.tr("SHIELD +30")
        case .rapid: return ar ? "رمي سريع" : L.tr("RAPID FIRE")
        case .double: return ar ? "ضرر مضاعف" : L.tr("DOUBLE DAMAGE")
        case .slowmo: return ar ? "تبطيء الزمن" : L.tr("SLOW TIME")
        }
    }
    var symbol: String {
        switch self {
        case .shield: return "shield.lefthalf.filled"
        case .rapid: return "hare.fill"
        case .double: return "bolt.fill"
        case .slowmo: return "hourglass"
        }
    }
    var hex: UInt32 {
        switch self {
        case .shield: return 0x3DA9FF
        case .rapid: return 0xFFB547
        case .double: return 0xFF4FD8
        case .slowmo: return 0x8A7CFF
        }
    }
    /// Seconds it lasts (0 = instant).
    var duration: Double {
        switch self {
        case .shield: return 0
        case .rapid: return 8
        case .double: return 8
        case .slowmo: return 6
        }
    }
    /// Deterministic drop table: roughly 1 in 5 drones drops something, bosses always drop.
    static func drop(roll: Double, boss: Bool, pick: Double) -> PowerUp? {
        guard boss || roll < 0.2 else { return nil }
        let i = min(allCases.count - 1, Int(pick * Double(allCases.count)))
        return allCases[i]
    }
}

/// Three small goals per Solo run; each one done gives bonus score.
struct SoloMission: Equatable, Identifiable {
    enum Kind: String, CaseIterable { case tags, cores, cleanWave, pickups, multi, boss, survive, coreSafe }
    /// The kinds a classic Waves run draws its three missions from.
    static let wavesPool: [Kind] = [.tags, .cores, .cleanWave, .pickups, .multi, .boss]
    let kind: Kind
    let target: Int
    var progress = 0
    var id: String { kind.rawValue }
    var done: Bool { progress >= target }
    var reward: Int {
        switch kind {
        case .tags: return 150
        case .cores: return 200
        case .cleanWave: return 250
        case .pickups: return 150
        case .multi: return 250
        case .boss: return target > 1 ? 150 * target : 400
        case .survive: return 500
        case .coreSafe: return 400
        }
    }
    var title: String {
        let ar = L.lang == .ar
        switch kind {
        case .tags: return ar ? "اطفي \(target) درونات" : L.trf("Tag {0} drones", "\(target)")
        case .cores: return ar ? "اضرب النواة \(target) مرات" : L.trf("Hit {0} cores", "\(target)")
        case .cleanWave: return ar ? "خلّص موجة بدون إصابة" : L.tr("Clear a wave untouched")
        case .pickups: return ar ? "اجمع \(target) طاقات" : L.trf("Collect {0} power-ups", "\(target)")
        case .multi: return ar ? "سوي دبل تاغ" : L.tr("Land a double tag")
        case .boss: return target > 1 ? (ar ? "اهزم \(target) زعماء" : L.trf("Defeat {0} bosses", "\(target)")) : (ar ? "اطفي زعيم" : L.tr("Defeat a boss"))
        case .survive: return ar ? "اصمد \(target) موجات" : L.trf("Hold {0} waves", "\(target)")
        case .coreSafe: return ar ? "خلّي النواة فوق 50٪" : L.tr("Keep the core above 50%")
        }
    }
}

struct SoloMissions: Equatable {
    private(set) var list: [SoloMission]

    /// Fixed objectives for the round-4 modes.
    init(mode: SoloModeKind, seed: UInt64) {
        switch mode {
        case .waves: self = SoloMissions(seed: seed)
        case .defend: list = [SoloMission(kind: .survive, target: DefendRules.waves), SoloMission(kind: .coreSafe, target: 1), SoloMission(kind: .cores, target: 8)]
        case .timeAttack: list = [SoloMission(kind: .tags, target: 25), SoloMission(kind: .multi, target: 1), SoloMission(kind: .cores, target: 8)]
        case .bossRush: list = [SoloMission(kind: .boss, target: BossRushRules.order.count), SoloMission(kind: .cores, target: 12), SoloMission(kind: .pickups, target: 2)]
        }
    }

    init(seed: UInt64) {
        var g = SeededRandom(seed: seed &+ 4242)
        let kinds = SoloMission.wavesPool.shuffled(using: &g).prefix(3)
        list = kinds.map { k in
            switch k {
            case .tags: return SoloMission(kind: k, target: 15)
            case .cores: return SoloMission(kind: k, target: 6)
            case .cleanWave: return SoloMission(kind: k, target: 1)
            case .pickups: return SoloMission(kind: k, target: 2)
            case .multi: return SoloMission(kind: k, target: 1)
            case .boss: return SoloMission(kind: k, target: 1)
            case .survive, .coreSafe: return SoloMission(kind: k, target: 1)
            }
        }
    }

    /// Records progress; returns the missions that just completed.
    mutating func record(_ kind: SoloMission.Kind, _ amount: Int = 1) -> [SoloMission] {
        var finished: [SoloMission] = []
        for i in list.indices where list[i].kind == kind && !list[i].done {
            list[i].progress = min(list[i].target, list[i].progress + amount)
            if list[i].done { finished.append(list[i]) }
        }
        return finished
    }

    var completed: Int { list.filter(\.done).count }
}
