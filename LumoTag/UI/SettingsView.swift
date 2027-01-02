import SwiftUI
import UserNotifications

/// Build 37: the full 8-tab Settings of the old game (about 60 controls) in the v3 look: side tabs, cut-corner
/// plates, teal / amber. Every setting is saved in GameSettings and applied at once (Boot.apply).
struct SettingsView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    enum Tab: String, CaseIterable, Identifiable {
        case graphics, controls, audio, hud, account, access, language, help
        var id: String { rawValue }
        var title: String {
            switch self {
            case .graphics: return T("Graphics", "الرسوميات")
            case .controls: return T("Controls", "التحكم")
            case .audio: return T("Audio", "الصوت")
            case .hud: return T("HUD", "الواجهة")
            case .account: return T("Account", "الحساب")
            case .access: return T("Accessibility", "سهولة الوصول")
            case .language: return T("Language", "اللغة")
            case .help: return T("Help", "مساعدة")
            }
        }
        var icon: String {
            switch self {
            case .graphics: return "sparkles.tv"
            case .controls: return "gamecontroller.fill"
            case .audio: return "speaker.wave.2.fill"
            case .hud: return "scope"
            case .account: return "person.crop.circle.fill"
            case .access: return "accessibility"
            case .language: return "globe"
            case .help: return "questionmark.circle.fill"
            }
        }
    }
    @State var tab: Tab = .graphics
    @State private var editingHUD = false
    var onDone: (() -> Void)?

    var body: some View {
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [Color(hex: 0x141B21), Color(hex: 0x07090B)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(T("SETTINGS", "الإعدادات")).font(Theme.title(26)).foregroundStyle(Theme.text).padding(.bottom, 4)
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 5) {
                                ForEach(Tab.allCases) { t in tabButton(t) }
                            }
                        }
                    }
                    .frame(width: min(200, g.size.width * 0.24))
                    VStack(spacing: 8) {
                        HStack {
                            Text(tab.title).font(Theme.title(24)).foregroundStyle(Theme.amberHot)
                            Spacer()
                            Button { Haptics.shared.ui(); close() } label: {
                                Text(T("Done", "تم")).font(Theme.label(15, .bold)).foregroundStyle(.black)
                                    .padding(.horizontal, 18).padding(.vertical, 7).background(Capsule().fill(Theme.amberHot))
                            }
                            .accessibilityIdentifier("settings.done")
                        }
                        ScrollView(.vertical, showsIndicators: true) {
                            VStack(spacing: 8) { content }
                                .padding(.bottom, 20)
                        }
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 12)
                if editingHUD {
                    HUDEditorView(backdrop: true) { editingHUD = false }
                }
            }
        }
        .environment(\.layoutDirection, L.layout)
        .tint(Theme.amber)
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("screen.settings")
    }

    private func close() {
        if let onDone { onDone() } else { dismiss() }
    }

    private func tabButton(_ t: Tab) -> some View {
        Button { Haptics.shared.tick(); withAnimation(.easeOut(duration: 0.15)) { tab = t } } label: {
            HStack(spacing: 10) {
                Image(systemName: t.icon).font(.system(size: 15, weight: .semibold)).frame(width: 22)
                Text(t.title).font(Theme.label(15, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .foregroundStyle(tab == t ? Color.black : Theme.text)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(Plate(cut: 7).fill(tab == t ? AnyShapeStyle(Theme.amberHot) : AnyShapeStyle(Color.white.opacity(0.06))))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("settings.tab." + t.rawValue)
    }

    // MARK: binding helper

    private func b<V>(_ kp: WritableKeyPath<GameSettings, V>) -> Binding<V> {
        Binding(get: { store.profile.settings[keyPath: kp] },
                set: { v in store.update { $0.settings[keyPath: kp] = v }; Boot.apply(store.profile.settings) })
    }

    @ViewBuilder private var content: some View {
        switch tab {
        case .graphics: graphics
        case .controls: controls
        case .audio: audio
        case .hud: hudTab
        case .account: AccountSettings()
        case .access: access
        case .language: language
        case .help: help
        }
    }

    private var graphics: some View {
        VStack(spacing: 8) {
            SSection(T("Quality", "الجودة")) {
                ChoiceRow(title: T("Quality", "الجودة"), options: [T("Auto", "تلقائي"), T("Low", "منخفضة"), T("Medium", "متوسطة"), T("High", "عالية")], selection: b(\.qualityPreset))
                QualityNow()
                ToggleRow(title: T("60 FPS", "٦٠ إطار"), note: T("Off = 30 fps camera and game: cooler phone, longer battery.", "مطفي = ٣٠ إطار: الجهاز أبرد والبطارية تدوم."), isOn: b(\.fps60))
                ToggleRow(title: T("Battery saver", "توفير البطارية"), note: T("Lowest quality all the time.", "أقل جودة دائماً."), isOn: b(\.batterySaver))
            }
            SSection(T("Effects", "المؤثرات")) {
                SliderRow(title: T("Effects density", "كثافة المؤثرات"), value: b(\.effectsDensity), range: 0.3...1)
                ToggleRow(title: T("Shot marks on walls", "آثار الطلقات على الجدران"), isOn: b(\.shotMarks))
                ToggleRow(title: T("Cinematic moments", "لقطات سينمائية"), note: T("Slow-motion when a boss goes down.", "تبطيء لما يطيح الزعيم."), isOn: b(\.cinematic))
                ToggleRow(title: T("Show FPS", "اعرض الإطارات"), isOn: b(\.showFPS))
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            SSection(T("Aiming & firing", "التصويب والإطلاق")) {
                ChoiceRow(title: T("Aim help", "مساعدة التصويب"), options: [T("Off", "طافي"), T("Low", "قليل"), T("Normal", "عادي"), T("Strong", "قوي")], selection: b(\.aimHelp))
                ChoiceRow(title: T("Fire mode", "نمط الإطلاق"), options: [T("Auto", "تلقائي"), T("Single", "طلقة"), T("Burst", "رشقة")], selection: b(\.fireMode))
                ToggleRow(title: T("Steady aim", "تثبيت التصويب"), isOn: b(\.steadyAim))
                SliderRow(title: T("Sensitivity", "الحساسية"), value: b(\.sensitivity), range: 0.5...1.5)
            }
            SSection(T("Buttons", "الأزرار")) {
                ToggleRow(title: T("Left-handed", "أعسر"), note: T("FIRE on the left (when no layout is saved).", "زر الإطلاق يسار (إذا ما حفظت ترتيب)."), isOn: b(\.leftHanded))
                ToggleRow(title: T("Second FIRE button", "زر إطلاق ثاني"), isOn: b(\.secondFire))
                ToggleRow(title: T("Dodge button", "زر التفادي"), isOn: b(\.dodgeButton))
                ToggleRow(title: T("Switch weapon button", "زر تبديل السلاح"), isOn: b(\.switchButton))
                SliderRow(title: T("FIRE button size", "حجم زر الإطلاق"), value: b(\.fireSize), range: 0.7...1.5)
                ButtonRow(title: T("HUD layout editor", "محرر ترتيب الأزرار"), icon: "rectangle.3.group") { editingHUD = true }
                    .accessibilityIdentifier("settings.hudeditor")
                ButtonRow(title: T("Reset layout", "رجّع الترتيب"), icon: "arrow.counterclockwise") { store.update { $0.settings.hudLayouts = [:] } }
            }
            SSection(T("Weapon", "السلاح")) {
                SliderRow(title: T("Weapon size", "حجم السلاح"), value: b(\.weaponSize), range: 0.8...1.2)
                SliderRow(title: T("Weapon distance", "بعد السلاح"), value: b(\.weaponDistance), range: 0.8...1.3)
            }
        }
    }

    private var audio: some View {
        VStack(spacing: 8) {
            SSection(T("Sound", "الصوت")) {
                ToggleRow(title: T("Sound effects", "المؤثرات"), isOn: b(\.sound))
                ToggleRow(title: T("Music", "الموسيقى"), isOn: b(\.music))
                ToggleRow(title: T("Music during matches", "موسيقى أثناء اللعب"), isOn: b(\.musicInMatch))
                SliderRow(title: T("Master", "العام"), value: b(\.master), range: 0...1)
                SliderRow(title: T("Music volume", "صوت الموسيقى"), value: b(\.musicVolume), range: 0...1)
                SliderRow(title: T("Effects volume", "صوت المؤثرات"), value: b(\.sfxVolume), range: 0...1)
                SliderRow(title: T("Voice & callouts", "الصوت والتنبيهات"), value: b(\.voiceVolume), range: 0...1)
            }
            SSection(T("Feel", "الإحساس")) {
                ToggleRow(title: T("Vibration", "الاهتزاز"), isOn: b(\.haptics))
                SliderRow(title: T("Vibration strength", "قوة الاهتزاز"), value: b(\.hapticStrength), range: 0.1...1)
            }
        }
    }

    private var hudTab: some View {
        VStack(spacing: 8) {
            SSection(T("Crosshair", "علامة التصويب")) {
                HStack {
                    Text(T("Preview", "معاينة")).font(Theme.label(14)).foregroundStyle(Theme.dim)
                    Spacer()
                    Crosshair(style: store.profile.settings.crosshair, color: CrossColors.color(store.profile.settings.crossColor), size: CGFloat(store.profile.settings.crossSize))
                        .frame(width: 60, height: 44).background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.4)))
                }
                ChoiceRow(title: T("Style", "الشكل"), options: [T("Cross", "صليب"), T("Dot", "نقطة"), T("Circle", "دائرة"), T("Chevron", "سهم")], selection: b(\.crosshair))
                ChoiceRow(title: T("Colour", "اللون"), options: CrossColors.all.map { _ in "●" }, selection: b(\.crossColor), colors: CrossColors.all.map { $0.color })
                SliderRow(title: T("Size", "الحجم"), value: b(\.crossSize), range: 0.7...1.6)
                ChoiceRow(title: T("Hit marker", "علامة الإصابة"), options: ["X", T("Ring", "حلقة"), T("Off", "طافي")], selection: b(\.hitMarker))
            }
            SSection(T("Screen", "الشاشة")) {
                ToggleRow(title: T("Minimal HUD", "واجهة بسيطة"), isOn: b(\.minimalHUD))
                ToggleRow(title: T("Enemy distance + health", "مسافة وصحة العدو"), isOn: b(\.enemyTags))
                ToggleRow(title: T("Off-screen arrows", "أسهم للي خارج الشاشة"), isOn: b(\.offscreenArrows))
                ToggleRow(title: T("Radar", "الرادار"), isOn: b(\.radar))
                ToggleRow(title: T("Damage numbers", "أرقام الضرر"), isOn: b(\.damageNumbers))
                ToggleRow(title: T("Overheat warning", "تنبيه السخونة"), isOn: b(\.overheatWarning))
                ToggleRow(title: T("Direction callouts", "تنبيهات الاتجاه"), note: T("\"Behind you!\" when a drone fires from behind.", "\"وراك!\" لما درون يرمي من وراك."), isOn: b(\.callouts))
                ToggleRow(title: T("Spoken callouts", "تنبيهات بالصوت"), isOn: b(\.spokenCallouts))
                ToggleRow(title: T("League notifications", "إشعارات الدوري"), isOn: b(\.leagueNotes))
                ToggleRow(title: T("Intro on launch", "المقدمة عند التشغيل"), isOn: b(\.introOnLaunch))
            }
        }
    }

    private var access: some View {
        VStack(spacing: 8) {
            SSection(T("Seeing", "الرؤية")) {
                ChoiceRow(title: T("Colour-blind mode", "وضع عمى الألوان"), options: [T("Off", "طافي"), "Protan", "Deutan", "Tritan"], selection: b(\.colorBlind))
                ToggleRow(title: T("Reduce motion", "تقليل الحركة"), note: T("Less weapon sway, no slow-motion.", "اهتزاز أقل للسلاح وبدون تبطيء."), isOn: b(\.reduceMotion))
                ToggleRow(title: T("Sound captions", "كتابة الأصوات"), isOn: b(\.captions))
            }
            SSection(T("HUD", "الواجهة")) {
                SliderRow(title: T("HUD size", "حجم الواجهة"), value: b(\.hudSize), range: 0.8...1.3)
                SliderRow(title: T("HUD opacity", "شفافية الواجهة"), value: b(\.hudOpacity), range: 0.4...1)
                SliderRow(title: T("FIRE button size", "حجم زر الإطلاق"), value: b(\.fireSize), range: 0.7...1.5)
                ToggleRow(title: T("Left-handed", "أعسر"), isOn: b(\.leftHanded))
            }
        }
    }

    private var language: some View {
        SSection(T("Language", "اللغة")) {
            ForEach([Lang.system] + Lang.picks, id: \.self) { l in
                Button { Haptics.shared.ui(); b(\.lang).wrappedValue = l } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(l == .system ? T("System", "النظام") : l.label).font(Theme.label(16, .semibold)).foregroundStyle(Theme.text)
                            if l != .system && l != .en { Text(l.englishName).font(Theme.label(11)).foregroundStyle(Theme.dim) }
                        }
                        Spacer()
                        if store.profile.settings.lang == l { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.amberHot) }
                    }
                    .padding(.vertical, 5)
                    .environment(\.layoutDirection, l.isRTL ? .rightToLeft : .leftToRight)
                }
                .accessibilityIdentifier("settings.lang." + l.rawValue)
            }
        }
    }

    private var help: some View {
        VStack(spacing: 8) {
            SSection(T("How to play", "طريقة اللعب")) {
                InfoText(T("Hold FIRE to shoot the laser at the crosshair. Drones fly around your room and fire orange orbs: step aside or tap DODGE. Overheating guns cool down when you stop firing; cell guns recharge with the reload button. Double-tap the crosshair to inspect your weapon.",
                           "اضغط إطلاق حتى ترمي الليزر على علامة التصويب. الدرونات تطير بغرفتك وترمي كرات برتقالية: تحرك أو اضغط تفادي. الأسلحة اللي تسخن تبرد لما توقف الرمي، وأسلحة الخلايا تتشحن بزر التعبئة. اضغط مرتين على علامة التصويب حتى تتفحص سلاحك."))
            }
            SSection(T("Safety", "السلامة")) {
                InfoText(T("• Play in a clear space, away from stairs, glass, pets and people.\n• Never play while walking near roads, driving or riding.\n• Take a break every 30 minutes.\n• Bright flashes: if you have a history of seizures, ask a doctor before playing.\n• Rated 17+.",
                           "• العب بمكان فاضي بعيد عن الدرج والزجاج والحيوانات والناس.\n• لا تلعب وانت تمشي يم الشوارع أو تسوق.\n• ارتاح كل ٣٠ دقيقة.\n• بيها ومضات قوية: إذا عندك تاريخ نوبات اسأل طبيب قبل اللعب.\n• العمر ١٧+."))
            }
            SSection(T("Privacy", "الخصوصية")) {
                InfoText(T("The camera picture stays on this phone: nothing is recorded or uploaded. Game Center and the App Store are Apple's. Babylon collects no data.",
                           "صورة الكاميرا تبقى بجهازك: ما نسجل ولا نرفع شي. Game Center والمتجر تابعين لـ Apple. بابل ما يجمع أي بيانات."))
                LinkRow(title: T("Privacy Policy", "سياسة الخصوصية"), url: "https://irqus.com/lumotag/privacy/")
                LinkRow(title: T("Terms of Use", "شروط الاستخدام"), url: "https://irqus.com/lumotag/terms/")
                LinkRow(title: T("Support", "الدعم"), url: "https://irqus.com/lumotag/support/")
            }
            SSection(T("About", "حول")) {
                InfoText(aboutText)
            }
        }
    }
}

