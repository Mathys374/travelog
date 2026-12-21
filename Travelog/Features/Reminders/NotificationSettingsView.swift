import SwiftUI
import UIKit
import UserNotifications

// MARK: - Notification settings and reminder health

struct NotificationSettingsView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var reminderCoordinator: ReminderCoordinator
    @Environment(\.openURL) private var openURL
    @State private var showPermissionPrimer = false

    private let metricColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                permissionCard
                summaryCard
                reminderList
                Label("提醒仅保存在本机并使用系统本地通知；通知摘要不会包含确认号、备注、地址或附件名。", systemImage: "lock.shield")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .screenBackground()
        .navigationTitle("通知与提醒")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            reminderCoordinator.requestRefresh(with: store.data)
        }
        .alert("开启提醒通知", isPresented: $showPermissionPrimer) {
            Button("暂不开启", role: .cancel) {}
            Button("继续开启") {
                Task { await requestNotifications() }
            }
        } message: {
            Text("旅迹只会发送你为预订、行程和备忘设置的本地提醒，最多安排最近 60 条；不会发送推广信息，也不会上传提醒。继续后系统会询问是否允许通知。")
        }
    }

    // MARK: Permission

    private var permissionTitle: String {
        switch reminderCoordinator.authorizationStatus {
        case .authorized: return "通知已开启"
        case .denied: return "系统通知已关闭"
        case .provisional: return "通知已临时允许"
        case .ephemeral: return "通知临时开启"
        case .notDetermined: return "通知尚未开启"
        @unknown default: return "通知状态未知"
        }
    }

    private var permissionDetail: String {
        switch reminderCoordinator.authorizationStatus {
        case .authorized:
            return "系统已允许旅迹发送提醒。你在这里看到的「已安排」仅表示系统已接受通知请求。"
        case .denied:
            return "你可以在系统设置中重新允许旅迹发送通知。关闭系统通知时，提醒仍会保存，但不会送达。"
        case .provisional, .ephemeral:
            return "当前通知权限受限，部分提醒可能不会以横幅送达。"
        case .notDetermined:
            return "首次开启时，旅迹会先说明用途，再由你主动继续并触发系统的通知权限弹窗。"
        @unknown default:
            return "系统返回了未知的通知权限状态，请在系统设置中检查。"
        }
    }

    private var permissionSymbol: String {
        reminderCoordinator.notificationsAllowed ? "bell.badge.fill" : "bell.slash.fill"
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                IconBadge(
                    systemName: permissionSymbol,
                    tint: reminderCoordinator.notificationsAllowed ? Theme.primary : Theme.warning,
                    size: 44
                )
                VStack(alignment: .leading, spacing: 4) {
                    Text(permissionTitle)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Text(permissionDetail)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if reminderCoordinator.authorizationStatus == .notDetermined {
                Button("开启通知") { showPermissionPrimer = true }
                    .buttonStyle(PrimaryButtonStyle())
            } else if reminderCoordinator.authorizationStatus == .denied {
                Button("前往系统设置") {
                    ReminderPermission.openSystemSettings(openURL)
                }
                .buttonStyle(PrimaryButtonStyle())
            } else if reminderCoordinator.notificationsAllowed {
                Button("管理系统通知") {
                    ReminderPermission.openSystemSettings(openURL)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
        .cardSurface()
    }

    // MARK: Summary

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeading(title: "提醒状态")
                if reminderCoordinator.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("正在校对提醒")
                }
            }

            LazyVGrid(columns: metricColumns, spacing: 10) {
                ReminderMetric(title: "全部提醒", value: "\(store.allReminders.count)", tint: Theme.primary)
                ReminderMetric(
                    title: "已安排",
                    value: "\(reminderCoordinator.scheduledIDs.count)",
                    tint: Theme.success
                )
                ReminderMetric(
                    title: "待安排",
                    value: "\(reminderCoordinator.overflowCount)",
                    tint: reminderCoordinator.overflowCount > 0 ? Theme.warning : Theme.textSecondary
                )
                ReminderMetric(
                    title: "有效待提醒",
                    value: "\(reminderCoordinator.activeReminderCount)",
                    tint: Theme.primary
                )
            }

            Text(lastSyncedText)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)

            if let message = reminderCoordinator.lastErrorMessage, !message.isEmpty {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                reminderCoordinator.requestRefresh(with: store.data)
                Haptics.selection()
            } label: {
                Label("重新同步提醒", systemImage: "arrow.clockwise")
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(reminderCoordinator.isRefreshing)

            Text("系统最多保留 \(ReminderEngine.maxScheduledCount) 条最近的有效提醒；超出部分会在前面的提醒过期或移除后按时间先后安排。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .cardSurface()
    }

    private var lastSyncedText: String {
        guard let lastScheduledAt = reminderCoordinator.lastScheduledAt else {
            return "尚未校对系统通知"
        }
        return "最近校对：\(DateText.fullDateTime(lastScheduledAt, timeZoneID: TimeZone.current.identifier))"
    }

    // MARK: Reminder list

    private var reminderList: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(
                title: "提醒清单",
                trailing: store.allReminders.isEmpty ? nil : "\(store.allReminders.count) 条"
            )

            if store.allReminders.isEmpty {
                Text("还没有提醒。打开一段旅程的预订、行程或备忘，在编辑页添加提醒。")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 0) {
                    ForEach(store.allReminders) { reminder in
                        NavigationLink {
                            reminderDestination(reminder)
                        } label: {
                            reminderRow(reminder)
                        }
                        .buttonStyle(.plain)
                        if reminder.id != store.allReminders.last?.id {
                            Divider()
                        }
                    }
                }
                Text("点按提醒可回到它的预订、行程或备忘。开关、编辑和删除请到对应记录的详情页或编辑页操作。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .cardSurface()
    }

    private func deliveryState(for reminder: Reminder) -> ReminderDeliveryState {
        ReminderEngine.deliveryState(
            for: reminder,
            in: store.data,
            authorizationStatus: reminderCoordinator.authorizationStatus,
            scheduledIDs: reminderCoordinator.scheduledIDs
        )
    }

    private func reminderRow(_ reminder: Reminder) -> some View {
        let info = ReminderEngine.targetInfo(for: reminder.targetKind, id: reminder.targetID, in: store.data)
        let title = info?.title ?? "目标已删除"
        let tripTitle = info?.tripTitle ?? ""
        let subtitleParts = [reminder.targetKind.label, tripTitle, reminder.ruleDisplayText].filter { !$0.isEmpty }
        return ReminderSettingsRow(
            reminder: reminder,
            title: title,
            subtitle: subtitleParts.joined(separator: " · "),
            delivery: deliveryState(for: reminder)
        )
    }

    @ViewBuilder
    private func reminderDestination(_ reminder: Reminder) -> some View {
        switch reminder.targetKind {
        case .reservation:
            ReservationDetailView(reservationID: reminder.targetID)
        case .itineraryItem:
            ReminderItineraryDetailView(itemID: reminder.targetID)
        case .memo:
            MemoDetailView(memoID: reminder.targetID)
        }
    }

    private func requestNotifications() async {
        _ = await reminderCoordinator.requestAuthorization()
        reminderCoordinator.requestRefresh(with: store.data)
    }
}

