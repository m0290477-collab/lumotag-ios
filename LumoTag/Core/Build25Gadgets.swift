import Foundation

// Build 25: six imaginative sci-fi gadgets (owner 2026-12-27, concept art gadgets_concept.png). Light effects only,
// no blood, own designs. One gadget is carried into a match with a few charges; it is used with the small gadget ring
// next to FIRE. Robot / drone modes only (the friends and online modes keep everyone on the same footing).
// Pure rules live here so the unit tests can check prices, charges, cool-downs and the balance numbers.

/// How shots look. Build 25: energy beams in every mode (the build-20 solo "ballistic" bullet look is gone).
enum ShotStyle25: Equatable {
    case energy, ballistic
    static let solo: ShotStyle25 = .energy
    static let party: ShotStyle25 = .energy
}

enum Gadget: String, CaseIterable, Codable, Identifiable {
    case pulse, shieldDisc, trap, radar, canister, sentry
    var id: String { rawValue }

    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .pulse: return ar ? "قنبلة النبض" : L.tr("Pulse Orb")
        case .shieldDisc: return ar ? "قرص الدرع" : L.tr("Shield Disc")
        case .trap: return ar ? "منارة الفخ" : L.tr("Trap Beacon")
        case .radar: return ar ? "رادار المعصم" : L.tr("Wrist Radar")
        case .canister: return ar ? "علبة الشحن" : L.tr("Recharge Canister")
        case .sentry: return ar ? "درون الحارس" : L.tr("Sentry Drone")
        }
    }

    var detail: String {
        let ar = L.lang == .ar
        switch self {
        case .pulse: return ar ? "ترميها قدّامك وتطلق حلقة ضوء تضرب الروبوتات القريبة منها" : L.tr("Thrown ahead, bursts into a light ring that hits robots near it")
        case .shieldDisc: return ar ? "حاجز ضوء قدّامك 5 ثواني يصد الطلقات" : L.tr("A light barrier in front of you that stops shots for 5 s")
        case .trap: return ar ? "تحطها عالأرض، تبطّئ وتضرب اللي يقرب منها 8 ثواني" : L.tr("Placed on the floor: slows and zaps anything close for 8 s")
        case .radar: return ar ? "يكشف كل الأعداء وأماكنهم 8 ثواني" : L.tr("Shows every enemy and where it is for 8 s")
        case .canister: return ar ? "يرجّع 40 صحة ويشحن العتاد كله" : L.tr("Restores 40 health and recharges your gear")
        case .sentry: return ar ? "درون صغير يدور حولك ويرمي على الأقرب 12 ثانية" : L.tr("A small drone that orbits you and zaps the nearest enemy for 12 s")
        }
    }

    /// SF Symbol for menus and the gadget ring.
    var symbol: String {
        switch self {
        case .pulse: return "circle.circle"
        case .shieldDisc: return "shield.lefthalf.filled"
        case .trap: return "dot.circle.and.hand.point.up.left.fill"
        case .radar: return "dot.radiowaves.left.and.right"
        case .canister: return "bolt.batteryblock.fill"
        case .sentry: return "circle.hexagongrid.circle"
        }
    }

    var hex: UInt32 {
        switch self {
        case .pulse: return 0x3DF5FF
        case .shieldDisc: return 0x3DA9FF
        case .trap: return 0xFF3B5C
        case .radar: return 0x2EE6C8
        case .canister: return 0x6BFF7A
        case .sentry: return 0xFFC13D
        }
    }
}

enum GadgetRules {
    /// The one gadget every player owns from the start.
    static let starter: Gadget = .pulse
    /// Charges carried into each match (the Recharge Canister has one fewer: it heals).
    static func charges(_ g: Gadget) -> Int { g == .canister ? 1 : 2 }
    /// Seconds between two uses in the same match.
    static func cooldown(_ g: Gadget) -> Double {
        switch g {
        case .pulse: return 8
        case .shieldDisc: return 14
        case .trap: return 12
        case .radar: return 10
        case .canister: return 0
        case .sentry: return 16
        }
    }
    /// How long its effect lasts (0 = instant).
    static func duration(_ g: Gadget) -> Double {
        switch g {
        case .pulse, .canister: return 0
        case .shieldDisc: return 5
        case .trap: return 8
        case .radar: return 8
        case .sentry: return 12
        }
    }
    /// Sparks price (earned by playing; never sold for money). The starter is free.
    static func price(_ g: Gadget) -> Int {
        switch g {
        case .pulse: return 0
        case .radar: return 900
        case .canister: return 1_100
        case .trap: return 1_300
        case .shieldDisc: return 1_500
        case .sentry: return 2_000
        }
    }
    /// Player level needed to buy it.
    static func unlockLevel(_ g: Gadget) -> Int {
        switch g {
        case .pulse: return 1
        case .radar: return 3
        case .canister: return 4
        case .trap: return 6
        case .shieldDisc: return 8
        case .sentry: return 10
        }
    }

