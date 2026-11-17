import Foundation
import KelpieCore
import UserNotifications

/// Asks for permission on the first notification, never at launch. A refusal, or a debug build that macOS gives none, posts nothing.
@MainActor
public final class WaitingNotifications: NSObject, WaitingNotifying {
    private let open: (WaitingItem.Kind) -> Void
    private let act: (TerminalID, WaitingAction) -> Void
    private let center = UNUserNotificationCenter.current()
    private var categories: [String: UNNotificationCategory] = [:]

    public init(open: @escaping (WaitingItem.Kind) -> Void, act: @escaping (TerminalID, WaitingAction) -> Void) {
        self.open = open
        self.act = act
        super.init()
        center.delegate = self
    }

    public func notify(_ item: WaitingItem, place: String) {
        let content = UNMutableNotificationContent()
        switch item.kind {
        case .agent:
            content.title = "\(place) waits on you"
            content.body = item.text ?? "An agent waits for your answer."
        case .approval:
            content.title = "Approval for \(place)"
            content.body = item.text ?? "The orchestrator asks for your approval."
        }
        content.sound = .default
        content.threadIdentifier = item.kind.rawValue
        content.userInfo = ["kind": item.kind.rawValue, "terminal": item.terminal.rawValue]
        content.categoryIdentifier = category(for: item)
        let id = "\(item.kind.rawValue)-\(item.terminal.rawValue)-\(Int(item.since.timeIntervalSince1970 * 1000))"
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        Task { await post(request) }
    }

    /// One category per set of buttons, since the system keys a notification's buttons to its category.
    private func category(for item: WaitingItem) -> String {
        let offered = WaitingAction.offered(for: item)
        let id = ([item.kind.rawValue] + offered.map(\.title)).joined(separator: "|")
        guard categories[id] == nil else { return id }
        let actions = offered.map { UNNotificationAction(identifier: $0.action.identifier, title: $0.title) }
        categories[id] = UNNotificationCategory(identifier: id, actions: actions, intentIdentifiers: [])
        center.setNotificationCategories(Set(categories.values))
        return id
    }

    private func post(_ request: UNNotificationRequest) async {
        guard await isAllowed() else { return }
        do {
            try await center.add(request)
        } catch {
            Log.notifications.error("notification not posted: \(String(describing: error), privacy: .public)")
        }
    }

    private func isAllowed() async -> Bool {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound])
                if !granted { Log.notifications.info("the user did not allow notifications") }
                return granted
            } catch {
                Log.notifications.error("notifications unavailable: \(String(describing: error), privacy: .public)")
                return false
            }
        default:
            Log.notifications.debug("notifications are turned off for Kelpie")
            return false
        }
    }
}

extension WaitingNotifications: UNUserNotificationCenterDelegate {
    public nonisolated func userNotificationCenter(_: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        if let action = WaitingAction(identifier: response.actionIdentifier), let terminal = (info["terminal"] as? Int).map({ TerminalID(rawValue: $0) }) {
            await MainActor.run { act(terminal, action) }
            return
        }
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let kind = (info["kind"] as? String).flatMap(WaitingItem.Kind.init(rawValue:))
        else { return }
        await MainActor.run { open(kind) }
    }

    /// Kelpie became active before the notification arrived, so the badge already says it.
    public nonisolated func userNotificationCenter(_: UNUserNotificationCenter, willPresent _: UNNotification) async -> UNNotificationPresentationOptions {
        []
    }
}
