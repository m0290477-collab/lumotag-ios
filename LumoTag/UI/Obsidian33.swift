import SwiftUI
import UIKit

// Build 33 visual direction (owner 2026-12-30 14:25: "اسود حلو احسه", direction 1 "Obsidian & Gold", for every section
// and every screen inside them, "ومرتب"). Quiet luxury like the Destiny 2 / Diablo IV menus: polished black stone
// panels, thin engraved gold lines, gold cuneiform at the edges, warm still gold dust, and ONE accent (gold).
//
// Layout grammar (the same on every screen):
//   - one obsidian backdrop picture (static, no per-frame drawing; dense screens get a deeper veil),
//   - panels = black stone + an outer gold hairline + an engraved inner line + small gold corner ticks,
//   - titles in a serif (New York) set in capitals, body in SF Pro, numbers monospaced,
//   - one primary action per screen: a black plate with a double gold rim and gold capitals,
//   - secondary actions: a single hairline outline, ivory text,
//   - selected = gold text + gold rule; unselected = ivory at 55 %.
// Nothing here animates; performance stays as build 31 left it (no full-screen animated layers).

enum Obsidian33 {
    // stone
    static let ink: UInt32 = 0x08080A
    static let stone: UInt32 = 0x111114
    static let stoneHi: UInt32 = 0x1B1B1F
    static let stoneLo: UInt32 = 0x0A0A0C
    // gold (the one accent)
    static let gold: UInt32 = 0xD4AF5A
    static let goldHi: UInt32 = 0xF0D592
    static let goldDeep: UInt32 = 0x8A6A2E
    static let ivory: UInt32 = 0xF2EBDD
    // semantic (muted so gold stays the only accent)
    static let danger: UInt32 = 0xC8483E
    static let ok: UInt32 = 0xB9C27A

    static var goldC: Color { Color(hex: gold) }
    static var goldHiC: Color { Color(hex: goldHi) }
    static var goldDeepC: Color { Color(hex: goldDeep) }
    static var ivoryC: Color { Color(hex: ivory) }

    /// Panel fill: polished black stone with a faint top sheen.
    static let panelFill = LinearGradient(colors: [Color(hex: 0x1A1A1E).opacity(0.94), Color(hex: 0x0C0C0E).opacity(0.96)],
                                          startPoint: .top, endPoint: .bottom)
    /// Rows / tiles inside a panel.
    static let tileFill = LinearGradient(colors: [Color(hex: 0x17171A), Color(hex: 0x0E0E10)], startPoint: .top, endPoint: .bottom)
    /// Outer engraved gold hairline and the dimmer inner line.
    static let line = Color(hex: gold).opacity(0.50)
    static let lineSoft = Color(hex: gold).opacity(0.22)
    static let lineFaint = Color(hex: gold).opacity(0.12)
    /// Gold gradient for primary text / rims (metal, top-lit).
    static let goldMetal = LinearGradient(colors: [Color(hex: goldHi), Color(hex: gold), Color(hex: goldDeep)], startPoint: .top, endPoint: .bottom)

    static let cut: CGFloat = 7        // chamfer of panels
    static let plateCut: CGFloat = 10  // chamfer of the primary plate

    /// Serif capitals for titles (New York; Arabic falls back to the system Arabic face).
    static func serif(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font { .system(size: size, weight: w, design: .serif) }
}

/// Rectangle with the four corners cut at 45° (the engraved stone panel).
struct ChamferRect33: InsettableShape {
    var cut: CGFloat = Obsidian33.cut
    var inset: CGFloat = 0
    func path(in r0: CGRect) -> Path {
        let r = r0.insetBy(dx: inset, dy: inset)
        let k = max(0, min(cut - inset * 0.4, min(r.width, r.height) / 2))
        var p = Path()
        p.move(to: CGPoint(x: r.minX + k, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - k, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY + k))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - k)); p.addLine(to: CGPoint(x: r.maxX - k, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + k, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY - k))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + k)); p.closeSubpath()
        return p
    }
    func inset(by amount: CGFloat) -> ChamferRect33 { var s = self; s.inset += amount; return s }
}

/// The obsidian panel: black stone, outer gold hairline, engraved inner line, gold corner ticks.
struct ObsidianPanel33: View {
    var emphasis = false
    var body: some View {
        ZStack {
            ChamferRect33().fill(Obsidian33.panelFill)
            ChamferRect33().strokeBorder(emphasis ? Obsidian33.line : Obsidian33.lineSoft.opacity(1.6), lineWidth: 1)
            ChamferRect33(cut: Obsidian33.cut - 1).inset(by: 3.5).stroke(Obsidian33.lineFaint, lineWidth: 0.75)
            CornerTicks33()
        }
        .allowsHitTesting(false)
    }
}

