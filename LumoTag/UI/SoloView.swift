import AVFoundation
import SwiftUI

struct SoloView: View {
    let kind: SoloGame.Kind
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    @StateObject private var game: SoloGameBox = SoloGameBox()
    @State private var cameraDenied = false

    var body: some View {
        ZStack {
            if let g = game.game {
                SoloStage(game: g, lefty: store.profile.settings.lefty, onExit: { g.stop(); dismiss() }, onAgain: restart)
            } else {
                Color.black.ignoresSafeArea()
            }
            if cameraDenied {
                VStack(spacing: 16) {
                    Image(systemName: "camera.fill").font(.largeTitle)
                    Text(L.t("ar.camera.denied")).multilineTextAlignment(.center).font(Theme.body(16))
                    Button(L.t("common.back")) { dismiss() }.buttonStyle(NeonButtonStyle())
                }
                .padding(30).background(RoundedRectangle(cornerRadius: 24).fill(Theme.panel)).padding(30)
            }
        }
        .onAppear {
            if AVCaptureDevice.authorizationStatus(for: .video) == .denied && ArenaCore.arAvailable { cameraDenied = true }
            restart()
        }
        .onDisappear { game.game?.stop() }
    }

    private func restart() {
        game.game?.stop()
        let g = SoloGame(kind: kind, store: store)
        game.game = g
        g.start()
    }
}

final class SoloGameBox: ObservableObject { @Published var game: SoloGame? }

private struct SoloStage: View {
    @ObservedObject var game: SoloGame
    var lefty: Bool
    var onExit: () -> Void
    var onAgain: () -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var focusDown = false
    @State private var lastDrag: CGSize = .zero

