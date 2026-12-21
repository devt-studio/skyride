import UserNotifications
import UIKit

/// Local, opt-in controls. An action belongs to a single displayed notification
/// and can never start a session, change the target or grant access.
@MainActor final class LiveControls: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private let prefix = "skyride.live."
    private var current: String?
    private var onAction: ((Bool?) -> Void)?

    override init() {
        super.init()
        center.delegate = self
        let stop = UNNotificationAction(identifier: "stop", title: "공유 중지", options: [.destructive])
        let mute = UNNotificationAction(identifier: "mute", title: "음소거", options: [.authenticationRequired])
        let unmute = UNNotificationAction(identifier: "unmute", title: "음소거 해제", options: [.authenticationRequired])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: "live", actions: [mute, stop], intentIdentifiers: []),
            UNNotificationCategory(identifier: "muted", actions: [unmute, stop], intentIdentifiers: []),
            UNNotificationCategory(identifier: "hold", actions: [stop], intentIdentifiers: [])
        ])
        Task {
            let old = await center.deliveredNotifications().map { $0.request.identifier }
                .filter { $0.hasPrefix(prefix) && $0 != current }
            center.removeDeliveredNotifications(withIdentifiers: old)
        }
    }

    func permitted(request: Bool = false) async -> Bool {
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined && request {
            return (try? await center.requestAuthorization(options: [.alert])) == true
        }
        return settings.authorizationStatus == .authorized && settings.notificationCenterSetting == .enabled
    }

    func dismiss() {
        guard let id = current else { return }
        current = nil
        onAction = nil
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }

    func display(muted: Bool, paused: Bool, action: @escaping (Bool?) -> Void) {
        dismiss()
        let id = prefix + UUID().uuidString
        current = id
        onAction = action
        let body = UNMutableNotificationContent()
        body.title = paused ? "Skyride · 안전 확인 중" : "Skyride · 화면 공유 중"
        body.body = paused ? "화면과 음성 전송을 멈췄어요." :
            (muted ? "음소거 중 · 화면 조작은 계속돼요." : "마이크 전송 중 · 길게 눌러 제어하세요.")
        body.categoryIdentifier = paused ? "hold" : muted ? "muted" : "live"
        body.interruptionLevel = .passive
        Task {
            guard current == id else { return }
            try? await center.add(UNNotificationRequest(identifier: id, content: body, trigger: nil))
            if current != id { center.removeDeliveredNotifications(withIdentifiers: [id]) }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse, withCompletionHandler completion: @escaping () -> Void) {
        let id = response.notification.request.identifier
        let action = response.actionIdentifier
        Task { @MainActor in
            defer { completion() }
            guard current == id, let perform = onAction else { return }
            switch action {
            case "mute": perform(true)
            case "unmute": perform(false)
            case "stop", UNNotificationDefaultActionIdentifier: perform(nil)
            default: break
            }
        }
    }
}
