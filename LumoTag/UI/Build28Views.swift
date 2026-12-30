import SwiftUI

// Build 28 in-match views: sci-fi scope per weapon, Leave / Stay confirm, direction callouts with arrows and edge
// glows, the first-time callout training, the kill-streak ability meter + activation flash and the emote wheel.

// MARK: - Scope (owner: "aiming shows nothing") — every weapon gets a real scope view, its lens style varies

enum ScopeStyle28: Int { case chevron, ring, triangle, cross }

extension ScopeStyle28 {
    static func of(_ a: Archetype27) -> ScopeStyle28 {
        switch a {
        case .railgun, .bow: return .cross
        case .plasma, .gravity, .smart: return .ring
        case .beam, .cryo, .stun: return .triangle
        default: return .chevron
        }
    }
}

struct SciFiScope28: View {
    var lens: Bool
    var accent: Color
    var style: ScopeStyle28
    var zoom: Double
    var range: String?
    @State private var spin = false

    var body: some View {
        GeometryReader { g in
            let d = min(g.size.width, g.size.height) * (lens ? ScopeLens.radiusFraction * 2 : 0.9)
            let cx = g.size.width / 2, cy = g.size.height / 2
            ZStack {
                // vignette outside the lens (the camera picture itself is never processed)
                Rectangle().fill(RadialGradient(colors: [.clear, Color(hex: 0x01040E).opacity(lens ? 0.55 : 0.94)], center: .center, startRadius: d * 0.5, endRadius: d * 0.5 + 60))
                    .mask(Rectangle().overlay(Circle().frame(width: d, height: d).position(x: cx, y: cy).blendMode(.destinationOut)).compositingGroup())
                // glass rim
                Circle().strokeBorder(RadialGradient(colors: [.clear, accent.opacity(0.32)], center: .center, startRadius: d * 0.34, endRadius: d * 0.5), lineWidth: d * 0.16)
                    .frame(width: d, height: d).position(x: cx, y: cy)
                Circle().strokeBorder(accent.opacity(0.95), lineWidth: 2.2).frame(width: d + 4, height: d + 4).position(x: cx, y: cy)
                    .shadow(color: accent, radius: 7)
                // rotating outer tick ring
                ZStack {
                    ForEach(0..<36, id: \.self) { i in
                        Capsule().fill(accent.opacity(i % 3 == 0 ? 0.95 : 0.4))
                            .frame(width: 1.6, height: i % 9 == 0 ? 14 : (i % 3 == 0 ? 8 : 4))
                            .offset(y: -(d / 2 + 12))
                            .rotationEffect(.degrees(Double(i) * 10))
                    }
                }
                .rotationEffect(.degrees(spin ? 360 : 0))
                .animation(.linear(duration: 24).repeatForever(autoreverses: false), value: spin)
                .position(x: cx, y: cy)
                reticle(d: d).position(x: cx, y: cy)
                // readouts: zoom + range under the lens, a heading strip above it
                HStack(spacing: 10) {
                    Text(ScopeZoom.label(zoom)).foregroundStyle(accent)
                    if let r = range { Text(r).foregroundStyle(.white) }
                }
                .font(.system(size: 12, weight: .bold, design: .default)).monospacedDigit()
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.6)))
                .overlay(Capsule().strokeBorder(accent.opacity(0.6)))
                .environment(\.layoutDirection, .leftToRight)
                .position(x: cx, y: cy + d / 2 + 26)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear { spin = true }
        .accessibilityIdentifier("scope28")
    }

    @ViewBuilder private func reticle(d: CGFloat) -> some View {
        let w = d * 0.12
        ZStack {
            switch style {
            case .chevron:
                ForEach(0..<4, id: \.self) { i in
                    Path { p in p.move(to: CGPoint(x: -7, y: -w)); p.addLine(to: CGPoint(x: 0, y: -w + 7)); p.addLine(to: CGPoint(x: 7, y: -w)) }
                        .stroke(accent, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                        .rotationEffect(.degrees(Double(i) * 90))
                }
            case .ring:
                Circle().stroke(accent, lineWidth: 2).frame(width: w * 1.6, height: w * 1.6)
                Circle().stroke(accent.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 4])).frame(width: w * 2.6, height: w * 2.6)
            case .triangle:
                Path { p in p.move(to: CGPoint(x: 0, y: -w)); p.addLine(to: CGPoint(x: w * 0.87, y: w * 0.5)); p.addLine(to: CGPoint(x: -w * 0.87, y: w * 0.5)); p.closeSubpath() }
                    .stroke(accent, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            case .cross:
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(accent).frame(width: 2, height: w * 1.4).offset(y: -w * 1.3).rotationEffect(.degrees(Double(i) * 90))
                }
                ForEach(1..<5, id: \.self) { i in
                    Capsule().fill(accent.opacity(0.8)).frame(width: i % 2 == 0 ? 10 : 6, height: 1.5).offset(y: CGFloat(i) * d * 0.05 + 6)
                }
            }
            Circle().fill(Color(hex: 0xF0D592)).frame(width: 4.5, height: 4.5).shadow(color: Color(hex: 0xD4AF5A), radius: 4)
        }
        .shadow(color: accent.opacity(0.9), radius: 3)
    }
}

