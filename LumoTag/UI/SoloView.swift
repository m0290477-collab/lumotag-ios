import AVFoundation
import SwiftUI

struct SoloView: View {
    let kind: SoloGame.Kind
    /// Build 23: Long Range challenge (practice variant).
    var longRange = false
    /// Build 23: carry on an interrupted Waves run (used once; Play again starts fresh).
    var restore: SoloSnapshot? = nil
    /// Build 24: training / robot mode, robot difficulty, aim drill.
    var arena: ArenaMode? = nil
    var difficulty: BotDifficulty = .normal
    var drill: DrillKind = .flick
    @State private var restoreUsed = false
    @State private var pickupPool: [Blaster] = []
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    @StateObject private var game: SoloGameBox = SoloGameBox()
    @State private var cameraDenied = false
    @State private var loading = true

    var body: some View {
        ZStack {
            if let g = game.game {
                SoloStage(game: g, layout: g.core.stageLayout, lefty: store.profile.settings.lefty, onExit: { g.bankBeforeLeaving(); g.stop(); OnlineSession.current?.leave(); Music.shared.play(.menu); dismiss() }, onAgain: restart)
                    // build 36: no black "Getting ready" screen: the match stays invisible (still rendering, so it warms
                    // up) until the camera is live, then fades in; the menu shows behind it meanwhile
                    .opacity(loading ? 0.001 : 1)
                    .animation(.easeOut(duration: 0.35), value: loading)
            } else {
                Color.clear.ignoresSafeArea()
            }
            if loading { ScanningChip36() }
            if cameraDenied {
                // build 18: same card as mid-match, with Open Settings (before: Back only)
                CameraProblemCard(denied: true, leave: { dismiss() })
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
            var list = [store.blaster, store.secondary]
            // build 24: weapons this mode can hand you mid-match (ladder: all of them; floor pickups: three)
            if arena == .weaponLadder {
                list += ArenaRules.ladderWeapons().filter { b in !list.contains { $0.id == b.id } }
            } else if let a = arena, a == .trainingRange || a == .botsTDM || a == .survival {
                pickupPool = Array(Blaster.all.filter { b in !list.contains { $0.id == b.id } }.shuffled().prefix(3))
                list += pickupPool
            }
            // build 25: the extra weapons (ladder / floor pickups) load 512 px maps; the two you hold keep full size
            ModelLibrary.lowResWeapons = WeaponTextureBudget25.lowRes(all: list.map(\.model), equipped: [store.blaster.model, store.secondary.model])
            let weapons = list.map { (model: $0.model, skin: store.skin(for: $0), gear: Optional($0.gearKey)) }
            // strong iPhones: 2048 maps for the equipped (primary) weapon only, picked before anything loads
            ModelLibrary.chooseTier(primaryModel: store.blaster.model)
            StartupLog.begin("solo screen"); Perf30.matchOpened()
            ModelLibrary.preloadAsync(DroneFactory.soloModels, weapons: weapons) {
                StartupLog.mark("models + textures loaded")
                // build 16: the curtain stays up until the match is warmed up and the camera is live
                if game.game == nil { restart() }
            }
        }
        // build 31: covered (Settings › Edit HUD / How to play pages open full screen on top) = suspend only. Builds
        // 28-30 ran the full stop here, so those pages reset the kill-streak meter, removed placed gadgets and forgot
        // the resume point. Leaving on purpose still stops the match (onExit / Play again / the box going away).
        .onDisappear { game.game?.suspend() }
    }

    private func restart() {
        game.game?.stop()
        loading = true
        let g = SoloGame(kind: kind, store: store)
        g.longRange = longRange
        g.arenaMode = arena
        g.botDifficulty = difficulty
        g.drill = drill
        g.pickupPool = pickupPool
        if let r = restore, !restoreUsed { restoreUsed = true; g.applyRestore(r) }
        game.game = g
        g.prepare { [weak g] in
            // a newer match (Play again) owns the curtain now
            guard let g, game.game === g else { return }
            loading = false
        }
    }
}

final class SoloGameBox: ObservableObject {
    @Published var game: SoloGame?
    /// Build 31: the screen went away without Leave (e.g. the app closed the match page): stop the match for good.
    deinit { game?.stop() }
}

private struct SoloStage: View {
    @ObservedObject var game: SoloGame
    /// Build 16: the AR view's shape (Wide / Whole picture leave dark side bars; the side HUD moves into them).
    @ObservedObject var layout: StageLayout
    var lefty: Bool
    var onExit: () -> Void
    var onAgain: () -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var lastDrag: CGSize = .zero
    @Environment(\.scenePhase) private var phase
    /// Full screen size (safe area included), for the side-bar width.
    @State private var screen: CGSize = .zero
    /// Build 18: Settings from the pause menu.
    @State private var showSettings = false
    /// Build 28: Leave / Stay confirm, HUD editor from the pause menu, emote wheel.
    @State private var confirmLeave = false
    @State private var showHUDEditor = false
    @State private var emoteOpen = false

