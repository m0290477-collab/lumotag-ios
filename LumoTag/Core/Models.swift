import Foundation
import SwiftUI

// MARK: - Colors

struct BeamColor: Identifiable, Codable, Hashable {
    let id: String
    let en: String
    let ar: String
    let hex: UInt32
    var name: String { L.lang == .ar ? ar : en }
    var color: Color { Color(hex: hex) }
    var ui: UIColor { UIColor(hex: hex) }

    static let all: [BeamColor] = [
        BeamColor(id: "cyan", en: "Glacier", ar: "جليدي", hex: 0x3DF5FF),
        BeamColor(id: "magenta", en: "Orchid", ar: "أوركيد", hex: 0xFF4FD8),
        BeamColor(id: "lime", en: "Volt", ar: "فولت", hex: 0xB6FF3B),
        BeamColor(id: "amber", en: "Sunrise", ar: "شروق", hex: 0xFFB547),
        BeamColor(id: "violet", en: "Nebula", ar: "سديم", hex: 0x8A7CFF),
        BeamColor(id: "coral", en: "Coral", ar: "مرجان", hex: 0xFF7A6B),
        BeamColor(id: "mint", en: "Mint", ar: "نعناع", hex: 0x4DFFB0),
        BeamColor(id: "gold", en: "Gold", ar: "ذهبي", hex: 0xFFE066),
        BeamColor(id: "ice", en: "Frost", ar: "صقيع", hex: 0xC9F1FF),
        BeamColor(id: "rose", en: "Rose", ar: "وردي", hex: 0xFF8FB1),
    ]
    static let starter: Set<String> = ["cyan", "magenta", "lime", "amber"]
    static func by(_ id: String) -> BeamColor { all.first { $0.id == id } ?? all[0] }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

// MARK: - Blasters

enum FireStyle: String, Codable { case single, auto, charge, spread }

struct Blaster: Identifiable, Codable, Hashable {
    let id: String
    let en: String
    let ar: String
    let damage: Int          // shield points per hit (party) / drone damage (solo)
    let interval: Double     // seconds between beams
    let heat: Double         // heat added per beam (0...100)
    let assist: Float        // aim tolerance multiplier
    let style: FireStyle
    let unlockLevel: Int
    let symbol: String
    var name: String { L.lang == .ar ? ar : en }

    static let all: [Blaster] = [
        Blaster(id: "spark", en: "Spark", ar: "شرارة", damage: 14, interval: 0.30, heat: 9, assist: 1.0, style: .single, unlockLevel: 1, symbol: "bolt.fill"),
        Blaster(id: "pulse", en: "Pulse", ar: "نبض", damage: 8, interval: 0.13, heat: 6, assist: 0.95, style: .auto, unlockLevel: 1, symbol: "waveform.path"),
        Blaster(id: "nova", en: "Nova Fan", ar: "مروحة نوفا", damage: 22, interval: 0.65, heat: 16, assist: 1.6, style: .spread, unlockLevel: 3, symbol: "sparkles"),
        Blaster(id: "lance", en: "Lance", ar: "رمح", damage: 34, interval: 0.95, heat: 24, assist: 0.8, style: .charge, unlockLevel: 5, symbol: "line.diagonal"),
        Blaster(id: "halo", en: "Halo Rail", ar: "سكة الهالة", damage: 11, interval: 0.10, heat: 7, assist: 1.0, style: .auto, unlockLevel: 8, symbol: "circle.dotted"),
        Blaster(id: "comet", en: "Comet", ar: "مذنّب", damage: 48, interval: 1.40, heat: 36, assist: 1.25, style: .charge, unlockLevel: 12, symbol: "moon.stars.fill"),
    ]
    static func by(_ id: String) -> Blaster { all.first { $0.id == id } ?? all[0] }
    static let base = all[0]