// MARK: - Leave / Stay (only in a match)

struct LeaveConfirm28: View {
    var leave: () -> Void
    var stay: () -> Void
    var body: some View {
        let ar = L.lang == .ar
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "door.left.hand.open").font(.system(size: 28, weight: .semibold)).foregroundStyle(Theme.amber)
                Text(ar ? "تطلع من الجولة؟" : L.tr("Leave the match?")).font(Theme.title(22)).foregroundStyle(Color(hex: Obsidian33.goldHi))
                Text(ar ? "اللي كسبته لهسه ينحفظ، بس الجولة تخلص." : L.tr("What you earned so far is kept, but this match ends."))
                    .font(Theme.body(12, .semibold)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
                HStack(spacing: 12) {
                    Button { Haptics.shared.tap(); stay() } label: {
                        // build 33: Stay is the gold primary plate, Leave a quiet hairline (b28: lime / magenta capsules)
                        Text(ar ? "ابقى" : L.tr("Stay")).font(Obsidian33.serif(15, .semibold)).textCase(.uppercase).goldText33()
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .background(GoldPlateBackground33())
                    }
                    .accessibilityIdentifier("stayButton")
                    Button { Haptics.shared.warning(); leave() } label: {
                        Text(ar ? "اطلع" : L.tr("Leave")).font(Theme.body(15, .semibold)).frame(maxWidth: .infinity).frame(height: 44)
                            .background(ChamferRect33(cut: 5).strokeBorder(Obsidian33.line, lineWidth: 1)).foregroundStyle(Theme.text)
                    }
                    .accessibilityIdentifier("confirmLeave")
                }
            }
            .padding(22)
            .frame(maxWidth: 340)
            .background(ObsidianPanel33(emphasis: true))
        }
        .accessibilityIdentifier("leaveConfirm")
    }
}

// MARK: - Direction callouts: banner + animated arrow, edge glows towards off-screen enemies, radar ping

struct CalloutLayer28: View {
    var callout: Callout28?
    var calloutID: Int
    var threats: [ThreatArrow28]
    var body: some View {
        GeometryReader { g in
            ZStack {
                ForEach(threats) { t in EdgeGlow28(angle: t.angle, near: t.near, size: g.size) }
                if let c = callout {
                    CalloutBanner28(callout: c)
                        .id(calloutID)
                        .position(x: g.size.width / 2, y: g.size.height * 0.3)
                        .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: calloutID)
        .accessibilityIdentifier("callouts28")
    }
}

struct CalloutBanner28: View {
    var callout: Callout28
    @State private var pulse = false
    var body: some View {
        let red = callout == .behind
        let tint = red ? Color(hex: 0xFF3B4A) : (callout == .forward ? Theme.lime : Color(hex: 0xFFB547))
        VStack(spacing: 6) {
            ZStack {
                // radar ping rings
                ForEach(0..<2, id: \.self) { i in
                    Circle().stroke(tint.opacity(pulse ? 0 : 0.8), lineWidth: 2)
                        .frame(width: pulse ? 86 : 30, height: pulse ? 86 : 30)
                        .animation(.easeOut(duration: 1.1).repeatForever(autoreverses: false).delay(Double(i) * 0.5), value: pulse)
                }
                Circle().fill(Color.black.opacity(0.5)).frame(width: 46, height: 46)
                Image(systemName: "arrow.up").font(.system(size: 24, weight: .bold)).foregroundStyle(tint)
                    .rotationEffect(.degrees(callout.arrowDegrees))
                    .offset(y: pulse ? -3 : 3)
                    .animation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true), value: pulse)
                    .shadow(color: tint, radius: 6)
            }
            .frame(width: 90, height: 90)
            Text(callout.text).font(.system(size: 15, weight: .bold, design: .default)).foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(Capsule().fill(tint.opacity(0.85)))
                .shadow(color: tint.opacity(0.8), radius: 8)
        }
        .onAppear { pulse = true }
    }
}

