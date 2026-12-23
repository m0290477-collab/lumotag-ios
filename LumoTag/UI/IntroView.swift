import SwiftUI

/// Cinematic opening: darkness, a light sweep and impact reveal the Lumo Tag mark and title, then a tagline,
/// then it opens into the menu. First launch plays the full version; later launches a short one. Tap to skip.
struct IntroView: View {
    var long: Bool
    var done: () -> Void
    @State private var phase = 0
    @State private var sweep: CGFloat = -1.2
    @State private var flash = false
    @State private var finished = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            // light pools
            RadialGradient(colors: [Color(hex: 0x1648F0).opacity(phase >= 1 ? 0.55 : 0), .clear], center: .center, startRadius: 0, endRadius: 520)
                .ignoresSafeArea()
            // horizon grid rising
            BlueBackdrop().opacity(phase >= 3 ? 0.55 : 0).ignoresSafeArea()
            VStack(spacing: 14) {
                LumoMark(size: 110)
                    .scaleEffect(phase >= 1 ? 1 : 0.2)
                    .opacity(phase >= 1 ? 1 : 0)
                    .shadow(color: Theme.cyan.opacity(0.8), radius: 30)
                ZStack {
                    Text("LUMO TAG")
                        .font(.system(size: 64, weight: .black, design: .rounded)).italic()
                        .tracking(phase >= 2 ? 6 : 40)
                        .foregroundStyle(LinearGradient(colors: [.white, Theme.cyan], startPoint: .top, endPoint: .bottom))
                        .shadow(color: Theme.cyan.opacity(0.9), radius: 18)
                    // specular light sweep across the title
                    Text("LUMO TAG")
                        .font(.system(size: 64, weight: .black, design: .rounded)).italic()
                        .tracking(phase >= 2 ? 6 : 40)
                        .foregroundStyle(.white)
                        .mask(
                            GeometryReader { g in
                                LinearGradient(colors: [.clear, .white, .clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: g.size.width * 0.35)
                                    .offset(x: sweep * g.size.width)
                            }
                        )
                        .blendMode(.screen)
                }
                .opacity(phase >= 2 ? 1 : 0)
                .scaleEffect(phase >= 2 ? 1 : 1.25)
                Text(L.lang == .ar ? "حفلة الضوء بالواقع المعزز" : "AR LIGHT PARTY")
                    .font(Theme.body(16, .heavy)).tracking(5)
                    .foregroundStyle(Theme.amber)
                    .opacity(phase >= 3 ? 1 : 0)
                    .offset(y: phase >= 3 ? 0 : 12)
            }
            Color.white.opacity(flash ? 0.85 : 0).ignoresSafeArea().allowsHitTesting(false)
            CinematicOverlay()
            Letterbox(on: phase < 4)
        }
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .environment(\.layoutDirection, .leftToRight)
        .task { await run() }
        .accessibilityIdentifier("intro")
    }

    private func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }

    private func run() async {
        if AppEnv.uiTest { finish(); return }
        let k = long ? 1.0 : 0.55
        await wait(0.25 * k)
        SFX.shared.play(.introHit)
        Haptics.shared.heavy()
        withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { phase = 1 }
        await wait(0.55 * k)
        withAnimation(.easeOut(duration: 0.08)) { flash = true }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { phase = 2 }
        withAnimation(.easeIn(duration: 0.4).delay(0.08)) { flash = false }
        withAnimation(.easeInOut(duration: 0.9)) { sweep = 1.2 }
        await wait(0.8 * k)
        SFX.shared.play(.whoosh, volume: 0.6)
        withAnimation(.easeOut(duration: 0.5)) { phase = 3 }
        await wait((long ? 1.3 : 0.6))
        withAnimation(.easeInOut(duration: 0.35)) { phase = 4 }
        await wait(0.3)
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        done()
    }
}
