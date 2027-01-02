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

// MARK: - D4 Home (build 40: clean top tab bar, big PLAY, a weapon you can turn and pinch)

struct HomeView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var appear = false
    @State private var showDaily = false
    @State private var showMissions = false

    var body: some View {
        let p = store.profile
        let w = p.equippedWeapon
        GeometryReader { g in
            // b45 (owner IMG_0414, iPhone 17 Pro Max): every phone puts the weapon name above the quick row; only iPad keeps it under the operator
            let compact = g.size.width < 1000
            ZStack {
                // build 38 (owner 12:06 PST): the equipped Background is the Home backdrop
                MenuBackdrop(fallback: "bg_home")
                Embers()
                // build 41 (owner items 8/9): the player's chosen body stands holding the equipped weapon; drag turns both,
                // pinch zooms, tap the weapon = Armory, tap the body = Profile > Look
                VStack(spacing: 4) {
                    HomeOperator(profile: p, openArmory: { app.go(.armory) }, openLook: { app.profileTab = .look; app.go(.profile) })
                        .frame(width: min(g.size.width * 0.38, g.size.height * 0.95), height: g.size.height * 0.74)   // b43: bigger stage
                        .scaleEffect(appear ? 1 : 0.94)
                    // build 41 fix (iPhone SE: the name ran into the Ranks pill): narrow screens put it in the bottom row
                    if !compact { weaponLabel(w, compact: false) }
                }
                .position(x: g.size.width * 0.5, y: g.size.height * 0.55)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 8) {
                        TopTabBar(current: .home, badges: badges(p)) { t in app.go(t.screen) }
                        Spacer(minLength: 4)
                        Button { Haptics.shared.ui(); showMissions = true } label: {
                            Image(systemName: "checklist").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.text.opacity(0.85))
                                .frame(width: 36, height: 34)
                                .background(Plate(cut: 7).fill(Color.black.opacity(0.5)))
                                .overlay(alignment: .topTrailing) {
                                    if Missions.unclaimed(p) > 0 { Circle().fill(Theme.danger).frame(width: 8, height: 8).offset(x: 2, y: -2) }
                                }
                        }
                        .buttonStyle(PressScale())
                        .accessibilityIdentifier("home.missions")
                        Button { Haptics.shared.ui(); app.showSettings = true } label: {
                            Image(systemName: "gearshape.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.text.opacity(0.85))
                                .frame(width: 36, height: 34)
                                .background(Plate(cut: 7).fill(Color.black.opacity(0.5)))
                        }
                        .buttonStyle(PressScale())
                        .accessibilityIdentifier("home.settings")
                        CurrencyChip(amount: p.sparks)
                    }
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 6) {
                            Wordmark(size: 22, flare: false)
                            MiniPlayer(profile: p) { app.go(.profile) }
                        }
                        Spacer()
                    }
                    Spacer()
                    HStack(alignment: .bottom, spacing: 8) {
                        // b44 (owner "ترتيب"): one tidy row of three: Spin, Compete (Leagues + Ranks), Achievements.
                        // My Items lives in the Armory (its Inventory page).
                        // b44 fix: on phones the weapon label sits above the row (it overlapped Achievements).
                        VStack(alignment: .leading, spacing: 6) {
                        if compact { weaponLabel(w, compact: true) }
                        HStack(spacing: 6) {
                            QuickPill(icon: "dial.medium.fill", title: T("Spin", "العجلة"), badge: SpinWheel.available(p)) { app.go(.spin) }
                            Menu {
                                Button { app.go(.leagues) } label: { Label(T("Leagues", "الدوريات"), systemImage: "shield.lefthalf.filled") }
                                Button { app.go(.ranks) } label: { Label(T("Ranks", "الترتيب"), systemImage: "trophy.fill") }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "flag.2.crossed.fill").font(.system(size: 12, weight: .bold))
                                    Text(T("Compete", "المنافسة")).font(Theme.label(11, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                                }
                                .foregroundStyle(Theme.text)
                                .padding(.horizontal, 9).frame(height: 28)
                                .background(Capsule().fill(Color.black.opacity(0.55)))
                                .overlay(Capsule().stroke(Theme.steel.opacity(0.3), lineWidth: 1))
                                .overlay(alignment: .topTrailing) {
                                    if League.weekendOpen(Date()) && p.league.tourneyTries == 0 { Circle().fill(Theme.danger).frame(width: 8, height: 8).offset(x: 1, y: -1) }
                                }
                            }
                            .accessibilityIdentifier("home.compete")
                            QuickPill(icon: "medal.fill", title: T("Achievements", "الإنجازات")) { app.go(.achievements) }
                        }
                        }
                        Spacer(minLength: 6)
                        VStack(alignment: .trailing, spacing: 6) {
                            // build 41 (owner IMG_0370): the Season card sits right above PLAY; the weekly mode moves into PLAY's caption
                            SeasonCard41(profile: p) { app.go(.season) }
                            // b47 (owner 01:37 / 02:23): playing with friends in the same room is the headline, first on
                            // Home; PLAY (solo camera modes + Galaxy) sits beside it
                            VStack(alignment: .trailing, spacing: 2) {
                                HStack(spacing: 8) {
                                    GlassButton(title: T("PLAY", "العب"), tint: Theme.steel, height: 58, icon: "play.fill") { app.go(.modes) }
                                        .frame(width: compact ? 104 : 130)
                                        .accessibilityIdentifier("home.play")
                                    AmberButton(title: T("FRIENDS", "الأصدقاء"), height: 58, minWidth: compact ? 176 : 214) {
                                        app.partyMode = .ffa; app.go(.lobby)
                                    }
                                    .accessibilityIdentifier("home.friends")
                                }
                                .environment(\.layoutDirection, .leftToRight)
                                Text(T("SAME ROOM · 2-8 PHONES · NO INTERNET", "نفس الغرفة · ٢-٨ أجهزة · بدون إنترنت"))
                                    .font(Theme.label(9.5, .heavy)).foregroundStyle(Theme.amberHot).lineLimit(1).minimumScaleFactor(0.6)
                                    .frame(maxWidth: compact ? 288 : 352, alignment: .trailing)
                                    .padding(.bottom, Device41.pad ? 14 : 0)   // b43/b47: iPad line off the bottom edge
                            }
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                if showDaily { DailyRewardSheet { withAnimation { showDaily = false } }.transition(.opacity) }
                if showMissions { MissionsView { withAnimation { showMissions = false } }.transition(.opacity) }
            }
        }
        .onAppear {
            if SnapshotEnv.active { appear = true } else { withAnimation(.spring(duration: 0.6)) { appear = true } }
            store.rollMissions()
            store.update { _ in }   // b44: converts any old Shards into Sparks
            let conv = UserDefaults.standard.integer(forKey: ProfileStore.convertedKey)
            if conv > 0 {
                UserDefaults.standard.set(0, forKey: ProfileStore.convertedKey)
                app.say(T("Shards converted to \(conv.grouped) Sparks", "تحوّلت الشظايا إلى \(conv.grouped) شرارة"))
            }
            // build 38: the daily reward greets the player once a day (UTC)
            if !SnapshotEnv.active && store.profile.onboarded && DailyLogin.due(store.profile) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { withAnimation { showDaily = true } }
            }
        }
        .accessibilityIdentifier("screen.home")
    }

    /// The equipped weapon's name under the player (tap = Armory).
    private func weaponLabel(_ w: Weapon, compact: Bool) -> some View {
        Button { Haptics.shared.ui(); app.go(.armory) } label: {
            HStack(spacing: 6) {
                Text(w.name).font(Theme.title(compact ? 15 : 17)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.5)
                RarityTag(r: w.tierRarity)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.dim)
            }
            .padding(.horizontal, compact ? 9 : 12).padding(.vertical, 4)
            .background(Capsule().fill(Color.black.opacity(0.5)))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("home.weaponName")
    }

    private func badges(_ p: Profile) -> Set<HomeTab> {
        var b: Set<HomeTab> = []
        if Season39.level(p.x.seasonXP) > p.x.seasonFree.count { b.insert(.season) }
        if Deals39.special(p) != nil { b.insert(.store) }
        return b
    }
}