/// A glowing wedge on the screen edge pointing at an enemy you can't see (pulses faster when it is close).
struct EdgeGlow28: View {
    var angle: Double
    var near: Bool
    var size: CGSize
    @State private var on = false
    var body: some View {
        let behind = abs(angle) > 2.2
        let right = angle > 0
        let c = near || behind ? Color(hex: 0xFF3B4A) : Color(hex: 0xFFB547)
        let y = behind ? size.height - 20 : size.height * (0.5 - 0.25 * CGFloat(cos(angle)))
        let x = behind ? size.width / 2 + CGFloat(sin(angle)) * size.width * 0.3 : (right ? size.width - 18 : 18)
        ZStack {
            Ellipse().fill(RadialGradient(colors: [c.opacity(on ? 0.55 : 0.25), .clear], center: .center, startRadius: 2, endRadius: 70))
                .frame(width: behind ? 220 : 90, height: behind ? 90 : 200)
            Image(systemName: behind ? "chevron.compact.down" : (right ? "chevron.right" : "chevron.left"))
                .font(.system(size: 26, weight: .bold)).foregroundStyle(c)
                .offset(x: behind ? 0 : (right ? (on ? 4 : -2) : (on ? -4 : 2)), y: behind ? (on ? 4 : -2) : 0)
                .shadow(color: c, radius: 6)
        }
        .position(x: x, y: y)
        .onAppear { withAnimation(.easeInOut(duration: near ? 0.3 : 0.6).repeatForever(autoreverses: true)) { on = true } }
    }
}

// MARK: - First-time callout training (short, timed, with voice)

struct Training28Card: View {
    var done: () -> Void
    @State private var step = 0
    @State private var timer: Timer?
    var body: some View {
        let ar = L.lang == .ar
        let s = Training28.steps[min(step, Training28.steps.count - 1)]
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            if s.callout != .forward {
                GeometryReader { g in
                    EdgeGlow28(angle: s.callout == .behind ? .pi : (s.callout == .right ? 1.4 : -1.4), near: s.callout == .behind, size: g.size)
                }
                .ignoresSafeArea()
            }
            VStack(spacing: 10) {
                Text(ar ? "تدريب سريع" : L.tr("QUICK TRAINING")).font(Theme.body(11, .black)).foregroundStyle(Theme.cyan)
                CalloutBanner28(callout: s.callout).id(step)
                Text(ar ? s.hintAR : s.hintEN).font(Theme.body(13, .semibold)).foregroundStyle(.white).multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
                HStack(spacing: 6) {
                    ForEach(0..<Training28.steps.count, id: \.self) { i in
                        Capsule().fill(i <= step ? Theme.cyan : Color.white.opacity(0.2)).frame(width: 22, height: 4)
                    }
                }
                Button(ar ? "تخطّي" : L.tr("Skip")) { finish() }
                    .font(Theme.body(12, .heavy)).foregroundStyle(Theme.dim)
                    .accessibilityIdentifier("trainingSkip")
            }
            .padding(18)
            .background(ChamferRect33(cut: 4.8).fill(Theme.bg.opacity(0.85)))
        }
        .onAppear { speak(); schedule() }
        .onDisappear { timer?.invalidate() }
        .accessibilityIdentifier("training28")
    }

    private func speak() {
        let s = Training28.steps[min(step, Training28.steps.count - 1)]
        SFX.shared.play(.calloutPing, volume: 0.7)
        CalloutVoice28.shared.say(s.callout.spoken, arabic: L.lang == .ar)
    }

    private func schedule() {
        guard !SnapshotEnv.active else { return }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: Training28.stepSeconds, repeats: true) { _ in
            DispatchQueue.main.async {
                if step + 1 >= Training28.steps.count { finish() } else { step += 1; speak() }
            }
        }
    }

    private func finish() { timer?.invalidate(); timer = nil; done() }
}

// MARK: - Kill-streak ability meter + activation flash