    private var barWidth: CGFloat { HUDBars.barWidth(screen: screen, aspect: layout.aspect) }
    private var bars: Bool { barWidth >= HUDBars.minBar }

    var body: some View {
        let hud = game.hud
        let bars = self.bars
        // build 25: minimal HUD by default (Settings › HUD › Minimal HUD); off = the build-24 detailed HUD
        let minimal = store.profile.settings.hudMinimal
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
            // build 28: a real scope view on ADS for every weapon (lens style per weapon family, its own accent colour)
            if hud.scope {
                let cur = game.loadout.current
                SciFiScope28(lens: game.core.isAR, accent: Color(hex: GearCatalog.design(cur.gearKey)?.accent ?? 0x3DF5FF),
                             style: ScopeStyle28.of(cur.arch), zoom: hud.zoomStep, range: hud.rangeText)
                    .allowsHitTesting(false)
            }
            RedFlash(pulse: hud.hurtPulse, hpFrac: showsShield ? Double(hud.shield) / Double(max(1, hud.maxShield)) : 1, knocked: hud.over, amount: hud.hurtAmount)
            if store.profile.settings.showFPS {
                FPSMeter(perf: game.core.perf)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: bars ? .bottom : .bottomLeading)
                    .padding(.leading, bars ? 0 : 8).padding(.bottom, 4)
            }
            Crosshair(locked: hud.onTarget, spread: CGFloat(hud.spread) * 3 + (hud.aiming ? 0 : 4), hitPulse: hud.hitPulse, hidden: hud.scope || hud.over, killPulse: hud.killPulse)
            if !hud.scope && !hud.over { RangeReadout(text: hud.rangeText) }
            if hud.charge27 > 0 && !hud.over { ChargeRing27(value: hud.charge27) }
            DamageIndicatorLayer(marks: hud.damage)
            if minimal {
                if store.profile.settings.enemyTags && !hud.over { EnemyTagLayer(tags: hud.tags25) }
            } else if store.profile.settings.damageNumbers { PopupLayer(popups: hud.popups) }
            // build 34: no letterbox bars over the camera (countdown / slow motion); the camera stays fully clear
            if CameraClear34.letterbox { Letterbox(on: hud.letterbox) }

