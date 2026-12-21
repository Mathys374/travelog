import SwiftUI

// MARK: - Grouped itinerary list

struct ItineraryDayGroup: Identifiable {
    let day: LocalDate
    let items: [ItineraryItem]
    var id: String { day.isoString }
}

struct ItineraryGroupedList: View {
    let trip: Trip
    let items: [ItineraryItem]
    let onEdit: (ItineraryItem) -> Void
    let onDelete: (ItineraryItem) -> Void
    let onAdd: (LocalDate) -> Void

    var body: some View {
        let groups = Self.grouped(items)
        VStack(alignment: .leading, spacing: 18) {
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(trip.label(for: group.day))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(group.day.monthDayWeekdayText)
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Button {
                            onAdd(group.day)
                        } label: {
                            Label("加一项", systemImage: "plus")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Theme.primary.opacity(0.11))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("在\(group.day.monthDayText)添加行程")
                    }

                    ForEach(group.items) { item in
                        Button {
                            onEdit(item)
                        } label: {
                            ItineraryRow(item: item)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                onEdit(item)
                            } label: {
                                Label("编辑", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                onDelete(item)
                            } label: {
                                Label("移到最近删除", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }

    static func grouped(_ items: [ItineraryItem]) -> [ItineraryDayGroup] {
        var order: [LocalDate] = []
        var buckets: [LocalDate: [ItineraryItem]] = [:]
        for item in items {
            if buckets[item.localDay] == nil { order.append(item.localDay) }
            buckets[item.localDay, default: []].append(item)
        }
        order.sort()
        return order.map { ItineraryDayGroup(day: $0, items: buckets[$0] ?? []) }
    }
}

struct ItineraryRow: View {
    let item: ItineraryItem

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.timeText)
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.primary)
                if !item.isAllDay, item.startAt != nil, let endAt = item.endAt {
                    Text(DateText.time(endAt, timeZoneID: item.timeZoneID))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(width: 48, alignment: .leading)
            .padding(.top, 2)

            IconBadge(systemName: item.kind.symbol, tint: Theme.primary, size: 34)

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                if !item.locationName.trimmed.isEmpty || item.placeLocation != nil {
                    Label(
                        item.locationName.trimmed.isEmpty ? (item.placeLocation?.displayName ?? "地图位置") : item.locationName,
                        systemImage: item.placeLocation == nil ? "mappin" : "mappin.circle.fill"
                    )
                        .font(.caption)
                        .foregroundStyle(item.placeLocation == nil ? Theme.textSecondary : Theme.accent)
                        .lineLimit(2)
                }
                if !item.notes.trimmed.isEmpty {
                    Text(item.notes)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .cardSurface(padding: 12)
        .accessibilityElement(children: .combine)
        .accessibilityHint("轻点编辑这项行程")
    }
}

// MARK: - Itinerary editor

private enum ItineraryTimeMode: Int, CaseIterable, Identifiable {
    case scheduled = 0
    case allDay = 1
    case pending = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .scheduled: return "指定时间"
        case .allDay: return "全天"
        case .pending: return "时间待定"
        }
    }
}

struct ItineraryEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let trip: Trip
    private let original: ItineraryItem?
    private let tripZone: TimeZone
    private let draftID: UUID

    @State private var title: String
    @State private var kind: ItineraryKind
    @State private var timeMode: ItineraryTimeMode
    @State private var startTime: Date
    @State private var hasEndTime: Bool
    @State private var endTime: Date
    @State private var locationName: String
    @State private var placeLocation: PlaceLocation?
    @State private var notes: String
    @State private var validationMessage: String?
    @State private var reminderDrafts: [ReminderDraft] = []
    @State private var reminderEditorDraft: ReminderDraft?
    @State private var didLoadReminders = false

    init(trip: Trip, item: ItineraryItem? = nil, initialDay: LocalDate? = nil) {
        self.trip = trip
        self.original = item
        let zone = TimeZone(identifier: trip.timeZoneID) ?? TimeZone.current
        self.tripZone = zone
        self.draftID = item?.id ?? UUID()
        let day = item?.localDay ?? initialDay ?? trip.startLocalDate
        let fallbackStart = day.date(in: zone, hour: 9, minute: 0) ?? Date()
        let start = item?.startAt ?? fallbackStart

        _title = State(initialValue: item?.title ?? "")
        _kind = State(initialValue: item?.kind ?? .activity)
        if let item {
            if item.isAllDay {
                _timeMode = State(initialValue: .allDay)
            } else if item.startAt == nil {
                _timeMode = State(initialValue: .pending)
            } else {
                _timeMode = State(initialValue: .scheduled)
            }
        } else {
            _timeMode = State(initialValue: .scheduled)
        }
        _startTime = State(initialValue: start)
        _hasEndTime = State(initialValue: item?.endAt != nil)
        _endTime = State(initialValue: item?.endAt ?? start.addingTimeInterval(3600))
        _locationName = State(initialValue: item?.locationName ?? "")
        _placeLocation = State(initialValue: item?.placeLocation)
        _notes = State(initialValue: item?.notes ?? "")
    }

