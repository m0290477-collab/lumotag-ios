import Foundation
import SwiftUI

// Build 19: live settings for the HUD, one animated menu backdrop at a time, Spark-spend confirmation, harder daily +
// weekly challenges, a longer rank ladder, a weighted daily wheel with real gifts, and the Pro catalogue (paid looks
// only, never stats) wired to the com.irqus.ar.* products that already exist in App Store Connect.

// MARK: - Live settings (crosshair style / colour update the moment they are tapped)

final class LiveSettings: ObservableObject {
    static let shared = LiveSettings()
    @Published private(set) var value = Settings()
    func update(_ s: Settings) { if s != value { value = s } }
}

// MARK: - Only the top-most menu backdrop animates

/// Every `ArenaBackdrop` registers here. Only the newest one on screen animates, and none animate while an opaque
/// sheet (Settings, Challenges) covers the menu: the old menus kept 2-3 full-screen canvases redrawing at 20 fps behind
/// Settings, which is what made its scrolling stutter.
final class BackdropStack: ObservableObject {
    static let shared = BackdropStack()
    @Published private(set) var top = 0
    @Published private(set) var covers = 0
    private var ids: [Int] = []
    private var next = 0
    func push() -> Int { next += 1; ids.append(next); top = next; return next }
    func pop(_ id: Int) { ids.removeAll { $0 == id }; top = ids.last ?? 0 }
    func cover() { covers += 1 }
    func uncover() { covers = max(0, covers - 1) }
    func animates(_ id: Int) -> Bool { id != 0 && id == top && covers == 0 }
}

extension View {
    /// An opaque full-screen sheet: menu backdrops underneath stop animating while it is up.
    func coversBackdrop() -> some View {
        onAppear { BackdropStack.shared.cover() }.onDisappear { BackdropStack.shared.uncover() }
    }
}

// MARK: - Spending Sparks always asks first

struct SpendRequest: Identifiable {
    let id = UUID()
    let what: String
    let cost: Int
    let action: () -> Void
}

enum SpendRule {
    /// Balance after spending, or nil when there are not enough Sparks.
    static func after(balance: Int, cost: Int) -> Int? { cost <= balance ? balance - cost : nil }
}

private struct SpendConfirmModifier: ViewModifier {
    @Binding var request: SpendRequest?
    let balance: Int
    func body(content: Content) -> some View {
        let ar = L.lang == .ar
        content.alert(ar ? "تأكيد الصرف" : L.tr("Spend Sparks?"),
                      isPresented: Binding(get: { request != nil }, set: { if !$0 { request = nil } }),
                      presenting: request) { r in
            Button(ar ? "اصرف ✦\(r.cost)" : L.trf("Spend ✦{0}", "\(r.cost)")) { r.action(); request = nil }
            Button(ar ? "لا، رجوع" : L.tr("Cancel"), role: .cancel) { request = nil }
        } message: { r in
            let left = SpendRule.after(balance: balance, cost: r.cost) ?? 0
            Text(ar ? "\(r.what)\nعندك ✦\(balance) · يبقى ✦\(left)" : L.trf("{0}\nYou have ✦{1} · left after: ✦{2}", "\(r.what)", "\(balance)", "\(left)"))
        }
    }
}

extension View {
    func spendConfirm(_ request: Binding<SpendRequest?>, balance: Int) -> some View {
        modifier(SpendConfirmModifier(request: request, balance: balance))
    }
}

// MARK: - Reset clocks (local time)

enum ResetClock {
    static var iso: Calendar { var c = Calendar(identifier: .iso8601); c.timeZone = .current; return c }

    /// Next local midnight.
    static func nextDaily(after d: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: d)) ?? d.addingTimeInterval(86_400)
    }
    /// Next Monday 00:00 local.
    static func nextWeekly(after d: Date, calendar: Calendar = ResetClock.iso) -> Date {
        let start = calendar.dateInterval(of: .weekOfYear, for: d)?.start ?? calendar.startOfDay(for: d)
        return calendar.date(byAdding: .weekOfYear, value: 1, to: start) ?? d.addingTimeInterval(7 * 86_400)
    }
    static func weekKey(_ d: Date, calendar: Calendar = ResetClock.iso) -> String {
        let c = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: d)
        return String(format: "%04d-W%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
    }
    /// "05:12:09" under a day, "2d 05h" / "2 يوم 5 س" above.
    static func format(_ seconds: TimeInterval, ar: Bool) -> String {
        let s = max(0, Int(seconds))
        if s >= 86_400 {
            let d = s / 86_400, h = (s % 86_400) / 3600
            return ar ? "\(d) يوم \(h) س" : L.trf("{0}d {1}h", "\(d)", "\(String(format: "%02d", h))")
        }
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
}