            // top bar
            if !minimal {
            VStack(spacing: 6) {
                HStack(alignment: .top) {
                    if store.profile.settings.minimap && !bars { RadarView(blips: hud.blips) } else { Color.clear.frame(width: 10, height: 10) }
                    Spacer()
                    VStack(spacing: 5) {
                    VStack(spacing: 4) {
                        if game.arenaMode != nil {
                            ArenaTopPanel(hud: hud)
                        } else {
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
                            Text((L.lang == .ar ? "تاغ \(hud.tags) · " : L.trf("Tags {0} · ", "\(hud.tags)")) + L.f("solo.score", hud.score))
                                .font(Theme.body(12, .heavy)).foregroundStyle(Theme.amber)
                        case .defend:
                            Text(L.lang == .ar ? "الموجة \(max(1, hud.modeWave))/\(DefendRules.waves)" : L.trf("Wave {0}/{1}", "\(max(1, hud.modeWave))", "\(DefendRules.waves)"))
                                .font(Theme.title(17)).foregroundStyle(.white)
                                .accessibilityIdentifier("defendWave")
                            VStack(spacing: 3) {
                                Text(L.lang == .ar ? "النواة" : L.tr("CORE")).font(Theme.body(10, .heavy)).foregroundStyle(Theme.cyan)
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
                            Text(L.lang == .ar ? "زعيم \(min(BossRushRules.order.count, hud.rushIndex + 1))/\(BossRushRules.order.count)" : L.trf("Boss {0}/{1}", "\(min(BossRushRules.order.count, hud.rushIndex + 1))", "\(BossRushRules.order.count)"))
                                .font(Theme.title(17)).foregroundStyle(.white)
                                .accessibilityIdentifier("rushLabel")
                            Label(SoloModeMenu.clock(Double(hud.elapsed)), systemImage: "stopwatch").font(Theme.body(12, .heavy)).foregroundStyle(Theme.amber)
                        case .treasure:
                            Label(SoloModeMenu.clock(Double(hud.timeLeft)), systemImage: "hourglass").font(Theme.title(17))
                                .foregroundStyle(hud.timeLeft <= 20 ? Theme.magenta : .white)
                                .accessibilityIdentifier("treasureTimer")
                            Text((L.lang == .ar ? "الآثار " : L.tr("Artifacts ")) + Bidi.num("\(hud.found)/\(game.treasureFound.total)"))
                                .font(Theme.body(12, .heavy)).foregroundStyle(Theme.goldHi)
                                .accessibilityIdentifier("treasureFound")
                        }
                        }
                        if let gs = hud.ghostScore {
                            Text((L.lang == .ar ? "الشبح " : L.tr("Ghost ")) + Bidi.num(gs))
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
                    .background(ChamferRect33(cut: 3.6).fill(Color.black.opacity(0.62)))   // build 24: darker so real text behind it (a TV screen) never shows through
                    // build 16: the shield bar sits up here, under the wave panel (at the bottom it covered the gun)
                    if showsShield {
                        HealthBar(value: hud.shield, max: hud.maxShield, compact: true)
                        if hud.covered { CoveredBadge(pulse: hud.coverPulse) }
                    }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        if !bars {
                            CircleIconButton(symbol: "pause.fill") { game.setPaused(true) }
                                .accessibilityIdentifier("pauseButton")
                        } else {
                            Color.clear.frame(width: 44, height: 44)
                        }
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
            .opacity(hud.over ? 0 : store.profile.settings.hudOpacity)   // build 20: nothing of the HUD shows under the results
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: hud.combo >= 3)
            }

            if minimal && !hud.over {
                // build 25: big centre banners / streak calls become one short line under the crosshair
                CalloutLine(text: hud.streak?.title ?? hud.banner, color: hud.streak != nil ? Theme.amber : .white)
            }
            if let t = hud.toast, !hud.over, !minimal {
                VStack { Spacer(); HStack { MissionToastView(toast: t).id(t.id); Spacer() } }
                    .padding(.leading, 120).padding(.bottom, 150)
            }
            if let s = hud.streak, !hud.over, !minimal {
                StreakBannerView(call: s).id(s.id).offset(y: -96)
            }
            CountdownCinematic(value: hud.countdown)
            CaptionsLayer()   // build 17: optional sound captions

            if let b = hud.banner, !hud.over, !minimal {
                Text(b).font(Theme.title(34)).foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.7), radius: 6)
                    .padding(.horizontal, 22).padding(.vertical, 8)
                    .background(Capsule().fill(Color.black.opacity(0.35)))
                    .offset(y: -70)
                    .transition(.scale.combined(with: .opacity))
                    .accessibilityIdentifier("banner")
            }

            if minimal && !hud.over {
                MinimalHUD25(game: game, hud: hud, lefty: lefty, bars: bars ? barWidth : 0)
                    .opacity(max(0.6, store.profile.settings.hudOpacity))
            } else if bars && !hud.over {
                barControls(hud, width: barWidth)
                    .opacity(max(0.55, store.profile.settings.hudOpacity))
            } else if !hud.over {
                controls(hud)   // build 24: HUD scale is applied inside the layout (sizes), never as a whole-screen scale
                    .opacity(max(0.55, store.profile.settings.hudOpacity))
            }

            // build 28: direction callouts, kill-streak super meter, emotes
            if store.profile.settings.callouts28 && !hud.over && !hud.paused { CalloutLayer28(callout: hud.b28.callout, calloutID: hud.b28.calloutID, threats: hud.b28.threats) }
            if !hud.over && OnlineSession.current == nil {
                B28Controls(game: game, hud: hud, lefty: lefty, bars: bars ? barWidth : 0, openEmotes: { emoteOpen = true })
            }
            if let a = hud.b28.activated, hud.b28.activation > 0, !hud.over { AbilityActivation28(ability: a, key: hud.b28.activation) }
            if emoteOpen && !hud.over {
                EmoteWheel28(emotes: store.profile.emoteSlots28.compactMap(Emote28.init(rawValue:)),
                             pick: { e in emoteOpen = false; game.playEmote(e) }, close: { emoteOpen = false })
            }
            if hud.b28.training && !hud.over && !hud.howTo && !hud.paused { Training28Card { game.finishTraining28() } }

            if hud.smallRoom { SmallRoomCard(recheck: { game.recheckRoom() }, anyway: { game.playAnyway() }, leave: onExit) }
            if !hud.perkOffer.isEmpty { perkPicker(hud.perkOffer) }
            if hud.paused { pauseMenu }
            // build 28: leaving a running match asks first (never on the main menu)
            if confirmLeave && hud.paused && !hud.over {
                LeaveConfirm28(leave: { confirmLeave = false; onExit() }, stay: { confirmLeave = false })
            }
            if hud.over { overCard(hud) }
            if hud.howTo && !hud.over { HowToPlayCard { game.finishHowTo() } }
            if hud.cameraBlocked { CameraProblemCard(denied: true, leave: onExit) }
            // build 31: Edit HUD from the pause menu opens over the match in place (a full-screen cover made the match
            // screen disappear underneath, which stopped the run)
            if showHUDEditor {
                HUDLayoutEditor28(onClose: { showHUDEditor = false })
                    .environmentObject(store)
                    .transition(.opacity)
                    .zIndex(20)
            }
        }
        .background(GeometryReader { g in
            Color.clear
                .onAppear { screen = g.size }
                .onChange(of: g.size) { _, v in screen = v }
        }.ignoresSafeArea())
        .modifier(ShakeEffect(amount: MotionRule.shake(6, reduced: MotionRule.current), animatableData: CGFloat(hud.shake)))
        .animation(.linear(duration: 0.32), value: hud.shake)
        .environment(\.layoutDirection, .leftToRight)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: hud.banner)
        .onDisappear { game.trigger = false }
        // build 23: screen-edge swipes (home indicator, Control Centre) wait for a second swipe so they never
        // delay or steal a touch on the corner controls
        .defersSystemGestures(on: .all)
        .persistentSystemOverlays(.hidden)
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(store)
                .environment(\.layoutDirection, store.profile.settings.lang.isRTL ? .rightToLeft : .leftToRight)
                .presentationBackground(Theme.navy)
                .preferredColorScheme(.dark)
        }
        // build 14: a call, Control Centre or a home swipe pauses the run (drones no longer shoot while you are away)
        .onChange(of: phase) { _, p in
            // build 23: background = pause + stop the camera + free caches + save the run; foreground = same match
            switch p {
            case .background: game.enterBackground()
            case .active: game.enterForeground()
            default: game.autoPause()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in game.memoryWarning() }
    }

