import SwiftUI

/// Build 37 first launch (owner 03:10 PST): language FIRST, then birth year, then the safety screen, then sign-in.
struct OnboardingView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    enum Step: Int { case language, age, safety }
    @State private var step: Step
    @State private var digits: String

    init(start: Step = .language, digits: String = "") {
        _step = State(initialValue: start)
        _digits = State(initialValue: digits)
    }

    var body: some View {
        GeometryReader { g in
            ZStack {
                Backdrop(name: "bg_signin", dim: 0.35)
                Embers(tint: Theme.teal.opacity(0.8), smoke: false)
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        ForEach(0..<3, id: \.self) { i in
                            Capsule().fill(i <= step.rawValue ? Theme.amberHot : Color.white.opacity(0.25)).frame(width: i == step.rawValue ? 26 : 10, height: 6)
                        }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    Group {
                        switch step {
                        case .language: languageStep
                        case .age: ageStep(g.size)
                        case .safety: safetyStep
                        }
                    }
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                }
                .padding(.vertical, 12)
            }
        }
        .accessibilityIdentifier("screen.onboarding")
    }

    private var languageStep: some View {
        VStack(spacing: 10) {
            Wordmark(size: 32, flare: false)
            Text("Choose your language · اختر لغتك").font(Theme.label(15, .semibold)).foregroundStyle(Theme.text)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(150), spacing: 8), count: 4), spacing: 8) {
                ForEach(Lang.picks) { l in
                    langButton(l).accessibilityIdentifier("onb.lang." + l.rawValue)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func langButton(_ l: Lang) -> some View {
        Button {
            Haptics.shared.ui()
            store.update { $0.settings.lang = l }
            Boot.apply(store.profile.settings)
            withAnimation(.spring(duration: 0.4)) { step = .age }
        } label: {
            VStack(spacing: 1) {
                Text(l.label).font(Theme.label(15, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                Text(l.englishName).font(Theme.label(9.5)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(width: 150, height: 44)
            .background(Hex(cut: 9).fill(LinearGradient(colors: [Theme.teal.opacity(0.22), Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom)))
            .overlay(Hex(cut: 9).stroke(Theme.teal.opacity(0.7), lineWidth: 1))
        }
        .buttonStyle(PressScale())
    }

    private var yearValue: Int? { digits.count == 4 ? Int(digits) : nil }
    private var yearOK: Bool {
        guard let y = yearValue else { return false }
        let now = Calendar(identifier: .gregorian).component(.year, from: Date())
        return y >= 1900 && y <= now
    }

    private func ageStep(_ size: CGSize) -> some View {
        HStack(spacing: 30) {
            VStack(alignment: .leading, spacing: 10) {
                Text(T("What year were you born?", "شنو سنة ميلادك؟")).font(Theme.title(30)).foregroundStyle(Theme.text)
                Text(T("Babylon is for ages 17+. Some store items (crates and premium spins) are only for players 18 and over. Your year stays on this phone.",
                       "بابل للأعمار ١٧+. بعض أغراض المتجر (الصناديق واللفات المميزة) بس للي عمرهم ١٨ وفوق. سنتك تبقى على جهازك."))
                    .font(Theme.label(13)).foregroundStyle(Theme.dim).frame(maxWidth: 340, alignment: .leading)
                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { i in
                        Text(i < digits.count ? String(Array(digits)[i]) : "–")
                            .font(Theme.number(32)).foregroundStyle(i < digits.count ? Theme.amberHot : Theme.dim)
                            .frame(width: 50, height: 60)
                            .background(Plate(cut: 8).fill(Color.black.opacity(0.5)))
                            .overlay(Plate(cut: 8).stroke(Theme.teal.opacity(0.6), lineWidth: 1))
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityIdentifier("onb.year")
                AmberButton(title: T("CONTINUE", "استمرار"), height: 50, minWidth: 230, enabled: yearOK) {
                    guard let y = yearValue else { return }
                    store.update { $0.birthYear = y }
                    withAnimation(.spring(duration: 0.4)) { step = .safety }
                }
                .accessibilityIdentifier("onb.age.next")
            }
            Keypad(digits: $digits).frame(width: min(250, size.width * 0.28))
        }
        .environment(\.layoutDirection, L.layout)
    }

    private var safetyStep: some View {
        GlassPanel(tint: Theme.amber) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 26)).foregroundStyle(Theme.amberHot)
                    Text(T("PLAY SAFE", "العب بأمان")).font(Theme.title(30)).foregroundStyle(Theme.text)
                }
                SafetyLine(icon: "figure.walk", text: T("Play in a clear space, away from stairs, glass, pets and people.", "العب بمكان فاضي بعيد عن الدرج والزجاج والحيوانات والناس."))
                SafetyLine(icon: "car.fill", text: T("Never play while driving, riding or walking near roads.", "لا تلعب وانت تسوق أو راكب أو تمشي يم الشوارع."))
                SafetyLine(icon: "bolt.fill", text: T("The game has bright flashes. If you have had seizures, ask a doctor first.", "اللعبة بيها ومضات قوية. إذا صارتلك نوبات قبل اسأل طبيب أول."))
                SafetyLine(icon: "clock.fill", text: T("Take a break every 30 minutes. Stop if you feel dizzy.", "ارتاح كل ٣٠ دقيقة. وقف إذا دخت."))
                SafetyLine(icon: "camera.fill", text: T("The camera only shows your room on this phone. Nothing is recorded.", "الكاميرا بس تعرض غرفتك على جهازك. ما نسجل شي."))
                HStack {
                    Spacer()
                    AmberButton(title: T("I UNDERSTAND", "فهمت"), height: 50, minWidth: 240) { done() }
                        .accessibilityIdentifier("onb.safety.ok")
                    Spacer()
                }
                .padding(.top, 4)
            }
            .frame(width: 560)
        }
    }

    private func done() {
        store.update { $0.onboarded = true; $0.safetyOK = true }
        app.go(store.profile.signIn == nil ? .signIn : .home)
    }
}

struct SafetyLine: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.teal).frame(width: 22)
            Text(text).font(Theme.label(14)).foregroundStyle(Theme.text.opacity(0.92)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct Keypad: View {
    @Binding var digits: String
    var body: some View {
        let rows: [[String]] = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["⌫", "0", ""]]
        VStack(spacing: 8) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 8) {
                    ForEach(rows[r], id: \.self) { k in key(k) }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
    @ViewBuilder private func key(_ k: String) -> some View {
        if k.isEmpty {
            Color.clear.frame(height: 50)
        } else {
            Button {
                Haptics.shared.tick()
                if k == "⌫" { if !digits.isEmpty { digits.removeLast() } } else if digits.count < 4 { digits.append(k) }
            } label: {
                Text(k).font(Theme.number(24)).foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Plate(cut: 8).fill(Color.white.opacity(0.08)))
                    .overlay(Plate(cut: 8).stroke(Theme.steel.opacity(0.3), lineWidth: 1))
            }
            .buttonStyle(PressScale())
            .accessibilityIdentifier(k == "⌫" ? "key.del" : "key." + k)
        }
    }
}
