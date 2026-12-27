import SwiftUI

struct SheetHeader: View {
    let title: String
    @Environment(\.dismiss) var dismiss
    var body: some View {
        HStack {
            Text(title).font(Theme.title(18)).foregroundStyle(.white)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 36, height: 36).background(Circle().fill(Color.white.opacity(0.1)))
            }
            .accessibilityIdentifier("closeSheet")
            .accessibilityLabel(L.t("common.close"))
        }
        .padding(.horizontal, 20).padding(.top, 20)
    }
}

struct StatLine: View {
    let name: String
    let value: Double
    let color: Color
    var body: some View {
        HStack(spacing: 10) {
            Text(name).font(Theme.body(12, .bold)).foregroundStyle(Theme.dim).frame(width: 96, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule().fill(color).frame(width: g.size.width * CGFloat(max(0.04, min(1, value))))
                }
            }
            .frame(height: 6)
        }
    }
}

// MARK: - Rewards

struct RewardsView: View {
    @EnvironmentObject var store: ProfileStore
    @State private var message: String?
    @State private var cacheAsk = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: L.t("home.rewards"))
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(L.t("rewards.daily")).font(Theme.title(18))
                    let next = store.nextDayIndex()
                    let can = store.canClaim()
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(0..<7, id: \.self) { i in
                            let r = Progression.daily[i]
                            let done = can ? i < next : i <= next
                            VStack(spacing: 4) {
                                Text(L.f("rewards.day", i + 1)).font(Theme.body(11, .heavy)).foregroundStyle(Theme.dim)
                                Image(systemName: r.cache > 0 ? "shippingbox.fill" : "sparkles")
                                    .font(.title3).foregroundStyle(r.cache > 0 ? Theme.magenta : Theme.amber)
                                Text("\(r.sparks)").font(Theme.body(13, .heavy))
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 14).fill(done ? Theme.lime.opacity(0.18) : (i == next && can ? Theme.amber.opacity(0.18) : Color.white.opacity(0.05))))
                            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(i == next && can ? Theme.amber : .clear, lineWidth: 1.5))
                            .overlay(alignment: .topTrailing) { if done { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.lime).padding(4) } }
                        }
                    }
                    Button(can ? L.t("rewards.claim") : L.t("rewards.claimed")) {
                        if let r = store.claimDaily() {
                            SFX.shared.play(.cache); Haptics.shared.success()
                            message = L.f("rewards.got.sparks", r.sparks) + " · " + L.f("rewards.got.xp", r.xp)
                        }
                    }
                    .buttonStyle(NeonButtonStyle(color: can ? Theme.amber : .gray, filled: can))
                    .disabled(!can)
                    .accessibilityIdentifier("claimDaily")

                    Divider().overlay(Color.white.opacity(0.15)).padding(.vertical, 6)
                    HStack {
                        Image(systemName: "shippingbox.fill").foregroundStyle(Theme.magenta)
                        Text(L.f("rewards.caches", store.profile.caches)).font(Theme.title(18))
                    }
                    Text(L.t("rewards.odds")).font(Theme.body(12, .medium)).foregroundStyle(Theme.dim)
                    Button(L.t("rewards.open")) { cacheAsk = true }
                    .buttonStyle(NeonButtonStyle(color: Theme.magenta, filled: store.profile.caches > 0))
                    .disabled(store.profile.caches == 0)
                    .accessibilityIdentifier("openCache")
                    .cacheOdds($cacheAsk, missingColors: store.missingCacheColors) {
                        if let r = store.openCache() {
                            SFX.shared.play(.cache); Haptics.shared.success()
                            switch r {
                            case .sparks(let s): message = L.f("rewards.got.sparks", s)
                            case .color(let c): message = L.f("rewards.got.color", BeamColor.by(c).name)
                            case .xp(let x): message = L.f("rewards.got.xp", x)
                            }
                        }
                    }

                    if let message {
                        Text(message).font(Theme.body(16, .heavy)).foregroundStyle(Theme.lime)
                            .frame(maxWidth: .infinity).padding(12)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.lime.opacity(0.1)))
                            .accessibilityIdentifier("rewardMessage")
                    }

                    Text(L.t("rewards.achievements")).font(Theme.title(18)).padding(.top, 8)
                    ForEach(Achievement.all) { a in
                        let got = store.profile.achievements.contains(a.id)
                        HStack(spacing: 12) {
                            Image(systemName: a.symbol).foregroundStyle(got ? Theme.amber : Theme.dim).frame(width: 28)
                            Text(a.name).font(Theme.body(15, .bold)).foregroundStyle(got ? .white : Theme.dim)
                            Spacer()
                            Image(systemName: got ? "checkmark.seal.fill" : "lock").foregroundStyle(got ? Theme.lime : Theme.dim)
                        }
                        .padding(.vertical, 6)
                    }
                    Text(L.t("rewards.free")).font(Theme.body(12)).foregroundStyle(Theme.dim).padding(.top, 6)
                }
                .padding(20)
            }
        }
    }
}

// MARK: - Badge

struct BadgeView: View {
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let img = BadgeMaker.image(playerID: store.profile.playerID, name: store.profile.name, color: BeamColor.by(store.profile.colorID).ui)
        VStack(spacing: 0) {
            SheetHeader(title: L.t("badge.title"))
            ScrollView {
                VStack(spacing: 18) {
                    Image(uiImage: img).resizable().interpolation(.none).scaledToFit()
                        .frame(maxWidth: 300)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .shadow(color: BeamColor.by(store.profile.colorID).color.opacity(0.6), radius: 20)
                        .accessibilityIdentifier("badgeImage")
                    Text(L.t("badge.body")).font(Theme.body(15, .medium)).foregroundStyle(.white).multilineTextAlignment(.center)
                    ShareLink(item: Image(uiImage: img), preview: SharePreview(L.t("badge.title"), image: Image(uiImage: img))) {
                        Label(L.t("badge.share"), systemImage: "printer.fill")
                    }
                    .buttonStyle(NeonButtonStyle(color: Theme.magenta))
                }
                .padding(20)
            }
        }
    }
}

struct StatTile: View {
    let title: String, value: String, color: Color
    var body: some View {
        VStack(spacing: 6) {
            Text(value).font(Theme.title(30)).foregroundStyle(color)
            Text(title).font(Theme.body(12, .bold)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.05)))
    }
}