    /// Build 24: every control has a fixed place from HUDLayout (pure maths, unit-tested): main FIRE in the
    /// bottom-right thumb zone above the ammo / weapon cluster, reload right beside them, AIM + zoom in the
    /// bottom-left corner with the optional left FIRE next to AIM. Nothing sits in the middle half of the screen.
    /// (Build 23's fire surface was a UIViewRepresentable that grew to fill its stack, so the buttons were drawn
    /// in the middle of the screen; the surface is now fixed-size and the layout is explicit.)
    private func controls(_ hud: SoloGame.HUD) -> some View {
        GeometryReader { g in
            let ins = UIEdgeInsetsLike(top: g.safeAreaInsets.top, left: g.safeAreaInsets.leading,
                                       bottom: g.safeAreaInsets.bottom, right: g.safeAreaInsets.trailing)
            let full = CGSize(width: g.size.width + ins.left + ins.right, height: g.size.height + ins.top + ins.bottom)
            let st = store.profile.settings
            let l = HUDLayout.make(screen: full, insets: ins, lefty: lefty, leftFire: st.leftFire, treasure: game.kind == .treasure,
                                   fireScale: st.fireScale, offsetX: st.fireOffsetX * (lefty ? -1 : 1), offsetY: st.fireOffsetY,
                                   hudScale: st.hudScale)
            let empty = hud.rounds == 0
            let dx = -ins.left, dy = -ins.top
            ZStack {
                FireButton(size: l.fireRight.width - 2, empty: empty, onDrag: lookDrag) { game.setTrigger($0) }
                    .accessibilityIdentifier("fireButton")
                    .position(x: l.fireRight.midX + dx, y: l.fireRight.midY + dy)
                if let lf = l.fireLeft {
                    FireButton(size: min(70, lf.width), empty: empty, onDrag: lookDrag) { game.setTrigger($0) }
                        .accessibilityIdentifier("fireLeft")
                        .position(x: lf.midX + dx, y: lf.midY + dy)
                }
                aimButton(hud, size: l.aim.width, withZoom: false)
                    .position(x: l.aim.midX + dx, y: l.aim.midY + dy)
                ZoomChip(step: hud.zoomStep, aiming: hud.aiming) { game.cycleZoom() }
                    .position(x: l.zoom.midX + dx, y: l.zoom.midY + dy)
                if let sc = l.scan {
                    Button { game.scanPulse() } label: {
                        HUDRound(size: sc.width, tint: Theme.goldHi, active: hud.scanWait == 0) {
                            Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 18, weight: .bold))
                        }
                        .overlay(CooldownRing(frac: hud.scanWait))
                    }
                    .accessibilityIdentifier("scanButton")
                    .position(x: sc.midX + dx, y: sc.midY + dy)
                }
                if let pk = hud.pickupName {
                    PickupPrompt(name: pk) { game.pickUpWeapon() }
                        .position(x: l.pickup.midX + dx, y: l.pickup.midY + dy)
                }
                Button { game.reload() } label: {
                    HUDRound(size: l.reload.width, tint: Theme.amber) { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 17, weight: .bold)) }
                }
                .accessibilityIdentifier("reloadButton")
                .position(x: l.reload.midX + dx, y: l.reload.midY + dy)
                AmmoView(rounds: hud.rounds, mag: hud.mag, reload: hud.reload, weapon: hud.weaponModel, name: hud.weaponName)
                    .frame(width: l.ammo.width, height: l.ammo.height)
                    .onTapGesture { game.inspect() }
                    .position(x: l.ammo.midX + dx, y: l.ammo.midY + dy)
                HStack(spacing: 6) {
                    Button { game.inspect() } label: {
                        Image(systemName: "eye.fill").font(.system(size: 12, weight: .bold))
                            .frame(width: 34, height: l.switchRow.height)
                            .background(ChamferRect33(cut: 3.6).fill(Color.black.opacity(0.4)))
                            .overlay(ChamferRect33(cut: 3.6).strokeBorder(Color.white.opacity(0.3)))
                    }
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("inspectButton")
                    Button { game.switchWeapon() } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.left.arrow.right").font(.system(size: 11, weight: .bold))
                            WeaponThumb(model: hud.otherModel, height: 20)
                        }
                        .frame(maxWidth: .infinity).frame(height: l.switchRow.height)
                        .background(ChamferRect33(cut: 3.6).fill(Color.black.opacity(0.4)))
                        .overlay(ChamferRect33(cut: 3.6).strokeBorder(Color.white.opacity(0.3)))
                    }
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("switchButton")
                }
                .frame(width: l.switchRow.width, height: l.switchRow.height)
                .position(x: l.switchRow.midX + dx, y: l.switchRow.midY + dy)
            }
        }
    }

    private var showsShield: Bool { !(game.kind == .practice || game.kind == .timeAttack || game.kind == .treasure) }   // robot modes run as .solo (shield shown); training as .practice

    /// Aim-down-sights toggle: cyan, with a word under the icon so it never reads as a second fire button.
    private func aimButton(_ hud: SoloGame.HUD, size: CGFloat, withZoom: Bool = true) -> some View {
        let face = HUDRound(size: size, tint: Theme.cyan, active: hud.aiming) {
            VStack(spacing: 1) {
                Image(systemName: hud.aiming ? "scope" : "viewfinder").font(.system(size: size * 0.33, weight: .bold))
                Text(L.lang == .ar ? "تنشين" : L.tr("AIM")).font(.system(size: max(8, size * 0.15), weight: .bold, design: .default))
            }
        }
        return VStack(spacing: 6) {
            // build 23: zoom chip (1x / 2x / 4x / 8x) while aiming
            // build 24: the zoom chip is always there (was only while aiming, so it looked missing)
            if withZoom { ZoomChip(step: hud.zoomStep, aiming: hud.aiming) { game.cycleZoom() } }
            if store.profile.settings.adsHold {
                // Settings › Controls › Hold to aim: aim while the finger is down
                InstantPress(minHit: max(60, size), a11y: L.lang == .ar ? "تنشين" : L.tr("Aim"), onChange: { game.setAim($0) }) { _ in face }
                    .accessibilityIdentifier("aimButton")
            } else {
                Button { game.toggleAim() } label: { face }
                    .accessibilityIdentifier("aimButton")
            }
        }
    }

    /// Build 23: a finger sliding on FIRE also looks around (preview stage; in AR you aim with the iPhone).
    private var lookDrag: ((CGFloat, CGFloat) -> Void)? {
        guard !game.core.isAR else { return nil }
        return { dx, dy in game.look(dx: Float(dx), dy: Float(dy)) }
    }

    /// Build 16 (Wide / Whole picture): the side controls live in the dark bars left and right of the camera
    /// picture, so the picture stays clean. Top and bottom of each bar only (the middle of one side has the
    /// Dynamic Island). Right-handed: radar + aim on the left; pause, weapon switch, ammo, reload and fire on
    /// the right (mirrored for left-handed).
    private func barControls(_ hud: SoloGame.HUD, width w: CGFloat) -> some View {
        let empty = hud.rounds == 0
        let fireSize = HUDBars.fit(86 * store.profile.settings.fireScale, bar: w)
        let small = HUDBars.fit(46, bar: w)
        let aimBar = VStack(spacing: 10) {
            if store.profile.settings.minimap {
                RadarView(blips: hud.blips)
                    .scaleEffect(min(1, (w - 8) / 92))
                    .frame(width: min(92, w - 8), height: min(92, w - 8))
            }
            if game.kind == .treasure {
                Button { game.scanPulse() } label: {
                    HUDRound(size: small, tint: Theme.goldHi, active: hud.scanWait == 0) {
                        Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 16, weight: .bold))
                    }
                    .overlay(CooldownRing(frac: hud.scanWait))
                }
                .accessibilityIdentifier("scanButton")
            }
            Spacer(minLength: 0)
            if store.profile.settings.leftFire {
                FireButton(size: HUDBars.fit(66, bar: w), empty: empty, onDrag: lookDrag) { game.setTrigger($0) }
                    .accessibilityIdentifier("fireLeft")
            }
            aimButton(hud, size: HUDBars.fit(60, bar: w))
        }
        let fireBar = VStack(alignment: .center, spacing: 8) {
            CircleIconButton(symbol: "pause.fill") { game.setPaused(true) }
                .accessibilityIdentifier("pauseButton")
            Button { game.switchWeapon() } label: {
                VStack(spacing: 2) {
                    WeaponThumb(model: hud.otherModel, height: 18)
                    Image(systemName: "arrow.left.arrow.right").font(.system(size: 10, weight: .bold))
                }
                .frame(width: w - 12, height: 40)
                .background(ChamferRect33(cut: 3.6).fill(Color.black.opacity(0.4)))
                .overlay(ChamferRect33(cut: 3.6).strokeBorder(Color.white.opacity(0.3)))
            }
            .foregroundStyle(.white)
            .accessibilityIdentifier("switchButton")
            BarAmmo(rounds: hud.rounds, mag: hud.mag, reload: hud.reload)
                .frame(width: w - 8)
                .onTapGesture { game.inspect() }
            // build 24: reload sits right under the ammo counter
            Button { game.reload() } label: {
                HUDRound(size: small, tint: Theme.amber) { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 16, weight: .bold)) }
            }
            .accessibilityIdentifier("reloadButton")
            Spacer(minLength: 0)
            FireButton(size: fireSize, empty: empty, onDrag: lookDrag) { game.setTrigger($0) }
                .accessibilityIdentifier("fireButton")
        }
        return HStack(spacing: 0) {
            Group { if lefty { fireBar } else { aimBar } }
                .frame(width: w)
            Spacer(minLength: 0)
            Group { if lefty { aimBar } else { fireBar } }
                .frame(width: w)
        }
        .padding(.top, 10).padding(.bottom, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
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
                        .background(ChamferRect33(cut: 4.8).fill(Color.white.opacity(0.07)))
                        .overlay(ChamferRect33(cut: 4.8).strokeBorder(Theme.lime.opacity(0.5)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("perk_\(p.rawValue)")
                }
            }
        }
        .padding(20)
        .background(ChamferRect33(cut: 4.8).fill(Theme.bg.opacity(0.92)))
    }

    private var pauseMenu: some View {
        // build 33: one shared pause card (also drawn by the snapshot tests)
        PauseCard33(cameraFailed: game.hud.cameraFailed,
                    canRestart: PauseRule.canRestart(online: OnlineSession.current != nil, over: game.hud.over),
                    resume: { game.setPaused(false) },
                    restart: { game.setPaused(false); onAgain() },
                    settings: { showSettings = true },
                    editHUD: { showHUDEditor = true },
                    leave: { if game.hud.over { onExit() } else { Haptics.shared.tap(); confirmLeave = true } })
    }

    private func overCard(_ hud: SoloGame.HUD) -> some View {
        Group {
            if game.arenaMode != nil { arenaOverCard(hud) } else if let o = game.outcome { modeOverCard(hud, o) } else { classicOverCard(hud) }
        }
    }

    /// Build 24: results for training / robot modes (same cinematic: title, stats, XP bar, rewards, play again).
    private func arenaOverCard(_ hud: SoloGame.HUD) -> some View {
        let ar = L.lang == .ar
        let m = game.arenaMode ?? .trainingRange
        let won = game.b24.won
        var stats: [(String, String)] = []
        stats.append((ar ? "النتيجة" : L.tr("Score"), "\(game.arenaScore)"))
        if m.usesRobots { stats.append((ar ? "إسقاطات" : L.tr("Takedowns"), "\(game.b24.kills)")) } else { stats.append((ar ? "إصابات" : L.tr("Hits"), "\(game.b24.hits)")) }
        stats.append((ar ? "الدقة" : L.tr("Accuracy"), "\(Int((game.engine.accuracy * 100).rounded()))%"))
        if game.b24.longest > 0 { stats.append((ar ? "أبعد رمية" : L.tr("Longest shot"), "\(Int(game.b24.longest)) m")) }
        if !game.b24.reactions.isEmpty {
            let avg = game.b24.reactions.reduce(0, +) / Double(game.b24.reactions.count)
            stats.append((ar ? "سرعة الرد" : L.tr("Reaction"), String(format: "%.2fs", avg)))
        }
        let best = store.profile.career.arenaBest[game.arenaBestKey] ?? 0
        stats.append((ar ? "أحسن نتيجة" : L.tr("Personal best"), "\(best)"))
        if m.usesRobots { stats.append((ar ? "الصعوبة" : L.tr("Difficulty"), game.botDifficulty.name)) }
        if let mk = game.b24.weaponKills.keys.first, let k = store.profile.career.weaponKills[mk] {
            let ms = Mastery.of(kills: k)
            stats.append((ar ? "إتقان السلاح" : L.tr("Weapon mastery"), ms.name + (ms.next.map { " · \(k)/\($0)" } ?? "")))
        }
        let title = m.usesRobots ? (won ? (ar ? "فزت!" : L.tr("VICTORY")) : (ar ? "خسرت" : L.tr("DEFEAT"))) : (ar ? "خلص التدريب" : L.tr("TRAINING DONE"))
        let sub = m == .aimDrills ? "\(m.title) · \(game.drill.name)" : m.title
        let model = ResultModel(title: title, win: won || !m.usesRobots, subtitle: sub, mvpName: nil, mvpLine: nil,
                                stats: stats, award: game.award, xpBefore: game.xpBefore, xpAfter: store.profile.xp, weaponModel: game.hud.weaponModel)
        return ResultCinematic(model: model, primary: (L.t("solo.again"), onAgain), secondary: (L.t("solo.home"), onExit))
            .id(game.award?.xp ?? -1)
    }

    /// Results for Defend the Core / Time Attack / Boss Rush.
    private func modeOverCard(_ hud: SoloGame.HUD, _ o: ModeOutcome) -> some View {
        let ar = L.lang == .ar
        let a = game.award
        var stats: [(String, String)] = []
        var title = "", sub = ""
        switch o.mode {
        case .defend:
            title = o.won ? (ar ? "النواة صمدت!" : L.tr("CORE HELD!")) : (ar ? "النواة طفت" : L.tr("CORE LOST"))
            sub = ar ? "صمدت \(o.waves)/\(DefendRules.waves) موجات" : L.trf("Held {0}/{1} waves", "\(o.waves)", "\(DefendRules.waves)")
            stats.append((ar ? "النواة" : L.tr("Core"), "\(o.coreLeft)%"))
        case .timeAttack:
            let medals = ar ? ["بدون ميدالية", "برونزية", "فضية", "ذهبية"] : ["No medal", "Bronze", "Silver", "Gold"].map(L.tr)
            title = ar ? "انتهى الوقت!" : L.tr("TIME!")
            sub = (ar ? "ميدالية: " : L.tr("Medal: ")) + medals[o.medal]
            stats.append((ar ? "تاغ" : L.tr("Tags"), "\(o.tags)"))
        case .bossRush:
            title = o.won ? (ar ? "خلّصت الزعماء!" : L.tr("RUSH CLEARED!")) : (ar ? "انتهى التحدي" : L.tr("RUSH OVER"))
            sub = o.won ? (ar ? "الوقت " : L.tr("Time ")) + SoloModeMenu.clock(o.seconds) : (ar ? "هزمت \(o.bosses)/5 زعماء" : L.trf("Beat {0}/5 bosses", "\(o.bosses)"))
            stats.append((ar ? "زعماء" : L.tr("Bosses"), "\(o.bosses)/5"))
            stats.append((ar ? "الوقت" : L.tr("Time"), SoloModeMenu.clock(o.seconds)))
        case .waves: break
        }
        stats.append((ar ? "النقاط" : L.tr("Score"), "\(o.score)"))
        stats.append((ar ? "أعلى كومبو" : L.tr("Best combo"), "\(game.bestCombo)"))
        stats.append((ar ? "المهمات" : L.tr("Missions"), "\(game.missions.completed)/\(game.missions.list.count)"))
        stats.append((ar ? "الدقة" : L.tr("Accuracy"), "\(Int((game.engine.accuracy * 100).rounded()))%"))
        // solo: no MVP card (there is only one player); MVP is a party-match thing
        let model = ResultModel(title: title, win: o.won || o.medal > 0, subtitle: sub, mvpName: nil,
                                mvpLine: nil, stats: stats, award: a, xpBefore: game.xpBefore, xpAfter: store.profile.xp, weaponModel: game.hud.weaponModel)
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
            stats.append((ar ? "الآثار" : L.tr("Artifacts"), "\(t.found)/\(t.total)"))
            stats.append((ar ? "النقاط" : L.tr("Score"), "\(hud.score)"))
            let model = ResultModel(title: t.found >= t.total ? (ar ? "لگيت كل الكنوز!" : L.tr("ALL TREASURE FOUND!")) : (ar ? "انتهى الصيد" : L.tr("HUNT OVER")),
                                    win: t.found >= t.total, subtitle: ar ? "صيد كنوز بابل" : L.tr("Babylon treasure hunt"),
                                    mvpName: nil, mvpLine: nil, stats: stats, award: a, xpBefore: game.xpBefore, xpAfter: store.profile.xp, weaponModel: game.hud.weaponModel)
            return ResultCinematic(model: model, primary: (L.t("solo.again"), onAgain), secondary: (L.t("solo.home"), onExit))
                .id(a?.xp ?? -1)
        }
        if solo {
            stats.append((L.lang == .ar ? "الموجة" : L.tr("Wave"), "\(hud.wave)"))
            stats.append((L.lang == .ar ? "النقاط" : L.tr("Score"), "\(hud.score)"))
            stats.append((L.lang == .ar ? "درونات" : L.tr("Drones"), "\(game.engine.dronesCleared)"))
            stats.append((L.lang == .ar ? "أعلى كومبو" : L.tr("Best combo"), "\(game.bestCombo)"))
            stats.append((L.lang == .ar ? "المهمات" : L.tr("Missions"), "\(game.missions.completed)/\(game.missions.list.count)"))
            stats.append((L.lang == .ar ? "الدقة" : L.tr("Accuracy"), "\(Int((game.engine.accuracy * 100).rounded()))%"))
        } else {
            stats.append((L.lang == .ar ? "الحلقات" : L.tr("Rings"), "\(hud.rings)"))
        }
        let best = solo && hud.wave >= store.profile.stats.bestWave && hud.wave > 1
        let model = ResultModel(
            title: solo ? (best ? (L.lang == .ar ? "رقم قياسي!" : L.tr("NEW RECORD!")) : L.t("solo.over").uppercased()) : L.t("home.practice").uppercased(),
            win: best || !solo,
            subtitle: solo ? L.f("solo.best", store.profile.stats.bestWave) : L.f("practice.score", hud.rings),
            mvpName: nil,
            mvpLine: nil,
            stats: stats, award: a, xpBefore: game.xpBefore, xpAfter: store.profile.xp, weaponModel: game.hud.weaponModel)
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
            .background(ChamferRect33(cut: 4.2).fill(Color.black.opacity(0.3)))
            .allowsHitTesting(false)
            .accessibilityIdentifier("missions")
        }
    }
}

