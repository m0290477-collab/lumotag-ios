import SwiftUI
import UIKit

/// Build 14: the first-match how-to-play card, in the plain build-8 style (navy panel, teal title, green button).
struct HowToPlayCard: View {
    var done: () -> Void
    var body: some View {
        let ar = L.lang == .ar
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 10) {
                Text(ar ? "شلون تلعب" : L.tr("HOW TO PLAY")).font(Theme.title(22)).foregroundStyle(Theme.cyan)
                    .frame(maxWidth: .infinity)
                ForEach(HowToPlay.tips) { t in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: t.symbol).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.cyan)
                            .frame(width: 24)
                            .accessibilityHidden(true)
                        Text(ar ? t.ar : L.tr(t.en)).font(Theme.body(13, .semibold)).foregroundStyle(.white.opacity(0.92))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityElement(children: .combine)
                }
                Button(ar ? "فهمت، يلا" : L.tr("Got it")) { done() }
                    .buttonStyle(NeonButtonStyle(color: Theme.lime))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                    .accessibilityIdentifier("howToDone")
            }
            .environment(\.layoutDirection, L.lang.isRTL ? .rightToLeft : .leftToRight)
            .padding(20)
            .frame(maxWidth: 520)
            .background(RoundedRectangle(cornerRadius: 22).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.cyan.opacity(0.35)))
            .padding(24)
        }
        .accessibilityIdentifier("howToCard")
    }
}

/// Build 14: shown instead of a frozen camera when camera access is off (or the camera keeps failing).
struct CameraProblemCard: View {
    var denied: Bool
    var leave: () -> Void
    var body: some View {
        let ar = L.lang == .ar
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: denied ? "camera.fill" : "exclamationmark.triangle.fill").font(.largeTitle)
                    .foregroundStyle(denied ? .white : Theme.amber)
                Text(denied ? L.t("ar.camera.denied")
                            : (ar ? "الكاميرا ما اشتغلت. اطلع وارجع للعبة، وإذا بقت هيج سكّر التطبيق وافتحه من جديد."
                                  : L.tr("The camera could not start. Leave and come back to the match; if it keeps happening, close the app and open it again.")))
                    .multilineTextAlignment(.center).font(Theme.body(15, .semibold)).foregroundStyle(.white)
                    .frame(maxWidth: 440)
                HStack(spacing: 10) {
                    if denied, let u = URL(string: UIApplication.openSettingsURLString) {
                        Button(ar ? "افتح الإعدادات" : L.tr("Open Settings")) { UIApplication.shared.open(u) }
                            .buttonStyle(NeonButtonStyle(color: Theme.lime))
                    }
                    Button(L.t("common.back")) { leave() }.buttonStyle(NeonButtonStyle(color: Theme.magenta, filled: false))
                }
            }
            .padding(24).background(RoundedRectangle(cornerRadius: 22).fill(Theme.panel)).padding(30)
        }
        .accessibilityIdentifier("cameraProblemCard")
    }
}
