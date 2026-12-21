import Combine
import Foundation
import UserNotifications

/// Owns the app's system-notification state. Data changes request a refresh;
/// refreshes are serialized so an older async snapshot can never overwrite a
/// newer schedule plan.
@MainActor
final class ReminderCoordinator: ObservableObject {
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var scheduledIDs: Set<UUID> = []
    @Published private(set) var activeReminderCount = 0
    @Published private(set) var overflowCount = 0
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastScheduledAt: Date?
    @Published private(set) var lastErrorMessage: String?

    private let center: UNUserNotificationCenter
    private var pendingData: AppData?
    private var refreshTask: Task<Void, Never>?

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    var notificationsAllowed: Bool {
        ReminderEngine.notificationsAllowed(authorizationStatus)
    }

    /// Non-blocking entry used by SwiftUI whenever data was saved or the app
    /// became active. Additional calls made while a refresh is running are
    /// coalesced, with the latest snapshot processed last.
    func requestRefresh(with data: AppData) {
        pendingData = data
        guard refreshTask == nil else { return }
        refreshTask = Task { [weak self] in
            guard let self else { return }
            await self.drainRefreshes()
        }
    }

    private func drainRefreshes() async {
        while let snapshot = pendingData {
            pendingData = nil
            await performRefresh(with: snapshot)
        }
        refreshTask = nil
    }

    private func performRefresh(with data: AppData) async {
        isRefreshing = true
        defer { isRefreshing = false }

        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus
        let plan = ReminderEngine.schedulePlan(in: data)
        activeReminderCount = plan.activeCount

        let pending = await center.pendingNotificationRequests()
        let existingReminderIdentifiers = pending
            .map { $0.identifier }
            .filter { $0.hasPrefix(ReminderEngine.notificationIdentifierPrefix) }

        // Rebuild our own pending set from a clean slate. This makes repeated
        // scheduling idempotent and guarantees that changed titles, bodies,
        // time zones and triggers replace the old requests.
        if !existingReminderIdentifiers.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: existingReminderIdentifiers)
        }

        var added: Set<UUID> = []
        var errorMessage: String?
        if ReminderEngine.notificationsAllowed(authorizationStatus) {
            for entry in plan.desired {
                do {
                    let request = ReminderEngine.makeNotificationRequest(for: entry, in: data)
                    try await center.add(request)
                    added.insert(entry.reminder.id)
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }

        scheduledIDs = added
        overflowCount = ReminderEngine.notificationsAllowed(authorizationStatus) ? plan.overflowCount : 0
        lastScheduledAt = Date()
        lastErrorMessage = errorMessage
    }

    /// The only call site that triggers the system authorization prompt. The UI
    /// first shows its own explanation and only invokes this after the person
    /// chooses to continue.
    @discardableResult
    func requestAuthorization() async -> Bool {
        let granted: Bool
        do {
            granted = try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            lastErrorMessage = error.localizedDescription
            granted = false
        }
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus
        return granted || ReminderEngine.notificationsAllowed(authorizationStatus)
    }

    func refreshAuthorizationStatus() async {
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }
}