/// Short gold strokes along the cut corners (the "engraved" detail), drawn once.
struct CornerTicks33: View {
    var len: CGFloat = 12
    var body: some View {
        Canvas { g, s in
            let k = Obsidian33.cut, L = len
            var p = Path()
            // top-left / top-right / bottom-left / bottom-right: a cut line and a short run along each edge
            p.move(to: CGPoint(x: 0, y: k + L)); p.addLine(to: CGPoint(x: 0, y: k)); p.addLine(to: CGPoint(x: k, y: 0)); p.addLine(to: CGPoint(x: k + L, y: 0))
            p.move(to: CGPoint(x: s.width - k - L, y: 0)); p.addLine(to: CGPoint(x: s.width - k, y: 0)); p.addLine(to: CGPoint(x: s.width, y: k)); p.addLine(to: CGPoint(x: s.width, y: k + L))
            p.move(to: CGPoint(x: 0, y: s.height - k - L)); p.addLine(to: CGPoint(x: 0, y: s.height - k)); p.addLine(to: CGPoint(x: k, y: s.height)); p.addLine(to: CGPoint(x: k + L, y: s.height))
            p.move(to: CGPoint(x: s.width - k - L, y: s.height)); p.addLine(to: CGPoint(x: s.width - k, y: s.height)); p.addLine(to: CGPoint(x: s.width, y: s.height - k)); p.addLine(to: CGPoint(x: s.width, y: s.height - k - L))
            g.stroke(p, with: .color(Color(hex: Obsidian33.gold).opacity(0.85)), lineWidth: 1.2)
        }
        .padding(0.5)
        .allowsHitTesting(false)
    }
}

/// The menu backdrop: one still obsidian temple picture (black stone, gold cuneiform bands at the edges, ziggurat
/// with a warm glow, still gold dust) under a veil that deepens on dense screens. No animation at all.
struct ObsidianBackdrop33: View {
    var scene: String = "home"
    var body: some View {
        GeometryReader { g in
            ZStack {
                Color(hex: Obsidian33.ink)
                if let ui = MenuArt26.ui("obsidian33_bg") {
                    Image(uiImage: ui).resizable().interpolation(.high).scaledToFill()
                        .frame(width: g.size.width, height: g.size.height).clipped()
                }
                LinearGradient(colors: [Color.black.opacity(0.35), Color.black.opacity(Self.veil(scene)), Color.black.opacity(Self.veil(scene) + 0.15)],
                               startPoint: .top, endPoint: .bottom)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityIdentifier("obsidianBackdrop")
    }
    static func veil(_ scene: String) -> Double {
        switch scene {
        case "home": return 0.12
        case "standings", "modes": return 0.30
        default: return 0.42
        }
    }
}

/// Primary plate (PLAY, START, EQUIP, BUY): black stone with a double gold rim and cut ends, gold capitals.
struct GoldPlate33: Shape {
    func path(in r: CGRect) -> Path {
        let k = min(r.height * 0.32, Obsidian33.plateCut)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + k, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX - k, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX - k, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + k, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.midY)); p.closeSubpath()
        return p
    }
}

struct GoldPlateBackground33: View {
    var enabled = true
    var pressed = false
    var body: some View {
        ZStack {
            GoldPlate33().fill(LinearGradient(colors: [Color(hex: 0x24211A), Color(hex: 0x0D0C0A)], startPoint: .top, endPoint: .bottom))
            GoldPlate33().fill(Color(hex: Obsidian33.gold).opacity(pressed ? 0.20 : (enabled ? 0.07 : 0)))
            GoldPlate33().stroke(enabled ? AnyShapeStyle(Obsidian33.goldMetal) : AnyShapeStyle(Color.white.opacity(0.18)), lineWidth: 1.4)
            GoldPlate33().inset(by: 3.5).stroke(enabled ? Color(hex: Obsidian33.gold).opacity(0.35) : Color.white.opacity(0.08), lineWidth: 0.8)
        }
    }
}

extension GoldPlate33: InsettableShape {
    func inset(by amount: CGFloat) -> InsetGoldPlate33 { InsetGoldPlate33(d: amount) }
}
struct InsetGoldPlate33: InsettableShape {
    var d: CGFloat
    func path(in r: CGRect) -> Path { GoldPlate33().path(in: r.insetBy(dx: d, dy: d)) }
    func inset(by amount: CGFloat) -> InsetGoldPlate33 { InsetGoldPlate33(d: d + amount) }
}