/// The equipped weapon on Home: the 3D stand on a phone (drag 360, pinch, tap = Armory), the picture elsewhere.
struct HomeWeapon: View {
    let weapon: Weapon
    let skin: String
    let open: () -> Void
    var body: some View {
        if WeaponStage.twoD {
            WeaponHero(weapon: weapon.id, skin: skin, glow: weapon.beamColor)
                .contentShape(Rectangle())
                .onTapGesture { Haptics.shared.ui(); open() }
        } else {
            WeaponStage3D(weapon: weapon, skin: skin, fireTick: 0, home: true, onTap: open)
                .accessibilityIdentifier("home.stage3d")
        }
    }
}

// MARK: - D5 Modes (build 40, owner IMG_0347 as a LAYOUT idea: big illustrated tilted cards, our own art)

struct ModesView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var picked: GameMode?
    @State private var group: GameMode.Group?
    /// Build 41 (owner 20:22 PST): the first choice is Camera Play (every AR mode) or Galaxy Play (no camera).
    @State private var camera = false
    init(group: GameMode.Group? = nil, camera: Bool = false) {
        // b43: Galaxy Play has its own menus (Galaxy43Hub); the old Galaxy mode list is never shown
        _group = State(initialValue: group == .galaxy ? nil : group)
        _camera = State(initialValue: camera || (group?.camera ?? false))
    }

    var body: some View {
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [Color(hex: 0x10305A), Color(hex: 0x071426)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                if let id = store.profile.wearing(.background), !Cosmetics.isDefault(id), let c = Cosmetics.item(id) {
                    BackgroundArt(item: c).ignoresSafeArea().overlay(Color.black.opacity(0.5).ignoresSafeArea())
                }
                ModesBackdrop().ignoresSafeArea()
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        BackButton(title: group?.title ?? (camera ? T("CAMERA PLAY", "لعب الكاميرا") : T("SELECT MODE", "اختر الطور"))) {
                            withAnimation(.easeOut(duration: 0.2)) {
                                if let gr = group { group = nil; camera = gr.camera } else if camera { camera = false } else { app.go(.home) }
                            }
                        }
                        Spacer()
                        CurrencyChip(amount: store.profile.sparks)
                    }
                    let h = max(160, g.size.height - 96)
                    if let gr = group {
                        let list = GameMode.modes(gr)
                        let w = min(h * 0.74, (g.size.width - 60) / (g.size.width / max(1, g.size.height) < 1.6 && list.count <= 4 ? CGFloat(list.count) + 0.15 : 3.15))   // b42: iPad shows all four Galaxy modes
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(list) { m in
                                    ModeCard40(art: ModeCard40.art(m), title: m.title, line: line(m), tint: m.tint,
                                               badge: m == WeeklyMode40.current() ? T("WEEKLY", "الأسبوعي") : nil,
                                               selected: picked == m, width: w, height: h)
                                        .onTapGesture { tap(m) }
                                        .accessibilityIdentifier("mode." + m.rawValue)
                                }
                            }
                            .padding(.horizontal, 6)
                        }
                        .environment(\.layoutDirection, .leftToRight)
                    } else if !camera {
                        // build 41: Camera Play | Galaxy Play
                        let w = min(h * 0.74, (g.size.width - 60) / 2.6)
                        HStack(spacing: 18) {
                            ModeCard40(art: "mode41_g_camera", title: T("CAMERA PLAY", "لعب الكاميرا"),
                                       line: Device41.worldTracking ? T("Your room is the arena · 13 camera modes", "غرفتك هي الساحة · ١٣ طور كاميرا")
                                                                    : T("Needs an iPhone / iPad with ARKit world tracking", "يحتاج آيفون / آيباد يدعم ARKit"),
                                       tint: Color(hex: 0xFFB43C), badge: nil, selected: false, width: w, height: h)
                                .opacity(Device41.worldTracking ? 1 : 0.5)
                                .onTapGesture {
                                    Haptics.shared.ui()
                                    guard Device41.worldTracking else { app.say(T("Camera Play needs ARKit. Galaxy Play works on this device.", "لعب الكاميرا يحتاج ARKit. لعب المجرة يشتغل على هالجهاز.")); return }
                                    withAnimation(.easeOut(duration: 0.2)) { camera = true }
                                }
                                .accessibilityIdentifier("modes.camera")
                            ModeCard40(art: "mode41_g_galaxy", title: T("GALAXY PLAY", "لعب المجرة"),
                                       line: T("Cockpit flight · 4 modes · 30 missions · 5 bosses · no camera", "طيران من القمرة · ٤ أطوار · ٣٠ مهمة · ٥ زعماء · بدون كاميرا"),
                                       tint: Color(hex: 0x8F7CFF), badge: T("NEW", "جديد"), selected: false, width: w, height: h)
                                .onTapGesture { Haptics.shared.ui(); app.go(.galaxy) }   // b43: the Galaxy Play menus
                                .accessibilityIdentifier("modes.galaxy")
                        }
                        .frame(maxWidth: .infinity)
                        .environment(\.layoutDirection, .leftToRight)
                    } else {
                        let w = min(h * 0.74, (g.size.width - 60) / 3)
                        HStack(spacing: 14) {
                            ForEach(GameMode.Group.cameraGroups) { gr in
                                ModeCard40(art: "mode40_g_" + gr.rawValue, title: gr.title, line: groupLine(gr), tint: groupTint(gr),
                                           badge: nil, selected: false, width: w, height: h)
                                    .onTapGesture { Haptics.shared.ui(); withAnimation(.easeOut(duration: 0.2)) { group = gr } }
                                    .accessibilityIdentifier("modes.tab." + gr.rawValue)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .environment(\.layoutDirection, .leftToRight)
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 12)
            }
        }
        .accessibilityIdentifier("screen.modes")
    }

    private func line(_ m: GameMode) -> String {
        if let b = store.profile.bests[m.rawValue] {
            return m.lowerIsBetter ? T("BEST ", "الأفضل ") + Clock.text(Double(b) / 100) : T("BEST ", "الأفضل ") + b.grouped
        }
        return m.rule
    }
    private func groupLine(_ g: GameMode.Group) -> String {
        switch g {
        case .solo: return store.profile.bestWave > 0 ? T("BEST WAVE ", "أفضل موجة ") + "\(store.profile.bestWave)" : T("Drones, bosses and the clock", "درونات وزعماء ووقت")
        case .challenge: return T("7 special rules · weekly mode", "٧ قواعد خاصة · طور الأسبوع")
        case .party: return T("Same room or Game Center friends", "نفس الغرفة أو أصدقاء Game Center")
        case .galaxy: return T("4 modes · 5 galaxies · no camera", "٤ أطوار · ٥ مجرات · بدون كاميرا")
        }
    }
    private func groupTint(_ g: GameMode.Group) -> Color {
        switch g {
        case .solo: return Color(hex: 0xFFB43C)
        case .challenge: return Color(hex: 0xFF4FD8)
        case .party: return Color(hex: 0xB77CFF)
        case .galaxy: return Color(hex: 0x8F7CFF)
        }
    }

    private func tap(_ m: GameMode) {
        if m.party { Haptics.shared.ui(); app.partyMode = m; app.go(.lobby); return }
        Haptics.shared.ui()
        withAnimation(.easeOut(duration: 0.15)) { picked = m }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { app.go(.match(m)) }
    }
}

