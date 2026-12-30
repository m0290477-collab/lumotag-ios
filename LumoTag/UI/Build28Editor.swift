import SwiftUI

// Build 28 HUD layout editor (owner: "only the red fire button moves; a giant Done bar; empty boxes"). Every HUD
// element can be selected, dragged anywhere inside the safe area (snap guides to centre lines, thirds and other
// elements; never overlapping another), resized (pinch or the size slider) and faded (opacity slider). A compact
// toolbar: element name, Size, Opacity, Reset, Save, Close. Layouts are saved per screen size. Opens from Settings ›
// Controls and from the pause menu. Draws the same rects the match uses (HUDLayout28 over MinimalHUDLayout).

struct HUDLayoutEditor28: View {
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    /// Working copy (saved only on Save).
    @State private var tweaks: [String: HUDTweak28] = [:]
    @State private var selected: HUDElement28? = .fire
    @State private var dragOffset: CGSize = .zero
    @State private var pinch: CGFloat = 1
    @State private var guidesX: [CGFloat] = []
    @State private var guidesY: [CGFloat] = []
    @State private var loaded = false
    @State private var savedNote = false
    var onClose: (() -> Void)? = nil

    var body: some View {
        GeometryReader { g in
            let ins = (top: g.safeAreaInsets.top, left: g.safeAreaInsets.leading, bottom: g.safeAreaInsets.bottom, right: g.safeAreaInsets.trailing)
            let full = CGSize(width: g.size.width + ins.left + ins.right, height: g.size.height + ins.top + ins.bottom)
            let s = store.profile.settings
            let base = MinimalHUDLayout.make(screen: full, insets: ins, lefty: s.lefty, leftFire: s.minimalLeftFire, treasure: false, bars: 0, scale: CGFloat(s.hudScale), gadget: true)
            let safe = HUDLayout28.safeRect(screen: full, insets: ins)
            let rects = HUDLayout28.rects(base, screen: full, safe: safe, tweaks: tweaks)
            ZStack {
                CameraBackdrop()
                Color.black.opacity(0.25)
                // safe area outline + guides
                Rectangle().strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                    .frame(width: safe.width, height: safe.height).position(x: safe.midX, y: safe.midY)
                ForEach(guidesX, id: \.self) { x in Rectangle().fill(Theme.cyan.opacity(0.7)).frame(width: 1, height: full.height).position(x: x, y: full.height / 2) }
                ForEach(guidesY, id: \.self) { y in Rectangle().fill(Theme.cyan.opacity(0.7)).frame(width: full.width, height: 1).position(x: full.width / 2, y: y) }
                Crosshair(locked: false, spread: 0, hitPulse: 0, hidden: false)
                ForEach(HUDElement28.allCases) { e in
                    if let r = rects[e] { element(e, rect: r, full: full, safe: safe, rects: rects) }
                }
                toolbar(full: full, safe: safe, base: base)
                    .position(x: full.width / 2, y: max(ins.top, 0) + 30)
                if savedNote {
                    Text(L.lang == .ar ? "انحفظ ✓" : L.tr("Saved ✓")).font(Theme.body(13, .heavy)).foregroundStyle(.black)
                        .padding(.horizontal, 14).padding(.vertical, 6).background(Capsule().fill(Theme.lime))
                        .position(x: full.width / 2, y: full.height * 0.55)
                        .transition(.opacity)
                }
            }
            .frame(width: full.width, height: full.height)
            .offset(x: -ins.left, y: -ins.top)
            .onAppear {
                guard !loaded else { return }
                loaded = true
                tweaks = HUDLayout28.resolved(store.profile.settings.hudLayout28, screen: full)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .statusBarHidden(true)
        .accessibilityIdentifier("hudEditor28")
    }

    // MARK: element ghosts

    @ViewBuilder private func element(_ e: HUDElement28, rect r: CGRect, full: CGSize, safe: CGRect, rects: [HUDElement28: CGRect]) -> some View {
        let isSel = selected == e
        let k = isSel ? pinch : 1
        let w = max(18, r.width * k), h = max(18, r.height * k)
        let op = HUDLayout28.opacity(e, screen: full, tweaks: tweaks)
        ghost(e, w: w, h: h)
            .opacity(op)
            .overlay(
                RoundedRectangle(cornerRadius: 10).strokeBorder(isSel ? Theme.lime : Color.white.opacity(0.35), style: StrokeStyle(lineWidth: isSel ? 2 : 1, dash: isSel ? [] : [4, 3]))
                    .padding(-5)
            )
            .overlay(alignment: .top) {
                if isSel {
                    Text(e.name).font(Theme.body(9, .heavy)).foregroundStyle(.black).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(Theme.lime)).fixedSize().offset(y: -22)
                }
            }
            .position(x: r.midX + (isSel ? dragOffset.width : 0), y: r.midY + (isSel ? dragOffset.height : 0))
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { v in
                        if selected != e { selected = e; pinch = 1 }
                        let others = rects.filter { $0.key != e }.map(\.value)
                        let p = CGPoint(x: r.midX + v.translation.width, y: r.midY + v.translation.height)
                        let sn = HUDLayout28.snap(p, screen: full, others: others)
                        dragOffset = CGSize(width: sn.0.x - r.midX, height: sn.0.y - r.midY)
                        guidesX = sn.1; guidesY = sn.2
                    }
                    .onEnded { _ in
                        let others = rects.filter { $0.key != e }.map(\.value)
                        let moved = r.offsetBy(dx: dragOffset.width, dy: dragOffset.height)
                        let fixed = HUDLayout28.resolve(moved, others: others, safe: safe)
                        var t = tweaks[HUDLayout28.key(e, screen: full)] ?? HUDTweak28()
                        t.cx = Double(fixed.midX / full.width)
                        t.cy = Double(fixed.midY / full.height)
                        tweaks[HUDLayout28.key(e, screen: full)] = t.clamped()
                        dragOffset = .zero; guidesX = []; guidesY = []
                        Haptics.shared.tap()
                    }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { m in selected = e; pinch = max(0.6, min(1.8, m)) }
                    .onEnded { m in
                        var t = tweaks[HUDLayout28.key(e, screen: full)] ?? HUDTweak28()
                        t.scale = t.scale * Double(max(0.6, min(1.8, m)))
                        tweaks[HUDLayout28.key(e, screen: full)] = t.clamped()
                        pinch = 1
                    }
            )
            .onTapGesture { selected = e; Haptics.shared.tap() }
            .accessibilityIdentifier("edit_\(e.rawValue)")
    }

