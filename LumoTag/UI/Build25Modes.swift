import SwiftUI
import UIKit

// Build 25 mode screens (owner: "modes have no soul, no pictures, can't tell what's what"):
// - Home: one large hero tile with the selected mode's key art, its name, a one-line description, chips
//   (players · minutes · difficulty) and a big START. Tapping the art opens the full-screen picker.
// - Picker: category tabs (labelled), a horizontal carousel of key-art tiles that snaps, the selected tile larger with a
//   glow, page dots, and a detail panel (description, rules, rewards, best score) with START. NEW / LIMITED ribbons,
//   locked tiles show a lock + what unlocks them. Background drifts slowly. Haptic + select sound (SFX slider).
// Key art: rendered offline from the game's own 3D models (robots, drones, weapons) with procedural sci-fi backdrops
// (tools in /modeart, see Credits). No stock or third-party images.

enum ModeSelection25 {
    static let key = "lumo.mode25.selected"
    static var current: String {
        get { UserDefaults.standard.string(forKey: key) ?? ModeCatalog25.defaultID }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// Mode key art from the bundle; a tinted gradient only if the file is missing.
struct ModeArt: View {
    var mode: PlayMode25
    var body: some View {
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [Obsidian33.modeTint.opacity(0.5), Color(hex: 0x08080A)], startPoint: .topTrailing, endPoint: .bottomLeading)
                if let ui = ModeArt.image(mode.art) {
                    // build 33: gold duotone so the colourful key art sits inside the obsidian & gold look
                    Image(uiImage: ui).resizable().interpolation(.high).scaledToFill()
                        .frame(width: g.size.width, height: g.size.height)
                        .goldGrade33()
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
    }
    private static var cache: [String: UIImage] = [:]
    static func image(_ name: String) -> UIImage? {
        if let c = cache[name] { return c }
        guard let u = Bundle.main.url(forResource: name, withExtension: "jpg"), let i = UIImage(contentsOfFile: u.path) else { return nil }
        cache[name] = i
        return i
    }
}

/// Small info chip (players · minutes · difficulty · best).
struct ModeChip: View {
    var symbol: String
    var text: String
    var tint: Color = .white
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol).font(.system(size: 8.5, weight: .bold))
            Text(text).font(Theme.body(9.5, .heavy)).lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 6).frame(height: 18)
        .background(ChamferRect33(cut: 3).fill(Color.black.opacity(0.55)))   // build 33
        .overlay(ChamferRect33(cut: 3).strokeBorder(Obsidian33.lineSoft, lineWidth: 1))
        .fixedSize()
        .environment(\.layoutDirection, L.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}

/// NEW / LIMITED corner ribbon.
struct ModeRibbon: View {
    var ribbon: PlayMode25.Ribbon
    var body: some View {
        let ar = L.lang == .ar
        let (t, c): (String, Color) = ribbon == .new ? (ar ? "جديد" : L.tr("NEW"), Theme.lime) : (ar ? "لفترة محدودة" : L.tr("LIMITED"), Theme.amber)
        Text(t).font(Theme.body(9, .black)).foregroundStyle(.black)
            .padding(.horizontal, 8).frame(height: 16)
            .background(Parallelogram().fill(c))
            .accessibilityIdentifier("ribbon")
    }
}

enum ModeInfo25 {
    static func best(_ m: PlayMode25, store: ProfileStore) -> String? {
        let ar = L.lang == .ar
        let p = store.profile
        var v: Int? = nil
        switch m.id {
        case "waves": v = p.stats.bestWave > 0 ? p.stats.bestWave : nil
            if let w = v { return ar ? "أحسن موجة \(w)" : L.trf("Best wave {0}", "\(w)") }
        case "practice": v = p.stats.practiceBest > 0 ? p.stats.practiceBest : nil
        case "defend", "timeAttack", "bossRush", "treasure": v = p.modeBest[m.id]
        case "ffa", "teams", "online": v = nil
        default:
            if case .arena(let a) = m.launch {
                let keys = a == .aimDrills ? DrillKind.allCases.map { "\(a.rawValue).\($0.rawValue)" } : [a.rawValue]
                v = keys.compactMap { p.career.arenaBest[$0] }.max()
            }
        }
        return v.map { (ar ? "أحسن " : L.tr("Best ")) + "\($0)" }
    }
    static func minutes(_ m: PlayMode25) -> String { m.minutes + (L.lang == .ar ? " د" : L.tr(" min")) }
}

// MARK: - Home hero tile

struct HomeHeroTile25: View {
    var choose: (ArenaGroup) -> Void
    var start: (String) -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var selected = ModeSelection25.current
    @State private var glow = false