extension SettingsView {
    var aboutText: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let v: String = (info["CFBundleShortVersionString"] as? String) ?? "1.0"
        let b: String = (info["CFBundleVersion"] as? String) ?? ""
        let head: String = "Babylon · " + T("version", "الإصدار") + " \(v) (\(b))"
        let credit: String = T("First-person arms: \"fps arms (rigged)\" by para (OpenGameArt, CC0), posed and skinned for Babylon. Glove textures: ambientCG (CC0). Weapons, drones, sounds and everything else made for Babylon.",
                               "الأيادي: \"fps arms (rigged)\" من para (OpenGameArt، CC0) مركّبة ومحرّكة لبابل. خامات القفازات: ambientCG (CC0). الأسلحة والدرونات والأصوات وكل الباقي مصنوع لبابل.")
        return head + "\n" + credit
    }
}

/// Account tab (own view: it needs Game Center and alerts).
struct AccountSettings: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @ObservedObject private var gc = GameCenter.shared
    @State private var confirmReset = false
    @State private var confirmTestReset = false
    @State private var showDelete = false
    /// Build 41: an earlier save picked to bring back (confirmation first).
    @State private var restoreID: String?

    var body: some View {
        VStack(spacing: 8) {
            SSection(T("Player", "اللاعب")) {
                HStack {
                    Text(T("Name", "الاسم")).font(Theme.label(15)).foregroundStyle(Theme.text)
                    Spacer()
                    TextField(T("Name", "الاسم"), text: Binding(get: { store.profile.name }, set: { v in store.update { $0.name = String(v.prefix(16)) } }))
                        .multilineTextAlignment(.trailing).frame(width: 200).foregroundStyle(Theme.amberHot)
                }
                HStack {
                    Text(T("Title", "اللقب")).font(Theme.label(15)).foregroundStyle(Theme.text)
                    Spacer()
                    Menu {
                        ForEach(Cosmetics.list(.title).filter { store.profile.ownsCos($0.id) }) { t in
                            Button(t.name) { store.wear(t.id) }
                        }
                    } label: {
                        Text(Cosmetics.item(store.profile.wearing(.title) ?? "title.default")?.name ?? "").foregroundStyle(Theme.amberHot)
                    }
                }
            }
            SSection("Game Center") {
                HStack {
                    Text("Game Center").font(Theme.label(15)).foregroundStyle(Theme.text)
                    Spacer()
                    Text(gc.isSignedIn ? gc.alias : T("Not signed in", "مو مسجّل")).foregroundStyle(Theme.dim)
                }
                if !gc.isSignedIn {
                    ButtonRow(title: T("Sign in to Game Center", "سجّل بـ Game Center"), icon: "gamecontroller.fill") {
                        GameCenter.shared.onSignedIn = {
                            store.update { $0.signIn = .gameCenter; $0.name = GameCenter.shared.alias }
                            Task { await GameCenter.shared.syncBests(store) }
                        }
                        GameCenter.shared.signIn(interactive: true)
                    }
                }
            }
            SSection(T("Account", "الحساب")) {
                ToggleRow(title: T("Daily gift reminder (8 pm)", "تذكير الهدية اليومية (٨ مساءً)"),
                          isOn: Binding(get: { store.profile.settings.dailyReminder }, set: { v in store.update { $0.settings.dailyReminder = v }; Reminder.set(v) }))
                ButtonRow(title: T("Restore purchases", "استرجاع المشتريات"), icon: "arrow.clockwise") { Task { await Shop.shared.restore() } }
                InfoText(T("Sparks are used up when you spend them, so they are not restored; your saved balance stays on this phone.", "الشرارات تنصرف لما تستعملها فما ترجع بالاسترجاع؛ رصيدك محفوظ على هذا الجهاز."))
                ButtonRow(title: T("Restore default settings", "رجّع الإعدادات الافتراضية"), icon: "slider.horizontal.3") {
                    store.update { p in let lang = p.settings.lang; p.settings = GameSettings(); p.settings.lang = lang }
                    Boot.apply(store.profile.settings)
                }
                ButtonRow(title: T("Reset progress", "صفّر التقدم"), icon: "trash", destructive: true) { confirmReset = true }
                // build 40 (owner 17:17 PST; Apple 5.1.1(v)): permanent account deletion
                ButtonRow(title: T("Delete account permanently", "احذف الحساب نهائياً"), icon: "person.crop.circle.badge.xmark", destructive: true) { showDelete = true }
                    .accessibilityIdentifier("account.delete")
            }
            // build 41 (owner report: Sparks 70,728 -> 264 after a new player ID replaced the save): the richest save of every
            // player ID this phone has seen is kept and can be brought back here
            let older = store.vault.filter { $0.playerID != store.profile.x.playerID }
            if !older.isEmpty {
                SSection(T("Earlier saves on this phone", "حفظات سابقة على هالجهاز")) {
                    ForEach(older, id: \.playerID) { e in
                        HStack(spacing: 10) {
                            Image(systemName: "externaldrive.fill.badge.timemachine").foregroundStyle(Theme.teal).frame(width: 22)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(T("LV \(e.level) · \(e.sparks.grouped) Sparks · \(e.matches) matches", "مستوى \(e.level) · \(e.sparks.grouped) شرارة · \(e.matches) جولة"))
                                    .font(Theme.label(14, .semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                                Text("ID \(e.playerID) · " + Date(timeIntervalSince1970: e.saved).formatted(date: .abbreviated, time: .shortened))
                                    .font(Theme.label(11)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            Spacer()
                            Button { Haptics.shared.ui(); restoreID = e.playerID } label: {
                                Text(T("Restore", "استرجع")).font(Theme.label(13, .bold)).foregroundStyle(.black)
                                    .padding(.horizontal, 12).frame(height: 30).background(Capsule().fill(Theme.amberHot))
                            }
                            .accessibilityIdentifier("vault.restore." + e.playerID)
                        }
                    }
                    InfoText(T("The save in use now is kept here too, so you can switch back.", "الحفظ الحالي ينحفظ هنا هم، فتكدر ترجعله."))
                }
                .accessibilityIdentifier("account.vault")
            }
            // build 38: where every Spark came from and went (TEST = Apple sandbox purchase, no money charged)
            SSection(T("Sparks history", "سجل الشرارات")) {
                SparkHistoryView()
            }
            // b47 (security review): compiled in only when CI runs with tools=yes (TestFlight-only binaries), and even
            // then shown only on an Apple sandbox receipt (TestFlight / Xcode), never on an App Store install.
            #if TESTFLIGHT_TOOLS
            if Shop.sandboxBuild {
            SSection(T("Tester tools (TestFlight only)", "أدوات الاختبار (TestFlight فقط)")) {
                // build 38 (owner 12:10 PST: Sparks appeared without buying): no free Sparks / unlock buttons any more
                ButtonRow(title: T("Reset test balance & items", "صفّر رصيد وأغراض الاختبار"), icon: "arrow.counterclockwise", destructive: true) { confirmTestReset = true }
                ButtonRow(title: T("Reset daily spin", "صفّر العجلة"), icon: "dial.medium") { store.update { $0.lastSpinDay = nil } }
                ButtonRow(title: "+300 LP", icon: "trophy") { store.update { $0.league.lp += 300 } }
                ButtonRow(title: T("Replay first launch", "أعد أول تشغيل"), icon: "arrow.uturn.backward") { store.update { $0.onboarded = false; $0.safetyOK = false; $0.birthYear = nil } }
            }
            }
            #endif
        }
        .confirmationDialog(T("Reset the test balance and items?", "تصفّر رصيد وأغراض الاختبار؟"), isPresented: $confirmTestReset, titleVisibility: .visible) {
            Button(T("Reset Sparks and items", "صفّر الشرارات والأغراض"), role: .destructive) { store.resetTestEconomy() }
        } message: {
            Text(T("Sparks go to 0 and every bought or won item is removed (weapons back to the starter). Records, level and settings stay.",
                   "الشرارات تصير ٠ وينشال كل غرض مشترى أو مربوح (الأسلحة ترجع للأول). الأرقام والمستوى والإعدادات تبقى."))
        }
        .confirmationDialog(T("Bring back this earlier save?", "ترجّع هذا الحفظ السابق؟"),
                            isPresented: Binding(get: { restoreID != nil }, set: { if !$0 { restoreID = nil } }), titleVisibility: .visible) {
            Button(T("Restore this save", "استرجع هذا الحفظ")) {
                if let id = restoreID, store.restoreVault(id) {
                    Boot.apply(store.profile.settings)
                    app.say(T("Earlier save restored", "رجع الحفظ السابق"))
                }
                restoreID = nil
            }
        } message: {
            Text(T("Your current progress stays on this phone and can be restored the same way.", "تقدمك الحالي يبقى على هالجهاز وتكدر ترجعه بنفس الطريقة."))
        }
        .sheet(isPresented: $showDelete) {
            DeleteAccountView {
                showDelete = false
                store.deleteAccount()
                Boot.apply(store.profile.settings)
                app.showSettings = false
                app.go(.splash)
            } cancel: { showDelete = false }
        }
        .confirmationDialog(T("Reset all progress?", "تصفّر كل التقدم؟"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(T("Reset progress", "صفّر التقدم"), role: .destructive) {
                store.allowDowngradeOnce = true
                store.update { p in
                    let keep = p.settings, sign = p.signIn, by = p.birthYear
                    p = Profile(); p.settings = keep; p.signIn = sign; p.birthYear = by; p.onboarded = true; p.safetyOK = true
                }
            }
        } message: {
            Text(T("Weapons, skins, cosmetics, Sparks and records on this phone go back to zero.", "الأسلحة والأشكال والزينة والشرارات والأرقام على هذا الجهاز ترجع صفر."))
        }
    }
}

enum Reminder {
    static let id = "babylon.daily.gift"
    static func set(_ on: Bool) {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: [id])
        guard on else { return }
        c.requestAuthorization(options: [.alert, .sound]) { ok, _ in
            guard ok else { return }
            let content = UNMutableNotificationContent()
            content.title = T("Your daily spin is ready", "لفّتك اليومية جاهزة")
            content.body = T("Spin the wheel in Babylon for free Sparks.", "لف العجلة ببابل واحصل شرارات مجاناً.")
            var dc = DateComponents()
            dc.hour = 20
            let req = UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: dc, repeats: true))
            c.add(req)
        }
    }
}