    /// What each element looks like in the match (no empty boxes: every ghost is drawn and labelled).
    @ViewBuilder private func ghost(_ e: HUDElement28, w: CGFloat, h: CGFloat) -> some View {
        switch e {
        case .fire, .fireLeft:
            RingFace(size: min(w, h), label: L.lang == .ar ? "رمي" : L.tr("FIRE"), tint: Theme.magenta, pressed: false)
        case .aim:
            RingFace(size: min(w, h), label: L.lang == .ar ? "تنشين" : L.tr("AIM"), tint: Theme.cyan, pressed: false)
        case .ammo:
            SegmentAmmoBar(rounds: 22, mag: 30, height: h)
        case .health:
            ThinBar(value: 0.8, number: 80, tint: .white, height: h)
        case .ability:
            AbilityMeter28(b: HUD28(streakFrac: 0.6, kills: 6), size: min(w, h))
        case .score:
            Text(L.lang == .ar ? "الموجة 3  ·  1240" : L.tr("WAVE 3  ·  1240")).font(.system(size: 12, weight: .heavy, design: .rounded)).italic()
                .foregroundStyle(.white).frame(width: w, height: h).background(Capsule().fill(Color.black.opacity(0.42)))
        default:
            ZStack {
                Circle().fill(Color.black.opacity(0.42))
                Circle().strokeBorder(Color.white.opacity(0.3), lineWidth: 1)
                Image(systemName: e.symbol).font(.system(size: min(w, h) * 0.4, weight: .bold)).foregroundStyle(.white)
            }
            .frame(width: min(w, h), height: min(w, h))
        }
    }