/// Build 33: the pause card in the obsidian & gold look: serif title, one gold primary (Resume), the rest as quiet
/// hairline rows, inside the engraved obsidian panel.
struct PauseCard33: View {
    var cameraFailed = false
    var canRestart = true
    var resume: () -> Void
    var restart: () -> Void
    var settings: () -> Void
    var editHUD: () -> Void
    var leave: () -> Void
    var body: some View {
        VStack(spacing: 12) {
            Text(L.t("solo.pause")).font(Theme.title(26)).foregroundStyle(Color(hex: Obsidian33.goldHi))
            EngravedRule33().frame(width: 160)
            if cameraFailed {
                Text(L.lang == .ar ? "الكاميرا وكفت. إذا ما رجعت بعد «كمّل»، اطلع وارجع للعبة." : L.tr("The camera stopped. If it does not come back after Resume, leave and start again."))
                    .font(Theme.body(13, .semibold)).foregroundStyle(Theme.amber).multilineTextAlignment(.center)
            }
            Button(L.t("solo.resume"), action: resume).buttonStyle(NeonButtonStyle(color: Theme.lime))
                .accessibilityIdentifier("resumeButton")
            // build 18: restart the run and open Settings without leaving the match
            if canRestart {
                Button(L.lang == .ar ? "إعادة من البداية" : L.tr("Restart"), action: restart)
                    .buttonStyle(NeonButtonStyle(color: Theme.cyan, filled: false))
                    .accessibilityIdentifier("restartButton")
            }
            Button(L.t("home.settings"), action: settings)
                .buttonStyle(NeonButtonStyle(color: Theme.amber, filled: false))
                .accessibilityIdentifier("pauseSettings")
            // build 28: edit the HUD (move / resize / fade every button) without leaving the match
            Button(L.lang == .ar ? "ترتيب الأزرار" : L.tr("Edit HUD"), action: editHUD)
                .buttonStyle(NeonButtonStyle(color: Theme.cyan, filled: false))
                .accessibilityIdentifier("pauseEditHUD")
            Button(L.t("common.leave"), action: leave).buttonStyle(NeonButtonStyle(color: Theme.magenta, filled: false))
                .accessibilityIdentifier("leaveButton")
        }
        .padding(22)
        .frame(maxWidth: 320)
        .background(ObsidianPanel33(emphasis: true))
    }
}
