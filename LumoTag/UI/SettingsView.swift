import SwiftUI

/// Settings with side tabs: Account · Safety · Game · Alerts · Privacy · Help.
/// No sign-in: the profile is local to this iPhone; the username is editable here.
struct SettingsView: View {
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    @State private var tab: Tab = .account
    @State private var confirmReset = false
    @State private var showBadge = false

    enum Tab: String, CaseIterable {
        case account, safety, game, alerts, privacy, help
        var symbol: String {
            switch self {
            case .account: return "person.crop.circle"
            case .safety: return "exclamationmark.shield"
            case .game: return "gamecontroller"
            case .alerts: return "bell"
            case .privacy: return "lock.shield"
            case .help: return "questionmark.circle"
            }
        }
    }

    var body: some View {
        ZStack {
            Theme.navy.ignoresSafeArea()
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 32, height: 32).background(Circle().fill(Color.white.opacity(0.12))) }
                            .foregroundStyle(.white)
                            .accessibilityIdentifier("closeSheet")
                        Text(L.t("home.settings").uppercased()).font(.system(size: 16, weight: .black, design: .rounded)).italic()
                    }
                    .padding(.bottom, 4)
                    ForEach(Tab.allCases, id: \.self) { t in
                        Button { tab = t; Haptics.shared.tap() } label: {
                            Label(L.t("settings.tab.\(t.rawValue)").uppercased(), systemImage: t.symbol)
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10).padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 8).fill(tab == t ? Theme.teal.opacity(0.25) : .clear))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(tab == t ? Theme.teal : .clear))
                        }
                        .foregroundStyle(.white)
                        .accessibilityIdentifier("settingsTab_\(t.rawValue)")
                    }
                    Spacer()
                }
                .frame(width: 170)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) { content }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(MenuPanel())
            }
            .padding(.horizontal, 22).padding(.vertical, 14)
        }
        .confirmationDialog(L.t("settings.reset"), isPresented: $confirmReset) {
            Button(L.t("settings.reset"), role: .destructive) { store.reset() }
        }
        .sheet(isPresented: $showBadge) {
            BadgeView().environmentObject(store).presentationBackground(Theme.navy)
        }
    }

    @ViewBuilder private var content: some View {
        switch tab {
        case .account:
            Text(L.t("settings.name")).font(Theme.body(12, .heavy)).foregroundStyle(Theme.dim)
            TextField(L.t("settings.name"), text: Binding(get: { store.profile.name }, set: { store.profile.name = String($0.prefix(16)) }))
                .font(Theme.title(20))
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.3)))
                .accessibilityIdentifier("nameField")
            Text(L.t("settings.account.local")).font(Theme.body(12)).foregroundStyle(Theme.dim)
            Button { showBadge = true } label: { Label(L.t("home.badge"), systemImage: "qrcode.viewfinder") }
                .font(Theme.body(14, .heavy)).foregroundStyle(Theme.teal)
                .accessibilityIdentifier("tileBadge")
            StatsGrid()
            Button(L.t("settings.reset"), role: .destructive) { confirmReset = true }.font(Theme.body(14, .heavy))
        case .safety:
            ForEach(1...5, id: \.self) { i in
                Label(L.t("safety.\(i)"), systemImage: "checkmark.shield").font(Theme.body(13, .medium))
            }
            Text(L.t("settings.safety.age")).font(Theme.body(12)).foregroundStyle(Theme.amber)
        case .game:
            Picker(L.t("settings.lang"), selection: Binding(get: { store.profile.settings.lang }, set: { store.setLang($0) })) {
                ForEach(Lang.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("langPicker")
            Toggle(L.t("settings.sound"), isOn: Binding(get: { store.profile.settings.sound }, set: { store.profile.settings.sound = $0 }))
            Toggle(L.t("settings.music"), isOn: Binding(get: { store.profile.settings.music }, set: { store.profile.settings.music = $0 }))
                .accessibilityIdentifier("musicToggle")
            Toggle(L.t("settings.haptics"), isOn: Binding(get: { store.profile.settings.haptics }, set: { store.profile.settings.haptics = $0 }))
            Toggle(L.t("settings.lefty"), isOn: Binding(get: { store.profile.settings.lefty }, set: { store.profile.settings.lefty = $0 }))
            Toggle(L.lang == .ar ? "مؤثرات سينمائية (حواف داكنة خفيفة)" : "Cinematic effects (soft dark edges)",
                   isOn: Binding(get: { store.profile.settings.cinematic }, set: { store.profile.settings.cinematic = $0 }))
                .accessibilityIdentifier("cinematicToggle")
            if ArenaCore.occlusionSupported {
                Toggle(L.lang == .ar ? "تغطية الأشخاص (أثقل على الجهاز)" : "People occlusion (heavier on the phone)",
                       isOn: Binding(get: { store.profile.settings.occlusion }, set: { store.profile.settings.occlusion = $0 }))
                    .accessibilityIdentifier("occlusionToggle")
            }
            Toggle(L.lang == .ar ? "عرض عدد الإطارات (FPS)" : "Show FPS",
                   isOn: Binding(get: { store.profile.settings.showFPS }, set: { store.profile.settings.showFPS = $0 }))
                .accessibilityIdentifier("fpsToggle")
            Toggle(L.lang == .ar ? "مقدمة اللعبة عند الفتح" : "Intro when the app opens",
                   isOn: Binding(get: { store.profile.settings.intro }, set: { store.profile.settings.intro = $0 }))
        case .alerts:
            Label(L.t("settings.alerts.body"), systemImage: "bell.slash").font(Theme.body(13, .medium))
        case .privacy:
            Text(L.t("settings.privacy.body")).font(Theme.body(13, .regular))
                .accessibilityIdentifier("privacyText")
            Link(L.t("settings.support"), destination: URL(string: "https://irqus.com/lumotag/privacy/")!).font(Theme.body(14, .heavy))
        case .help:
            ForEach(1...4, id: \.self) { i in
                Text(L.t("help.\(i)")).font(Theme.body(13, .medium)).fixedSize(horizontal: false, vertical: true)
            }
            Link(L.t("settings.support"), destination: URL(string: "https://irqus.com/lumotag/support/")!).font(Theme.body(14, .heavy))
            Divider().overlay(Color.white.opacity(0.2))
            Text(L.t("credits.title")).font(Theme.body(14, .heavy))
            Text(Credits.text).font(Theme.body(11, .regular)).foregroundStyle(Theme.dim)
                .accessibilityIdentifier("credits")
            Text(L.f("settings.version", (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0") + " (" + (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1") + ")"))
                .font(Theme.body(12)).foregroundStyle(Theme.dim)
        }
    }
}