    // MARK: compact toolbar

    private func toolbar(full: CGSize, safe: CGRect, base: MinimalHUDLayout) -> some View {
        let ar = L.lang == .ar
        let key = selected.map { HUDLayout28.key($0, screen: full) }
        let t = key.flatMap { tweaks[$0] } ?? HUDTweak28()
        return HStack(spacing: 10) {
            Image(systemName: "rectangle.3.group").foregroundStyle(Theme.cyan)
            Text(selected?.name ?? (ar ? "اختار زر" : L.tr("Pick an element"))).font(Theme.body(12, .heavy)).foregroundStyle(.white)
                .frame(width: 78, alignment: .leading).lineLimit(1).minimumScaleFactor(0.7)
            miniSlider(ar ? "الحجم" : L.tr("Size"), value: t.scale, range: HUDTweak28.minScale...HUDTweak28.maxScale) { v in
                guard let k = key else { return }
                var x = tweaks[k] ?? HUDTweak28(); x.scale = v; tweaks[k] = x.clamped()
            }
            .accessibilityIdentifier("editSize")
            miniSlider(ar ? "الشفافية" : L.tr("Opacity"), value: t.opacity, range: HUDTweak28.minOpacity...1) { v in
                guard let k = key else { return }
                var x = tweaks[k] ?? HUDTweak28(); x.opacity = v; tweaks[k] = x.clamped()
            }
            .accessibilityIdentifier("editOpacity")
            toolButton("arrow.uturn.backward", ar ? "افتراضي" : L.tr("Reset"), tint: Theme.amber, id: "layoutReset") {
                let prefix = HUDLayout28.deviceKey(full) + "."
                tweaks = tweaks.filter { !$0.key.hasPrefix(prefix) }
                Haptics.shared.success()
            }
            toolButton("checkmark", ar ? "حفظ" : L.tr("Save"), tint: Theme.lime, id: "layoutSave") {
                store.profile.settings.hudLayout28 = tweaks
                Haptics.shared.success()
                withAnimation { savedNote = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { withAnimation { savedNote = false } }
            }
            Button { close() } label: {
                Image(systemName: "xmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 30, height: 30).background(Circle().fill(Color.white.opacity(0.14)))
            }
            .accessibilityIdentifier("layoutDone")
        }
        .padding(.horizontal, 12).frame(height: 44)
        .background(Capsule().fill(Color.black.opacity(0.72)))
        .overlay(Capsule().strokeBorder(Theme.cyan.opacity(0.45)))
        .fixedSize()
    }

    private func close() {
        // build 29: closing keeps your changes (build 28 threw them away unless you pressed Save first, which
        // looked like the layout "resetting" in the next match)
        if loaded, store.profile.settings.hudLayout28 != tweaks { store.profile.settings.hudLayout28 = tweaks }
        if let c = onClose { c() } else { dismiss() }
    }

    private func toolButton(_ sym: String, _ title: String, tint: Color, id: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: sym).font(Theme.body(11, .heavy)).foregroundStyle(tint)
                .padding(.horizontal, 9).frame(height: 28)
                .background(Capsule().fill(tint.opacity(0.14)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func miniSlider(_ title: String, value: Double, range: ClosedRange<Double>, _ set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 4) {
            Text(title).font(Theme.body(9.5, .heavy)).foregroundStyle(Theme.dim)
            Slider(value: Binding(get: { value }, set: { set($0) }), in: range).frame(width: 86).tint(Theme.cyan)
        }
    }
}
