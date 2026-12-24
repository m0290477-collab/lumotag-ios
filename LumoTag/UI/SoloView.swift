import AVFoundation
import SwiftUI

struct SoloView: View {
    let kind: SoloGame.Kind
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    @StateObject private var game: SoloGameBox = SoloGameBox()
    @State private var cameraDenied = false
    @State private var loading = true

    var body: some View {
        ZStack {
            if let g = game.game {
                SoloStage(game: g, lefty: store.profile.settings.lefty, onExit: { g.stop(); OnlineSession.current?.leave(); Music.shared.play(.menu); dismiss() }, onAgain: restart)
            } else {
                Color.black.ignoresSafeArea()
            }
            if loading { LoadingCurtain() }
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
            let st = AVCaptureDevice.authorizationStatus(for: .video)
            let blocked = st == .denied || st == .restricted
            if blocked && ArenaCore.arAvailable {
                // build 14: nothing starts behind the card (before, the match ran and drones shot at a black screen)
                cameraDenied = true
                loading = false
                return
            }
            // onAppear can fire again (e.g. after a sheet); a running match is never rebuilt, so the camera never resets
            if let g = game.game { g.resume(); return }
            guard loading else { return }
            let weapons = [store.blaster, store.secondary].map { (model: $0.model, skin: store.skin(for: $0)) }
            // strong iPhones: 2048 maps for the equipped (primary) weapon only, picked before anything loads
            ModelLibrary.chooseTier(primaryModel: store.blaster.model)
            ModelLibrary.preloadAsync(DroneFactory.soloModels, weapons: weapons) {
                loading = false
                if game.game == nil { restart() }
            }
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
    @State private var lastDrag: CGSize = .zero
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let hud = game.hud
        ZStack {
            ARContainer(view: game.core.view)
                .ignoresSafeArea()
                .gesture(DragGesture().onChanged { v in
                    game.look(dx: Float(v.translation.width - lastDrag.width), dy: Float(v.translation.height - lastDrag.height))
                    lastDrag = v.translation
                }.onEnded { _ in lastDrag = .zero }, including: game.core.isAR ? .none : .all)
                .accessibilityIdentifier("arena")

            CinematicEdges(slowmo: hud.slowmo)
            if game.kind == .solo, let o = OnlineSession.current {
                OnlineScoreboard(session: o)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, 54)
            }
            if HangWatchdog.shared.running { HangOverlay() }
            if hud.scope { ScopeOverlay(lens: game.core.isAR) }
            RedFlash(pulse: hud.hurtPulse)
            if store.profile.settings.showFPS {
                FPSMeter(perf: game.core.perf)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, 8).padding(.bottom, 4)
            }
            Crosshair(locked: hud.onTarget, spread: CGFloat(hud.spread) * 3 + (hud.aiming ? 0 : 4), hitPulse: hud.hitPulse, hidden: hud.scope)
            DamageIndicatorLayer(marks: hud.damage)
            if store.profile.settings.damageNumbers { PopupLayer(popups: hud.popups) }
            Letterbox(on: hud.letterbox)

            // top bar
            VStack(spacing: 6) {
                HStack(alignment: .top) {
                    if store.profile.settings.minimap { RadarView(blips: hud.blips) } else { Color.clear.frame(width: 10, height: 10) }
                    Spacer()
                    VStack(spacing: 4) {
                        switch game.kind {
                        case .solo:
                            Text(L.f("solo.wave", max(1, hud.wave))).font(Theme.title(17)).foregroundStyle(.white)
                                .accessibilityIdentifier("waveLabel")
                            Text(L.f("solo.score", hud.score)).font(Theme.body(12, .heavy)).foregroundStyle(Theme.amber)
                        case .practice:
                            Label("\(hud.timeLeft)s", systemImage: "timer").font(Theme.title(17))
                                .accessibilityIdentifier("practiceTimer")
                            Text(L.f("practice.score", hud.rings)).font(Theme.body(12, .heavy)).foregroundStyle(Theme.amber)
                        case .timeAttack:
                            Label("\(hud.timeLeft)s", systemImage: "timer").font(Theme.title(19))
                                .foregroundStyle(hud.timeLeft <= 10 ? Theme.magenta : .white)
                                .accessibilityIdentifier("timeAttackTimer")
                            Text((L.lang == .ar ? "تاغ \(hud.tags) · " : "Tags \(hud.tags) · ") + L.f("solo.score", hud.score))
                                .font(Theme.body(12, .heavy)).foregroundStyle(Theme.amber)
                        case .defend:
                            Text(L.lang == .ar ? "الموجة \(max(1, hud.modeWave))/\(DefendRules.waves)" : "Wave \(max(1, hud.modeWave))/\(DefendRules.waves)")
                                .font(Theme.title(17)).foregroundStyle(.white)
                                .accessibilityIdentifier("defendWave")
                            VStack(spacing: 3) {
                                Text(L.lang == .ar ? "النواة" : "CORE").font(Theme.body(10, .heavy)).foregroundStyle(Theme.cyan)
                                GeometryReader { g in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.15))
                                        Capsule().fill((hud.coreFrac ?? 1) > 0.35 ? Theme.cyan : Theme.magenta).frame(width: g.size.width * (hud.coreFrac ?? 1))
                                    }
                                }
                                .frame(width: 200, height: 6)
                            }
                            .accessibilityIdentifier("coreBar")
                        case .bossRush:
                            Text(L.lang == .ar ? "زعيم \(min(BossRushRules.order.count, hud.rushIndex + 1))/\(BossRushRules.order.count)" : "Boss \(min(BossRushRules.order.count, hud.rushIndex + 1))/\(BossRushRules.order.count)")
                                .font(Theme.title(17)).foregroundStyle(.white)
                                .accessibilityIdentifier("rushLabel")
                            Label(SoloModeMenu.clock(Double(hud.elapsed)), systemImage: "stopwatch").font(Theme.body(12, .heavy)).foregroundStyle(Theme.amber)
                        case .treasure:
                            Label(SoloModeMenu.clock(Double(hud.timeLeft)), systemImage: "hourglass").font(Theme.title(17))
                                .foregroundStyle(hud.timeLeft <= 20 ? Theme.magenta : .white)
                                .accessibilityIdentifier("treasureTimer")
                            Text((L.lang == .ar ? "الآثار " : "Artifacts ") + Bidi.num("\(hud.found)/\(game.treasureFound.total)"))
                                .font(Theme.body(12, .heavy)).foregroundStyle(Theme.goldHi)
                                .accessibilityIdentifier("treasureFound")
                        }
                        if let gs = hud.ghostScore {
                            Text((L.lang == .ar ? "الشبح " : "Ghost ") + Bidi.num(gs))
                                .font(Theme.body(10, .heavy)).foregroundStyle(Theme.goldHi.opacity(0.85))
                                .accessibilityIdentifier("ghostScore")
                        }
                        if let boss = hud.bossName {
                            VStack(spacing: 3) {
                                Text(boss).font(Theme.body(11, .heavy)).foregroundStyle(Theme.magenta)
                                GeometryReader { g in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.15))
                                        Capsule().fill(Theme.magenta).frame(width: g.size.width * hud.bossFrac)
                                    }
                                }
                                .frame(width: 220, height: 6)
                            }
                        }
                        if let t = hud.tracking { PillLabel(text: t, color: Theme.amber) }
                        if !game.core.isAR {
                            Text(L.t("common.preview.short")).font(Theme.body(10, .medium)).foregroundStyle(.white.opacity(0.7))
                                .accessibilityIdentifier("previewNote")
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.35)))   // build 11: build-8 plain look
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        CircleIconButton(symbol: "pause.fill") { game.setPaused(true) }
                            .accessibilityIdentifier("pauseButton")
                        // build 10: no per-drone kill feed in solo (kills show as compact "+100 كشّاف" popups)
                        if hud.voiceOn || hud.voiceHeard != nil { VoiceChip(on: hud.voiceOn, heard: hud.voiceHeard) }
                    }
                }
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        if game.kind != .practice && game.kind != .treasure && !hud.missions.isEmpty { MissionList(missions: hud.missions) }
                        ComboMeter(combo: hud.combo, mult: hud.mult, frac: hud.comboFrac)
                    }
                    Spacer()
                }
                Spacer()
                PowerChips(powers: hud.powers).padding(.bottom, 96)
            }
            .padding(.horizontal, 14).padding(.top, 8)
            .scaleEffect(store.profile.settings.hudScale, anchor: .top)
            .opacity(store.profile.settings.hudOpacity)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: hud.combo >= 3)

            if let t = hud.toast {
                VStack { Spacer(); HStack { MissionToastView(toast: t).id(t.id); Spacer() } }
                    .padding(.leading, 120).padding(.bottom, 150)
            }
            if let s = hud.streak {
                StreakBannerView(call: s).id(s.id).offset(y: -96)
            }
            CountdownCinematic(value: hud.countdown)

            if let b = hud.banner {
                Text(b).font(Theme.title(34)).foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.7), radius: 6)
                    .padding(.horizontal, 22).padding(.vertical, 8)
                    .background(Capsule().fill(Color.black.opacity(0.35)))
                    .offset(y: -70)
                    .transition(.scale.combined(with: .opacity))
                    .accessibilityIdentifier("banner")
            }

            controls(hud)
                .scaleEffect(store.profile.settings.hudScale, anchor: .bottom)
                .opacity(max(0.55, store.profile.settings.hudOpacity))

            if hud.smallRoom { SmallRoomCard(recheck: { game.recheckRoom() }, anyway: { game.playAnyway() }, leave: onExit) }
            if !hud.perkOffer.isEmpty { perkPicker(hud.perkOffer) }
            if hud.paused { pauseMenu }
            if hud.over { overCard(hud) }
            if hud.howTo && !hud.over { HowToPlayCard { game.finishHowTo() } }
            if hud.cameraBlocked { CameraProblemCard(denied: true, leave: onExit) }
        }
        .modifier(ShakeEffect(amount: 6, animatableData: CGFloat(hud.shake)))
        .animation(.linear(duration: 0.32), value: hud.shake)
        .environment(\.layoutDirection, .leftToRight)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: hud.banner)
        .onDisappear { game.trigger = false }
        // build 14: a call, Control Centre or a home swipe pauses the run (drones no longer shoot while you are away)
        .onChange(of: phase) { _, p in if p != .active { game.autoPause() } }
    }

    /// Minimal FPS layout: fire on both sides, aim under the left fire, reload / switch / ammo on the right.
    private func controls(_ hud: SoloGame.HUD) -> some View {
        let empty = hud.rounds == 0
        let left = VStack(spacing: 14) {
            FireButton(size: 70, empty: empty) { game.trigger = $0 }
                .accessibilityIdentifier("fireLeft")
            Button { game.toggleAim() } label: {
                HUDRound(size: 54, tint: Theme.cyan, active: hud.aiming) {
                    Image(systemName: hud.aiming ? "scope" : "viewfinder").font(.system(size: 20, weight: .bold))
                }
            }
            .accessibilityIdentifier("aimButton")
            if game.kind == .treasure {
                Button { game.scanPulse() } label: {
                    HUDRound(size: 54, tint: Theme.goldHi, active: hud.scanWait == 0) {
                        Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 18, weight: .bold))
                    }
                    .overlay(CooldownRing(frac: hud.scanWait))
                }
                .accessibilityIdentifier("scanButton")
            }
            // build 11: no extra shield button in the match (kept simple, like build 8)
        }
        let right = VStack(alignment: .trailing, spacing: 12) {
            HStack(spacing: 12) {
                Button { game.reload() } label: {
                    HUDRound(size: 46, tint: Theme.amber) { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 17, weight: .bold)) }
                }
                .accessibilityIdentifier("reloadButton")
                FireButton(size: 86 * store.profile.settings.fireScale, empty: empty) { game.trigger = $0 }
                    .offset(x: store.profile.settings.fireOffsetX * 110 * (lefty ? -1 : 1), y: store.profile.settings.fireOffsetY * 70)
                    .accessibilityIdentifier("fireButton")
            }
            AmmoView(rounds: hud.rounds, mag: hud.mag, reload: hud.reload, weapon: hud.weaponModel, name: hud.weaponName)
                .onTapGesture { game.inspect() }
            HStack(spacing: 8) {
            Button { game.inspect() } label: {
                Image(systemName: "eye.fill").font(.system(size: 12, weight: .bold))
                    .frame(width: 34, height: 30)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.4)))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.3)))
            }
            .foregroundStyle(.white)
            .accessibilityIdentifier("inspectButton")
            Button { game.switchWeapon() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.left.arrow.right").font(.system(size: 11, weight: .bold))
                    WeaponThumb(model: hud.otherModel, height: 22)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.4)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.3)))
            }
            .foregroundStyle(.white)
            .accessibilityIdentifier("switchButton")
            }
        }
        return VStack {
            Spacer()
            HStack(alignment: .bottom) {
                if lefty { right } else { left }
                Spacer()
                VStack(spacing: 6) {
                    if hud.covered { CoveredBadge(pulse: hud.coverPulse) }
                    HealthBar(value: hud.shield, max: hud.maxShield)
                        .opacity(game.kind == .practice || game.kind == .timeAttack || game.kind == .treasure ? 0 : 1)
                }
                .padding(.bottom, 4)
                .animation(.easeOut(duration: 0.2), value: hud.covered)
                Spacer()
                if lefty { left } else { right }
            }
        }
        .padding(.horizontal, 22).padding(.bottom, 14)
    }

    private func perkPicker(_ offer: [SoloPerk]) -> some View {
        VStack(spacing: 12) {
            Text(L.t("solo.pick")).font(Theme.title(22)).foregroundStyle(Theme.gradient)
            HStack(spacing: 12) {
                ForEach(offer) { p in
                    Button { game.pick(p) } label: {
                        VStack(spacing: 8) {
                            Image(systemName: p.symbol).font(.title).foregroundStyle(Theme.lime)
                            Text(p.name).font(Theme.body(16, .heavy)).foregroundStyle(.white)
                            Text(p.detail).font(Theme.body(12, .medium)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
                            if game.engine.level(p) > 0 { PillLabel(text: "×\(game.engine.level(p) + 1)", color: Theme.amber) }
                        }
                        .frame(width: 170, height: 150)
                        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.07)))
                        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.lime.opacity(0.5)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("perk_\(p.rawValue)")
                }
            }
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 26).fill(Theme.bg.opacity(0.92)))
    }

    private var pauseMenu: some View {
        VStack(spacing: 14) {
            Text(L.t("solo.pause")).font(Theme.title(28))
            if game.hud.cameraFailed {
                Text(L.lang == .ar ? "الكاميرا وكفت. إذا ما رجعت بعد «كمّل»، اطلع وارجع للعبة." : "The camera stopped. If it does not come back after Resume, leave and start again.")
                    .font(Theme.body(13, .semibold)).foregroundStyle(Theme.amber).multilineTextAlignment(.center)
            }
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
        Group {
            if let o = game.outcome { modeOverCard(hud, o) } else { classicOverCard(hud) }
        }
    }

    /// Results for Defend the Core / Time Attack / Boss Rush.
    private func modeOverCard(_ hud: SoloGame.HUD, _ o: ModeOutcome) -> some View {
        let ar = L.lang == .ar
        let a = game.award
        var stats: [(String, String)] = []
        var title = "", sub = ""
        switch o.mode {
        case .defend:
            title = o.won ? (ar ? "النواة صمدت!" : "CORE HELD!") : (ar ? "النواة طفت" : "CORE LOST")
            sub = ar ? "صمدت \(o.waves)/\(DefendRules.waves) موجات" : "Held \(o.waves)/\(DefendRules.waves) waves"
            stats.append((ar ? "النواة" : "Core", "\(o.coreLeft)%"))
        case .timeAttack:
            let medals = ar ? ["بدون ميدالية", "برونزية", "فضية", "ذهبية"] : ["No medal", "Bronze", "Silver", "Gold"]
            title = ar ? "انتهى الوقت!" : "TIME!"
            sub = (ar ? "ميدالية: " : "Medal: ") + medals[o.medal]
            stats.append((ar ? "تاغ" : "Tags", "\(o.tags)"))
        case .bossRush:
            title = o.won ? (ar ? "خلّصت الزعماء!" : "RUSH CLEARED!") : (ar ? "انتهى التحدي" : "RUSH OVER")
            sub = o.won ? (ar ? "الوقت " : "Time ") + SoloModeMenu.clock(o.seconds) : (ar ? "هزمت \(o.bosses)/5 زعماء" : "Beat \(o.bosses)/5 bosses")
            stats.append((ar ? "زعماء" : "Bosses", "\(o.bosses)/5"))
            stats.append((ar ? "الوقت" : "Time", SoloModeMenu.clock(o.seconds)))
        case .waves: break
        }
        stats.append((ar ? "النقاط" : "Score", "\(o.score)"))
        stats.append((ar ? "أعلى كومبو" : "Best combo", "\(game.bestCombo)"))
        stats.append((ar ? "المهمات" : "Missions", "\(game.missions.completed)/\(game.missions.list.count)"))
        stats.append((ar ? "الدقة" : "Accuracy", "\(Int((game.engine.accuracy * 100).rounded()))%"))
        // solo: no MVP card (there is only one player); MVP is a party-match thing
        let model = ResultModel(title: title, win: o.won || o.medal > 0, subtitle: sub, mvpName: nil,
                                mvpLine: nil, stats: stats, award: a, xpBefore: game.xpBefore, xpAfter: store.profile.xp)
        return ResultCinematic(model: model, primary: (L.t("solo.again"), onAgain), secondary: (L.t("solo.home"), onExit))
            .id(a?.xp ?? -1)
    }

    private func classicOverCard(_ hud: SoloGame.HUD) -> some View {
        let solo = game.kind == .solo
        let a = game.award
        var stats: [(String, String)] = []
        if game.kind == .treasure {
            let ar = L.lang == .ar
            let t = game.treasureFound
            stats.append((ar ? "الآثار" : "Artifacts", "\(t.found)/\(t.total)"))
            stats.append((ar ? "النقاط" : "Score", "\(hud.score)"))
            let model = ResultModel(title: t.found >= t.total ? (ar ? "لگيت كل الكنوز!" : "ALL TREASURE FOUND!") : (ar ? "انتهى الصيد" : "HUNT OVER"),
                                    win: t.found >= t.total, subtitle: ar ? "صيد كنوز بابل" : "Babylon treasure hunt",
                                    mvpName: nil, mvpLine: nil, stats: stats, award: a, xpBefore: game.xpBefore, xpAfter: store.profile.xp)
            return ResultCinematic(model: model, primary: (L.t("solo.again"), onAgain), secondary: (L.t("solo.home"), onExit))
                .id(a?.xp ?? -1)
        }
        if solo {
            stats.append((L.lang == .ar ? "الموجة" : "Wave", "\(hud.wave)"))
            stats.append((L.lang == .ar ? "النقاط" : "Score", "\(hud.score)"))
            stats.append((L.lang == .ar ? "درونات" : "Drones", "\(game.engine.dronesCleared)"))
            stats.append((L.lang == .ar ? "أعلى كومبو" : "Best combo", "\(game.bestCombo)"))
            stats.append((L.lang == .ar ? "المهمات" : "Missions", "\(game.missions.completed)/\(game.missions.list.count)"))
            stats.append((L.lang == .ar ? "الدقة" : "Accuracy", "\(Int((game.engine.accuracy * 100).rounded()))%"))
        } else {
            stats.append((L.lang == .ar ? "الحلقات" : "Rings", "\(hud.rings)"))
        }
        let best = solo && hud.wave >= store.profile.stats.bestWave && hud.wave > 1
        let model = ResultModel(
            title: solo ? (best ? (L.lang == .ar ? "رقم قياسي!" : "NEW RECORD!") : L.t("solo.over").uppercased()) : L.t("home.practice").uppercased(),
            win: best || !solo,
            subtitle: solo ? L.f("solo.best", store.profile.stats.bestWave) : L.f("practice.score", hud.rings),
            mvpName: nil,
            mvpLine: nil,
            stats: stats, award: a, xpBefore: game.xpBefore, xpAfter: store.profile.xp)
        return ResultCinematic(model: model, primary: (L.t("solo.again"), onAgain), secondary: (L.t("solo.home"), onExit))
            .id(a?.xp ?? -1)
    }
}


/// The run's three missions (top-left, under the radar).
struct MissionList: View {
    var missions: [SoloMission]
    /// Build 11: only the mission you are on now, small and plain (finished ones drop away).
    var body: some View {
        if let m = missions.first(where: { !$0.done }) {
            HStack(spacing: 5) {
                Image(systemName: "circle").font(.system(size: 8, weight: .bold)).foregroundStyle(.white.opacity(0.6))
                Text(m.title).font(Theme.body(9, .bold)).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                    .minimumScaleFactor(0.8)
                if m.target > 1 { Text(Bidi.num("\(m.progress)/\(m.target)")).font(Theme.body(9, .heavy)).foregroundStyle(Theme.amber) }
            }
            .padding(.horizontal, 7).padding(.vertical, 4)
            .frame(maxWidth: 190, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.black.opacity(0.3)))
            .allowsHitTesting(false)
            .accessibilityIdentifier("missions")
        }
    }
}
