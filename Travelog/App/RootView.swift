import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @State private var selectedTab = 0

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
