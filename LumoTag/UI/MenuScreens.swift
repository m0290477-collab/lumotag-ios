import SwiftUI

// MARK: - D1 Splash

struct SplashView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var pulse = false
    @State private var shown = false

    var body: some View {
        GeometryReader { g in
            ZStack {
                Backdrop(name: "bg_splash")
                Embers()
                VStack(spacing: 6) {
                    Spacer()
                    Wordmark(size: min(g.size.width * 0.105, 120))
                        .scaleEffect(shown ? 1 : 1.08)
                        .opacity(shown ? 1 : 0)
                    if L.isAR {
                        Text("بابل").font(Theme.title(26)).foregroundStyle(Theme.amberHot).opacity(shown ? 1 : 0)
                    }
                    Spacer().frame(height: g.size.height * 0.12)
                    Text(T("TAP TO START", "اضغط للبدء"))
                        .font(Theme.label(22, .semibold)).tracking(L.isAR ? 0 : 2)
                        .foregroundStyle(Theme.text)
                        .shadow(color: .black, radius: 4)
                        .opacity(pulse ? 1 : 0.45)
                        .padding(.bottom, g.size.height * 0.06)
                }
                .frame(maxWidth: .infinity)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                Haptics.shared.ui()
                // build 37 first launch: language, birth year, safety, then sign-in
                app.go(!store.profile.onboarded ? .onboarding : (store.profile.signIn == nil ? .signIn : .home))
            }
        }
        .onAppear {
            SFX.shared.playMusic("music_menu")
            withAnimation(.easeOut(duration: 0.9)) { shown = true }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulse = true }
            // build 38: Settings > Gameplay > Intro on launch off = straight past the title screen
            let p = store.profile
            if !SnapshotEnv.active && !p.settings.introOnLaunch && p.onboarded && p.signIn != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { app.go(.home) }
            }
        }
        .accessibilityIdentifier("screen.splash")
    }
}

// MARK: - D2 Sign in

struct SignInView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @ObservedObject private var gc = GameCenter.shared

    var body: some View {
        GeometryReader { g in
            ZStack {
                Backdrop(name: "bg_signin")
                Embers(tint: Theme.teal.opacity(0.8), smoke: false)
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 8) {
                        Wordmark(size: min(g.size.width * 0.06, 64), flare: false)
                        Text(T("Your room is the arena", "غرفتك هي الساحة"))
                            .font(Theme.label(20, .medium)).foregroundStyle(Theme.text.opacity(0.9))
                            .shadow(color: .black, radius: 4)
                    }
                    .padding(.leading, g.size.width * 0.05)
                    Spacer()
                    VStack(spacing: 16) {
                        Spacer()
                        if Flags.appleSignIn {
                            GlassButton(title: T("Sign in with Apple", "تسجيل الدخول عبر Apple"), tint: .white, icon: "apple.logo") { apple() }
                                .accessibilityIdentifier("signin.apple")
                        }
                        GlassButton(title: gc.state == .signingIn ? T("Connecting…", "جاري الاتصال…") : "Game Center", tint: Theme.teal, icon: "gamecontroller.fill") { gameCenter() }
                            .accessibilityIdentifier("signin.gamecenter")
                        GlassButton(title: T("Play as Guest", "العب كضيف"), tint: Theme.steel, icon: "person.fill") { guest() }
                            .accessibilityIdentifier("signin.guest")
                        Text(T("Your Apple ID keeps your progress, Sparks and items in iCloud. Game Center keeps your ranks.", "Apple ID يحفظ تقدمك وشراراتك وأغراضك على iCloud. Game Center يحفظ ترتيبك."))
                            .font(Theme.label(12)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
                        Spacer().frame(height: g.size.height * 0.04)
                    }
                    .frame(width: min(360, g.size.width * 0.36))
                    .padding(.trailing, g.size.width * 0.04)
                }
            }
        }
        .accessibilityIdentifier("screen.signin")
        .onChange(of: gc.state) { _, s in
            if s == .failed { app.say(T("Game Center isn't available. You can play as a guest.", "Game Center مو متوفر. تكدر تلعب كضيف.")) }
        }
    }

    private func gameCenter() {
        GameCenter.shared.onSignedIn = {
            store.update { $0.signIn = .gameCenter; $0.name = GameCenter.shared.alias }
            Task { await GameCenter.shared.syncBests(store) }
            app.go(.home)
        }
        GameCenter.shared.signIn(interactive: true)
    }

    private func apple() {
        store.signInWithApple { ok in
            if ok { app.say(T("Signed in. Your progress is saved to your Apple ID (iCloud).", "تم الدخول. تقدمك محفوظ على Apple ID (iCloud).")); app.go(.home) }
            else { app.say(T("Sign in with Apple did not finish. You can try again or play as a guest.", "ما كمل الدخول عبر Apple. جرّب مرة ثانية أو العب كضيف.")) }
        }
    }

    private func guest() {
        store.update { $0.signIn = .guest }
        app.go(.home)
    }
}

