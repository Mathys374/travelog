import Foundation
import SwiftUI
import UIKit
import UserNotifications

/// A minimal, privacy-preserving route carried by a notification tap. It only
/// contains identifiers; the matching record is always loaded from current
/// app data before anything is displayed.
struct ReminderRoute: Identifiable, Equatable {
    let id = UUID()
    let reminderID: UUID?
    let targetKind: ReminderTargetKind?
    let targetID: UUID?
    let tripID: UUID?

    init(
        reminderID: UUID?,
        targetKind: ReminderTargetKind? = nil,
        targetID: UUID? = nil,
        tripID: UUID? = nil
    ) {
        self.reminderID = reminderID
        self.targetKind = targetKind
        self.targetID = targetID
        self.tripID = tripID
    }

    init?(userInfo: [AnyHashable: Any]) {
        guard let rawReminderID = userInfo["reminderID"] as? String,
              let reminderID = UUID(uuidString: rawReminderID) else { return nil }
        self.reminderID = reminderID
        self.targetKind = (userInfo["targetKind"] as? String).flatMap(ReminderTargetKind.init(rawValue:))
        self.targetID = (userInfo["targetID"] as? String).flatMap(UUID.init(uuidString:))
        self.tripID = (userInfo["tripID"] as? String).flatMap(UUID.init(uuidString:))
    }
}

/// Cold launches can deliver the notification response before RootView is
/// subscribed, so the most recent route is kept here until RootView consumes it.
final class ReminderRouteCenter: ObservableObject {
    static let shared = ReminderRouteCenter()

    @Published var route: ReminderRoute?

    private init() {}

    func open(_ route: ReminderRoute) {
        if Thread.isMainThread {
            self.route = route
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.route = route
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if let route = ReminderRoute(userInfo: response.notification.request.content.userInfo) {
            ReminderRouteCenter.shared.open(route)
        }
    }
}
