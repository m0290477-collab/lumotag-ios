import Foundation
import Combine

/// Keeps the phone cool. One quality tier for the whole game, chosen from the thermal state, Low Power Mode and the
/// player's Battery saver switch. Every effect reads its budget from here.
enum QualityTier: Int, Comparable, CaseIterable {
    case saver = 0, balanced = 1, high = 2
    static func < (a: QualityTier, b: QualityTier) -> Bool { a.rawValue < b.rawValue }

    /// Spark / debris pieces per hit.
    var sparkBudget: Int { [4, 8, 14][rawValue] }
    /// Pieces alive at once across all effects.
    var effectsCap: Int { [24, 48, 90][rawValue] }
    /// Room reflections on the metal (environment texturing).
    var reflections: Bool { self == .high }
    /// Camera / renderer frames per second in a match.
    var matchFPS: Int { self == .saver ? 30 : 60 }
    /// Menu animation frames per second (embers, weapon float).
    var menuFPS: Double { self == .high ? 30 : (self == .balanced ? 24 : 15) }
    /// Drones flying at once may be capped lower when hot.
    var droneCap: Int { [3, 4, 5][rawValue] }
    /// Ember particles in menus.
    var embers: Int { [10, 22, 36][rawValue] }
}

enum QualityGovernor {
    /// Pure rule (unit-tested).
    static func tier(thermal: ProcessInfo.ThermalState, lowPower: Bool, batterySaver: Bool) -> QualityTier {
        if batterySaver { return .saver }
        var t: QualityTier
        switch thermal {
        case .nominal: t = .high
        // build 37 (audit): step down already at "fair", like build 7 did
        case .fair, .serious: t = .balanced
        case .critical: t = .saver
        @unknown default: t = .balanced
        }
        if lowPower { t = min(t, .balanced) }
        return t
    }
}

final class Quality: ObservableObject {
    static let shared = Quality()
    @Published private(set) var tier: QualityTier = .high
    var batterySaver = false { didSet { refresh() } }
    /// Settings > Graphics > Quality: 0 auto, 1 low, 2 medium, 3 high (high still steps down when the phone is hot).
    var preset = 0 { didSet { refresh() } }
    /// Settings > Graphics > 60 FPS (off = 30 fps camera + renderer in a match).
    var allow60 = true
    /// Settings > Graphics > Effects density (0.3 ... 1): multiplies spark / debris budgets.
    var density: Double = 1
    var sparks: Int { max(2, Int(Double(tier.sparkBudget) * density)) }
    var matchFPS: Int { allow60 ? tier.matchFPS : 30 }
    private var bag: [NSObjectProtocol] = []

    private init() {
        let nc = NotificationCenter.default
        bag.append(nc.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.refresh() })
        bag.append(nc.addObserver(forName: Notification.Name.NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in self?.refresh() })
        refresh()
    }

    func refresh() {
        let pi = ProcessInfo.processInfo
        var t = QualityGovernor.tier(thermal: pi.thermalState, lowPower: pi.isLowPowerModeEnabled, batterySaver: batterySaver)
        if preset == 1 { t = .saver } else if preset == 2 { t = min(t, .balanced) }
        if t != tier { tier = t }
    }
}

/// Where each in-match HUD piece sits, as a fraction of the screen (x, y, width, height). The camera stays clear:
/// only the crosshair is near the centre and nothing covers more than a small edge strip (tested).
enum HUDLayout {
    struct Item { let name: String; let rect: CGRect; let opaque: Bool }
    static let items: [Item] = [
        Item(name: "health", rect: CGRect(x: 0.03, y: 0.03, width: 0.24, height: 0.07), opaque: false),
        Item(name: "score", rect: CGRect(x: 0.43, y: 0.03, width: 0.14, height: 0.08), opaque: false),
        Item(name: "timer", rect: CGRect(x: 0.46, y: 0.115, width: 0.08, height: 0.05), opaque: false),
        Item(name: "pause", rect: CGRect(x: 0.93, y: 0.03, width: 0.05, height: 0.08), opaque: false),
        Item(name: "crosshair", rect: CGRect(x: 0.48, y: 0.46, width: 0.04, height: 0.08), opaque: false),
        Item(name: "ammo", rect: CGRect(x: 0.03, y: 0.80, width: 0.14, height: 0.17), opaque: false),
        Item(name: "fire", rect: CGRect(x: 0.84, y: 0.70, width: 0.13, height: 0.27), opaque: false),
    ]
    /// Total share of the screen the HUD covers.
    static var coverage: Double { items.reduce(0) { $0 + Double($1.rect.width * $1.rect.height) } }
    /// Damage feedback is a thin edge glow, never a full-screen layer.
    static let damageEdge: CGFloat = 0.06
}
