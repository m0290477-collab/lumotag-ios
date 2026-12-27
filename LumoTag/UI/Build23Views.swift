import SwiftUI
import UIKit

// MARK: - Build 23: instant fire button

/// A plain UIKit touch surface for FIRE. No gesture recognizer sits between the finger and the game: touchesBegan
/// reports "down" in the same run-loop turn the finger lands (SwiftUI's DragGesture/GestureState path reached the
/// game only after its gesture pass + a view update, and the game then waited for its next AR frame).
/// The finger can slide on the button without stopping fire (the slide is reported as a look drag), a second
/// finger elsewhere (AIM, the other FIRE) works at the same time, and the touch area is a circle of at least 88 pt.
final class FireTouchView: UIView {
    var onDown: (() -> Void)?
    var onUp: (() -> Void)?
    var onDrag: ((CGFloat, CGFloat) -> Void)?
    var minHit: CGFloat = 88
    private weak var active: UITouch?
    private var last: CGPoint = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        isExclusiveTouch = false
        // the SwiftUI wrapper is the accessibility element (keeps the HUD identifiers); taps still land here
        isAccessibilityElement = false
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func point(inside p: CGPoint, with event: UIEvent?) -> Bool {
        let r = max(min(bounds.width, bounds.height), minHit) / 2
        return hypot(p.x - bounds.midX, p.y - bounds.midY) <= r
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard active == nil, let t = touches.first else { return }
        active = t
        last = t.location(in: self)
        onDown?()
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let a = active, touches.contains(a) else { return }
        let p = a.location(in: self)
        onDrag?(p.x - last.x, p.y - last.y)
        last = p
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
    private func finish(_ touches: Set<UITouch>) {
        guard let a = active, touches.contains(a) else { return }
        active = nil
        onUp?()
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        // a pause card / results replaced the button mid-press: never leave the gun firing
        if window == nil, active != nil { active = nil; onUp?() }
    }
}

struct FireTouchPad: UIViewRepresentable {
    var minHit: CGFloat = 88
    var label: String = "Fire"
    var onDown: () -> Void
    var onUp: () -> Void
    var onDrag: ((CGFloat, CGFloat) -> Void)? = nil
    func makeUIView(context: Context) -> FireTouchView {
        let v = FireTouchView(frame: .zero)
        update(v)
        return v
    }
    func updateUIView(_ v: FireTouchView, context: Context) { update(v) }
    private func update(_ v: FireTouchView) {
        v.minHit = minHit
        v.onDown = onDown
        v.onUp = onUp
        v.onDrag = onDrag
    }
}

/// Press / release surface for any HUD control that needs instant down/up (FIRE, hold-to-aim).
struct InstantPress<Label: View>: View {
    var minHit: CGFloat = 88
    var a11y: String
    var onChange: (Bool) -> Void
    var onDrag: ((CGFloat, CGFloat) -> Void)? = nil
    @ViewBuilder var label: (Bool) -> Label
    @State private var down = false
    var body: some View {
        ZStack {
            label(down)
            FireTouchPad(minHit: minHit, label: a11y,
                         onDown: { down = true; onChange(true) },
                         onUp: { down = false; onChange(false) },
                         onDrag: onDrag)
        }
        .frame(minWidth: minHit, minHeight: minHit)
        .contentShape(Circle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(a11y)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onChange(true); onChange(false) }
        .onDisappear { if down { down = false; onChange(false) } }
    }
}

// MARK: - Range finder + zoom chip

struct RangeReadout: View {
    var text: String?
    var body: some View {
        if let t = text {
            Text(t)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(Color.black.opacity(0.45)))
                .offset(y: 34)
                .allowsHitTesting(false)
                .accessibilityIdentifier("rangeReadout")
        }
    }
}

/// Zoom chip beside AIM: shows the current step (1x / 2x / 4x / 8x) and cycles it.
struct ZoomChip: View {
    var step: Double
    var aiming: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(ScopeZoom.label(step))
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(aiming ? Theme.cyan : .white.opacity(0.85))
                .frame(width: 44, height: 30)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.black.opacity(0.45)))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder((aiming ? Theme.cyan : Color.white).opacity(0.5)))
        }
        .frame(minWidth: 48, minHeight: 44)
        .accessibilityIdentifier("zoomChip")
        .accessibilityLabel(L.lang == .ar ? "التقريب \(ScopeZoom.label(step))" : "Zoom \(ScopeZoom.label(step))")
    }
}

/// Scope extras: zoom label + mil range ticks (lens only).
struct ScopeMarks: View {
    var step: Double
    var range: String?
    var body: some View {
        GeometryReader { g in
            let d = min(g.size.width, g.size.height) * ScopeLens.radiusFraction * 2
            let cx = g.size.width / 2, cy = g.size.height / 2
            ZStack {
                ForEach(1..<6) { i in
                    Capsule().fill(Color.black.opacity(0.8)).frame(width: i % 2 == 0 ? 12 : 7, height: 1.2)
                        .position(x: cx, y: cy + CGFloat(i) * d * 0.045)
                }
                ForEach([-2, -1, 1, 2], id: \.self) { i in
                    Capsule().fill(Color.black.opacity(0.8)).frame(width: 1.2, height: 7)
                        .position(x: cx + CGFloat(i) * d * 0.06, y: cy)
                }
                Text(ScopeZoom.label(step) + (range.map { "  ·  " + $0 } ?? ""))
                    .font(.system(size: 12, weight: .heavy, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Theme.cyan)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                    .position(x: cx, y: cy + d / 2 + 22)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
