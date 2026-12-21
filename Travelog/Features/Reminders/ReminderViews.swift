import SwiftUI
import UIKit
import UserNotifications

// MARK: - Editable reminder draft

/// Edits happen on drafts until the owning record is saved, so cancelling an
/// editor never leaves a half-saved reminder behind.
struct ReminderDraft: Identifiable, Equatable {
    var id: UUID
    var fireAt: Date
    var timeZoneID: String
    var rule: ReminderRule?
    var isEnabled: Bool

    init(
        id: UUID = UUID(),
        fireAt: Date,
        timeZoneID: String,
        rule: ReminderRule? = nil,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.fireAt = fireAt
        self.timeZoneID = timeZoneID
        self.rule = rule
        self.isEnabled = isEnabled
    }

    init(reminder: Reminder) {
        self.id = reminder.id
        self.fireAt = reminder.fireAt
        self.timeZoneID = reminder.timeZoneID
        self.rule = reminder.rule
        self.isEnabled = reminder.isEnabled
    }

    var displayRuleText: String {
        rule?.detailText ?? "固定日期时间"
    }

    func materialized(for targetKind: ReminderTargetKind, targetID: UUID) -> Reminder {
        Reminder(
            id: id,
            targetKind: targetKind,
            targetID: targetID,
            fireAt: fireAt,
            timeZoneID: timeZoneID,
            ruleJSON: rule?.encodedJSON(),
            isEnabled: isEnabled
        )
    }
}

extension ReminderDeliveryState {
    var tint: Color {
        switch self {
        case .scheduled:
            return Theme.success
        case .overflow, .pending, .notificationsOff:
            return Theme.warning
        case .deleted, .disabled, .expired:
            return Theme.textSecondary
        case .invalidRule, .targetUnavailable:
            return Theme.danger
        }
    }
}

// MARK: - Permission helper

enum ReminderPermission {
    static let primerKey = "travelog.reminder.primerAcknowledged"

    static func openSystemSettings(_ open: OpenURLAction) {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            open(url)
        }
    }
}

// MARK: - Rule editor

private enum ReminderRuleMode: String, CaseIterable, Identifiable {
    case absolute
    case reservationBefore
    case reservationCalendar
    case itineraryBefore
    case itineraryCalendar
    case tripStart
    case tripEnd

    var id: String { rawValue }

    var title: String {
        switch self {
        case .absolute: return "固定日期时间"
        case .reservationBefore: return "预订开始前固定时长"
        case .reservationCalendar: return "预订开始日前日历时刻"
        case .itineraryBefore: return "行程开始前固定时长"
        case .itineraryCalendar: return "行程开始日前日历时刻"
        case .tripStart: return "相对旅程开始日"
        case .tripEnd: return "相对旅程结束日"
        }
    }
}

