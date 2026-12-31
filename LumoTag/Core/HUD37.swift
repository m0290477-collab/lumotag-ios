import SwiftUI

/// Build 37 HUD layout editor model: every in-match control can be moved, resized and faded; layouts are saved
/// per screen size; Reset and a left-handed preset. Pure (unit-tested); MatchHUD and HUDEditorView draw from it.
enum HUDControl: String, CaseIterable, Identifiable, Codable {
    case health, score, pause, radar, ammo, reload, fire, fire2, dodge, switchW, zoom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .health: return T("Health", "الصحة")
        case .score: return T("Score", "النقاط")
        case .pause: return T("Pause", "إيقاف")
        case .radar: return T("Radar", "الرادار")
        case .ammo: return T("Ammo / heat", "الذخيرة / الحرارة")
        case .reload: return T("Reload", "تعبئة")
        case .fire: return T("Fire", "إطلاق")
        case .fire2: return T("Second fire", "إطلاق ثاني")
        case .dodge: return T("Dodge", "تفادي")
        case .switchW: return T("Switch weapon", "تبديل السلاح")
        case .zoom: return T("Zoom", "زوم")
        }
    }
    /// Size of the control in points at scale 1 (on a 390-pt-tall landscape phone).
    var base: CGSize {
        switch self {
        case .health: return CGSize(width: 190, height: 30)
        case .score: return CGSize(width: 130, height: 62)
        case .pause: return CGSize(width: 40, height: 36)
        case .radar: return CGSize(width: 74, height: 74)
        case .ammo: return CGSize(width: 96, height: 62)
        case .reload: return CGSize(width: 54, height: 54)
        case .fire: return CGSize(width: 112, height: 112)
        case .fire2: return CGSize(width: 84, height: 84)
        case .dodge: return CGSize(width: 62, height: 62)
        case .switchW: return CGSize(width: 58, height: 58)
        case .zoom: return CGSize(width: 58, height: 58)
        }
    }
    /// Buttons the player presses (the rest are read-outs).
    var pressable: Bool { [.pause, .reload, .fire, .fire2, .dodge, .switchW, .ammo, .zoom].contains(self) }
}

enum HUD37 {
    static let defaults: [HUDControl: HUDItem] = [
        .health: HUDItem(x: 0.155, y: 0.075),
        .score: HUDItem(x: 0.5, y: 0.1),
        .pause: HUDItem(x: 0.955, y: 0.075),
        .radar: HUDItem(x: 0.075, y: 0.3, scale: 1, opacity: 0.9),
        .ammo: HUDItem(x: 0.085, y: 0.86),
        .reload: HUDItem(x: 0.2, y: 0.87),
        .fire: HUDItem(x: 0.9, y: 0.76),
        .fire2: HUDItem(x: 0.1, y: 0.6),
        .dodge: HUDItem(x: 0.775, y: 0.87),
        .switchW: HUDItem(x: 0.905, y: 0.45),
        .zoom: HUDItem(x: 0.775, y: 0.62),
    ]

    static func key(_ size: CGSize) -> String { "\(Int(size.width.rounded()))x\(Int(size.height.rounded()))" }

    /// The default layout, mirrored for left-handed players (FIRE on the left).
    static func preset(leftHanded: Bool) -> [HUDControl: HUDItem] {
        guard leftHanded else { return defaults }
        var out: [HUDControl: HUDItem] = [:]
        for (k, v) in defaults {
            var m = v
            if k != .score { m.x = 1 - v.x }
            out[k] = m
        }
        return out
    }

    /// The layout for this screen: the saved one (missing controls filled in) or the preset.
    static func layout(_ s: GameSettings, size: CGSize) -> [HUDControl: HUDItem] {
        var out = preset(leftHanded: s.leftHanded)
        if let saved = s.hudLayouts[key(size)] {
            for (k, v) in saved { if let c = HUDControl(rawValue: k) { out[c] = clamp(v) } }
        } else {
            // optional buttons follow their Settings switches until a layout is saved
            out[.fire2]?.shown = s.secondFire
            out[.dodge]?.shown = s.dodgeButton
            out[.switchW]?.shown = s.switchButton
            out[.radar]?.shown = s.radar
        }
        return out
    }

    static func clamp(_ i: HUDItem) -> HUDItem {
        var o = i
        o.x = min(0.98, max(0.02, i.x))
        o.y = min(0.97, max(0.03, i.y))
        o.scale = min(1.8, max(0.5, i.scale))
        o.opacity = min(1, max(0.15, i.opacity))
        return o
    }

    static func encode(_ l: [HUDControl: HUDItem]) -> [String: HUDItem] {
        var out: [String: HUDItem] = [:]
        for (k, v) in l { out[k.rawValue] = clamp(v) }
        return out
    }
}

/// Crosshair colours (Settings > HUD).
enum CrossColors {
    static let all: [(name: String, color: Color)] = [
        ("Teal", Color(hex: 0x45E6D6)), ("White", .white), ("Green", Color(hex: 0x5BFF6A)),
        ("Yellow", Color(hex: 0xFFE14A)), ("Red", Color(hex: 0xFF4D3D)), ("Magenta", Color(hex: 0xFF4FD8)),
    ]
    static func color(_ i: Int) -> Color { all[max(0, min(all.count - 1, i))].color }
}

/// Colour-blind safe danger / enemy colours (Settings > Accessibility).
enum Palette {
    static func danger(_ mode: Int) -> Color {
        switch mode {
        case 1, 2: return Color(hex: 0xFF9F1C)   // protan / deutan: orange instead of red
        case 3: return Color(hex: 0xFF3D8B)      // tritan: pink-red
        default: return Theme.danger
        }
    }
    static func enemyOrb(_ mode: Int) -> SIMD3<Float> {
        switch mode {
        case 1, 2: return [1.0, 0.62, 0.1]
        case 3: return [1.0, 0.24, 0.55]
        default: return [1.0, 0.35, 0.1]
        }
    }
    static func friendly(_ mode: Int) -> Color { mode == 3 ? Color(hex: 0x4FC3FF) : Theme.teal }
}
