import SwiftUI

enum TripSection: String, CaseIterable, Identifiable {
    case journal
    case itinerary
    case reservations
    case memos

    var id: String { rawValue }

    var title: String {
        switch self {
        case .journal: return "记录"
        case .itinerary: return "行程"
        case .reservations: return "预订"
        case .memos: return "备忘"
        }
    }

    var icon: String {
        switch self {
        case .journal: return "book.pages.fill"
        case .itinerary: return "map.fill"
        case .reservations: return "ticket.fill"
        case .memos: return "checklist"
        }
    }
}

private enum TripActiveSheet: Identifiable {
    case editTrip
    case newEntry
    case itinerary(item: ItineraryItem?, day: LocalDate?)
    case newReservation
    case editReservation(Reservation)
    case newMemo
    case editMemo(Memo)
    case tripMap
    case reminders

    var id: String {
        switch self {
        case .editTrip: return "editTrip"
        case .newEntry: return "newEntry"
        case .itinerary(let item, let day):
            return "itinerary-\(item?.id.uuidString ?? "new")-\(day?.isoString ?? "")"
        case .newReservation: return "newReservation"
        case .editReservation(let item): return "reservation-\(item.id.uuidString)"
        case .newMemo: return "newMemo"
        case .editMemo(let memo): return "memo-\(memo.id.uuidString)"
        case .tripMap: return "tripMap"
        case .reminders: return "reminders"
        }
    }
}