/// Gold text style for primary labels.
struct GoldText33: ViewModifier {
    var enabled = true
    func body(content: Content) -> some View {
        content.foregroundStyle(enabled ? AnyShapeStyle(Obsidian33.goldMetal) : AnyShapeStyle(Color.white.opacity(0.45)))
    }
}
extension View {
    func goldText33(_ enabled: Bool = true) -> some View { modifier(GoldText33(enabled: enabled)) }
    /// Build 33: duotone grade for colourful key art (mode cards, store art) so it sits in the obsidian & gold look.
    func goldGrade33(_ amount: Double = 1) -> some View {
        self.saturation(1 - 0.85 * amount)
            .colorMultiply(Color(hex: 0xF3E2B8).opacity(1))
            .contrast(1 + 0.06 * amount)
    }
}

/// A thin engraved divider with a small gold diamond in the middle.
struct EngravedRule33: View {
    var body: some View {
        HStack(spacing: 6) {
            Rectangle().fill(LinearGradient(colors: [.clear, Obsidian33.line], startPoint: .leading, endPoint: .trailing)).frame(height: 1)
            Rectangle().fill(Color(hex: Obsidian33.gold)).frame(width: 5, height: 5).rotationEffect(.degrees(45))
            Rectangle().fill(LinearGradient(colors: [Obsidian33.line, .clear], startPoint: .leading, endPoint: .trailing)).frame(height: 1)
        }
        .allowsHitTesting(false)
    }
}

/// Just the engraved frame of an obsidian panel (for pictures that bring their own fill).
struct ObsidianFrameOnly33: View {
    var body: some View {
        ZStack {
            ChamferRect33().strokeBorder(Obsidian33.line, lineWidth: 1)
            ChamferRect33(cut: Obsidian33.cut - 1).inset(by: 3.5).stroke(Obsidian33.lineFaint, lineWidth: 0.75)
            CornerTicks33()
        }
        .allowsHitTesting(false)
    }
}

extension Obsidian33 {
    /// Build 33: every mode uses the one gold accent (b25 gave each mode its own colour).
    static var modeTint: Color { Color(hex: gold) }
}

/// Build 33: the "Skip" chip shown while the gate opens at the start of a match.
struct PortalSkipChip33: View {
    var body: some View {
        HStack(spacing: 5) {
            Text(L.lang == .ar ? "تخطّي" : L.tr("Skip")).font(Obsidian33.serif(13, .semibold))
            Image(systemName: L.lang.isRTL ? "chevron.left.2" : "chevron.right.2").font(.system(size: 10, weight: .bold))
        }
        .goldText33()
        .padding(.horizontal, 16).frame(height: 30)
        .background(GoldPlateBackground33())
        .contentShape(Rectangle())
    }
}

/// Build 33: the one "selected" look for tabs, chips and segments: a gold rim, a faint gold wash and gold-ivory text
/// (unselected: dark stone with a faint line). Replaces the solid teal/amber fills with black text.
struct ObsidianSelect33: ViewModifier {
    var on: Bool
    var cut: CGFloat = 4
    var enabled = true
    func body(content: Content) -> some View {
        content
            .foregroundStyle(on ? Color(hex: Obsidian33.goldHi) : Color(hex: Obsidian33.ivory).opacity(enabled ? 0.75 : 0.4))
            .background(ChamferRect33(cut: cut).fill(on ? Color(hex: Obsidian33.gold).opacity(0.14) : Color.black.opacity(0.35)))
            .overlay(ChamferRect33(cut: cut).strokeBorder(on ? Obsidian33.line : Obsidian33.lineFaint, lineWidth: on ? 1.2 : 1))
    }
}
extension View {
    func obsidianSelect33(_ on: Bool, cut: CGFloat = 4, enabled: Bool = true) -> some View { modifier(ObsidianSelect33(on: on, cut: cut, enabled: enabled)) }
}

extension Obsidian33 {
    /// Build 33: the system controls SwiftUI still uses (segmented pickers, switches, sliders) in the same look:
    /// a gold-edged dark segment for the choice, ivory text, gold switches. Set once at launch.
    static func applyUIKitLook() {
        let seg = UISegmentedControl.appearance()
        seg.selectedSegmentTintColor = UIColor(hex: 0x3A2F18)
        seg.backgroundColor = UIColor(hex: 0x0E0E10).withAlphaComponent(0.9)
        seg.setTitleTextAttributes([.foregroundColor: UIColor(hex: 0xF0D592), .font: UIFont.systemFont(ofSize: 13, weight: .semibold)], for: .selected)
        seg.setTitleTextAttributes([.foregroundColor: UIColor(hex: 0xF2EBDD).withAlphaComponent(0.7), .font: UIFont.systemFont(ofSize: 13, weight: .medium)], for: .normal)
        UISwitch.appearance().onTintColor = UIColor(hex: 0xB8954A)
        UISlider.appearance().minimumTrackTintColor = UIColor(hex: 0xD4AF5A)
    }
}
