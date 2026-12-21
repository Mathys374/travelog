import SwiftUI

/// A plain description of an alert. Actions only enqueue the next alert; they
/// never replace the alert that is currently on screen.
struct AppAlert: Identifiable {
    let id: UUID
    let title: String
    let message: String
    let primaryTitle: String
    let primaryDestructive: Bool
    let primaryAction: (() -> Void)?
    let secondaryTitle: String?

    init(
        id: UUID = UUID(),
        title: String,
        message: String,
        primaryTitle: String = "好",
        primaryDestructive: Bool = false,
        primaryAction: (() -> Void)? = nil,
        secondaryTitle: String? = nil
    ) {
        self.id = id
        self.title = title
        self.message = message
        self.primaryTitle = primaryTitle
        self.primaryDestructive = primaryDestructive
        self.primaryAction = primaryAction
        self.secondaryTitle = secondaryTitle
    }

    static func info(title: String, message: String) -> AppAlert {
        AppAlert(title: title, message: message)
    }
}

/// Presents alerts one at a time.
///
/// UIKit removes the current UIAlertController while its button action is still
/// running. Presenting another alert synchronously from that action (the old
/// `alert(item:)` + `activeAlert = next` pattern) can leave the replacement on
/// screen with buttons that no longer respond. `AppAlertCenter` keeps the next
/// alert in a queue and only presents it after the previous one has finished
/// dismissing.
final class AppAlertCenter: ObservableObject {
    @Published private(set) var current: AppAlert?
    @Published private(set) var isPresented = false

    private var queue: [AppAlert] = []
    private var pendingPresentation: DispatchWorkItem?

    func enqueue(_ alert: AppAlert) {
        queue.append(alert)
        scheduleNextIfPossible(after: 0.05)
    }

    /// Called by the `isPresented` binding. False arrives when the user taps an
    /// alert button or the system dismisses the alert.
    func setPresented(_ presented: Bool) {
        guard !presented, isPresented else { return }
        isPresented = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, !self.isPresented else { return }
            self.current = nil
            self.scheduleNextIfPossible(after: 0.30)
        }
    }

    func performPrimary(for alert: AppAlert) {
        guard current?.id == alert.id else { return }
        alert.primaryAction?()
    }

    private func scheduleNextIfPossible(after delay: TimeInterval) {
        guard pendingPresentation == nil,
              !isPresented,
              current == nil,
              !queue.isEmpty else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingPresentation = nil
            guard !self.isPresented, self.current == nil, !self.queue.isEmpty else { return }
            self.current = self.queue.removeFirst()
            self.isPresented = true
        }
        pendingPresentation = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
}

private struct AppAlertModifier: ViewModifier {
    @ObservedObject var center: AppAlertCenter

    func body(content: Content) -> some View {
        content.alert(
            center.current?.title ?? "",
            isPresented: Binding(
                get: { center.isPresented },
                set: { center.setPresented($0) }
            ),
            presenting: center.current
        ) { alert in
            if let secondaryTitle = alert.secondaryTitle {
                if alert.primaryDestructive {
                    Button(alert.primaryTitle, role: .destructive) {
                        center.performPrimary(for: alert)
                    }
                } else {
                    Button(alert.primaryTitle) {
                        center.performPrimary(for: alert)
                    }
                }
                Button(secondaryTitle, role: .cancel) { }
            } else if alert.primaryDestructive {
                Button(alert.primaryTitle, role: .destructive) {
                    center.performPrimary(for: alert)
                }
            } else {
                Button(alert.primaryTitle, role: .cancel) {
                    center.performPrimary(for: alert)
                }
            }
        } message: { alert in
            Text(alert.message)
        }
    }
}

extension View {
    /// Presents a queue of alerts from an `AppAlertCenter`.
    func appAlerts(_ center: AppAlertCenter) -> some View {
        modifier(AppAlertModifier(center: center))
    }
}
