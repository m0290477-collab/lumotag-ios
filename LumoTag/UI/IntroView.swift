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
        // Build 21: the first frame is the launch screen exactly (same backdrop picture, same round emblem, same size,
        // same centre), so there is no jump from the system launch screen into the splash. Then the emblem lifts and
        // the title appears under it.
        let titleShown = phase >= 2
        ZStack {
            // build 22: the picture fills the whole screen edge to edge (a thin darker strip showed on the right)
            GeometryReader { g in
                Image("LaunchBackdrop").resizable().scaledToFill()
                    .frame(width: g.size.width + 2, height: g.size.height + 2).position(x: g.size.width / 2, y: g.size.height / 2).clipped()
            }
            .ignoresSafeArea()
            // horizon grid rising
            BlueBackdrop().opacity(phase >= 3 ? 0.55 : 0).ignoresSafeArea()
            // light pulse behind the emblem
            Circle().fill(RadialGradient(colors: [Theme.cyan.opacity(phase >= 1 ? 0.35 : 0), .clear], center: .center, startRadius: 0, endRadius: 170))
                .frame(width: 340, height: 340)
                .offset(y: titleShown ? -Self.lift : 0)
                .allowsHitTesting(false)
            LumoEmblem(canvas: Self.emblemCanvas)
                .scaleEffect(phase == 1 ? 1.05 : 1)
                .offset(y: titleShown ? -Self.lift : 0)
            VStack(spacing: 10) {
                ZStack {
                    Text(title)
                        .font(Theme.display(52)).minimumScaleFactor(0.5).lineLimit(1)
                        .tracking(ArabicText.tracking(phase >= 2 ? 4 : 30, for: title))
                        .foregroundStyle(LinearGradient(colors: [.white, Theme.cyan], startPoint: .top, endPoint: .bottom))
                        .shadow(color: Theme.cyan.opacity(0.9), radius: 18)
                    // specular light sweep across the title
                    Text(title)
                        .font(Theme.display(52)).minimumScaleFactor(0.5).lineLimit(1)
                        .tracking(ArabicText.tracking(phase >= 2 ? 4 : 30, for: title))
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
                .opacity(titleShown ? 1 : 0)
                .scaleEffect(titleShown ? 1 : 1.25)
                // build 19: no letter spacing on Arabic (it breaks the joined letters), brighter
                Text(subtitle)
                    .font(Theme.body(17, .heavy)).tracking(ArabicText.tracking(4, for: subtitle))
                    .foregroundStyle(Color(hex: 0xFFD27A))
                    .shadow(color: .black.opacity(0.6), radius: 4)
                    .opacity(phase >= 3 ? 1 : 0)
                    .offset(y: phase >= 3 ? 0 : 12)
            }
            .offset(y: Self.titleOffset)
            Color.white.opacity(flash ? 0.3 : 0).ignoresSafeArea().allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .ignoresSafeArea()
        .environment(\.layoutDirection, .leftToRight)
        .task { await run() }
        .accessibilityIdentifier("intro")
    }

    /// Same as LaunchScreen.storyboard: a 180 pt emblem picture (140 pt medallion + glow) at the centre.
    static let emblemCanvas: CGFloat = 180
    /// How far the emblem lifts when the title comes in, and where the title block sits under it.
    static let lift: CGFloat = 52
    static let titleOffset: CGFloat = 84

    /// Build 19: the current brand (was the old "LUMO TAG").
    private var title: String { L.lang == .ar ? Brand.nameAR : Brand.shortEN.uppercased() }
    private var subtitle: String { L.lang == .ar ? "لعبة ضوء بالواقع المعزز" : L.tr("LIGHT STRIKE · AR") }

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