/// Diagonal light bands behind the mode cards (drawn, no picture).
struct ModesBackdrop: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            for i in 0..<3 {
                let x = w * (0.35 + CGFloat(i) * 0.18)
                var p = Path()
                p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x + w * 0.12, y: 0))
                p.addLine(to: CGPoint(x: x - w * 0.18, y: h)); p.addLine(to: CGPoint(x: x - w * 0.3, y: h)); p.closeSubpath()
                ctx.fill(p, with: .color(Color(hex: 0x3F9EFF, alpha: 0.07 + Double(i) * 0.02)))
            }
            var y: CGFloat = h * 0.1
            while y < h * 0.5 {
                var p = Path(); p.move(to: CGPoint(x: w * 0.55, y: y)); p.addLine(to: CGPoint(x: w * 0.8, y: y - h * 0.3))
                ctx.stroke(p, with: .color(Color.white.opacity(0.06)), lineWidth: 1); y += 9
            }
        }
        .allowsHitTesting(false)
    }
}

/// Parallelogram card outline (cards lean like the layout idea, drawn in our own style).
struct LeanCard: Shape {
    var lean: CGFloat = 0.07
    func path(in r: CGRect) -> Path {
        let d = r.width * lean
        var p = Path()
        p.move(to: CGPoint(x: r.minX + d, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - d, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Big illustrated mode card: our own generated art (Resources/Art/mode40_*.webp), a title, a best / rule line and a
/// coloured bottom bar.
struct ModeCard40: View {
    let art: String
    let title: String
    let line: String
    let tint: Color
    let badge: String?
    let selected: Bool
    let width: CGFloat
    let height: CGFloat
    static func art(_ m: GameMode) -> String { m.galaxy ? "mode41_" + m.rawValue : (m == .teams ? "mode40_g_party" : "mode40_" + m.rawValue) }
    var body: some View {
        ZStack(alignment: .bottom) {
            Art.image(art).resizable().scaledToFill().frame(width: width, height: height).clipped()
            LinearGradient(colors: [.clear, .black.opacity(0.88)], startPoint: .center, endPoint: .bottom)
            VStack(spacing: 4) {
                Text(title).font(.system(size: min(30, width * 0.13), weight: .black).width(.condensed)).italic()
                    .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
                    .shadow(color: .black.opacity(0.7), radius: 3, y: 2)
                Text(line).font(Theme.label(11, .semibold)).foregroundStyle(tint)
                    .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.6)
                    .padding(.horizontal, width * 0.08)
                Rectangle().fill(tint).frame(height: 5).padding(.top, 6)
            }
            if let b = badge {
                VStack {
                    Text(b).font(Theme.label(10, .heavy)).foregroundStyle(.black)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(Theme.amberHot))
                        .padding(.top, 10)
                    Spacer()
                }
            }
        }
        .frame(width: width, height: height)
        .clipShape(LeanCard())
        .overlay(LeanCard().stroke(selected ? Theme.amberHot : Color.white.opacity(0.18), lineWidth: selected ? 3 : 1))
        .shadow(color: selected ? tint.opacity(0.8) : .black.opacity(0.5), radius: selected ? 16 : 10, y: 6)
        .scaleEffect(selected ? 1.03 : 1)
        .contentShape(LeanCard())
    }
}

/// Home profile chip (build 40 bug A1: reads the one live profile): avatar / photo, name, level with its band colour,
/// XP bar, league crest; opens Profile.
struct MiniPlayer: View {
    let profile: Profile
    let action: () -> Void
    var body: some View {
        let fr = Cosmetics.item(profile.wearing(.frame) ?? "frame.default")
        let band = profile.band
        Button(action: { Haptics.shared.ui(); action() }) {
            HStack(spacing: 8) {
                ZStack {
                    AvatarView(profile: profile, size: 32)
                    Circle().stroke(fr?.color ?? Theme.steel, lineWidth: 2).frame(width: 36, height: 36)
                }
                VStack(alignment: .leading, spacing: 2) {
                    NameText(name: profile.name, colorID: profile.wearing(.namecolor), size: 14)
                    HStack(spacing: 5) {
                        Text(T("LV ", "مستوى ") + "\(profile.level)").font(Theme.label(10, .heavy)).foregroundStyle(band.color).lineLimit(1).fixedSize()
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.15))
                                Capsule().fill(band.gradient).frame(width: max(3, g.size.width * CGFloat(profile.levelProgress)))
                            }
                        }
                        .frame(width: 70, height: 4)
                        .environment(\.layoutDirection, .leftToRight)
                    }
                }
                LeagueCrest(tier: profile.leagueTier, size: 16)
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Plate(cut: 8).fill(Color.black.opacity(0.55)))
            .overlay(Plate(cut: 8).stroke(band.color.opacity(0.5), lineWidth: 1))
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