struct ReminderRuleEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let draft: ReminderDraft
    let targetKind: ReminderTargetKind
    let targetID: UUID
    let tripID: UUID?
    let onSave: (ReminderDraft) -> Void

    @State private var mode: ReminderRuleMode
    @State private var absoluteDate: Date
    @State private var minutesBefore: Int
    @State private var calendarDays: Int
    @State private var tripOffset: Int
    @State private var clockHour: Int
    @State private var clockMinute: Int
    @State private var timeZoneID: String
    @State private var enabled: Bool
    @State private var validationMessage: String?

    init(
        draft: ReminderDraft,
        targetKind: ReminderTargetKind,
        targetID: UUID,
        tripID: UUID?,
        onSave: @escaping (ReminderDraft) -> Void
    ) {
        self.draft = draft
        self.targetKind = targetKind
        self.targetID = targetID
        self.tripID = tripID
        self.onSave = onSave

        var initialMode: ReminderRuleMode = .absolute
        var minutes = 120
        var days = 1
        var offset = -1
        var hour = 9
        var minute = 0
        if let rule = draft.rule {
            switch rule {
            case .reservationBefore(let value):
                initialMode = .reservationBefore
                minutes = value
            case .reservationCalendar(let value, let h, let m):
                initialMode = .reservationCalendar
                days = value
                hour = h
                minute = m
            case .itineraryBefore(let value):
                initialMode = .itineraryBefore
                minutes = value
            case .itineraryCalendar(let value, let h, let m):
                initialMode = .itineraryCalendar
                days = value
                hour = h
                minute = m
            case .tripStart(let value, let h, let m):
                initialMode = .tripStart
                offset = value
                hour = h
                minute = m
            case .tripEnd(let value, let h, let m):
                initialMode = .tripEnd
                offset = value
                hour = h
                minute = m
            }
        }
        _mode = State(initialValue: initialMode)
        _absoluteDate = State(initialValue: draft.fireAt)
        _minutesBefore = State(initialValue: minutes)
        _calendarDays = State(initialValue: days)
        _tripOffset = State(initialValue: offset)
        _clockHour = State(initialValue: hour)
        _clockMinute = State(initialValue: minute)
        _timeZoneID = State(initialValue: draft.timeZoneID)
        _enabled = State(initialValue: draft.isEnabled)
    }

    private var zone: TimeZone {
        TimeZone(identifier: timeZoneID) ?? TimeZone.current
    }

    private var anchorName: String {
        targetKind == .reservation ? "预订" : "行程"
    }

    private var availableModes: [ReminderRuleMode] {
        var values: [ReminderRuleMode]
        switch targetKind {
        case .reservation:
            values = [.absolute, .reservationBefore, .reservationCalendar]
        case .itineraryItem:
            values = [.absolute, .itineraryBefore, .itineraryCalendar]
        case .memo:
            values = [.absolute]
        }
        if tripID != nil {
            values.append(.tripStart)
            values.append(.tripEnd)
        }
        if !values.contains(mode) { values.append(mode) }
        return values
    }

    private var zoneOptions: [String] {
        var values = AppTimeZones.options(including: timeZoneID)
        if let tripID, let trip = store.trip(id: tripID), !values.contains(trip.timeZoneID) {
            values.insert(trip.timeZoneID, at: 0)
        }
        return values
    }

    private var currentRule: ReminderRule? {
        switch mode {
        case .absolute:
            return nil
        case .reservationBefore:
            return .reservationBefore(minutes: minutesBefore)
        case .reservationCalendar:
            return .reservationCalendar(daysBefore: calendarDays, hour: clockHour, minute: clockMinute)
        case .itineraryBefore:
            return .itineraryBefore(minutes: minutesBefore)
        case .itineraryCalendar:
            return .itineraryCalendar(daysBefore: calendarDays, hour: clockHour, minute: clockMinute)
        case .tripStart:
            return .tripStart(daysOffset: tripOffset, hour: clockHour, minute: clockMinute)
        case .tripEnd:
            return .tripEnd(daysOffset: tripOffset, hour: clockHour, minute: clockMinute)
        }
    }

    private var previewText: String {
        let zoneText = AppTimeZones.shortLabel(timeZoneID)
        if let rule = currentRule {
            let resolved = ReminderEngine.resolveFireAt(
                rule: rule,
                timeZoneID: timeZoneID,
                targetKind: targetKind,
                targetID: targetID,
                in: store.data
            )
            let dateText = resolved.map { DateText.fullDateTime($0, timeZoneID: timeZoneID) }
                ?? "保存后按关联日期与开始时间计算"
            return "\(dateText) · \(zoneText)\n\(rule.detailText)"
        }
        return "\(DateText.fullDateTime(absoluteDate, timeZoneID: timeZoneID)) · \(zoneText)\n固定日期时间，不随关联记录变化"
    }

    private var clockBinding: Binding<Date> {
        Binding(
            get: {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = zone
                return calendar.date(from: DateComponents(
                    year: 2000, month: 1, day: 1, hour: clockHour, minute: clockMinute
                )) ?? Date()
            },
            set: { newValue in
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = zone
                let parts = calendar.dateComponents([.hour, .minute], from: newValue)
                clockHour = parts.hour ?? clockHour
                clockMinute = parts.minute ?? clockMinute
            }
        )
    }

    var body: some View {
        Form {
            Section("提醒方式") {
                Picker("类型", selection: $mode) {
                    ForEach(availableModes) { item in
                        Text(item.title).tag(item)
                    }
                }
            }

            Section {
                switch mode {
                case .absolute:
                    DatePicker(
                        "提醒日期与时间",
                        selection: $absoluteDate,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .environment(\.timeZone, zone)

                case .reservationBefore, .itineraryBefore:
                    Stepper(value: $minutesBefore, in: 1...43_200, step: 15) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("提前 \(ReminderRule.durationText(minutes: minutesBefore))")
                            Text("\(minutesBefore) 分钟，从\(anchorName)开始时间倒推")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }

                case .reservationCalendar, .itineraryCalendar:
                    Stepper(value: $calendarDays, in: 0...365) {
                        Text(calendarDays == 0 ? "\(anchorName)开始当天" : "提前 \(calendarDays) 天")
                    }
                    DatePicker("提醒时刻", selection: clockBinding, displayedComponents: .hourAndMinute)
                        .environment(\.timeZone, zone)

                case .tripStart, .tripEnd:
                    Stepper(value: $tripOffset, in: -365...365) {
                        Text(ReminderRule.offsetText(
                            prefix: mode == .tripStart ? "旅程开始" : "旅程结束",
                            offset: tripOffset
                        ))
                    }
                    DatePicker("提醒时刻", selection: clockBinding, displayedComponents: .hourAndMinute)
                        .environment(\.timeZone, zone)
                }
            } header: {
                Text("提醒时间")
            } footer: {
                switch mode {
                case .absolute:
                    Text("绝对时间固定保存；已经过去的时间不会安排系统通知。")
                case .reservationBefore, .itineraryBefore:
                    Text("从开始时间起倒推固定时长；开始时间发生变化时会自动重算。")
                case .reservationCalendar, .itineraryCalendar:
                    Text("日期基线取开始时间在当地时区的日历日；下方提醒时刻按所选提醒时区解释。")
                case .tripStart, .tripEnd:
                    Text("以旅程日期为基线；提醒时刻按所选提醒时区解释，可选择旅程当地时区以避免时差。")
                }
            }

            Section {
                Picker("提醒时区", selection: $timeZoneID) {
                    ForEach(zoneOptions, id: \.self) { id in
                        Text(AppTimeZones.label(id)).tag(id)
                    }
                }
            } footer: {
                Text("保存后按所选时区的本地时间计算；夏令时变化由系统日历规则处理。")
            }

            Section("时间预览") {
                Text(previewText)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                Toggle("启用这条提醒", isOn: $enabled)
            } footer: {
                Text("关闭后保留规则和记录，但不会安排系统通知。")
            }
        }
        .themedForm()
        .navigationTitle(draft.rule == nil ? "添加提醒" : "编辑提醒")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("完成") { save() }
                    .fontWeight(.semibold)
            }
        }
        .alert("还不能保存", isPresented: validationPresented) {
            Button("好", role: .cancel) { validationMessage = nil }
        } message: {
            Text(validationMessage ?? "")
        }
    }

    private var validationPresented: Binding<Bool> {
        Binding(
            get: { validationMessage != nil },
            set: { presented in if !presented { validationMessage = nil } }
        )
    }

    private func save() {
        guard let zone = TimeZone(identifier: timeZoneID) else {
            validationMessage = "请选择有效的提醒时区。"
            return
        }
        _ = zone
        let rule = currentRule
        if let rule, !rule.isValid {
            validationMessage = "提醒规则超出可用范围，请调整提前量或时刻。"
            return
        }
        if let rule, !rule.isApplicable(to: targetKind) {
            validationMessage = "这条规则不适用于当前记录。"
            return
        }

        var updated = draft
        updated.timeZoneID = timeZoneID
        updated.rule = rule
        updated.isEnabled = enabled
        if let rule {
            updated.fireAt = ReminderEngine.resolveFireAt(
                rule: rule,
                timeZoneID: timeZoneID,
                targetKind: targetKind,
                targetID: targetID,
                in: store.data
            ) ?? draft.fireAt
        } else {
            updated.fireAt = absoluteDate
        }
        onSave(updated)
        dismiss()
    }
}

