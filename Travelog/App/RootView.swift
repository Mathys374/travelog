import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var reminderCoordinator: ReminderCoordinator
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var routeCenter = ReminderRouteCenter.shared
    @State private var selectedTab = 0
    @State private var deepLink: ReminderDeepLink?

    var body: some View {
        Group {
            if store.isReadOnly {
                DataRecoveryView()
            } else {
                TabView(selection: $selectedTab) {
                    TripsHomeView()
                        .tabItem { Label("旅程", systemImage: "suitcase.rolling.fill") }
                        .tag(0)

                    JournalListView()
                        .tabItem { Label("记录", systemImage: "book.pages.fill") }
                        .tag(1)

                    FootprintsView()
                        .tabItem { Label("足迹", systemImage: "map.fill") }
                        .tag(2)

                    MoreView()
                        .tabItem { Label("更多", systemImage: "ellipsis.circle.fill") }
                        .tag(3)
                }
                .tint(Theme.primary)
                .alert("数据提示", isPresented: loadNoticePresented) {
                    Button("知道了", role: .cancel) { store.loadNotice = nil }
                } message: {
                    Text(store.loadNotice ?? "")
                }
            }
        }
        .alert("保存遇到问题", isPresented: saveErrorPresented) {
            Button("好", role: .cancel) { store.saveError = nil }
        } message: {
            Text(store.saveError ?? "")
        }
        .fullScreenCover(item: $deepLink) { link in
            ReminderDeepLinkView(destination: link.destination, notice: link.notice)
        }
        .onReceive(NotificationCenter.default.publisher(for: .travelogDataDidChange)) { _ in
            reminderCoordinator.requestRefresh(with: store.data)
        }
        .onReceive(routeCenter.$route) { route in
            guard let route else { return }
            handleNotificationRoute(route)
        }
        .onOpenURL { url in
            handleIncomingURL(url)
        }
        .task {
            reminderCoordinator.requestRefresh(with: store.data)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                reminderCoordinator.requestRefresh(with: store.data)
            }
        }
    }

    /// Notification payloads carry identifiers only. Resolve the reminder and
    /// its target against the latest on-disk data so a deleted, archived or
    /// cancelled target can never be opened from a stale notification.
    private func handleNotificationRoute(_ route: ReminderRoute) {
        guard let reminderID = route.reminderID,
              let reminder = store.reminder(id: reminderID),
              let info = ReminderEngine.targetInfo(
                  for: reminder.targetKind,
                  id: reminder.targetID,
                  in: store.data
              ),
              info.isActive else {
            selectedTab = 3
            deepLink = ReminderDeepLink(
                destination: .notifications,
                reminderID: route.reminderID,
                notice: "这条提醒对应的内容已删除或暂不可用，已为你打开通知设置。"
            )
            return
        }

        let destination: ReminderDeepLinkDestination
        switch reminder.targetKind {
        case .reservation:
            destination = .reservation(reminder.targetID)
        case .itineraryItem:
            destination = .itineraryItem(reminder.targetID)
        case .memo:
            destination = .memo(reminder.targetID)
        }
        deepLink = ReminderDeepLink(destination: destination, reminderID: reminderID, notice: nil)
    }

    private func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "travelog" else { return }
        switch url.host?.lowercased() {
        case "reminder":
            guard let component = url.pathComponents.last(where: { $0 != "/" }),
                  let reminderID = UUID(uuidString: component) else {
                selectedTab = 3
                deepLink = ReminderDeepLink(
                    destination: .notifications,
                    reminderID: nil,
                    notice: "这个提醒链接无法识别，已为你打开通知设置。"
                )
                return
            }
            routeCenter.open(ReminderRoute(reminderID: reminderID))
        case "notifications":
            selectedTab = 3
            deepLink = ReminderDeepLink(destination: .notifications, reminderID: nil, notice: nil)
        default:
            return
        }
    }

    private var saveErrorPresented: Binding<Bool> {
        Binding(
            get: { store.saveError != nil },
            set: { presented in
                if !presented { store.saveError = nil }
            }
        )
    }

    private var loadNoticePresented: Binding<Bool> {
        Binding(
            get: { store.loadNotice != nil },
            set: { presented in
                if !presented { store.loadNotice = nil }
            }
        )
    }
}
