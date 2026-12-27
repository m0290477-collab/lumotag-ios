import Foundation
import UserNotifications

/// Build 26: optional local reminder (Settings › Account › Notifications) at 8 pm when the free daily gift is ready.
/// Scheduled on the device only; nothing is sent anywhere. Off by default; asks iOS for permission the first time.
enum DailyReminder26 {
    static let id = "babylon.dailyGift"
    static let hour = 20

    static func apply(on: Bool, center: UNUserNotificationCenter = .current(), done: @escaping (Bool) -> Void = { _ in }) {
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard on else { done(true); return }
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async {
                guard granted else { done(false); return }
                center.add(request())
                done(true)
            }
        }
    }

    static func request() -> UNNotificationRequest {
        let c = UNMutableNotificationContent()
        c.title = L.p(L.lang == .ar, "Your daily gift is ready", "هدية اليوم جاهزة")
        c.body = L.p(L.lang == .ar, "Spin the Babylon wheel and keep your streak going.", "لف عجلة بابل وكمّل سلسلتك.")
        c.sound = .default
        var dc = DateComponents()
        dc.hour = hour
        return UNNotificationRequest(identifier: id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: dc, repeats: true))
    }
}