// MARK: - Arabic text safety

enum ArabicText {
    /// Western digits everywhere (the app's numbers are drawn with Western digits, so labels match them).
    static func westernDigits(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        for ch in s {
            if let v = ch.unicodeScalars.first?.value, ch.unicodeScalars.count == 1, (0x0660...0x0669).contains(v) {
                out.append(Character(UnicodeScalar(v - 0x0660 + 0x30)!))
            } else { out.append(ch) }
        }
        return out
    }
    static func hasArabic(_ s: String) -> Bool { s.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) } }
    /// Letter spacing breaks Arabic joining: 0 for Arabic text, the wanted value otherwise.
    static func tracking(_ want: CGFloat, for s: String) -> CGFloat { hasArabic(s) ? 0 : want }
}

// MARK: - Challenges (5 daily, 3 weekly)

enum ChallengeTier: Int, Codable, CaseIterable {
    case easy, medium, hard, elite
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .easy: return ar ? "سهل" : L.tr("Easy")
        case .medium: return ar ? "متوسط" : L.tr("Medium")
        case .hard: return ar ? "صعب" : L.tr("Hard")
        case .elite: return ar ? "نخبة" : L.tr("Elite")
        }
    }
    var color: Color {
        switch self {
        case .easy: return Theme.lime
        case .medium: return Theme.cyan
        case .hard: return Theme.amber
        case .elite: return Theme.magenta
        }
    }
}

/// Minimum shots before an accuracy challenge counts.
enum ChallengeRules {
    static let dailyAccuracyShots = 120
    static let weeklyAccuracyShots = 600
    static let dailyTiers: [ChallengeTier] = [.easy, .easy, .medium, .medium, .hard]
    static let weeklyTiers: [ChallengeTier] = [.medium, .hard, .elite]
}

// MARK: - Daily wheel (weighted, one free spin a day, odds shown)

enum GiftKind: String, Codable { case tracer, look }

enum SpinReward: Equatable {
    case sparks(Int), xp(Int), cache, gift(GiftKind)

    /// Ten equal slices; the chance of each is its weight / 1000 and is shown on the wheel screen.
    static let wheel: [SpinReward] = [.sparks(25), .xp(60), .sparks(50), .xp(120), .sparks(100), .cache, .sparks(250), .gift(.tracer), .sparks(500), .gift(.look)]
    static let weights: [Int] = [220, 180, 170, 110, 100, 70, 50, 40, 20, 40]

    var label: String {
        switch self {
        case .sparks(let n): return "\(n)"
        case .xp(let n): return "\(n) XP"
        case .cache: return L.lang == .ar ? "صندوق" : L.tr("Box")
        case .gift: return L.lang == .ar ? "هدية" : L.tr("Gift")
        }
    }
    static func percent(_ i: Int) -> Double { Double(weights[i]) / Double(weights.reduce(0, +)) * 100 }
    /// Rare = 5% or less.
    static func rarity(_ i: Int) -> Rarity {
        let p = percent(i)
        return p <= 2.5 ? .legendary : (p <= 5 ? .epic : (p <= 10 ? .rare : .common))
    }
    static func pick<G: RandomNumberGenerator>(using g: inout G) -> Int {
        let total = weights.reduce(0, +)
        var r = Int.random(in: 0..<total, using: &g)
        for (i, w) in weights.enumerated() { if r < w { return i }; r -= w }
        return 0
    }
}

// MARK: - Charms (hang on the weapon card, shown on your profile)

struct Charm: Identifiable, Hashable {
    let id: String
    let en: String
    let ar: String
    let symbol: String
    let hex: UInt32
    /// Sparks price (free charms); 0 with a product = Pro.
    let price: Int
    let unlockLevel: Int
    var product: String? = nil
    var name: String { L.lang == .ar ? ar : L.tr(en) }
    var isPro: Bool { product != nil }

