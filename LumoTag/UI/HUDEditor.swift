import SwiftUI

/// Build 37: full HUD layout editor. Drag any control, pick it to change its size / opacity or hide it; layouts are
/// saved per screen size; Reset and a left-handed preset. Opens from Settings > Controls and from Pause.
struct HUDEditorView: View {
    @EnvironmentObject var store: ProfileStore
    var backdrop = false
    let onClose: () -> Void
    @State private var items: [HUDControl: HUDItem] = [:]
    @State private var selected: HUDControl? = .fire
    @State private var loaded = false
    @State private var size: CGSize = .zero
    @State private var dragStart: [HUDControl: CGPoint] = [:]

    private var sample: HUDState {
        var h = HUDState()
        h.score = 2_450; h.health = 76; h.ammo = 18; h.magazine = 24; h.wave = 4; h.timeText = "1:12"
        h.canSwitch = true; h.dodgeReady = 1
        return h
    }

    var body: some View {
        let s = store.profile.settings
        GeometryReader { g in
            let k = g.size.height / 390 * CGFloat(s.hudSize)
            ZStack {
                if backdrop { Backdrop(name: "room_preview", dim: 0.2) } else { Color.black.opacity(0.35).ignoresSafeArea() }
                // safe grid
                Path { p in
                    for i in 1..<8 { let x = g.size.width * CGFloat(i) / 8; p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: g.size.height)) }
                    for i in 1..<4 { let y = g.size.height * CGFloat(i) / 4; p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: g.size.width, y: y)) }
                }
                .stroke(Color.white.opacity(0.06), lineWidth: 1)
                Crosshair().position(x: g.size.width / 2, y: g.size.height / 2).allowsHitTesting(false)
                ForEach(HUDControl.allCases) { c in
                    if let it = items[c] {
                        controlView(c, it, k: k, s: s, size: g.size)
                    }
                }
                panel(s)
                    .position(x: g.size.width / 2, y: (items[selected ?? .fire]?.y ?? 1) > 0.55 ? g.size.height * 0.24 : g.size.height * 0.74)
            }
            .onAppear {
                size = g.size
                if !loaded { items = HUD37.layout(s, size: g.size); loaded = true }
            }
        }
        .ignoresSafeArea()
        .accessibilityIdentifier("screen.hudeditor")
    }

    private func controlView(_ c: HUDControl, _ it: HUDItem, k: CGFloat, s: GameSettings, size: CGSize) -> some View {
        let scale = CGFloat(it.scale) * k * (c == .fire || c == .fire2 ? CGFloat(s.fireSize) : 1)
        let b = c.base
        return ZStack {
            HUDControlView(control: c, hud: sample, mode: .waves, settings: s, tags: PreviewDrones.tags(size), editing: true)
                .opacity(it.shown ? it.opacity : 0.25)
                .allowsHitTesting(false)
            Rectangle()
                .stroke(selected == c ? Theme.amberHot : Theme.teal.opacity(0.45), style: StrokeStyle(lineWidth: selected == c ? 2 : 1, dash: [5, 4]))
                .frame(width: b.width + 10, height: b.height + 10)
            if !it.shown {
                Image(systemName: "eye.slash").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.dim)
            }
        }
        .frame(width: b.width + 10, height: b.height + 10)
        .contentShape(Rectangle())
        .scaleEffect(scale)
        .position(x: CGFloat(it.x) * size.width, y: CGFloat(it.y) * size.height)
        .gesture(DragGesture(minimumDistance: 2)
            .onChanged { v in
                selected = c
                let start = dragStart[c] ?? CGPoint(x: CGFloat(it.x) * size.width, y: CGFloat(it.y) * size.height)
                if dragStart[c] == nil { dragStart[c] = start }
                var n = it
                n.x = Double((start.x + v.translation.width) / max(1, size.width))
                n.y = Double((start.y + v.translation.height) / max(1, size.height))
                items[c] = HUD37.clamp(n)
            }
            .onEnded { _ in dragStart[c] = nil })
        .simultaneousGesture(TapGesture().onEnded { selected = c; Haptics.shared.tick() })
        .accessibilityIdentifier("edit." + c.rawValue)
    }

    @ViewBuilder private func panel(_ s: GameSettings) -> some View {
        GlassPanel(tint: Theme.teal) {
            VStack(spacing: 8) {
                HStack {
                    Text(selected?.title ?? T("Pick a control", "اختار زر")).font(Theme.title(20)).foregroundStyle(Theme.text)
                    Spacer()
                    if let c = selected, let it = items[c] {
                        Toggle(T("Show", "ظاهر"), isOn: Binding(get: { it.shown }, set: { v in items[c]?.shown = v }))
                            .toggleStyle(.switch).tint(Theme.amber).fixedSize()
                    }
                }
                if let c = selected, let it = items[c] {
                    EditorSlider(label: T("Size", "الحجم"), value: Binding(get: { it.scale }, set: { v in items[c]?.scale = v }), range: 0.5...1.8)
                    EditorSlider(label: T("Opacity", "الشفافية"), value: Binding(get: { it.opacity }, set: { v in items[c]?.opacity = v }), range: 0.15...1)
                }
                HStack(spacing: 8) {
                    smallButton(T("Reset", "افتراضي"), "arrow.counterclockwise") { items = HUD37.preset(leftHanded: false) }
                        .accessibilityIdentifier("edit.reset")
                    smallButton(T("Left-handed", "أعسر"), "hand.point.left.fill") { items = HUD37.preset(leftHanded: true) }
                        .accessibilityIdentifier("edit.lefthanded")
                    smallButton(T("Cancel", "إلغاء"), "xmark") { onClose() }
                    Button {
                        Haptics.shared.reward()
                        let key = HUD37.key(size)
                        store.update { $0.settings.hudLayouts[key] = HUD37.encode(items) }
                        onClose()
                    } label: {
                        Label(T("Save", "حفظ"), systemImage: "checkmark").font(Theme.label(14, .bold)).foregroundStyle(.black)
                            .padding(.horizontal, 14).padding(.vertical, 8).background(Capsule().fill(Theme.amberHot))
                    }
                    .accessibilityIdentifier("edit.save")
                }
            }
            .frame(width: 430)
        }
    }

    private func smallButton(_ t: String, _ icon: String, _ a: @escaping () -> Void) -> some View {
        Button(action: { Haptics.shared.ui(); a() }) {
            Label(t, systemImage: icon).font(Theme.label(13, .semibold)).foregroundStyle(Theme.text)
                .padding(.horizontal, 10).padding(.vertical, 8).background(Capsule().fill(Color.white.opacity(0.1)))
        }
    }
}

struct EditorSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var body: some View {
        HStack(spacing: 10) {
            Text(label).font(Theme.label(13, .medium)).foregroundStyle(Theme.dim).frame(width: 78, alignment: .leading)
            Slider(value: $value, in: range).tint(Theme.amber)
            Text("\(Int((value * 100).rounded()))%").font(Theme.number(12)).foregroundStyle(Theme.text).frame(width: 44)
        }
    }
}