struct TripDetailView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let tripID: UUID

    @State private var selectedSection: TripSection = .journal
    @State private var activeSheet: TripActiveSheet?
    @State private var showDeleteConfirmation = false

    init(tripID: UUID, initialSection: TripSection = .journal) {
        self.tripID = tripID
        _selectedSection = State(initialValue: initialSection)
    }

    var body: some View {
        Group {
            if let trip = store.trip(id: tripID) {
                content(trip)
            } else {
                MissingRecordView(message: "这段旅程已被删除，或已经不在。你可以在「更多 → 最近删除」中恢复它。")
            }
        }
        .screenBackground()
        .navigationTitle(store.trip(id: tripID)?.title ?? "旅程详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let trip = store.trip(id: tripID) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        quickAdd(for: trip)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("添加\(selectedSection.title)")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            activeSheet = .editTrip
                        } label: {
                            Label("编辑旅程", systemImage: "pencil")
                        }
                        Divider()
                        Button(role: .destructive) {
                            showDeleteConfirmation = true
                        } label: {
                            Label("移到最近删除", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("旅程操作")
                }
            }
        }
        .sheet(item: $activeSheet) { sheet in
            if let trip = store.trip(id: tripID) {
                sheetContent(sheet, trip: trip)
            }
        }
        .confirmationDialog(
            "删除这段旅程？",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("移到最近删除", role: .destructive) {
                store.softDeleteTrip(tripID)
                if store.saveError == nil { dismiss() }
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text("旅程会移到「最近删除」，其中的记录、行程、预订和备忘也会一起隐藏。30 天内恢复旅程即可全部找回。")
        }
    }

    private func content(_ trip: Trip) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header(trip)
                MapEntryCard(
                    systemName: "map.fill",
                    title: "旅程地图",
                    subtitle: mapEntrySubtitle(for: trip),
                    tint: Theme.accent
                ) {
                    activeSheet = .tripMap
                }
                MapEntryCard(
                    systemName: "bell.badge.fill",
                    title: "通知与提醒",
                    subtitle: reminderEntrySubtitle(),
                    tint: Theme.primary
                ) {
                    activeSheet = .reminders
                }
                sectionPicker
                selectedContent(trip)
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
    }

    private func header(_ trip: Trip) -> some View {
        let palette = TripPalette.palette(for: trip.colorToken)
        let today = LocalDate(Date(), in: TimeZone.current)
        let status = trip.status(on: today)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(status.label)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.96))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.18))
                    .clipShape(Capsule())
                Spacer()
                Image(systemName: palette.symbol)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.88))
            }

            Text(trip.title)
                .font(.system(size: 29, weight: .bold, design: .serif))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)

            if !trip.destinationName.trimmed.isEmpty {
                Label(trip.destinationName, systemImage: "mappin.and.ellipse")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.92))
            }
            Label("\(trip.dateRangeText) · \(trip.dayCount) 天", systemImage: "calendar")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.92))
            if !trip.companions.trimmed.isEmpty {
                Label(trip.companions, systemImage: "person.2.fill")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.92))
            }
            if !trip.summary.trimmed.isEmpty {
                Text(trip.summary)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.9))
                    .lineSpacing(3)
                    .padding(.top, 2)
            }
            if status == .upcoming {
                Text(trip.statusLine(on: today))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.86))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(palette.gradient)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: palette.colors.first?.opacity(0.22) ?? .clear, radius: 14, x: 0, y: 7)
    }

    private var sectionPicker: some View {
        HStack(spacing: 8) {
            ForEach(TripSection.allCases) { section in
                let isSelected = selectedSection == section
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        selectedSection = section
                    }
                    Haptics.selection()
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: section.icon)
                            .font(.subheadline.weight(.semibold))
                        Text(section.title)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(isSelected ? Color.white : Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isSelected ? Theme.primary : Theme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isSelected ? Color.clear : Theme.separator, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(section.title)\(isSelected ? "，已选中" : "")")
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func selectedContent(_ trip: Trip) -> some View {
        switch selectedSection {
        case .journal:
            journalSection(trip)
        case .itinerary:
            itinerarySection(trip)
        case .reservations:
            reservationsSection(trip)
        case .memos:
            memosSection(trip)
        }
    }

    // MARK: Journal

    private func journalSection(_ trip: Trip) -> some View {
        let entries = store.entries(forTrip: trip.id)
        return VStack(alignment: .leading, spacing: 13) {
            SectionHeading(title: "旅行记录", trailing: "\(entries.count) 篇")
            if entries.isEmpty {
                EmptyStateView(
                    icon: "book.pages",
                    title: "还没有写下记录",
                    message: "记下第一天的见闻、一道喜欢的菜，或只是此刻的心情。",
                    actionTitle: "写第一篇记录",
                    action: { activeSheet = .newEntry }
                )
                .cardSurface(padding: 6)
            } else {
                ForEach(entries) { entry in
                    NavigationLink {
                        EntryDetailView(entryID: entry.id)
                    } label: {
                        EntryCard(entry: entry, showsTrip: false)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    activeSheet = .newEntry
                } label: {
                    Label("再写一篇记录", systemImage: "square.and.pencil")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    // MARK: Itinerary

    private func itinerarySection(_ trip: Trip) -> some View {
        let items = store.itinerary(forTrip: trip.id)
        return VStack(alignment: .leading, spacing: 13) {
            SectionHeading(title: "行程安排", trailing: "\(items.count) 项")
            if items.isEmpty {
                EmptyStateView(
                    icon: "map",
                    title: "行程还是空白",
                    message: "先把航班、酒店、想去的餐厅和散步路线安排进来。",
                    actionTitle: "添加第一项行程",
                    action: { activeSheet = .itinerary(item: nil, day: suggestedDay(for: trip)) }
                )
                .cardSurface(padding: 6)
            } else {
                ItineraryGroupedList(
                    trip: trip,
                    items: items,
                    onEdit: { activeSheet = .itinerary(item: $0, day: nil) },
                    onDelete: { store.softDeleteItinerary($0.id) },
                    onAdd: { activeSheet = .itinerary(item: nil, day: $0) }
                )
                Button {
                    activeSheet = .itinerary(item: nil, day: suggestedDay(for: trip))
                } label: {
                    Label("添加一项行程", systemImage: "plus")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    // MARK: Reservations

    private func reservationsSection(_ trip: Trip) -> some View {
        let items = store.reservations(forTrip: trip.id)
        return VStack(alignment: .leading, spacing: 13) {
            SectionHeading(title: "预订信息", trailing: "\(items.count) 项")
            if items.isEmpty {
                EmptyStateView(
                    icon: "ticket",
                    title: "还没有预订",
                    message: "把航班、火车、酒店和餐厅预订放在这里，出发前不用翻找邮件。",
                    actionTitle: "添加第一条预订",
                    action: { activeSheet = .newReservation }
                )
                .cardSurface(padding: 6)
            } else {
                ForEach(items) { item in
                    NavigationLink {
                        ReservationDetailView(reservationID: item.id)
                    } label: {
                        ReservationRow(reservation: item)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    activeSheet = .newReservation
                } label: {
                    Label("添加一条预订", systemImage: "plus")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    // MARK: Memos

    private func memosSection(_ trip: Trip) -> some View {
        let memos = store.memos(inTrip: trip.id)
        return VStack(alignment: .leading, spacing: 13) {
            SectionHeading(title: "旅行备忘", trailing: "\(memos.count) 条")
            if memos.isEmpty {
                EmptyStateView(
                    icon: "checklist",
                    title: "还没有旅行备忘",
                    message: "建一份行李清单，或者写下出发前要确认的事。",
                    actionTitle: "新建第一条备忘",
                    action: { activeSheet = .newMemo }
                )
                .cardSurface(padding: 6)
            } else {
                ForEach(memos) { memo in
                    NavigationLink {
                        MemoDetailView(memoID: memo.id)
                    } label: {
                        MemoCard(memo: memo, tripTitle: nil)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    activeSheet = .newMemo
                } label: {
                    Label("新建一条备忘", systemImage: "plus")
                }
                .buttonStyle(SecondaryButtonStyle())
                Text("已归档的备忘可以在「更多 → 全部备忘」中查看。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: Actions

    private func mapEntrySubtitle(for trip: Trip) -> String {
        let count = TravelMapData.points(forTrip: trip, store: store).count
        return count == 0
            ? "给记录、行程、预订或目的地选点，点亮第一处位置"
            : "\(count) 个位置已点亮，轻点查看旅程地图"
    }

    private func reminderEntrySubtitle() -> String {
        let count = store.allReminders.filter { reminder in
            ReminderEngine.targetInfo(for: reminder.targetKind, id: reminder.targetID, in: store.data)?.tripID == tripID
        }.count
        return count == 0
            ? "为预订、行程和备忘设置本地提醒"
            : "\(count) 条提醒 · 查看状态与系统通知权限"
    }

    private func suggestedDay(for trip: Trip) -> LocalDate {
        let today = LocalDate(Date(), in: trip.timeZone)
        return trip.contains(today) ? today : trip.startLocalDate
    }

    private func quickAdd(for trip: Trip) {
        switch selectedSection {
        case .journal:
            activeSheet = .newEntry
        case .itinerary:
            activeSheet = .itinerary(item: nil, day: suggestedDay(for: trip))
        case .reservations:
            activeSheet = .newReservation
        case .memos:
            activeSheet = .newMemo
        }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: TripActiveSheet, trip: Trip) -> some View {
        switch sheet {
        case .editTrip:
            NavigationStack {
                TripEditorView(trip: trip)
            }
        case .newEntry:
            EntryEditorSheet(defaultTripID: trip.id)
        case .itinerary(let item, let day):
            NavigationStack {
                ItineraryEditorView(trip: trip, item: item, initialDay: day)
            }
        case .newReservation:
            NavigationStack {
                ReservationEditorView(tripID: trip.id)
            }
        case .editReservation(let item):
            NavigationStack {
                ReservationEditorView(tripID: trip.id, reservation: item)
            }
        case .newMemo:
            NavigationStack {
                MemoEditorView(tripID: trip.id)
            }
        case .editMemo(let memo):
            NavigationStack {
                MemoEditorView(memo: memo, tripID: memo.tripID)
            }
        case .tripMap:
            TripMapView(tripID: trip.id)
        case .reminders:
            NavigationStack {
                NotificationSettingsView()
            }
        }
    }
}