    static let free: [Charm] = [
        Charm(id: "ziggurat", en: "Ziggurat", ar: "زقورة", symbol: "triangle.fill", hex: 0xE2B04A, price: 300, unlockLevel: 3),
        Charm(id: "palm", en: "Date Palm", ar: "نخلة", symbol: "leaf.fill", hex: 0x6FCF6B, price: 400, unlockLevel: 5),
        Charm(id: "lion", en: "Lion of Babylon", ar: "أسد بابل", symbol: "pawprint.fill", hex: 0xFFB547, price: 600, unlockLevel: 8),
        Charm(id: "ishtarstar", en: "Star of Ishtar", ar: "نجمة عشتار", symbol: "star.fill", hex: 0xFFE066, price: 800, unlockLevel: 12),
        Charm(id: "wingedbull", en: "Winged Bull", ar: "الثور المجنح", symbol: "shield.fill", hex: 0x8A7CFF, price: 1100, unlockLevel: 16),
        Charm(id: "tablet", en: "Clay Tablet", ar: "رقيم طيني", symbol: "rectangle.portrait.fill", hex: 0xC98B3C, price: 1500, unlockLevel: 20),
    ]
}

// MARK: - Pro catalogue (paid, cosmetic only)

enum ProKind: String { case set, fx, charm }

/// One App Store product. Names match the product names already in App Store Connect so Apple's purchase sheet says
/// the same thing as the shop.
struct ProPack: Identifiable, Hashable {
    let key: String
    let kind: ProKind
    let en: String
    let ar: String
    /// Main, second and third colours.
    let a: UInt32
    let b: UInt32
    let c: UInt32
    let symbol: String
    var id: String { product }
    var product: String {
        switch kind {
        case .set: return "com.irqus.ar.weapon.\(key)"
        case .fx: return "com.irqus.ar.fx.\(key)"
        case .charm: return "com.irqus.ar.charm.\(key)"
        }
    }
    var name: String { L.lang == .ar ? ar : L.tr(en) }
    var fallbackPrice: String { kind == .set ? "$5.99" : (kind == .fx ? "$2.99" : "$1.99") }
    /// Content ids this product unlocks.
    var finishID: String? { kind == .set ? "pro_\(key)" : nil }
    var tracerID: String? { kind == .charm ? nil : "pro_\(key)" }
    var effectID: String? { kind == .charm ? nil : "pro_\(key)" }
    var charmID: String { "pro_\(key)" }
    var pattern: SkinPattern? { kind == .set ? ProCatalog.patterns[key] : nil }

    /// What the buyer gets, line by line (shown in the detail panel so the value is obvious).
    var contents: [String] {
        let ar = L.lang == .ar
        switch kind {
        case .set:
            return ar ? ["شكل متحرك يضوي على كل العتاد", "لون شعاع خاص", "تأثير إصابة خاص", "ضوء الباعث بلون الطقم", "حركة تفحّص بريميوم وإضاءة خاصة", "ميدالية الطقم", "إطار PRO"]
                      : ["Animated glowing finish for all gear", "Exclusive beam colour", "Exclusive hit effect", "Emitter light in the set colour", "Premium inspect motion + studio light", "Set charm", "PRO frame"].map(L.tr)
        case .fx:
            return ar ? ["لون شعاع متوهج", "تأثير إصابة متحرك", "يشتغل ويه كل العتاد"] : ["Glowing beam colour", "Animated hit effect", "Works with every weapon"].map(L.tr)
        case .charm:
            return ar ? ["ميدالية تتعلق على سلاحك", "تبين على بطاقتك وبالترتيب"] : ["A charm that hangs on your weapon", "Shown on your card and in standings"].map(L.tr)
        }
    }
    static func == (l: ProPack, r: ProPack) -> Bool { l.product == r.product }
    func hash(into h: inout Hasher) { h.combine(product) }
}