    var body: some View {
        Form {
            Section("行程内容") {
                TextField("要做什么，例如：参观明治神宫", text: $title)
                Picker("类型", selection: $kind) {
                    ForEach(ItineraryKind.allCases) { kind in
                        Label(kind.label, systemImage: kind.symbol).tag(kind)
                    }
                }
                PlaceLocationField(
                    placeholder: "地点（可选）",
                    locationName: $locationName,
                    placeLocation: $placeLocation,
                    suggestedCenter: trip.placeLocation?.coordinate
                )
            }

            Section("日期与时间") {
                DatePicker("日期", selection: dayBinding, displayedComponents: .date)
                Picker("时间", selection: $timeMode) {
                    ForEach(ItineraryTimeMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if timeMode == .scheduled {
                    DatePicker("开始时间", selection: $startTime, displayedComponents: .hourAndMinute)
                    Toggle("添加结束时间", isOn: $hasEndTime)
                    if hasEndTime {
                        DatePicker("结束时间", selection: $endTime, displayedComponents: [.date, .hourAndMinute])
                    }
                }
            }

            Section("备注") {
                TextField("补充说明，例如：提前预约、带什么（可选）", text: $notes, axis: .vertical)
                    .lineLimit(3...7)
            }

            ReminderSection(
                drafts: $reminderDrafts,
                targetKind: .itineraryItem,
                targetID: draftID,
                tripID: trip.id,
                suggestedTimeZoneID: trip.timeZoneID,
                editorDraft: $reminderEditorDraft
            )
        }
        .environment(\.timeZone, tripZone)
        .themedForm()
        .reminderDraftEditor(
            editorDraft: $reminderEditorDraft,
            drafts: $reminderDrafts,
            targetKind: .itineraryItem,
            targetID: draftID,
            tripID: trip.id
        )
        .navigationTitle(original == nil ? "添加行程" : "编辑行程")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") { save() }
                    .fontWeight(.semibold)
            }
        }
        .onChange(of: startTime) { oldValue, newValue in
            if hasEndTime {
                endTime = endTime.addingTimeInterval(newValue.timeIntervalSince(oldValue))
            }
        }
        .onAppear {
            guard !didLoadReminders else { return }
            didLoadReminders = true
            reminderDrafts = store.reminders(for: .itineraryItem, targetID: draftID)
                .map(ReminderDraft.init(reminder:))
        }
        .alert("还不能保存", isPresented: validationPresented) {
            Button("好", role: .cancel) { validationMessage = nil }
        } message: {
            Text(validationMessage ?? "")
        }
    }

    private var dayBinding: Binding<Date> {
        Binding(
            get: {
                LocalDate(startTime, in: tripZone).date(in: tripZone, hour: 12) ?? startTime
            },
            set: { newDay in
                let day = LocalDate(newDay, in: tripZone)
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = tripZone
                let parts = calendar.dateComponents([.hour, .minute], from: startTime)
                startTime = day.date(in: tripZone, hour: parts.hour ?? 9, minute: parts.minute ?? 0) ?? newDay
            }
        )
    }

    private var validationPresented: Binding<Bool> {
        Binding(
            get: { validationMessage != nil },
            set: { presented in if !presented { validationMessage = nil } }
        )
    }

    private func save() {
        let cleanTitle = title.trimmed
        guard !cleanTitle.isEmpty else {
            validationMessage = "请写下这项行程要做什么。"
            return
        }
        if timeMode == .scheduled, hasEndTime, endTime <= startTime {
            validationMessage = "结束时间需要晚于开始时间。"
            return
        }

        let localDay = LocalDate(startTime, in: tripZone)
        let isAllDay = timeMode == .allDay
        let startAt: Date? = timeMode == .scheduled ? startTime : nil
        let endAt: Date? = timeMode == .scheduled && hasEndTime ? endTime : nil

        let saved = store.performBatch {
            if var item = original {
                item.localDay = localDay
                item.title = cleanTitle
                item.kind = kind
                item.isAllDay = isAllDay
                item.startAt = startAt
                item.endAt = endAt
                item.timeZoneID = trip.timeZoneID
                item.locationName = locationName.trimmed
                item.placeLocation = placeLocation
                item.notes = notes.trimmed
                store.updateItinerary(item)
            } else {
                let item = ItineraryItem(
                    id: draftID,
                    tripID: trip.id,
                    localDay: localDay,
                    title: cleanTitle,
                    kind: kind,
                    isAllDay: isAllDay,
                    startAt: startAt,
                    endAt: endAt,
                    timeZoneID: trip.timeZoneID,
                    locationName: locationName.trimmed,
                    placeLocation: placeLocation,
                    notes: notes.trimmed
                )
                store.addItinerary(item)
            }
            let reminders = reminderDrafts.map {
                $0.materialized(for: .itineraryItem, targetID: draftID)
            }
            store.replaceReminders(for: .itineraryItem, targetID: draftID, with: reminders)
        }
        if let message = store.takeSaveError() {
            validationMessage = message
            return
        }
        guard saved else {
            validationMessage = "保存失败，请重试。"
            return
        }
        Haptics.success()
        dismiss()
    }
}