// MARK: - D4 Home

struct HomeView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var appear = false
    @State private var showDaily = false
    @State private var showMissions = false

    var body: some View {
        let p = store.profile
        GeometryReader { g in
            ZStack {
                // build 38 (owner 12:06 PST): the equipped Background is the Home backdrop
                MenuBackdrop(fallback: "bg_home")
                Embers()
                // build 37: no opacity fade on the hero (the Arabic 16e snapshot caught it invisible)
                // build 38 (owner 11:50 PST "everything too close"): smaller hero, clear of the bottom row
                WeaponHero(weapon: p.equippedWeapon.id, skin: p.equippedSkin, glow: p.equippedWeapon.beamColor)
                    .frame(width: g.size.width * 0.56, height: g.size.height * 0.56)
                    .scaleEffect(appear ? 1 : 0.94)
                    .position(x: g.size.width * 0.5, y: g.size.height * 0.45)
                VStack {
                    HStack(alignment: .top) {
                        Wordmark(size: 30, flare: false)
                            .padding(.top, 6)
                        MiniPlayer(profile: p) { app.go(.profile) }
                            .padding(.leading, 10)
                        Spacer()
                        Button { Haptics.shared.ui(); showMissions = true } label: {
                            Image(systemName: "checklist").font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.text.opacity(0.85))
                                .frame(width: 40, height: 36)
                                .background(Plate(cut: 8).fill(Color.black.opacity(0.5)))
                                .overlay(alignment: .topTrailing) {
                                    if Missions.unclaimed(p) > 0 { Circle().fill(Theme.danger).frame(width: 9, height: 9).offset(x: 2, y: -2) }
                                }
                        }
                        .buttonStyle(PressScale())
                        .accessibilityIdentifier("home.missions")
                        Button { Haptics.shared.ui(); app.showSettings = true } label: {
                            Image(systemName: "gearshape.fill").font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.text.opacity(0.85))
                                .frame(width: 42, height: 40)
                                .background(Plate(cut: 8).fill(Color.black.opacity(0.5)))
                        }
                        .buttonStyle(PressScale())
                        .accessibilityIdentifier("home.settings")
                        CurrencyChip(amount: p.sparks)
                    }
                    Spacer()
                    HStack(alignment: .center) {
                        HStack(alignment: .top, spacing: 4) {
                            IconTile(icon: "wrench.and.screwdriver.fill", title: T("Armory", "الأسلحة")) { app.go(.armory) }
                            IconTile(icon: "cart.fill", title: T("Store", "المتجر")) { app.go(.store) }
                            IconTile(icon: "shield.lefthalf.filled", title: T("Leagues", "الدوريات"), badge: League.weekendOpen(Date()) && p.league.tourneyTries == 0) { app.go(.leagues) }
                            IconTile(icon: "trophy.fill", title: T("Ranks", "الترتيب")) { app.go(.ranks) }
                            IconTile(icon: "dial.medium.fill", title: T("Spin", "العجلة"), badge: SpinWheel.available(p)) { app.go(.spin) }
                            IconTile(icon: "flag.checkered", title: T("Season", "الموسم"), badge: Season39.level(p.x.seasonXP) > p.x.seasonFree.count) { app.go(.season) }
                            IconTile(icon: "tray.full.fill", title: T("My Items", "أغراضي")) { app.go(.items) }
                            IconTile(icon: "person.3.fill", title: T("Friends", "الأصدقاء")) { app.go(.lobby) }
                        }
                        Spacer()
                        AmberButton(title: T("PLAY", "العب"), height: 54, minWidth: 160) { app.go(.modes) }
                            .accessibilityIdentifier("home.play")
                    }
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 16)
                if showDaily { DailyRewardSheet { withAnimation { showDaily = false } }.transition(.opacity) }
                if showMissions { MissionsView { withAnimation { showMissions = false } }.transition(.opacity) }
            }
        }
        .onAppear {
            if SnapshotEnv.active { appear = true } else { withAnimation(.spring(duration: 0.6)) { appear = true } }
            store.rollMissions()
            // build 38: the daily reward greets the player once a day (UTC)
            if !SnapshotEnv.active && store.profile.onboarded && DailyLogin.due(store.profile) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { withAnimation { showDaily = true } }
            }
        }
        .accessibilityIdentifier("screen.home")
    }
}

