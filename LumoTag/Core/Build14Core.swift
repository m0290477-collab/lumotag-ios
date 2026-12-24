import Foundation

/// Build 14: the short how-to-play card before the very first match (shown once; Settings › Help shows it again).
enum HowToPlay {
    static let key = "lumo.howToSeen.v14"

    static func shouldShow(uiTest: Bool, online: Bool, defaults: UserDefaults = .standard) -> Bool {
        !uiTest && !online && !defaults.bool(forKey: key)
    }

    static func markSeen(_ defaults: UserDefaults = .standard) { defaults.set(true, forKey: key) }

    struct Tip: Identifiable, Equatable {
        let id: Int
        let symbol: String
        let en: String
        let ar: String
    }

    /// Plain, short steps (build-8 style: one icon + one line each).
    static let tips: [Tip] = [
        Tip(id: 1, symbol: "iphone.landscape", en: "Hold the phone sideways and move it to aim. The drones fly around your real room.",
            ar: "امسك الجهاز بالعرض وحرّكه حتى تصوّب. الدرونات تطير بغرفتك الحقيقية."),
        Tip(id: 2, symbol: "scope", en: "Press either FIRE button. The crosshair turns red when you are on a target.",
            ar: "اضغط أي زر رمي. علامة التصويب تصير حمرة لمن تكون على الهدف."),
        Tip(id: 3, symbol: "arrow.triangle.2.circlepath", en: "Reload with the arrows button. The aim button zooms in a little.",
            ar: "عبّي بزر الأسهم. زر التنشين يقرّب شوية."),
        Tip(id: 4, symbol: "figure.walk", en: "Keep about 3 m clear in front of you. Stay away from stairs and glass, and never play while driving.",
            ar: "خلّي قدامك تقريباً ٣ متر فاضية. ابتعد عن الدرج والزجاج، ولا تلعب وانت سايق."),
        Tip(id: 5, symbol: "pause.circle", en: "A call or leaving the app pauses the game. Tap Resume when you are ready.",
            ar: "إذا إجاك اتصال أو طلعت من التطبيق، اللعبة توكف. اضغط «كمّل» لمن تكون جاهز."),
    ]
}

/// Build 14: when the game should pause by itself (the app left the screen, or the camera was interrupted).
enum AutoPauseRule {
    static func shouldPause(over: Bool, alreadyPaused: Bool, pickingPerk: Bool, roomCheck: Bool, online: Bool) -> Bool {
        !(over || alreadyPaused || pickingPerk || roomCheck || online)
    }
}
