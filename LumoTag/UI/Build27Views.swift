import SwiftUI

// MARK: - Build 27: first-launch language picker (owner 2026-12-28: language first, then the age check)

/// All 16 languages, each written in its own script; the device language is picked already. The choice is saved at
/// once (Settings › Language changes it later) and the text on this screen follows the highlighted language.
struct FirstLanguagePicker: View {
    var onDone: () -> Void
    @EnvironmentObject var store: ProfileStore

    private var current: Lang { store.profile.settings.lang }

    var body: some View {
        GeometryReader { g in
            let cols = 4
            let w = min(150, (g.size.width - 48 - CGFloat(cols - 1) * 8) / CGFloat(cols))
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "globe").font(.system(size: 18, weight: .bold)).foregroundStyle(Theme.cyan)
                    Text(verbatim: FirstLanguagePicker.title(current))
                        .font(Theme.body(17, .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(height: 26)
                .accessibilityIdentifier("firstLangTitle")
                // build 28 (owner: the language items jumped around): the grid always lays out left-to-right in a fixed
                // order, every tile has a fixed size, and choosing one never animates the layout. Only the tick moves.
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(w), spacing: 8), count: cols), spacing: 8) {
                    ForEach(LangGrid28.order(), id: \.self) { l in
                        let on = current == l
                        Button { store.setLang(l); Haptics.shared.tap() } label: {
                            HStack(spacing: 6) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: l.label).font(.system(size: 13, weight: .bold, design: .default)).foregroundStyle(.white)
                                        .lineLimit(1).minimumScaleFactor(0.75)
                                    Text(verbatim: l.englishName).font(Theme.body(9, .semibold)).foregroundStyle(Theme.dim)
                                        .lineLimit(1).minimumScaleFactor(0.75)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(on ? Theme.lime : .white.opacity(0.3))
                            }
                            .padding(.horizontal, 8).frame(width: w, height: 42)
                            .glass26(radius: 10, tint: Theme.cyan, selected: on)
                            .environment(\.layoutDirection, l.isRTL ? .rightToLeft : .leftToRight)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("firstLang_\(l.rawValue)")
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
                .transaction { $0.animation = nil }
                Button(L.p(current == .ar, "Continue", "استمر")) {
                    store.profile.settings.langChosen = true
                    Haptics.shared.success()
                    onDone()
                }
                .buttonStyle(PlayButtonStyle(enabled: true))
                .frame(maxWidth: 260)
                .accessibilityIdentifier("firstLangContinue")
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(PortalBackdrop(scene: "home", animated: false))
        .environment(\.layoutDirection, current.isRTL ? .rightToLeft : .leftToRight)
    }

    /// "Choose your language" written in the highlighted language (hand-written, not machine-translated).
    static func title(_ l: Lang) -> String {
        switch l {
        case .en: return "Choose your language"
        case .ar: return "اختار لغتك"
        case .id: return "Pilih bahasa Anda"
        case .ja: return "言語を選んでください"
        case .ru: return "Выберите язык"
        case .de: return "Wähle deine Sprache"
        case .fr: return "Choisis ta langue"
        case .it: return "Scegli la tua lingua"
        case .zhHans: return "选择你的语言"
        case .zhHant: return "選擇你的語言"
        case .ko: return "언어를 선택하세요"
        case .vi: return "Chọn ngôn ngữ của bạn"
        case .pl: return "Wybierz swój język"
        case .ms: return "Pilih bahasa anda"
        case .ur: return "اپنی زبان منتخب کریں"
        case .bn: return "আপনার ভাষা বেছে নিন"
        }
    }

    /// The picker shows on the very first launch (and once for older installs) — never under UI tests.
    static func needed(_ s: Settings) -> Bool { !s.langChosen && !AppEnv.uiTest }
}

// MARK: - Build 27: charge ring around the crosshair (Shamash Ray, Ishtar Bow)

struct ChargeRing27: View {
    var value: Double
    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.18), lineWidth: 3)
            Circle().trim(from: 0, to: CGFloat(min(1, max(0, value))))
                .stroke(value >= 1 ? Theme.lime : Theme.amber, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: value >= 1 ? Theme.lime : Theme.amber, radius: 4)
        }
        .frame(width: 46, height: 46)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Build 27: archetype tag (weapon cards: Store, Armory, Try it)

struct ArchetypeTag27: View {
    var blaster: Blaster
    var showLine = false
    /// Build 29: one line only (Armory title row).
    var oneLine = false
    /// Build 35: fixed colour (Home keeps the weapon class blue); nil = the weapon's own accent.
    var tint: UInt32? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: blaster.symbol).font(.system(size: 9, weight: .bold))
                Text(blaster.archLabel.uppercased()).font(Theme.body(9, .black)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Color(hex: tint ?? GearCatalog.design(blaster.gearKey)?.accent ?? 0x3DF5FF))
            if showLine {
                Text(blaster.kindLine).font(Theme.body(9.5, .semibold)).foregroundStyle(Theme.dim)
                    .lineLimit(oneLine ? 1 : 2).minimumScaleFactor(oneLine ? 0.7 : 0.8).fixedSize(horizontal: false, vertical: !oneLine)
            }
        }
        .accessibilityIdentifier("arch_\(blaster.id)")
    }
}