enum ProCatalog {
    static let sets: [ProPack] = [
        ProPack(key: "comet", kind: .set, en: "Comet Bounce", ar: "المذنّب المرتد", a: 0x0B1440, b: 0x5BC8FF, c: 0xFFFFFF, symbol: "sparkle"),
        ProPack(key: "cryo", kind: .set, en: "Cryo Halo", ar: "هالة التجميد", a: 0x0E2A44, b: 0x9FF3FF, c: 0x3D7BFF, symbol: "snowflake"),
        ProPack(key: "hive", kind: .set, en: "Hive Swarm", ar: "سرب الخلية", a: 0x1A1306, b: 0xFFC13D, c: 0xFF7A1A, symbol: "hexagon.fill"),
        ProPack(key: "lance", kind: .set, en: "Lumen Lance", ar: "رمح النور", a: 0x101018, b: 0xFFF1B0, c: 0x2EE6C8, symbol: "bolt.fill"),
        ProPack(key: "nova", kind: .set, en: "Nova Core", ar: "قلب النوفا", a: 0x1B0830, b: 0xFF4FD8, c: 0xFFE066, symbol: "sun.max.fill"),
        ProPack(key: "prism", kind: .set, en: "Prism Fan", ar: "مروحة المنشور", a: 0x161A2A, b: 0x7CF5FF, c: 0xFF7AE0, symbol: "rays"),
        ProPack(key: "breaker", kind: .set, en: "Riftbreaker", ar: "كاسر الشق", a: 0x140806, b: 0xFF5A1F, c: 0xFFD04A, symbol: "flame.fill"),
        ProPack(key: "singularity", kind: .set, en: "Singularity", ar: "التفرّد", a: 0x05040C, b: 0x8A5CFF, c: 0x2E1A66, symbol: "circle.circle.fill"),
        ProPack(key: "weaver", kind: .set, en: "Storm Weaver", ar: "حائك العاصفة", a: 0x0A1630, b: 0x6FA8FF, c: 0xB6FF3B, symbol: "wind"),
        ProPack(key: "needle", kind: .set, en: "Void Needle", ar: "إبرة الفراغ", a: 0x07080B, b: 0xFF2E6A, c: 0xE8E8F0, symbol: "scope"),
    ]
    static let fx: [ProPack] = [
        ProPack(key: "auroraseam", kind: .fx, en: "Aurora Seam", ar: "خيط الشفق", a: 0x10203A, b: 0x5CFFB0, c: 0xB07CFF, symbol: "sparkles"),
        ProPack(key: "emberfault", kind: .fx, en: "Ember Fault", ar: "صدع الجمر", a: 0x200A05, b: 0xFF6A2B, c: 0xFFC13D, symbol: "flame"),
        ProPack(key: "glacier", kind: .fx, en: "Glacier", ar: "الجليد", a: 0x0C2030, b: 0xC9F1FF, c: 0x5BC8FF, symbol: "snowflake"),
        ProPack(key: "ionbloom", kind: .fx, en: "Ion Bloom", ar: "زهرة الأيون", a: 0x0A1430, b: 0x3DF5FF, c: 0xFF4FD8, symbol: "atom"),
        ProPack(key: "magmavein", kind: .fx, en: "Magma Vein", ar: "عرق الحمم", a: 0x1A0604, b: 0xFF3D1F, c: 0xFFB547, symbol: "drop.fill"),
        ProPack(key: "neontide", kind: .fx, en: "Neon Tide", ar: "مد النيون", a: 0x06142A, b: 0x2EE6C8, c: 0x3D6BFF, symbol: "water.waves"),
        ProPack(key: "quantum", kind: .fx, en: "Quantum Echo", ar: "صدى الكم", a: 0x100A24, b: 0xB6FF3B, c: 0x8A7CFF, symbol: "circle.hexagongrid.fill"),
        ProPack(key: "solarflare", kind: .fx, en: "Solar Flare", ar: "توهج شمسي", a: 0x2A1404, b: 0xFFE066, c: 0xFF7A1A, symbol: "sun.max"),
        ProPack(key: "starfall", kind: .fx, en: "Starfall", ar: "مطر النجوم", a: 0x0A0A20, b: 0xFFFFFF, c: 0xFFD04A, symbol: "star.fill"),
        ProPack(key: "voidstatic", kind: .fx, en: "Void Static", ar: "سكون الفراغ", a: 0x050508, b: 0xA070FF, c: 0x40E0FF, symbol: "waveform"),
    ]
    static let charms: [ProPack] = [
        ProPack(key: "sigil", kind: .charm, en: "Rift Sigil", ar: "ختم الشق", a: 0, b: 0x8A7CFF, c: 0, symbol: "seal.fill"),
        ProPack(key: "firstseal", kind: .charm, en: "First Seal", ar: "الختم الأول", a: 0, b: 0xE2B04A, c: 0, symbol: "rosette"),
        ProPack(key: "crown", kind: .charm, en: "Shard Crown", ar: "تاج الشظية", a: 0, b: 0xFFE066, c: 0, symbol: "crown.fill"),
        ProPack(key: "orbit", kind: .charm, en: "Orbit Medal", ar: "ميدالية المدار", a: 0, b: 0x3DF5FF, c: 0, symbol: "circle.dashed"),
        ProPack(key: "crescent", kind: .charm, en: "Crescent Ward", ar: "هلال الحماية", a: 0, b: 0xC9F1FF, c: 0, symbol: "moon.fill"),
        ProPack(key: "prismeye", kind: .charm, en: "Prism Eye", ar: "عين المنشور", a: 0, b: 0xFF7AE0, c: 0, symbol: "eye.fill"),
        ProPack(key: "warden", kind: .charm, en: "Warden Star", ar: "نجمة الحارس", a: 0, b: 0xFFB547, c: 0, symbol: "star.circle.fill"),
        ProPack(key: "emberring", kind: .charm, en: "Ember Ring", ar: "حلقة الجمر", a: 0, b: 0xFF6A2B, c: 0, symbol: "circle.circle"),
        ProPack(key: "voidkey", kind: .charm, en: "Void Key", ar: "مفتاح الفراغ", a: 0, b: 0xA070FF, c: 0, symbol: "key.fill"),
        ProPack(key: "zenith", kind: .charm, en: "Zenith Badge", ar: "شارة الذروة", a: 0, b: 0x2EE6C8, c: 0, symbol: "chevron.up.circle.fill"),
    ]
    static let all: [ProPack] = sets + fx + charms
    static let products: [String] = all.map(\.product)

