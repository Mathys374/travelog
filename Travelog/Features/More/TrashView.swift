import SwiftUI

/// The recycle bin for soft-deleted records. Items live here for 30 days and
/// can be restored to where they were, or removed permanently.
struct TrashView: View {
    @EnvironmentObject private var store: AppStore

    @State private var activeAlert: TrashAlert?

    private var items: [TrashItem] { store.trashItems }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                retentionBanner

                if items.isEmpty {
                    EmptyStateView(
                        icon: "trash",
                        title: "最近删除是空的",
                        message: "删除的旅程、记录、行程、预订和备忘会在这里保留 30 天。你可以在到期前恢复它们。"
                    )
                    .cardSurface(padding: 8)
                } else {
                    Text("共 \(items.count) 项 · 按删除时间排序")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 2)

                    ForEach(items) { item in
                        TrashItemCard(
                            item: item,
                            metadata: metadata(for: item),
                            onRestore: { restore(item) },
                            onPurge: { requestPurge(of: item) }
                        )
                    }

                    Button(role: .destructive) {
                        requestEmptyAll()
                    } label: {
                        Label("清空最近删除", systemImage: "trash.slash.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.danger)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Theme.danger.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .screenBackground()
        .navigationTitle("最近删除")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !items.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("清空", role: .destructive) {
                        requestEmptyAll()
                    }
                }
            }
        }
        .onAppear {
            store.purgeExpiredTrash()
        }
        .alert(item: $activeAlert) { alert in
            makeAlert(alert)
        }
    }

    private var retentionBanner: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.primary)
                .frame(width: 26)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text("删除后保留 30 天")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("恢复会把内容放回原处，旅程的子项也会一起回来。到期或彻底删除后将无法找回；彻底删除旅程会连同它的所有内容一起移除。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 14)
    }

    // MARK: Formatting

    private func metadata(for item: TrashItem) -> String {
        let deleted = DateText.monthDayTime(item.deletedAt, timeZoneID: TimeZone.current.identifier)
        let expiry = item.deletedAt.addingTimeInterval(AppStore.trashLifetime)
        let remaining = expiry.timeIntervalSinceNow
        let remainingText: String
        if remaining <= 0 {
            remainingText = "即将自动清理"
        } else {
            let days = Int(ceil(remaining / 86_400))
            remainingText = days <= 1 ? "剩余不到 1 天" : "剩余 \(days) 天"
        }
        return "删除于 \(deleted) · \(remainingText)"
    }

    // MARK: Actions

    private func restore(_ item: TrashItem) {
        store.restoreTrashItem(item)
        Haptics.success()
        activeAlert = TrashAlert(
            title: "已恢复",
            message: "「\(item.title)」已经回到原来的位置。"
        )
    }

    private func requestPurge(of item: TrashItem) {
        let consequence: String
        if item.kind == .trip {
            consequence = "该旅程下的记录、照片、行程、预订和备忘也会一并永久移除，无法恢复。"
        } else {
            consequence = "这会从这台设备永久移除该项目，无法恢复。"
        }
        activeAlert = TrashAlert(
            title: "彻底删除「\(item.title)」？",
            message: consequence,
            primaryTitle: "彻底删除",
            primaryDestructive: true,
            primaryAction: {
                store.purgeTrashItem(item)
                Haptics.light()
                activeAlert = TrashAlert(
                    title: "已彻底删除",
                    message: "「\(item.title)」已永久移除。"
                )
            },
            secondaryTitle: "取消"
        )
    }

    private func requestEmptyAll() {
        let count = items.count
        activeAlert = TrashAlert(
            title: "清空最近删除？",
            message: "将永久删除这里的 \(count) 项内容，以及属于已删除旅程的全部记录和照片，无法恢复。",
            primaryTitle: "清空",
            primaryDestructive: true,
            primaryAction: {
                let pending = store.trashItems
                for item in pending {
                    store.purgeTrashItem(item)
                }
                Haptics.light()
                activeAlert = TrashAlert(
                    title: "最近删除已清空",
                    message: "已永久移除最近的删除内容。"
                )
            },
            secondaryTitle: "取消"
        )
    }

    private func makeAlert(_ alert: TrashAlert) -> Alert {
        let primaryButton: Alert.Button = alert.primaryDestructive
            ? .destructive(Text(alert.primaryTitle), action: alert.primaryAction)
            : .default(Text(alert.primaryTitle), action: alert.primaryAction)
        if let secondaryTitle = alert.secondaryTitle {
            return Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                primaryButton: primaryButton,
                secondaryButton: .cancel(Text(secondaryTitle))
            )
        }
        return Alert(
            title: Text(alert.title),
            message: Text(alert.message),
            dismissButton: primaryButton
        )
    }
}

// MARK: - Supporting UI

private struct TrashItemCard: View {
    let item: TrashItem
    let metadata: String
    let onRestore: () -> Void
    let onPurge: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top, spacing: 12) {
                IconBadge(systemName: item.kind.symbol, tint: Theme.danger, size: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    Text(item.subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                    Text(metadata)
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 10) {
                Button(action: onRestore) {
                    Label("恢复", systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.primary.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("恢复 \(item.title)")

                Button(action: onPurge) {
                    Label("彻底删除", systemImage: "trash")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.danger)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.danger.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("彻底删除 \(item.title)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 14)
    }
}

private struct TrashAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    var primaryTitle: String = "好"
    var primaryDestructive: Bool = false
    var primaryAction: (() -> Void)? = nil
    var secondaryTitle: String? = nil
}