// MARK: - D5 Modes

struct ModesView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var picked: GameMode?
    @State private var appear = false
    @State private var group: GameMode.Group = .solo
    init(group: GameMode.Group = .solo) { _group = State(initialValue: group) }

    var body: some View {
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [Color(hex: 0x1A222A), Color(hex: 0x0B0F13)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                if let id = store.profile.wearing(.background), !Cosmetics.isDefault(id), let c = Cosmetics.item(id) {
                    BackgroundArt(item: c).ignoresSafeArea().overlay(Color.black.opacity(0.45).ignoresSafeArea())
                }
                Plate(cut: 26, cutTopLeading: true, cutBottomTrailing: true, cutTopTrailing: true, cutBottomLeading: true)
                    .stroke(LinearGradient(colors: [Theme.steel.opacity(0.5), Theme.steel.opacity(0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
                    .padding(8)
                    .ignoresSafeArea()
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        BackButton(title: T("SELECT MODE", "اختر الطور")) { app.go(.home) }
                        Spacer()
                        // build 39: mode picker tabs (solo / challenges / with friends)
                        ForEach(GameMode.Group.allCases) { gr in
                            Button { Haptics.shared.tick(); withAnimation(.easeOut(duration: 0.15)) { group = gr } } label: {
                                Text(gr.title).font(Theme.label(12, .heavy)).lineLimit(1)
                                    .foregroundStyle(group == gr ? Color.black : Theme.text)
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .background(Capsule().fill(group == gr ? Theme.amberHot : Color.black.opacity(0.5)))
                            }
                            .accessibilityIdentifier("modes.tab." + gr.rawValue)
                        }
                    }
                    let list = GameMode.modes(group)
                    let n = CGFloat(max(3, min(4, list.count)))
                    let w = min(230, (g.size.width - 40 - (n - 1) * 14) / n)
                    let h = min(g.size.height - 100, w * 1.5)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(Array(list.enumerated()), id: \.element) { i, m in
                                PosterCard(mode: m, best: store.profile.bests[m.rawValue], selected: picked == m, width: w, height: h)
                                    .opacity(appear ? 1 : 0)
                                    .offset(y: appear ? 0 : 30)
                                    .animation(.spring(duration: 0.5).delay(Double(i) * 0.05), value: appear)
                                    .onTapGesture { tap(m) }
                                    .accessibilityIdentifier("mode." + m.rawValue)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .environment(\.layoutDirection, .leftToRight)
                }
                .padding(.horizontal, 20).padding(.vertical, 14)
            }
        }
        .onAppear { appear = true }
        .accessibilityIdentifier("screen.modes")
    }

    private func tap(_ m: GameMode) {
        if m.party { Haptics.shared.ui(); app.partyMode = m; app.go(.lobby); return }
        Haptics.shared.ui()
        withAnimation(.easeOut(duration: 0.15)) { picked = m }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { app.go(.match(m)) }
    }
}

struct PosterCard: View {
    let mode: GameMode
    let best: Int?
    let selected: Bool
    let width: CGFloat
    let height: CGFloat
    var body: some View {
        ZStack(alignment: .bottom) {
            Art.image(mode.poster).resizable().scaledToFill().frame(width: width, height: height).clipped()
                .saturation(mode.available ? 1 : 0.35)
                .brightness(mode.available ? 0 : -0.15)
            LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
            VStack(spacing: 3) {
                Text(mode.title).font(Theme.title(min(26, width * 0.15))).foregroundStyle(mode.tint)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .shadow(color: mode.tint.opacity(0.6), radius: 6)
                if !mode.available {
                    Text(T("SOON", "قريباً")).font(Theme.label(12, .bold)).foregroundStyle(.black)
                        .padding(.horizontal, 8).padding(.vertical, 2).background(Capsule().fill(Theme.steel))
                } else if let b = best {
                    Text(mode.lowerIsBetter ? T("BEST ", "الأفضل ") + Clock.text(Double(b) / 100) : T("BEST ", "الأفضل ") + b.grouped)
                        .font(Theme.label(11, .semibold)).foregroundStyle(Theme.text.opacity(0.8))
                } else {
                    Text(mode.rule).font(Theme.label(10, .medium)).foregroundStyle(Theme.text.opacity(0.75))
                        .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                        .padding(.horizontal, 6)
                }
            }
            .padding(.bottom, 14)
        }
        .frame(width: width, height: height)
        .overlay(Rectangle().stroke(selected ? Theme.amberHot : Theme.steel.opacity(0.35), lineWidth: selected ? 3 : 1))
        .shadow(color: selected ? Theme.amber.opacity(0.7) : .clear, radius: 14)
        .scaleEffect(selected ? 1.03 : 1)
        .contentShape(Rectangle())
        .accessibilityIdentifier("mode." + mode.rawValue)
    }
}

/// Small profile chip on Home (avatar, name, level, league crest); opens the Profile screen.
struct MiniPlayer: View {
    let profile: Profile
    let action: () -> Void
    var body: some View {
        let av = Cosmetics.item(profile.wearing(.avatar) ?? "avatar.default")
        let fr = Cosmetics.item(profile.wearing(.frame) ?? "frame.default")
        Button(action: { Haptics.shared.ui(); action() }) {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(av?.color2 ?? Theme.gunmetal).frame(width: 30, height: 30)
                    Image(systemName: av?.symbol ?? "person.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(av?.color ?? Theme.text)
                    Circle().stroke(fr?.color ?? Theme.steel, lineWidth: 2).frame(width: 34, height: 34)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(profile.name).font(Theme.label(13, .bold)).foregroundStyle(Theme.text).lineLimit(1)
                    Text(T("LV ", "مستوى ") + "\(profile.level)").font(Theme.label(10, .heavy)).foregroundStyle(Theme.amberHot)
                }
                LeagueCrest(tier: profile.leagueTier, size: 16)
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Plate(cut: 8).fill(Color.black.opacity(0.5)))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("home.profile")
    }
}

enum Clock {
    static func text(_ s: Double) -> String {
        let t = max(0, s)
        return String(format: "%d:%05.2f", Int(t) / 60, t.truncatingRemainder(dividingBy: 60))
    }
}