    static let patterns: [String: SkinPattern] = [
        "comet": .proComet, "cryo": .proCryo, "hive": .proHive, "lance": .proLance, "nova": .proNova,
        "prism": .proPrism, "breaker": .proBreaker, "singularity": .proSingularity, "weaver": .proWeaver, "needle": .proNeedle,
    ]

    static func pack(product: String) -> ProPack? { all.first { $0.product == product } }
    static func pack(content id: String) -> ProPack? {
        guard id.hasPrefix("pro_") else { return nil }
        let key = String(id.dropFirst(4))
        return all.first { $0.key == key }
    }

    /// Owned = bought (StoreKit ledger on this iPhone). `owns` is injectable for tests.
    /// Build 25: Pro items bought with Sparks (synced from the device profile).
    static var sparkOwned: Set<String> = []
    /// Owned = bought with money before build 25 (StoreKit ledger, restorable), bought with Sparks, or tester mode.
    static var owns: (String) -> Bool = { Entitlements.shared.owns($0) || sparkOwned.contains($0) || TesterMode.active }
    static func ownsContent(_ id: String) -> Bool { pack(content: id).map { owns($0.product) } ?? false }

    /// Finishes made from the sets (one animated finish each; works on every weapon).
    static var finishes: [WeaponSkin] {
        sets.map { s in
            WeaponSkin(id: s.finishID!, en: s.en, ar: s.ar, tint: s.a, metallic: 0.75, roughness: 0.22, glow: s.b, price: 0, unlockLevel: 1,
                       product: s.product, pattern: s.pattern ?? .neonFlow, colorB: s.b, colorC: s.c)
        }
    }
    static var tracers: [BeamColor] {
        (sets + fx).map { p in BeamColor(id: p.tracerID!, en: p.en, ar: p.ar, hex: p.b, product: p.product) }
    }
    static func charm(_ p: ProPack) -> Charm {
        Charm(id: p.charmID, en: p.en, ar: p.ar, symbol: p.symbol, hex: p.b, price: 0, unlockLevel: 1, product: p.product)
    }
    /// Every Pro product grants a charm: charm packs their own, sets their emblem.
    static var proCharms: [Charm] { (charms + sets).map(charm) }
    static var allCharms: [Charm] { Charm.free + proCharms }
    static func charm(id: String?) -> Charm? { guard let id else { return nil }; return allCharms.first { $0.id == id } }

    /// Hit / tag effect for a Pro effect id ("pro_<key>").
    static func effect(_ id: String) -> ProPack? {
        guard let p = pack(content: id), p.kind != .charm else { return nil }
        return p
    }
    /// Muzzle light colour when a Pro set finish is on the weapon.
    static func muzzle(forFinish id: String) -> UInt32? { pack(content: id).flatMap { $0.kind == .set ? $0.b : nil } }
}

// MARK: - Harder progression

enum Economy {
    /// Sparks for a non-starter tracer colour.
    static let tracerPrice = 350
}

enum CrosshairColors {
    /// White, cyan, lime, yellow, pink, coral.
    static let all: [UInt32] = [0xFFFFFF, 0x3DF5FF, 0xB6FF3B, 0xFFE066, 0xFF4FD8, 0xFF7A6B]
}
