import SwiftUI

struct SafetyView: View {
    var isGate: Bool
    var onAccept: () -> Void
    @EnvironmentObject var store: ProfileStore

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if isGate {
                    HStack {
                        Spacer()
                        Menu {
                            ForEach(Lang.allCases, id: \.self) { l in
                                Button(l.label) { store.setLang(l) }
                            }
                        } label: {
                            Label(store.profile.settings.lang.label, systemImage: "globe")
                                .font(Theme.body(14, .bold))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Capsule().fill(Color.white.opacity(0.08)))
                        }
                        .accessibilityIdentifier("langMenu")
                    }
                    LumoMark(size: 96).padding(.top, 8)
                    Text(L.t("app.name")).font(Theme.title(38)).foregroundStyle(Theme.gradient)
                    Text(L.t("app.tagline")).font(Theme.body(15)).foregroundStyle(Theme.dim)
                }
                GlassCard(tint: Theme.amber) {
                    VStack(alignment: .leading, spacing: 14) {
                        Label(L.t("safety.title"), systemImage: "figure.stand")
                            .font(Theme.title(22)).foregroundStyle(Theme.amber)
                        ForEach(1...5, id: \.self) { i in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: ["square.dashed", "figure.stand", "person.2.fill", "light.beacon.max.fill", "clock"][i - 1])
                                    .frame(width: 24).foregroundStyle(Theme.amber)
                                Text(L.t("safety.\(i)")).font(Theme.body(15, .medium)).foregroundStyle(.white)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                GlassCard(tint: Theme.cyan) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "lock.shield.fill").font(.title2).foregroundStyle(Theme.cyan)
                        Text(L.t("safety.privacy")).font(Theme.body(15, .medium)).foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
                if isGate {
                    Button(L.t("safety.agree")) { Haptics.shared.success(); SFX.shared.play(.go); onAccept() }
                        .buttonStyle(NeonButtonStyle(color: Theme.lime))
                        .accessibilityIdentifier("safetyAgree")
                        .padding(.top, 4)
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
    }
}

struct HomeView: View {
    var open: (Screen) -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var sheet: HomeSheet?

    enum HomeSheet: String, Identifiable { case loadout, rewards, badge, settings, stats; var id: String { rawValue } }

    var body: some View {
        let lv = Progression.level(for: store.profile.xp)
        ScrollView {
            VStack(spacing: 16) {
                // header
                HStack(spacing: 12) {
                    LumoMark(size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L.t("app.name")).font(Theme.title(26)).foregroundStyle(Theme.gradient)
                        Text(store.profile.name).font(Theme.body(14)).foregroundStyle(Theme.dim)
                    }
                    Spacer()
                    CircleIconButton(symbol: "gearshape.fill") { sheet = .settings }
                        .accessibilityIdentifier("settingsButton")
                }
                // level / sparks
                GlassCard(tint: Theme.violet) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(L.f("home.level", lv.level)).font(Theme.title(18)).foregroundStyle(.white)
                            Spacer()
                            Label("\(store.profile.sparks)", systemImage: "sparkles").font(Theme.body(15, .heavy)).foregroundStyle(Theme.amber)
                                .accessibilityIdentifier("sparksLabel")
                        }
                        ProgressView(value: Double(lv.into), total: Double(lv.needed))
                            .tint(Theme.violet)
                        Text("\(lv.into) / \(lv.needed) XP").font(Theme.body(12)).foregroundStyle(Theme.dim)
                    }
                }
                if store.canClaim() {
                    Button { sheet = .rewards } label: {
                        HStack {
                            Image(systemName: "gift.fill")
                            Text(L.t("home.daily.ready"))
                            Spacer()
                            Image(systemName: store.profile.settings.lang.isRTL ? "chevron.left" : "chevron.right")
                        }
                        .font(Theme.body(15, .heavy))
                        .foregroundStyle(.black)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 18).fill(LinearGradient(colors: [Theme.amber, Theme.magenta], startPoint: .leading, endPoint: .trailing)))
                    }
                    .accessibilityIdentifier("dailyBanner")
                }

                ModeTile(title: L.t("home.party"), subtitle: L.t("home.party.sub"), symbol: "person.3.fill", color: Theme.magenta, id: "modeParty") { open(.party) }
                ModeTile(title: L.t("home.solo"), subtitle: L.t("home.solo.sub"), symbol: "circle.hexagongrid.fill", color: Theme.cyan, id: "modeSolo") { open(.solo) }
                ModeTile(title: L.t("home.practice"), subtitle: L.t("home.practice.sub"), symbol: "target", color: Theme.lime, id: "modePractice") { open(.practice) }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    SmallTile(title: L.t("home.loadout"), symbol: "bolt.horizontal.fill", color: Theme.cyan, id: "tileLoadout") { sheet = .loadout }
                    SmallTile(title: L.t("home.rewards"), symbol: "gift.fill", color: Theme.amber, id: "tileRewards") { sheet = .rewards }
                    SmallTile(title: L.t("home.badge"), symbol: "qrcode.viewfinder", color: Theme.magenta, id: "tileBadge") { sheet = .badge }
                    SmallTile(title: L.t("home.stats"), symbol: "chart.bar.fill", color: Theme.violet, id: "tileStats") { sheet = .stats }
                }
                Text(L.t("rewards.free")).font(Theme.body(12, .medium)).foregroundStyle(Theme.dim).padding(.top, 4)
            }
            .padding(18)
        }
        .scrollIndicators(.hidden)
        .sheet(item: $sheet) { s in
            Group {
                switch s {
                case .loadout: LoadoutView()
                case .rewards: RewardsView()
                case .badge: BadgeView()
                case .settings: SettingsView()
                case .stats: StatsView()
                }
            }
            .environmentObject(store)
            .environment(\.layoutDirection, store.profile.settings.lang.isRTL ? .rightToLeft : .leftToRight)
            .presentationDetents([.large])
            .presentationBackground(Theme.bg)
            .preferredColorScheme(.dark)
        }
    }
}

struct ModeTile: View {
    let title: String, subtitle: String, symbol: String, color: Color, id: String
    var action: () -> Void
    var body: some View {
        Button(action: { Haptics.shared.tap(); SFX.shared.play(.tap); action() }) {
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16).fill(color.opacity(0.18))
                    Image(systemName: symbol).font(.system(size: 26, weight: .bold)).foregroundStyle(color)
                        .shadow(color: color, radius: 8)
                }
                .frame(width: 60, height: 60)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(Theme.title(20)).foregroundStyle(.white)
                    Text(subtitle).font(Theme.body(13, .medium)).foregroundStyle(Theme.dim)
                }
                Spacer()
                Image(systemName: "play.fill").foregroundStyle(color)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(color.opacity(0.55), lineWidth: 1.3))
            .shadow(color: color.opacity(0.25), radius: 14)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

struct SmallTile: View {
    let title: String, symbol: String, color: Color, id: String
    var action: () -> Void
    var body: some View {
        Button(action: { Haptics.shared.tap(); action() }) {
            VStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 24, weight: .bold)).foregroundStyle(color)
                Text(title).font(Theme.body(14, .heavy)).foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(color.opacity(0.4)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}