private struct ReminderMetric: View {
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(.title2, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(tint)
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.surfaceAlt.opacity(0.7))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct ReminderSettingsRow: View {
    let reminder: Reminder
    let title: String
    let subtitle: String
    let delivery: ReminderDeliveryState

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 10) {
                IconBadge(systemName: reminder.targetKind.symbol, tint: Theme.primary, size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 7)
                    .accessibilityHidden(true)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Label(delivery.label, systemImage: delivery.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(delivery.tint)
                Text("·")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                Text("\(DateText.monthDayTime(reminder.fireAt, timeZoneID: reminder.timeZoneID)) \(AppTimeZones.shortLabel(reminder.timeZoneID))")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("返回这条提醒对应的记录")
    }
}

// MARK: - Deep link destinations

enum ReminderDeepLinkDestination: Equatable {
    case notifications
    case reservation(UUID)
    case itineraryItem(UUID)
    case memo(UUID)
}

struct ReminderDeepLink: Identifiable, Equatable {
    let id: UUID
    let destination: ReminderDeepLinkDestination
    let reminderID: UUID?
    let notice: String?

    init(destination: ReminderDeepLinkDestination, reminderID: UUID?, notice: String? = nil) {
        self.id = UUID()
        self.destination = destination
        self.reminderID = reminderID
        self.notice = notice
    }
}

struct ReminderDeepLinkView: View {
    @Environment(\.dismiss) private var dismiss
    let destination: ReminderDeepLinkDestination
    let notice: String?

    @State private var noticePresented = false

    var body: some View {
        NavigationStack {
            destinationContent
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("关闭") { dismiss() }
                    }
                }
        }
        .onAppear {
            if let notice, !notice.trimmed.isEmpty {
                noticePresented = true
            }
        }
        .alert("提醒", isPresented: $noticePresented) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(notice ?? "")
        }
    }

    @ViewBuilder
    private var destinationContent: some View {
        switch destination {
        case .notifications:
            NotificationSettingsView()
        case .reservation(let id):
            ReservationDetailView(reservationID: id)
        case .itineraryItem(let id):
            ReminderItineraryDetailView(itemID: id)
        case .memo(let id):
            MemoDetailView(memoID: id)
        }
    }
}

// MARK: - Read-only itinerary detail for reminder routes

struct ReminderItineraryDetailView: View {
    @EnvironmentObject private var store: AppStore
    let itemID: UUID

    var body: some View {
        Group {
            if let item = store.itineraryItem(id: itemID) {
                content(item)
            } else {
                MissingRecordView(message: "这项行程已被删除，或所属旅程已不在。你可以在「最近删除」中恢复。")
            }
        }
        .screenBackground()
        .navigationTitle("行程详情")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(_ item: ItineraryItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        TagPill(text: item.kind.label)
                        TagPill(text: item.localDay.monthDayWeekdayText, tint: Theme.accent)
                    }
                    Text(item.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface()

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeading(title: "日期与时间")
                    Label(item.localDay.monthDayWeekdayText, systemImage: "calendar")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                    if let startAt = item.startAt, !item.isAllDay {
                        Label(
                            "\(DateText.fullDateTime(startAt, timeZoneID: item.timeZoneID)) · \(AppTimeZones.shortLabel(item.timeZoneID))",
                            systemImage: "clock"
                        )
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                        if let endAt = item.endAt {
                            Label("结束 \(DateText.time(endAt, timeZoneID: item.timeZoneID))", systemImage: "clock.badge.checkmark")
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    } else {
                        Label(item.isAllDay ? "全天" : "时间待定", systemImage: "clock")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface()

                if !item.locationName.trimmed.isEmpty || item.placeLocation != nil {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeading(title: "地点")
                        Label(
                            item.locationName.trimmed.isEmpty
                                ? (item.placeLocation?.displayName ?? "地图位置")
                                : item.locationName,
                            systemImage: item.placeLocation == nil ? "mappin" : "mappin.circle.fill"
                        )
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface()
                }

                if !item.notes.trimmed.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeading(title: "备注")
                        Text(item.notes)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface()
                }

                Text("这是行程的只读详情。要修改时间、地点或提醒规则，请到所属旅程的行程列表或提醒设置中编辑。")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
    }
}
