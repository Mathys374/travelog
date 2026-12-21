import SwiftUI

// MARK: - Reservation row

/// Used inside a trip's reservation list. Confirmation numbers are always
/// masked here; the full number is only revealed on the detail screen.
struct ReservationRow: View {
    let reservation: Reservation

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconBadge(
                systemName: reservation.kind.symbol,
                tint: reservation.isActive ? Theme.primary : Theme.textSecondary,
                size: 40
            )

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(reservation.title)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                        .strikethrough(!reservation.isActive, color: Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                    if !reservation.isActive {
                        TagPill(text: "已取消", tint: Theme.textSecondary)
                    }
                }

                if !reservation.provider.trimmed.isEmpty {
                    Text(reservation.provider)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }

                Label(reservation.timeRangeText, systemImage: "calendar")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .labelStyle(.titleAndIcon)

                let masked = reservation.maskedConfirmation
                if !masked.isEmpty {
                    Label("确认号 \(masked)", systemImage: "number")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !reservation.isActive {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Theme.textSecondary.opacity(0.65))
                    .accessibilityHidden(true)
            }
        }
        .cardSurface(padding: 14)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Reservation detail

struct ReservationDetailView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let reservationID: UUID

    @State private var isPresentingEditor = false
    @State private var showDeleteConfirmation = false
    @State private var reminderEditorDraft: ReminderDraft?

    var body: some View {
        Group {
            if let reservation = store.reservation(id: reservationID) {
                content(reservation)
            } else {
                MissingRecordView(message: "这条预订已被删除，或所属旅程已不在。你可以在「最近删除」中恢复。")
            }
        }
        .screenBackground()
        .reminderStoredEditor(
            editorDraft: $reminderEditorDraft,
            targetKind: .reservation,
            targetID: reservationID
        )
        .navigationTitle("预订详情")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isPresentingEditor) {
            if let current = store.reservation(id: reservationID) {
                NavigationStack {
                    ReservationEditorView(tripID: current.tripID, reservation: current)
                }
            }
        }
        .confirmationDialog(
            "删除这条预订？",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("移到最近删除", role: .destructive) {
                store.softDeleteReservation(reservationID)
                if store.saveError == nil { dismiss() }
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text("预订会移到最近删除，30 天内可以恢复。")
        }
    }

    @ViewBuilder
    private func content(_ reservation: Reservation) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                header(reservation)
                details(reservation)
                ReminderDetailSection(
                    targetKind: .reservation,
                    targetID: reservation.id,
                    editorDraft: $reminderEditorDraft
                )
                if let place = reservation.placeLocation, place.isValidCoordinate {
                    PlaceDetailCard(place: place, tint: Theme.primary)
                }
                actions(reservation)
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
    }

    private func header(_ reservation: Reservation) -> some View {
        VStack(spacing: 10) {
            IconBadge(
                systemName: reservation.kind.symbol,
                tint: reservation.isActive ? Theme.primary : Theme.textSecondary,
                size: 60
            )
            Text(reservation.title)
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
            if !reservation.provider.trimmed.isEmpty {
                Text(reservation.provider)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 8) {
                TagPill(text: reservation.kind.label, tint: Theme.primary)
                TagPill(
                    text: reservation.status.label,
                    tint: reservation.isActive ? Theme.success : Theme.textSecondary
                )
            }
        }
        .frame(maxWidth: .infinity)
        .cardSurface(padding: 20)
    }

    @ViewBuilder
    private func details(_ reservation: Reservation) -> some View {
        let endZoneID = reservation.endTimeZoneID ?? reservation.startTimeZoneID
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "预订信息")

            timeRow(
                label: "开始",
                date: reservation.startAt,
                timeZoneID: reservation.startTimeZoneID
            )
            if let endAt = reservation.endAt {
                timeRow(label: "结束", date: endAt, timeZoneID: endZoneID)
            }

            if !reservation.locationName.trimmed.isEmpty {
                InfoRow(label: "地点", value: reservation.locationName)
            }

            if !reservation.confirmationNumber.trimmed.isEmpty {
                Divider().overlay(Theme.separator)
                VStack(alignment: .leading, spacing: 5) {
                    Text("确认号码")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Text(reservation.confirmationNumber.trimmed)
                        .font(.body.monospaced().weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .textSelection(.enabled)
                    Text("仅在详情中完整显示，请勿在公共场合展示屏幕。")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            if !reservation.notes.trimmed.isEmpty {
                Divider().overlay(Theme.separator)
                VStack(alignment: .leading, spacing: 5) {
                    Text("备注")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Text(reservation.notes)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private func timeRow(label: String, date: Date, timeZoneID: String) -> some View {
        InfoRow(
            label: label,
            value: "\(DateText.fullDateTime(date, timeZoneID: timeZoneID)) · \(AppTimeZones.shortLabel(timeZoneID))"
        )
    }

    private func actions(_ reservation: Reservation) -> some View {
        VStack(spacing: 10) {
            Button {
                isPresentingEditor = true
            } label: {
                Label("编辑预订", systemImage: "pencil")
            }
            .buttonStyle(PrimaryButtonStyle())

            Button {
                store.setReservationStatus(
                    reservation.id,
                    reservation.isActive ? .cancelled : .active
                )
                Haptics.selection()
            } label: {
                Label(
                    reservation.isActive ? "标记为已取消" : "恢复为有效",
                    systemImage: reservation.isActive ? "xmark.circle" : "arrow.uturn.backward.circle"
                )
            }
            .buttonStyle(SecondaryButtonStyle())

            Button(role: .destructive) {
                showDeleteConfirmation = true
            } label: {
                Label("移到最近删除", systemImage: "trash")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.danger)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Reservation editor

struct ReservationEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let tripID: UUID
    private let original: Reservation?
    private let draftID: UUID

    @State private var didPrepare: Bool
    @State private var kind: ReservationKind
    @State private var title: String
    @State private var provider: String
    @State private var confirmationNumber: String
    @State private var startAt: Date
    @State private var startTimeZoneID: String
    @State private var hasEndTime: Bool
    @State private var endAt: Date
    @State private var endTimeZoneID: String
    @State private var locationName: String
    @State private var placeLocation: PlaceLocation?
    @State private var notes: String
    @State private var validationMessage: String?
    @State private var reminderDrafts: [ReminderDraft] = []
    @State private var reminderEditorDraft: ReminderDraft?
    @State private var didLoadReminders = false

    init(tripID: UUID, reservation: Reservation? = nil) {
        self.tripID = tripID
        self.original = reservation
        self.draftID = reservation?.id ?? UUID()
        let start = reservation?.startAt ?? Date()
        let initialStartZone = reservation?.startTimeZoneID ?? TimeZone.current.identifier
        let initialEndZone = reservation?.endTimeZoneID ?? initialStartZone

        _didPrepare = State(initialValue: reservation != nil)
        _kind = State(initialValue: reservation?.kind ?? .hotel)
        _title = State(initialValue: reservation?.title ?? "")
        _provider = State(initialValue: reservation?.provider ?? "")
        _confirmationNumber = State(initialValue: reservation?.confirmationNumber ?? "")
        _startAt = State(initialValue: start)
        _startTimeZoneID = State(initialValue: initialStartZone)
        _hasEndTime = State(initialValue: reservation?.endAt != nil || reservation == nil)
        _endAt = State(initialValue: reservation?.endAt ?? start.addingTimeInterval(86_400))
        _endTimeZoneID = State(initialValue: initialEndZone)
        _locationName = State(initialValue: reservation?.locationName ?? "")
        _placeLocation = State(initialValue: reservation?.placeLocation)
        _notes = State(initialValue: reservation?.notes ?? "")
    }

    var body: some View {
        Group {
            if store.trip(id: tripID) != nil {
                formContent
            } else {
                MissingRecordView(message: "这条预订所属的旅程已不在，无法继续编辑。")
            }
        }
        .navigationTitle(original == nil ? "添加预订" : "编辑预订")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if store.trip(id: tripID) != nil {
                    Button("保存") { save() }
                        .fontWeight(.semibold)
                }
            }
        }
        .onAppear {
            prepareIfNeeded()
            loadRemindersIfNeeded()
        }
        .alert("还不能保存", isPresented: validationPresented) {
            Button("好", role: .cancel) { validationMessage = nil }
        } message: {
            Text(validationMessage ?? "")
        }
    }

    private var formContent: some View {
        Form {
            Section("预订内容") {
                TextField("例如：东京站酒店 / 上海到东京航班", text: $title)
                Picker("类型", selection: $kind) {
                    ForEach(ReservationKind.allCases) { kind in
                        Label(kind.label, systemImage: kind.symbol).tag(kind)
                    }
                }
                TextField("航空公司 / 酒店 / 平台（可选）", text: $provider)
                TextField("确认号码（可选）", text: $confirmationNumber)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
            }

            Section {
                DatePicker("开始", selection: $startAt, displayedComponents: [.date, .hourAndMinute])
                    .environment(\.timeZone, startZone)
                Picker("开始所在时区", selection: $startTimeZoneID) {
                    ForEach(AppTimeZones.options(including: startTimeZoneID), id: \.self) { id in
                        Text(AppTimeZones.label(id)).tag(id)
                    }
                }
                .pickerStyle(.navigationLink)

                Toggle("有结束时间", isOn: $hasEndTime)

                if hasEndTime {
                    DatePicker("结束", selection: $endAt, displayedComponents: [.date, .hourAndMinute])
                        .environment(\.timeZone, endZone)
                    Picker("结束所在时区", selection: $endTimeZoneID) {
                        ForEach(AppTimeZones.options(including: endTimeZoneID), id: \.self) { id in
                            Text(AppTimeZones.label(id)).tag(id)
                        }
                    }
                    .pickerStyle(.navigationLink)
                }
            } header: {
                Text("时间")
            } footer: {
                Text("日期和时间会按所选时区显示。跨时区航班请分别确认出发与到达时区。结束时间需要晚于开始时间。")
            }

            Section("地点与备注") {
                PlaceLocationField(
                    placeholder: "机场、酒店或地址（可选）",
                    locationName: $locationName,
                    placeLocation: $placeLocation,
                    suggestedCenter: store.trip(id: tripID)?.placeLocation?.coordinate
                )
                TextField("房型、座位、入住要求等（可选）", text: $notes, axis: .vertical)
                    .lineLimit(3...7)
            }

            ReminderSection(
                drafts: $reminderDrafts,
                targetKind: .reservation,
                targetID: draftID,
                tripID: tripID,
                suggestedTimeZoneID: store.trip(id: tripID)?.timeZoneID ?? TimeZone.current.identifier,
                editorDraft: $reminderEditorDraft
            )
        }
        .themedForm()
        .reminderDraftEditor(
            editorDraft: $reminderEditorDraft,
            drafts: $reminderDrafts,
            targetKind: .reservation,
            targetID: draftID,
            tripID: tripID
        )
    }

    private var startZone: TimeZone {
        TimeZone(identifier: startTimeZoneID) ?? TimeZone.current
    }

    private var endZone: TimeZone {
        TimeZone(identifier: endTimeZoneID) ?? TimeZone.current
    }

    private var validationPresented: Binding<Bool> {
        Binding(
            get: { validationMessage != nil },
            set: { presented in if !presented { validationMessage = nil } }
        )
    }

    private func prepareIfNeeded() {
        guard !didPrepare else { return }
        guard original == nil, let trip = store.trip(id: tripID) else {
            didPrepare = true
            return
        }
        didPrepare = true
        let zone = trip.timeZone
        // A calm first suggestion: check in on the first afternoon and check
        // out the following morning. Everything remains editable.
        if let suggestedStart = trip.startLocalDate.date(in: zone, hour: 15, minute: 0) {
            startAt = suggestedStart
            endAt = trip.startLocalDate.adding(days: 1).date(in: zone, hour: 11, minute: 0)
                ?? suggestedStart.addingTimeInterval(86_400)
        }
        startTimeZoneID = trip.timeZoneID
        endTimeZoneID = trip.timeZoneID
    }

    private func loadRemindersIfNeeded() {
        guard !didLoadReminders else { return }
        didLoadReminders = true
        reminderDrafts = store.reminders(for: .reservation, targetID: draftID)
            .map(ReminderDraft.init(reminder:))
    }

    private func save() {
        guard let trip = store.trip(id: tripID) else { return }
        let cleanTitle = title.trimmed
        guard !cleanTitle.isEmpty else {
            validationMessage = "请写下预订的名称，例如酒店或航班。"
            return
        }
        if hasEndTime, endAt <= startAt {
            validationMessage = "结束时间需要晚于开始时间。"
            return
        }

        let cleanProvider = provider.trimmed
        let cleanConfirmation = confirmationNumber.trimmed
        let cleanLocation = locationName.trimmed
        let cleanNotes = notes.trimmed
        let finalEndAt: Date? = hasEndTime ? endAt : nil
        let finalEndZone: String? = hasEndTime ? endTimeZoneID : nil

        let saved = store.performBatch {
            if var reservation = original {
                reservation.tripID = trip.id
                reservation.kind = kind
                reservation.title = cleanTitle
                reservation.provider = cleanProvider
                reservation.confirmationNumber = cleanConfirmation
                reservation.startAt = startAt
                reservation.startTimeZoneID = startTimeZoneID
                reservation.endAt = finalEndAt
                reservation.endTimeZoneID = finalEndZone
                reservation.locationName = cleanLocation
                reservation.placeLocation = placeLocation
                reservation.notes = cleanNotes
                store.updateReservation(reservation)
            } else {
                let reservation = Reservation(
                    id: draftID,
                    tripID: trip.id,
                    kind: kind,
                    title: cleanTitle,
                    provider: cleanProvider,
                    confirmationNumber: cleanConfirmation,
                    startAt: startAt,
                    startTimeZoneID: startTimeZoneID,
                    endAt: finalEndAt,
                    endTimeZoneID: finalEndZone,
                    locationName: cleanLocation,
                    placeLocation: placeLocation,
                    notes: cleanNotes,
                    status: .active
                )
                store.addReservation(reservation)
            }
            let reminders = reminderDrafts.map {
                $0.materialized(for: .reservation, targetID: draftID)
            }
            store.replaceReminders(for: .reservation, targetID: draftID, with: reminders)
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