// MARK: - rows

struct SSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased()).font(Theme.label(12, .bold)).foregroundStyle(Theme.teal).tracking(L.isAR ? 0 : 1)
            VStack(spacing: 4) { content }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Plate(cut: 10, cutTopLeading: false, cutBottomTrailing: false, cutTopTrailing: true, cutBottomLeading: true).fill(Color.white.opacity(0.05)))
                .overlay(Plate(cut: 10, cutTopLeading: false, cutBottomTrailing: false, cutTopTrailing: true, cutBottomLeading: true).stroke(Theme.steel.opacity(0.18), lineWidth: 1))
        }
    }
}

struct ToggleRow: View {
    let title: String
    var note: String?
    @Binding var isOn: Bool
    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.label(15)).foregroundStyle(Theme.text)
                if let note { Text(note).font(Theme.label(11)).foregroundStyle(Theme.dim) }
            }
        }
        .tint(Theme.amber)
        .padding(.vertical, 3)
    }
}

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(Theme.label(15)).foregroundStyle(Theme.text).frame(minWidth: 150, alignment: .leading)
            Slider(value: $value, in: range).tint(Theme.amber)
            Text("\(Int((value * 100).rounded()))%").font(Theme.number(13)).foregroundStyle(Theme.amberHot).frame(width: 48)
        }
        .padding(.vertical, 2)
    }
}