    var body: some View {
        let m = ModeCatalog25.mode(id: selected) ?? ModeCatalog25.all[0]
        let locked = m.locked(level: store.level)
        let ar = L.lang == .ar
        VStack(alignment: .leading, spacing: 7) {
            Text(ar ? "العب" : L.tr("PLAY")).font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(Theme.teal)
            Button { Haptics.shared.tap(); SFX.shared.play(.tap); choose(m.group) } label: {
                ZStack(alignment: .bottomLeading) {
                    // build 31: still picture (the endless 6 s zoom redrew Home every frame: heat + battery in menus)
                    ModeArt(mode: m)
                    LinearGradient(colors: [.clear, Color.black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(m.group.title.uppercased()).font(Theme.body(9, .black)).foregroundStyle(Obsidian33.modeTint)
                        Text(m.title.uppercased()).font(Theme.display(17)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.7)
                            .shadow(color: .black.opacity(0.7), radius: 3)
                        Text(m.line).font(Theme.body(10, .semibold)).foregroundStyle(.white.opacity(0.85)).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 4) {
                            ModeChip(symbol: "person.2.fill", text: m.players)
                            ModeChip(symbol: "clock.fill", text: ModeInfo25.minutes(m))
                        }
                        ModeChip(symbol: "gauge.with.dots.needle.33percent", text: m.difficulty, tint: Obsidian33.modeTint)
                    }
                    .padding(9)
                    if let r = m.ribbon { ModeRibbon(ribbon: r).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(7) }
                    Label(ar ? "غيّر النمط" : L.tr("Change mode"), systemImage: "square.grid.2x2.fill")
                        .font(Theme.body(9.5, .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 8).frame(height: 22)
                        .background(Capsule().fill(Color.black.opacity(0.5)))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(7)
                }
                .clipShape(ChamferRect33(cut: 3.6))
                .overlay(ChamferRect33(cut: 3.6).strokeBorder(Obsidian33.modeTint.opacity(0.8), lineWidth: 1.5))
                .shadow(color: Obsidian33.modeTint.opacity(0.45), radius: 10)
                .contentShape(ChamferRect33(cut: 3.6))
            }
            .buttonStyle(PressScale())
            .accessibilityIdentifier("heroTile")
            .accessibilityLabel(m.title)
            // labelled category shortcuts
            HStack(spacing: 3) {
                ForEach(ArenaGroup.playable) { g in
                    Button { Haptics.shared.tap(); choose(g) } label: {
                        VStack(spacing: 1) {
                            Image(systemName: g.symbol).font(.system(size: 10, weight: .bold))
                            Text(g.title).font(Theme.body(7.5, .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                        }
                        .frame(maxWidth: .infinity).frame(height: 30)
                        .foregroundStyle(m.group == g ? .white : .white.opacity(0.6))
                        .background(ChamferRect33(cut: 4.2).fill(m.group == g ? Theme.teal.opacity(0.3) : Color.white.opacity(0.05)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(g.title)
                    .accessibilityIdentifier("playGroup_\(g.rawValue)")
                }
            }
            Button(locked ? m.unlockText : (ar ? "ابدأ" : L.tr("START"))) {
                Haptics.shared.heavy(); SFX.shared.play(.go); start(m.id)
            }
            .buttonStyle(PlayButtonStyle(enabled: !locked))
            .disabled(locked)
            .accessibilityIdentifier("playButton")
        }
        .padding(10)
        .background(MenuPanel())
        .onAppear { selected = ModeSelection25.current; glow = true }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            let c = ModeSelection25.current
            if c != selected { selected = c }
        }
    }
}

/// Press = a little smaller (with the haptic from the action).
struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Full-screen mode picker

struct ModePicker25: View {
    var initial: ArenaGroup
    var close: () -> Void
    var launch: (PlayMode25) -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var group: ArenaGroup = .solo
    @State private var selected: String = ModeSelection25.current
    @State private var scrolled: String?
    @State private var didInit = false
    @State private var drift = false

    var body: some View {
        let modes = ModeCatalog25.modes(in: group)
        let sel = modes.first { $0.id == selected } ?? modes.first ?? ModeCatalog25.all[0]
        let ar = L.lang == .ar
        GeometryReader { g in
            let compact = g.size.height < 400
            let tileH = max(150, min(g.size.height * (compact ? 0.52 : 0.5), 360))
            let tileW = (tileH * 0.78).rounded()
            ZStack {
                ArenaBackdrop()
                // slow drifting key art of the selected mode behind everything
                // build 31: no endless drift: a full-screen blurred picture re-blurred every frame was the heaviest thing
                // in the menus
                ModeArt(mode: sel)
                    .opacity(0.22)
                    .blur(radius: 18)
                    .scaleEffect(1.06)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                VStack(alignment: .leading, spacing: compact ? 6 : 10) {
                    MenuHeader(title: L.t("mode.choose"), back: close)
                    tabs
                    HStack(alignment: .top, spacing: 12) {
                        carousel(modes, sel: sel, tileW: tileW, tileH: tileH)
                            .frame(maxWidth: .infinity)
                        detail(sel, compact: compact)
                            .frame(width: min(300, max(220, g.size.width * 0.3)))
                    }
                    Text(StoreClaim25.footer).font(Theme.body(10)).foregroundStyle(.white.opacity(0.6))
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: ar ? .leading : .trailing)
                        .accessibilityIdentifier("modeFooter")
                }
                .padding(.horizontal, 8).padding(.vertical, 8)
            }
        }
        .onAppear {
            drift = true
            guard !didInit else { return }
            didInit = true
            let cur = ModeCatalog25.mode(id: ModeSelection25.current)
            group = ModeGroup31.opening(initial, current: cur?.group)
            if cur?.group != group { selected = ModeCatalog25.modes(in: group).first?.id ?? selected }
            scrolled = selected
        }
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(ArenaGroup.playable) { g in
                Button {
                    guard g != group else { return }
                    Haptics.shared.tap(); SFX.shared.play(.tap)
                    withAnimation(.easeOut(duration: 0.2)) {
                        group = g
                        selected = ModeCatalog25.modes(in: g).first?.id ?? selected
                        scrolled = selected
                    }
                } label: {
                    Label(g.title, systemImage: g.symbol).font(Theme.body(MenuMetrics.body, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 10).frame(height: 30)
                        .foregroundStyle(group == g ? Color(hex: Obsidian33.goldHi) : Theme.text.opacity(0.6))
                        .background(ChamferRect33(cut: 5).fill(group == g ? Color(hex: Obsidian33.gold).opacity(0.12) : Color.black.opacity(0.35)))
                        .overlay(ChamferRect33(cut: 5).strokeBorder(group == g ? Obsidian33.line : Obsidian33.lineFaint, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("modeTab_\(g.rawValue)")
            }
            Spacer(minLength: 0)
        }
    }

    private func carousel(_ modes: [PlayMode25], sel: PlayMode25, tileW: CGFloat, tileH: CGFloat) -> some View {
        VStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(modes) { m in
                        tile(m, selected: m.id == sel.id, w: tileW, h: tileH)
                            .id(m.id)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 6).padding(.vertical, 10)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $scrolled)
            .frame(height: tileH + 20)
            .onChange(of: scrolled) { _, v in
                if let v, v != selected, modes.contains(where: { $0.id == v }) { select(v, sound: false) }
            }
            // page dots
            HStack(spacing: 5) {
                ForEach(modes) { m in
                    Capsule().fill(m.id == sel.id ? Obsidian33.modeTint : Color.white.opacity(0.3))
                        .frame(width: m.id == sel.id ? 16 : 6, height: 6)
                }
            }
            .animation(.easeOut(duration: 0.2), value: sel.id)
            .accessibilityHidden(true)
        }
    }

    private func tile(_ m: PlayMode25, selected: Bool, w: CGFloat, h: CGFloat) -> some View {
        let locked = m.locked(level: store.level)
        return Button { select(m.id, sound: true); withAnimation { scrolled = m.id } } label: {
            ZStack(alignment: .bottomLeading) {
                ModeArt(mode: m)
                    .saturation(locked ? 0.2 : 1)
                LinearGradient(colors: [.clear, Color.black.opacity(0.9)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 4) {
                    Text(m.title.uppercased()).font(Theme.display(selected ? 15 : 13)).foregroundStyle(.white)
                        .lineLimit(2).minimumScaleFactor(0.7)
                        .shadow(color: .black.opacity(0.7), radius: 3)
                    HStack(spacing: 4) {
                        ModeChip(symbol: "person.2.fill", text: m.players)
                        ModeChip(symbol: "clock.fill", text: ModeInfo25.minutes(m))
                    }
                    if let b = ModeInfo25.best(m, store: store) { ModeChip(symbol: "trophy.fill", text: b, tint: Theme.amber) }
                }
                .padding(9)
                if locked {
                    VStack(spacing: 4) {
                        Image(systemName: "lock.fill").font(.system(size: 22, weight: .bold))
                        Text(m.unlockText).font(Theme.body(10, .heavy)).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.white)
                    .padding(8)
                    .background(ChamferRect33(cut: 3.6).fill(Color.black.opacity(0.55)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityIdentifier("lock_\(m.id)")
                }
                if let r = m.ribbon, !locked { ModeRibbon(ribbon: r).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(7) }
            }
            .frame(width: w, height: h)
            .clipShape(ChamferRect33(cut: 4.8))
            .overlay(ChamferRect33(cut: 4.8).strokeBorder(selected ? Obsidian33.modeTint : Color.white.opacity(0.2), lineWidth: selected ? 2.5 : 1))
            .shadow(color: selected ? Obsidian33.modeTint.opacity(0.7) : .clear, radius: selected ? 14 : 0)
            .scaleEffect(selected ? 1.0 : 0.9)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: selected)
            .contentShape(ChamferRect33(cut: 4.8))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("mode_\(m.id)")
        .accessibilityLabel(m.title + (locked ? ", " + m.unlockText : ""))
    }

    private func detail(_ m: PlayMode25, compact: Bool) -> some View {
        let ar = L.lang == .ar
        let locked = m.locked(level: store.level)
        return VStack(alignment: .leading, spacing: compact ? 5 : 8) {
            HStack(spacing: 6) {
                Image(systemName: m.symbol).font(.system(size: 14, weight: .bold)).foregroundStyle(Obsidian33.modeTint)
                Text(m.title).font(Theme.title(compact ? 15 : 17)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.7)
            }
            Text(m.line).font(Theme.body(11, .semibold)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 4) {
                ModeChip(symbol: "person.2.fill", text: m.players)
                ModeChip(symbol: "clock.fill", text: ModeInfo25.minutes(m))
                ModeChip(symbol: "gauge.with.dots.needle.33percent", text: m.difficulty, tint: Obsidian33.modeTint)
            }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(m.rules, id: \.self) { r in
                        Label(r, systemImage: "checkmark.circle.fill").font(Theme.body(10.5, .semibold)).foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Label((ar ? "المكافأة: " : L.tr("Rewards: ")) + m.reward, systemImage: "gift.fill")
                        .font(Theme.body(10.5, .heavy)).foregroundStyle(Theme.amber)
                        .fixedSize(horizontal: false, vertical: true)
                    if let b = ModeInfo25.best(m, store: store) {
                        Label(b, systemImage: "trophy.fill").font(Theme.body(10.5, .heavy)).foregroundStyle(Theme.goldHi)
                    }
                }
            }
            Spacer(minLength: 2)
            Button(locked ? m.unlockText : (ar ? "ابدأ" : L.tr("START"))) {
                Haptics.shared.heavy(); SFX.shared.play(.go)
                ModeSelection25.current = m.id
                launch(m)
            }
            .buttonStyle(PlayButtonStyle(enabled: !locked))
            .disabled(locked)
            .accessibilityIdentifier("modeStart")
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(MenuPanel(tint: Obsidian33.modeTint))
        // build 31: the text swaps at once (the 0.2 s cross-fade drew two modes' rules on top of each other)
        .transaction { $0.animation = nil }
    }

    private func select(_ id: String, sound: Bool) {
        guard id != selected else { return }
        selected = id
        ModeSelection25.current = id
        Haptics.shared.tap()
        if sound { SFX.shared.play(.tap) }
    }
}