    // Balance numbers (light damage on the 100-HP drone scale).
    static let throwDistance: Float = 4.0
    static let pulseRadius: Float = 2.5
    static let pulseMax = 80
    static let pulseMin = 30
    /// Pulse damage falls off from the centre to the ring edge; nothing past the edge.
    static func pulseDamage(distance d: Float) -> Int {
        guard d <= pulseRadius else { return 0 }
        let k = max(0, min(1, d / pulseRadius))
        return Int((Float(pulseMax) - Float(pulseMax - pulseMin) * k).rounded())
    }
    static let trapRadius: Float = 2.0
    static let trapDPS = 18
    static let trapSlow: Float = 0.35
    static let canisterHeal = 40
    static let sentryInterval: Double = 0.8
    static let sentryDamage = 14
    static let sentryRange: Float = 14
    static let sentryOrbit: Float = 0.9

    /// Modes that carry gadgets: the drone and robot modes. Not the practice, treasure, training or drill ranges,
    /// and never online (everyone plays with base gear there).
    static func allowed(kind: SoloGame.Kind, arena: ArenaMode?, online: Bool) -> Bool {
        if online { return false }
        if let a = arena { return ![.trainingRange, .aimDrills].contains(a) }
        return kind != .practice && kind != .treasure
    }

    static func ready(lastUsed: Double?, now: Double, gadget g: Gadget) -> Bool {
        guard let t = lastUsed else { return true }
        return now - t >= cooldown(g)
    }

    /// 0 = ready, else the share of the cool-down still left.
    static func wait(lastUsed: Double?, now: Double, gadget g: Gadget) -> Double {
        guard let t = lastUsed, cooldown(g) > 0 else { return 0 }
        return max(0, min(1, 1 - (now - t) / cooldown(g)))
    }
}

extension ProfileStore {
    func ownsGadget(_ g: Gadget) -> Bool { g == GadgetRules.starter || profile.ownedGadgets.contains(g.rawValue) }
    var gadget: Gadget? {
        guard let id = profile.gadgetID, let g = Gadget(rawValue: id), ownsGadget(g) else { return GadgetRules.starter }
        return g
    }
    func equipGadget(_ g: Gadget) {
        guard ownsGadget(g) else { return }
        profile.gadgetID = g.rawValue
    }
    /// Buys with Sparks (callers confirm first). False when locked, already owned or not enough Sparks.
    @discardableResult
    func buyGadget(_ g: Gadget) -> Bool {
        guard !ownsGadget(g), level >= GadgetRules.unlockLevel(g) else { return false }
        return spendSparks(GadgetRules.price(g)) { p in
            if !p.ownedGadgets.contains(g.rawValue) { p.ownedGadgets.append(g.rawValue) }
            p.gadgetID = g.rawValue
        }
    }
}

// MARK: - Prism caches: odds and contents shown before opening (terms promise this)

enum CacheOdds25 {
    struct Line: Identifiable, Equatable { let id: String; let en: String; let ar: String; let percent: Int }
    /// Same rolls as ProfileStore.openCache (0..<60 Sparks, 60..<85 a beam colour you don't own, 85..<100 XP).
    /// With every colour owned, the colour share goes to Sparks.
    static func lines(missingColors: Int) -> [Line] {
        if missingColors == 0 {
            return [Line(id: "sparks", en: "Sparks 60–180", ar: "شرارات 60–180", percent: 85),
                    Line(id: "xp", en: "XP boost +150", ar: "خبرة +150", percent: 15)]
        }
        return [Line(id: "sparks", en: "Sparks 60–180", ar: "شرارات 60–180", percent: 60),
                Line(id: "color", en: "A beam colour you don't have (\(missingColors) left)", ar: "لون شعاع ما عندك (باقي \(missingColors))", percent: 25),
                Line(id: "xp", en: "XP boost +150", ar: "خبرة +150", percent: 15)]
    }
    static func total(_ l: [Line]) -> Int { l.reduce(0) { $0 + $1.percent } }
}

// MARK: - Pre-match reminder

enum MatchReminder25 {
    static var title: String { L.lang == .ar ? "ابقى بمكانك" : L.tr("Stay in place") }
    static var detail: String { L.lang == .ar ? "خلي المكان حواليك فاضي" : L.tr("Keep the area around you clear") }
}