struct ChoiceRow: View {
    let title: String
    let options: [String]
    @Binding var selection: Int
    var colors: [Color]?
    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(Theme.label(15)).foregroundStyle(Theme.text)
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                ForEach(options.indices, id: \.self) { i in
                    Button { Haptics.shared.tick(); selection = i } label: {
                        Text(options[i]).font(Theme.label(13, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(colors?[i] ?? (selection == i ? Color.black : Theme.text))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Capsule().fill(selection == i ? (colors == nil ? Theme.amberHot : Color.white.opacity(0.25)) : Color.white.opacity(0.07)))
                            .overlay(Capsule().stroke(selection == i ? Theme.amberHot : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 3)
    }
}

struct ButtonRow: View {
    let title: String
    var icon: String = "chevron.right"
    var destructive = false
    let action: () -> Void
    var body: some View {
        Button { Haptics.shared.ui(); action() } label: {
            HStack {
                Image(systemName: icon).frame(width: 22)
                Text(title).font(Theme.label(15, .semibold))
                Spacer()
                Image(systemName: L.isRTL ? "chevron.left" : "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.dim)
            }
            .foregroundStyle(destructive ? Theme.danger : Theme.text)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct LinkRow: View {
    let title: String
    let url: String
    var body: some View {
        if let u = URL(string: url) {
            Link(destination: u) {
                HStack {
                    Text(title).font(Theme.label(15, .semibold)).foregroundStyle(Theme.amberHot)
                    Spacer()
                    Image(systemName: "arrow.up.right.square").foregroundStyle(Theme.dim)
                }
                .padding(.vertical, 5)
            }
        }
    }
}

struct InfoText: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(Theme.label(13)).foregroundStyle(Theme.dim).frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true).padding(.vertical, 3)
    }
}

struct QualityNow: View {
    @ObservedObject private var q = Quality.shared
    var body: some View {
        HStack {
            Text(T("Quality now", "الجودة هسه")).font(Theme.label(15)).foregroundStyle(Theme.text)
            Spacer()
            Text(name).foregroundStyle(Theme.dim)
        }
        .padding(.vertical, 3)
    }
    private var name: String {
        switch q.tier {
        case .high: return T("High", "عالية")
        case .balanced: return T("Balanced", "متوازنة")
        case .saver: return T("Saver", "توفير")
        }
    }
}


/// Build 40 delete account: type DELETE, then confirm once more. Everything on this phone and in iCloud is wiped.
struct DeleteAccountView: View {
    let confirm: () -> Void
    let cancel: () -> Void
    @State private var typed = ""
    @State private var ask = false
    var body: some View {
        ZStack {
            Color(hex: 0x0B0F13).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Label(T("Delete account permanently", "احذف الحساب نهائياً"), systemImage: "exclamationmark.triangle.fill")
                        .font(Theme.title(24)).foregroundStyle(Theme.danger)
                    Text(T("This deletes your Babylon account: level, XP, Sparks, every item, weapons, records, season, badges, your photo, the save on this phone and the copy in your iCloud. Sparks and items bought are lost and cannot be restored. It cannot be undone.",
                           "هذا يحذف حسابك ببابل: المستوى والخبرة والشرارات وكل الأغراض والأسلحة والأرقام والموسم والأوسمة وصورتك، والحفظ على جهازك والنسخة بـ iCloud. الشرارات والأغراض المشتراة تروح وما ترجع. وما ينفع تتراجع."))
                        .font(Theme.label(14)).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                    Text(T("Sign in with Apple: to also remove the app's link to your Apple ID, open Settings > your name > Sign-In & Security > Sign in with Apple > Babylon > Stop Using.",
                           "تسجيل الدخول عبر Apple: حتى تشيل ربط اللعبة بـ Apple ID، افتح الإعدادات > اسمك > تسجيل الدخول والأمان > تسجيل الدخول عبر Apple > Babylon > إيقاف الاستخدام."))
                        .font(Theme.label(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    Text(T("Type DELETE to continue", "اكتب DELETE حتى تكمل")).font(Theme.label(13, .bold)).foregroundStyle(Theme.amberHot)
                    TextField("DELETE", text: $typed).textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .font(Theme.number(18)).padding(10).background(Plate(cut: 6).fill(Color.white.opacity(0.08)))
                        .accessibilityIdentifier("delete.field")
                    HStack(spacing: 12) {
                        GlassButton(title: T("Cancel", "إلغاء"), tint: Theme.steel, height: 44, action: cancel).frame(width: 160)
                        Button { ask = true } label: {
                            Text(T("Delete my account", "احذف حسابي")).font(Theme.label(16, .heavy)).foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(Hex(cut: 9).fill(typed.trimmingCharacters(in: .whitespaces).uppercased() == "DELETE" ? Theme.danger : Color.gray.opacity(0.4)))
                        }
                        .disabled(typed.trimmingCharacters(in: .whitespaces).uppercased() != "DELETE")
                        .accessibilityIdentifier("delete.go")
                    }
                }
                .padding(24)
            }
        }
        .preferredColorScheme(.dark)
        .confirmationDialog(T("Delete everything now?", "تحذف كل شي هسه؟"), isPresented: $ask, titleVisibility: .visible) {
            Button(T("Delete permanently", "احذف نهائياً"), role: .destructive, action: confirm)
        } message: {
            Text(T("Last chance: this cannot be undone.", "آخر فرصة: ما تكدر تتراجع."))
        }
    }
}