private struct StatsGrid: View {
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let s = store.profile.stats
        let acc = s.beamsFired == 0 ? 0 : Int(Double(s.beamsLanded) / Double(s.beamsFired) * 100)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
            StatTile(title: L.t("stats.matches"), value: "\(s.matches)", color: Theme.magenta)
            StatTile(title: L.t("stats.wins"), value: "\(s.wins)", color: Theme.amber)
            StatTile(title: L.t("stats.tags"), value: "\(s.tags)", color: Theme.cyan)
            StatTile(title: L.t("stats.drones"), value: "\(s.drones)", color: Theme.lime)
            StatTile(title: L.t("stats.bestWave"), value: "\(s.bestWave)", color: Theme.violet)
            StatTile(title: L.t("stats.bosses"), value: "\(s.bosses)", color: Theme.magenta)
            StatTile(title: L.t("stats.accuracy"), value: "\(acc)%", color: Theme.cyan)
            StatTile(title: L.t("home.practice"), value: "\(s.practiceBest)", color: Theme.lime)
        }
    }
}

/// Licences for the third-party assets bundled in Lumo Tag.
enum Credits {
    static let text = """
    3D weapons and their PBR textures: "Arsenal 128" by RetroFleshed (Marc Macbain, retrofleshed.itch.io) — royalty-free game licence, credit appreciated. Renamed and re-finished for Lumo Tag.
    Real weapon recordings (shots, reloads, bolts, pumps): Free Firearms SFX Library (github.com/buddingmonkey) via RetroFleshed Arsenal 128 — CC0 1.0.
    Muzzle flame card: RetroFleshed Arsenal 128 muzzle-flash pack — same licence as above.
    3D drones & boss: "Quad-Rotor Recon Drone", "Spherical Hover Sentry Drone" and "Bipedal Combat Mech" by tevy (tevy.dev) — CC0 1.0.
    First-person arms: "fps arms (rigged only)" by para (opengameart.org, made with MakeHuman) — CC0 1.0. Gloves and sleeves re-textured for Lumo Tag with ambientCG materials (Leather027, Leather039, Fabric036) — CC0 1.0.
    Layered gunshots: the CC0 recordings above mixed with original sub punch, mechanical action and room-tail layers made for Lumo Tag.
    Other weapon and impact sounds: "Impacts/Gun/sfx" by Eldritch Grim; "Gunshots" by kurt — CC0 (opengameart.org).
    Effects: "50 CC0 Sci-Fi SFX" and "100 CC0 SFX" by rubberduck; "Explosion" by TinyWorlds; "Chunky Explosion" by Joth — CC0.
    Music: "Chill Main Menu music" by HaelDB; "Fast fight / battle music (looped)" by XCVG; "Let the Games Begin" by section31; "Boss Battle Music" by Juhani Junkala (SubspaceAudio) — CC0.
    Preview lighting for store images: Poly Haven HDRIs (polyhaven.com) — CC0.
    Interface, light effects, beacons, badges, UI and game-feel sounds: original to Lumo Tag.
    """
}