    /// Stats after tuning (0...3). Tuning adds +6% damage and -6% heat per step.
    func damage(tune: Int) -> Int { Int((Double(damage) * (1 + 0.06 * Double(min(max(tune, 0), 3)))).rounded()) }
    func heat(tune: Int) -> Double { heat * (1 - 0.06 * Double(min(max(tune, 0), 3))) }
    static func tuneCost(next: Int) -> Int { [0, 120, 260, 450][min(max(next, 0), 3)] }
}

// MARK: - Power cores (party, equipped before a match)

enum PowerCore: String, Codable, CaseIterable, Identifiable {
    case coolant, aegis, overcharge, mend, glare
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .coolant: return "snowflake"
        case .aegis: return "shield.lefthalf.filled"
        case .overcharge: return "bolt.circle.fill"
        case .mend: return "cross.circle.fill"
        case .glare: return "sun.max.fill"
        }
    }
    var name: String {
        switch self {
        case .coolant: return L.lang == .ar ? "مبرّد" : "Coolant"
        case .aegis: return L.lang == .ar ? "حصن" : "Aegis"
        case .overcharge: return L.lang == .ar ? "شحنة زايدة" : "Overcharge"
        case .mend: return L.lang == .ar ? "ترميم" : "Mend"
        case .glare: return L.lang == .ar ? "وهج" : "Glare"
        }
    }
    var detail: String {
        switch self {
        case .coolant: return L.lang == .ar ? "يبرّد القاذف فوراً" : "Instantly cools your blaster"
        case .aegis: return L.lang == .ar ? "٤ ثواني ما ينحسب عليك أي إصابة" : "4 s where hits don't count"
        case .overcharge: return L.lang == .ar ? "الخمس أشعة الجاية +٥٠٪ قوة" : "Next 5 beams +50% power"
        case .mend: return L.lang == .ar ? "يرجّع ٤٠ من الدرع" : "Restores 40 shield"
        case .glare: return L.lang == .ar ? "يوهّج شاشات الخصوم ثانية ونص" : "Glares rivals' screens for 1.5 s"
        }
    }
    var unlockLevel: Int {
        switch self { case .coolant, .mend: return 1; case .aegis: return 2; case .overcharge: return 4; case .glare: return 6 }
    }
}

// MARK: - Modes

enum GameMode: String, Codable, CaseIterable {
    case ffa, teams
    var maxPlayers: Int { self == .ffa ? 4 : 6 }
    var title: String { L.t(self == .ffa ? "lobby.ffa" : "lobby.teams") }
    var subtitle: String { L.t(self == .ffa ? "lobby.ffa.sub" : "lobby.teams.sub") }
}

struct MatchRules: Codable, Equatable {
    var mode: GameMode = .ffa
    var fairPlay: Bool = false
    var timeLimit: Int = 300      // seconds
    var teamTarget: Int = 10      // tags to win in teams
    var startShield: Int = 100
    var recoverSeconds: Double = 5
}

/// What every phone knows about a player in the lobby and match.
struct PlayerCard: Codable, Equatable, Identifiable, Hashable {
    var id: String            // stable player id (UUID string)
    var name: String
    var colorID: String
    var blasterID: String
    var tune: Int
    var cores: [PowerCore]
    var team: Int             // 0 or 1 (teams), ignored in FFA
    var arSession: String?    // ARSession.identifier, to match participant anchors
    var isHost: Bool
    var color: BeamColor { BeamColor.by(colorID) }
    var blaster: Blaster { Blaster.by(blasterID) }
}

enum RoomCode {
    static let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ")
    static func make<G: RandomNumberGenerator>(using g: inout G) -> String {
        String((0..<4).map { _ in letters.randomElement(using: &g)! })
    }
    static func make() -> String { var g = SystemRandomNumberGenerator(); return make(using: &g) }
    static func isValid(_ s: String) -> Bool {
        s.count == 4 && s.allSatisfy { letters.contains($0) }
    }
    static func normalize(_ s: String) -> String {
        String(s.uppercased().filter { letters.contains($0) }.prefix(4))
    }
}