// MARK: - Draft list in an editor

private struct ReminderDraftRow: View {
    @Binding var draft: ReminderDraft
    let preview: String
    let onEnable: (Bool) -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(draft.displayRuleText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(preview)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Toggle("", isOn: Binding(
                    get: { draft.isEnabled },
                    set: { newValue in
                        draft.isEnabled = newValue
                        onEnable(newValue)
                    }
                ))
                .labelsHidden()
                .accessibilityLabel("启用提醒")
            }
            HStack(spacing: 20) {
                Button(action: onEdit) {
                    Label("编辑", systemImage: "pencil")
                }
                Button(role: .destructive, action: onDelete) {
                    Label("删除", systemImage: "trash")
                }
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 3)
    }
}

struct ReminderSection: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var reminderCoordinator: ReminderCoordinator
    @Environment(\.openURL) private var openURL

    @Binding var drafts: [ReminderDraft]
    let targetKind: ReminderTargetKind
    let targetID: UUID
    let tripID: UUID?
    let suggestedTimeZoneID: String
    @Binding var editorDraft: ReminderDraft?

    @State private var showPermissionPrimer = false
    @AppStorage(ReminderPermission.primerKey) private var primerAcknowledged = false

    var body: some View {
        Section {
            if drafts.isEmpty {
                Text("还没有提醒。添加一条，不错过重要安排。")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                ForEach($drafts) { $draft in
                    ReminderDraftRow(
                        draft: $draft,
                        preview: previewText(for: draft),
                        onEnable: { enabled in
                            if enabled { offerPrimerIfNeeded() }
                        },
                        onEdit: { editorDraft = draft },
                        onDelete: { drafts.removeAll { $0.id == draft.id } }
                    )
                }
            }

            Button {
                addDraft()
            } label: {
                Label("添加提醒", systemImage: "plus.circle.fill")
            }

            permissionStatus
        } header: {
            HStack {
                Text("提醒")
                Spacer()
                if !drafts.isEmpty {
                    Text("\(drafts.count) 条")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        } footer: {
            Text("保存记录时一并保存提醒。系统通知只在本机安排，不会上传；提醒数据会随备份保存。")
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

    @ViewBuilder
    private var permissionStatus: some View {
        if reminderCoordinator.authorizationStatus == .denied {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Label("系统通知已关闭，提醒已保存但不会送达。", systemImage: "bell.slash")
                    .font(.caption)
                    .foregroundStyle(Theme.warning)
                Spacer(minLength: 4)
                Button("去系统设置") {
                    ReminderPermission.openSystemSettings(openURL)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.primary)
            }
        } else if reminderCoordinator.authorizationStatus == .notDetermined {
            Label("首次开启时会先说明用途，再由你决定是否允许通知。", systemImage: "bell")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func previewText(for draft: ReminderDraft) -> String {
        let zoneText = AppTimeZones.shortLabel(draft.timeZoneID)
        if let rule = draft.rule {
            if let resolved = ReminderEngine.resolveFireAt(
                rule: rule,
                timeZoneID: draft.timeZoneID,
                targetKind: targetKind,
                targetID: targetID,
                in: store.data
            ) {
                return "\(DateText.fullDateTime(resolved, timeZoneID: draft.timeZoneID)) · \(zoneText)"
            }
            return "保存后按目标的最新日期与开始时间计算 · \(zoneText)"
        }
        return "\(DateText.fullDateTime(draft.fireAt, timeZoneID: draft.timeZoneID)) · \(zoneText)"
    }

    private func addDraft() {
        let draft = ReminderDraft(
            fireAt: Date().addingTimeInterval(3600),
            timeZoneID: suggestedTimeZoneID,
            rule: nil,
            isEnabled: true
        )
        editorDraft = draft
    }

    private func offerPrimerIfNeeded() {
        guard reminderCoordinator.authorizationStatus == .notDetermined, !primerAcknowledged else { return }
        primerAcknowledged = true
        showPermissionPrimer = true
    }

    private func requestNotifications() async {
        _ = await reminderCoordinator.requestAuthorization()
        reminderCoordinator.requestRefresh(with: store.data)
    }
}

// MARK: - Sheet presenters

// The editor rows live inside a Form Section. Presenting a sheet from that
// subtree can make SwiftUI tear the presenter down as soon as the Form updates,
// which closes the just-opened page. Keep the presentation anchored to the
// stable root of the owning editor instead.
private struct ReminderDraftEditorPresenter: ViewModifier {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var reminderCoordinator: ReminderCoordinator

    @Binding var editorDraft: ReminderDraft?
    @Binding var drafts: [ReminderDraft]
    let targetKind: ReminderTargetKind
    let targetID: UUID
    let tripID: UUID?

    @State private var pendingPermissionPrimer = false
    @State private var showPermissionPrimer = false
    @AppStorage(ReminderPermission.primerKey) private var primerAcknowledged = false

    func body(content: Content) -> some View {
        content
            .sheet(item: $editorDraft, onDismiss: offerPendingPrimerIfNeeded) { draft in
                NavigationStack {
                    ReminderRuleEditorView(
                        draft: draft,
                        targetKind: targetKind,
                        targetID: targetID,
                        tripID: tripID,
                        onSave: { saved in apply(saved) }
                    )
                }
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

    private func apply(_ saved: ReminderDraft) {
        if let index = drafts.firstIndex(where: { $0.id == saved.id }) {
            drafts[index] = saved
        } else {
            drafts.append(saved)
        }
        pendingPermissionPrimer = saved.isEnabled
    }

    private func offerPendingPrimerIfNeeded() {
        guard pendingPermissionPrimer else { return }
        pendingPermissionPrimer = false
        guard reminderCoordinator.authorizationStatus == .notDetermined, !primerAcknowledged else { return }
        primerAcknowledged = true
        showPermissionPrimer = true
    }

    private func requestNotifications() async {
        _ = await reminderCoordinator.requestAuthorization()
        reminderCoordinator.requestRefresh(with: store.data)
    }
}

private struct ReminderStoredEditorPresenter: ViewModifier {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var reminderCoordinator: ReminderCoordinator

    @Binding var editorDraft: ReminderDraft?
    let targetKind: ReminderTargetKind
    let targetID: UUID

    @State private var pendingPermissionPrimer = false
    @State private var showPermissionPrimer = false
    @State private var saveError: String?
    @AppStorage(ReminderPermission.primerKey) private var primerAcknowledged = false

    func body(content: Content) -> some View {
        content
            .sheet(item: $editorDraft, onDismiss: offerPendingPrimerIfNeeded) { draft in
                NavigationStack {
                    ReminderRuleEditorView(
                        draft: draft,
                        targetKind: targetKind,
                        targetID: targetID,
                        tripID: suggestedTripID,
                        onSave: { saved in save(saved) }
                    )
                }
            }
            .alert("开启提醒通知", isPresented: $showPermissionPrimer) {
                Button("暂不开启", role: .cancel) {}
                Button("继续开启") {
                    Task { await requestNotifications() }
                }
            } message: {
                Text("旅迹只会发送你为预订、行程和备忘设置的本地提醒，最多安排最近 60 条；不会发送推广信息，也不会上传提醒。继续后系统会询问是否允许通知。")
            }
            .alert("提醒未能保存", isPresented: errorPresented) {
                Button("好", role: .cancel) { saveError = nil }
            } message: {
                Text(saveError ?? "")
            }
    }

    private var suggestedTripID: UUID? {
        ReminderEngine.targetInfo(for: targetKind, id: targetID, in: store.data)?.tripID
    }

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { saveError != nil },
            set: { presented in if !presented { saveError = nil } }
        )
    }

    private func save(_ saved: ReminderDraft) {
        store.upsertReminder(saved.materialized(for: targetKind, targetID: targetID))
        if let message = store.takeSaveError() {
            saveError = message
            return
        }
        pendingPermissionPrimer = saved.isEnabled
        Haptics.success()
    }

    private func offerPendingPrimerIfNeeded() {
        guard pendingPermissionPrimer else { return }
        pendingPermissionPrimer = false
        guard reminderCoordinator.authorizationStatus == .notDetermined, !primerAcknowledged else { return }
        primerAcknowledged = true
        showPermissionPrimer = true
    }

    private func requestNotifications() async {
        _ = await reminderCoordinator.requestAuthorization()
        reminderCoordinator.requestRefresh(with: store.data)
    }
}

extension View {
    /// Presents the reminder rule editor from a stable ancestor of a record
    /// editor and writes the resulting draft back into its pending list.
    func reminderDraftEditor(
        editorDraft: Binding<ReminderDraft?>,
        drafts: Binding<[ReminderDraft]>,
        targetKind: ReminderTargetKind,
        targetID: UUID,
        tripID: UUID?
    ) -> some View {
        modifier(ReminderDraftEditorPresenter(
            editorDraft: editorDraft,
            drafts: drafts,
            targetKind: targetKind,
            targetID: targetID,
            tripID: tripID
        ))
    }

    /// Presents the reminder rule editor from a detail page and saves directly
    /// into the store. The sheet must not be attached to a card inside a scroll
    /// view or other frequently rebuilt subtree.
    func reminderStoredEditor(
        editorDraft: Binding<ReminderDraft?>,
        targetKind: ReminderTargetKind,
        targetID: UUID
    ) -> some View {
        modifier(ReminderStoredEditorPresenter(
            editorDraft: editorDraft,
            targetKind: targetKind,
            targetID: targetID
        ))
    }
}

// MARK: - Reminder card on detail pages

struct ReminderDetailSection: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var reminderCoordinator: ReminderCoordinator
    @Environment(\.openURL) private var openURL

    let targetKind: ReminderTargetKind
    let targetID: UUID
    @Binding var editorDraft: ReminderDraft?

    @State private var deleteCandidate: UUID?
    @State private var actionError: String?
    @State private var showPermissionPrimer = false
    @AppStorage(ReminderPermission.primerKey) private var primerAcknowledged = false

    private var reminders: [Reminder] {
        store.reminders(for: targetKind, targetID: targetID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                SectionHeading(title: "提醒", trailing: reminders.isEmpty ? nil : "\(reminders.count) 条")
                Button {
                    addDraft()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Theme.primary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("添加提醒")
            }

            if reminders.isEmpty {
                Text("为这条\(targetKind.label)添加提醒，之后可以在这里查看是否已安排。")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                ForEach(reminders) { reminder in
                    reminderRow(reminder)
                }
            }

            if reminderCoordinator.authorizationStatus == .denied {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("系统通知已关闭，开启后才能送达提醒。")
                        .font(.caption)
                        .foregroundStyle(Theme.warning)
                    Spacer(minLength: 4)
                    Button("去系统设置") {
                        ReminderPermission.openSystemSettings(openURL)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.primary)
                }
            }
        }
        .cardSurface()
        .confirmationDialog(
            "删除这条提醒？",
            isPresented: deleteConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("删除提醒", role: .destructive) {
                if let id = deleteCandidate {
                    store.softDeleteReminder(id)
                    deleteCandidate = nil
                    if let message = store.takeSaveError() {
                        actionError = message
                    } else {
                        Haptics.selection()
                    }
                }
            }
            Button("取消", role: .cancel) { deleteCandidate = nil }
        } message: {
            Text("删除后不会再安排通知；记录本身会保留。")
        }
        .alert("开启提醒通知", isPresented: $showPermissionPrimer) {
            Button("暂不开启", role: .cancel) {}
            Button("继续开启") {
                Task {
                    _ = await reminderCoordinator.requestAuthorization()
                    reminderCoordinator.requestRefresh(with: store.data)
                }
            }
        } message: {
            Text("旅迹只会发送你为预订、行程和备忘设置的本地提醒，最多安排最近 60 条；不会发送推广信息，也不会上传提醒。继续后系统会询问是否允许通知。")
        }
        .alert("提醒未能保存", isPresented: errorPresented) {
            Button("好", role: .cancel) { actionError = nil }
        } message: {
            Text(actionError ?? "")
        }
    }

    private var suggestedTripID: UUID? {
        ReminderEngine.targetInfo(for: targetKind, id: targetID, in: store.data)?.tripID
    }

    private var suggestedTimeZoneID: String {
        if let tripID = suggestedTripID, let trip = store.trip(id: tripID) {
            return trip.timeZoneID
        }
        return TimeZone.current.identifier
    }

    private var deleteConfirmationPresented: Binding<Bool> {
        Binding(
            get: { deleteCandidate != nil },
            set: { presented in if !presented { deleteCandidate = nil } }
        )
    }

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { actionError != nil },
            set: { presented in if !presented { actionError = nil } }
        )
    }

    private func state(for reminder: Reminder) -> ReminderDeliveryState {
        ReminderEngine.deliveryState(
            for: reminder,
            in: store.data,
            authorizationStatus: reminderCoordinator.authorizationStatus,
            scheduledIDs: reminderCoordinator.scheduledIDs
        )
    }

    private func reminderRow(_ reminder: Reminder) -> some View {
        let delivery = state(for: reminder)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(reminder.ruleDisplayText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(DateText.fullDateTime(reminder.fireAt, timeZoneID: reminder.timeZoneID)) · \(AppTimeZones.shortLabel(reminder.timeZoneID))")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Toggle("", isOn: Binding(
                    get: { store.reminder(id: reminder.id)?.isEnabled ?? false },
                    set: { newValue in
                        store.setReminderEnabled(reminder.id, isEnabled: newValue)
                        if newValue { offerPrimerIfNeeded() }
                        if let message = store.takeSaveError() { actionError = message }
                    }
                ))
                .labelsHidden()
                .accessibilityLabel("启用提醒")
            }
            HStack(spacing: 10) {
                Label(delivery.label, systemImage: delivery.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(delivery.tint)
                Spacer(minLength: 4)
                Button("编辑") { editorDraft = ReminderDraft(reminder: reminder) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.primary)
                Button("删除", role: .destructive) { deleteCandidate = reminder.id }
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.borderless)
        }
        .padding(12)
        .background(Theme.surfaceAlt.opacity(0.75))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func addDraft() {
        editorDraft = ReminderDraft(
            fireAt: Date().addingTimeInterval(3600),
            timeZoneID: suggestedTimeZoneID,
            rule: nil,
            isEnabled: true
        )
    }

    private func offerPrimerIfNeeded() {
        guard reminderCoordinator.authorizationStatus == .notDetermined, !primerAcknowledged else { return }
        primerAcknowledged = true
        showPermissionPrimer = true
    }
}