struct AbilityMeter28: View {
    var b: HUD28
    var size: CGFloat
    @State private var glow = false
    var body: some View {
        let a = b.ability
        let tint = a.map { Color(hex: $0.hex) } ?? (b.streakFrac >= 1 ? Theme.lime : Color(hex: 0xFFE14A))
        ZStack {
            Circle().fill(Color.black.opacity(0.42))
            Circle().stroke(Color.white.opacity(0.15), lineWidth: 3)
            Circle().trim(from: 0, to: CGFloat(a != nil ? b.abilityFrac : b.streakFrac))
                .stroke(tint, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: tint, radius: a != nil ? 6 : 2)
            if let a {
                VStack(spacing: 0) {
                    Image(systemName: a.symbol).font(.system(size: size * 0.32, weight: .bold)).foregroundStyle(tint)
                    Text("\(b.abilityLeft)").font(.system(size: size * 0.22, weight: .bold, design: .default)).monospacedDigit().foregroundStyle(.white)
                }
                .scaleEffect(glow ? 1.08 : 0.95)
                .animation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true), value: glow)
                .onAppear { glow = true }
            } else {
                VStack(spacing: 0) {
                    Image(systemName: "bolt.fill").font(.system(size: size * 0.26, weight: .bold)).foregroundStyle(tint.opacity(0.9))
                    Text("\(b.kills)/\(KillStreak28.every)").font(.system(size: size * 0.2, weight: .bold, design: .default)).monospacedDigit().foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityIdentifier("abilityMeter")
        .accessibilityLabel(a?.name ?? "\(b.kills)/\(KillStreak28.every)")
    }
}

/// Full-screen cinematic flash when a super power starts: colour wash, light rays, big icon and name.
struct AbilityActivation28: View {
    var ability: Ability28
    var key: Int
    @State private var t: CGFloat = 0
    var body: some View {
        let c = Color(hex: ability.hex)
        ZStack {
            RadialGradient(colors: [c.opacity(0.0), c.opacity(0.45 * (1 - t))], center: .center, startRadius: 60, endRadius: 520)
            ForEach(0..<12, id: \.self) { i in
                Capsule().fill(LinearGradient(colors: [c.opacity(0.9 * (1 - t)), .clear], startPoint: .bottom, endPoint: .top))
                    .frame(width: 4, height: 120 + 260 * t)
                    .offset(y: -(80 + 200 * t))
                    .rotationEffect(.degrees(Double(i) * 30))
            }
            VStack(spacing: 4) {
                Image(systemName: ability.symbol).font(.system(size: CGFloat(AbilityCall31.symbolSize), weight: .bold)).foregroundStyle(c)
                    .shadow(color: c, radius: 12)
                Text(ability.name).font(Obsidian33.serif(24, .semibold)).foregroundStyle(.white)
                    .shadow(color: c, radius: 10)
                Text(ability.line).font(Theme.body(12, .bold)).foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Capsule().fill(Color.black.opacity(0.35)))
            }
            .scaleEffect(0.7 + 0.4 * min(1, t * 3))
            // build 31: under the crosshair, never on it (it hid the aim point for 1.4 s at the moment you need it)
            .offset(y: CGFloat(AbilityCall31.offsetY))
            .opacity(Double(t < 0.75 ? 1 : (1 - t) * 4))
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .id(key)
        .onAppear {
            t = 0
            withAnimation(.easeOut(duration: 1.4)) { t = 1 }
        }
        .accessibilityIdentifier("abilityActivation")
    }
}

// MARK: - Emote button + wheel

struct EmoteButton28: View {
    var size: CGFloat
    var open: () -> Void
    var body: some View {
        Button { Haptics.shared.tap(); open() } label: {
            ZStack {
                Circle().fill(Color.black.opacity(0.4))
                Circle().strokeBorder(Color(hex: 0xFFC13D).opacity(0.8), lineWidth: 1.5)
                Image(systemName: "face.smiling.inverse").font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(Color(hex: 0xFFC13D))
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(.plain)
        .frame(minWidth: 44, minHeight: 44)
        .accessibilityIdentifier("emoteButton")
        .accessibilityLabel(L.lang == .ar ? "حركات" : L.tr("Emotes"))
    }
}

struct EmoteWheel28: View {
    var emotes: [Emote28]
    var pick: (Emote28) -> Void
    var close: () -> Void
    @State private var shown = false
    var body: some View {
        let n = max(1, emotes.count)
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea().onTapGesture { close() }
            ZStack {
                Circle().fill(Theme.bg.opacity(0.82)).frame(width: 236, height: 236)
                Circle().strokeBorder(Color(hex: 0xFFC13D).opacity(0.6), lineWidth: 1.5).frame(width: 236, height: 236)
                Text(L.lang == .ar ? "حركات" : L.tr("EMOTES")).font(Theme.body(11, .black)).foregroundStyle(Color(hex: 0xFFC13D))
                ForEach(Array(emotes.enumerated()), id: \.element) { i, e in
                    let a = Double(i) / Double(n) * 2 * .pi - .pi / 2
                    Button { Haptics.shared.tap(); pick(e) } label: {
                        VStack(spacing: 2) {
                            Image(systemName: e.symbol).font(.system(size: 20, weight: .bold))
                            Text(e.name).font(Theme.body(9, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(.white)
                        .frame(width: 70, height: 58)
                        .background(ChamferRect33(cut: 3.6).fill(Color.white.opacity(0.1)))
                        .overlay(ChamferRect33(cut: 3.6).strokeBorder(Color(hex: 0xFFC13D).opacity(0.5)))
                    }
                    .buttonStyle(.plain)
                    .offset(x: shown ? CGFloat(cos(a)) * 80 : 0, y: shown ? CGFloat(sin(a)) * 80 : 0)
                    .accessibilityIdentifier("emote_\(e.rawValue)")
                }
            }
            .scaleEffect(shown ? 1 : 0.4)
            .opacity(shown ? 1 : 0)
        }
        .environment(\.layoutDirection, .leftToRight)
        .onAppear { withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) { shown = true } }
        .accessibilityIdentifier("emoteWheel")
    }
}