    var body: some View {
        let hud = game.hud
        let color = BeamColor.by(store.profile.colorID).color
        ZStack {
            ARContainer(view: game.core.view)
                .ignoresSafeArea()
                .gesture(DragGesture().onChanged { v in
                    game.look(dx: Float(v.translation.width - lastDrag.width), dy: Float(v.translation.height - lastDrag.height))
                    lastDrag = v.translation
                }.onEnded { _ in lastDrag = .zero }, including: game.core.isAR ? .none : .all)
                .accessibilityIdentifier("arena")

            HurtFlash(pulse: hud.hurtPulse)
            Reticle(locked: hud.onTarget, focus: focusDown, color: color, pulse: hud.hitPulse)

            VStack {
                // top bar
                HStack(alignment: .top) {
                    if game.kind == .solo {
                        ShieldBar(value: hud.shield, max: hud.maxShield, color: Theme.cyan)
                    } else {
                        Label("\(hud.timeLeft)s", systemImage: "timer").font(Theme.title(20))
                            .accessibilityIdentifier("practiceTimer")
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        if game.kind == .solo {
                            Text(L.f("solo.wave", max(1, hud.wave))).font(Theme.title(18))
                                .accessibilityIdentifier("waveLabel")
                            Text(L.f("solo.score", hud.score)).font(Theme.body(14, .bold)).foregroundStyle(Theme.amber)
                        } else {
                            Text(L.f("practice.score", hud.rings)).font(Theme.title(18))
                        }
                    }
                    CircleIconButton(symbol: "pause.fill") { game.setPaused(true) }
                        .accessibilityIdentifier("pauseButton")
                }
                .padding(.horizontal, 16).padding(.top, 12)

                if let boss = hud.bossName {
                    VStack(spacing: 4) {
                        Text(boss).font(Theme.body(13, .heavy)).foregroundStyle(Theme.magenta)
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.15))
                                Capsule().fill(Theme.magenta).frame(width: g.size.width * hud.bossFrac).shadow(color: Theme.magenta, radius: 6)
                            }
                        }
                        .frame(height: 8)
                    }
                    .padding(.horizontal, 40).padding(.top, 6)
                }
                if let t = hud.tracking {
                    PillLabel(text: t, color: Theme.amber).padding(.top, 8)
                }
                if !game.core.isAR {
                    Text(L.t("common.preview")).font(Theme.body(12, .medium)).foregroundStyle(Theme.dim)
                        .padding(8).background(Capsule().fill(Color.black.opacity(0.4))).padding(.top, 6)
                        .accessibilityIdentifier("previewNote")
                }
                Spacer()
                if let b = hud.banner {
                    Text(b).font(Theme.title(34)).foregroundStyle(Theme.gradient)
                        .shadow(color: Theme.cyan.opacity(0.8), radius: 12)
                        .transition(.scale.combined(with: .opacity))
                        .accessibilityIdentifier("banner")
                }
                Spacer()
                // controls
                HStack(alignment: .bottom) {
                    if lefty { fire(hud: hud, color: color); Spacer(); focusButton } else { focusButton; Spacer(); fire(hud: hud, color: color) }
                }
                .environment(\.layoutDirection, .leftToRight)
                .padding(.horizontal, 22).padding(.bottom, 26)
            }

            if !hud.perkOffer.isEmpty { perkPicker(hud.perkOffer) }
            if hud.paused { pauseMenu }
            if hud.over { overCard(hud) }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: hud.banner)
        .onDisappear { game.trigger = false }
    }

    private var focusButton: some View {
        HoldButton(onChange: { down in focusDown = down; game.focus = down; if down { Haptics.shared.tap() } }) { pressed in
            ZStack {
                Circle().fill(Color.black.opacity(0.45))
                Circle().strokeBorder(Theme.violet, lineWidth: 2)
                VStack(spacing: 2) {
                    Image(systemName: "scope").font(.system(size: 20, weight: .bold))
                    Text(L.t("match.focus")).font(Theme.body(10, .heavy))
                }
                .foregroundStyle(Theme.violet)
            }
            .frame(width: 70, height: 70)
            .scaleEffect(pressed ? 0.92 : 1)
        }
        .accessibilityIdentifier("focusButton")
    }

    private func fire(hud: SoloGame.HUD, color: Color) -> some View {
        HoldButton(onChange: { game.trigger = $0 }) { pressed in
            FireButtonFace(pressed: pressed, heat: hud.heat, overheated: hud.overheated, color: color)
        }
        .accessibilityIdentifier("fireButton")
    }

    private func perkPicker(_ offer: [SoloPerk]) -> some View {
        VStack(spacing: 14) {
            Text(L.t("solo.pick")).font(Theme.title(24)).foregroundStyle(Theme.gradient)
            ForEach(offer) { p in
                Button { game.pick(p) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: p.symbol).font(.title2).foregroundStyle(Theme.lime).frame(width: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name).font(Theme.body(17, .heavy)).foregroundStyle(.white)
                            Text(p.detail).font(Theme.body(13, .medium)).foregroundStyle(Theme.dim)
                        }
                        Spacer()
                        if game.engine.level(p) > 0 { PillLabel(text: "×\(game.engine.level(p) + 1)", color: Theme.amber) }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.07)))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.lime.opacity(0.5)))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("perk_\(p.rawValue)")
            }
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 28).fill(Theme.bg.opacity(0.92)))
        .padding(20)
    }

    private var pauseMenu: some View {
        VStack(spacing: 14) {
            Text(L.t("solo.pause")).font(Theme.title(28))
            Button(L.t("solo.resume")) { game.setPaused(false) }.buttonStyle(NeonButtonStyle(color: Theme.lime))
                .accessibilityIdentifier("resumeButton")
            Button(L.t("common.leave")) { onExit() }.buttonStyle(NeonButtonStyle(color: Theme.magenta, filled: false))
                .accessibilityIdentifier("leaveButton")
        }
        .padding(24)
        .frame(maxWidth: 320)
        .background(RoundedRectangle(cornerRadius: 28).fill(Theme.bg.opacity(0.94)))
    }

    private func overCard(_ hud: SoloGame.HUD) -> some View {
        VStack(spacing: 12) {
            Text(game.kind == .solo ? L.t("solo.over") : L.t("home.practice")).font(Theme.title(30)).foregroundStyle(Theme.gradient)
            if game.kind == .solo {
                Text(L.f("solo.wave", hud.wave)).font(Theme.title(22))
                Text(L.f("solo.score", hud.score)).font(Theme.body(17, .bold)).foregroundStyle(Theme.amber)
                Text(L.f("solo.best", store.profile.stats.bestWave)).font(Theme.body(14)).foregroundStyle(Theme.dim)
            } else {
                Text(L.f("practice.score", hud.rings)).font(Theme.title(22))
            }
            if let a = game.award {
                HStack(spacing: 14) {
                    PillLabel(text: L.f("match.xp", a.xp), color: Theme.violet)
                    PillLabel(text: L.f("match.sparks", a.sparks), color: Theme.amber)
                    if a.caches > 0 { PillLabel(text: "📦 ×\(a.caches)", color: Theme.magenta) }
                }
            }
            Button(L.t("solo.again")) { onAgain() }.buttonStyle(NeonButtonStyle(color: Theme.lime))
                .accessibilityIdentifier("againButton")
            Button(L.t("solo.home")) { onExit() }.buttonStyle(NeonButtonStyle(color: Theme.cyan, filled: false))
                .accessibilityIdentifier("homeButton")
        }
        .padding(24)
        .frame(maxWidth: 340)
        .background(RoundedRectangle(cornerRadius: 28).fill(Theme.bg.opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(Theme.gradient, lineWidth: 1.2))
        .accessibilityIdentifier("overCard")
    }
}
