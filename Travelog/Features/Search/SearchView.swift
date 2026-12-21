import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var store: AppStore

    @State private var query = ""

    private var keyword: String { query.trimmed }

    private func matches(_ text: String, _ keyword: String) -> Bool {
        text.range(of: keyword, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    private var matchingTrips: [Trip] {
        let k = keyword
        return store.activeTrips
            .filter { trip in
                let fields = [
                    trip.title, trip.destinationName, trip.companions, trip.summary,
                    trip.dateRangeText, trip.status(on: LocalDate(Date(), in: TimeZone.current)).label
                ].joined(separator: " ")
                return matches(fields, k)
            }
            .sorted { $0.startLocalDate > $1.startLocalDate }
    }

    private var matchingEntries: [JournalEntry] {
        let k = keyword
        return store.allLiveEntries
            .filter { entry in
                let tripTitle = store.trip(id: entry.tripID)?.title ?? ""
                let fields = [
                    entry.displayTitle, entry.plainBody, entry.locationName,
                    entry.tags.joined(separator: " "), tripTitle
                ].joined(separator: " ")
                return matches(fields, k)
            }
            .sorted { $0.occurredAt > $1.occurredAt }
    }

    private var matchingItinerary: [ItineraryItem] {
        let k = keyword
        return store.data.itineraryItems
            .filter { item in
                guard item.deletedAt == nil, store.activeTripIDs.contains(item.tripID) else { return false }
                let tripTitle = store.trip(id: item.tripID)?.title ?? ""
                let fields = [
                    item.title, item.locationName, item.notes, item.kind.label, tripTitle,
                    item.localDay.fullDateText
                ].joined(separator: " ")
                return matches(fields, k)
            }
            .sorted { lhs, rhs in
                if lhs.localDay != rhs.localDay { return lhs.localDay < rhs.localDay }
                return (lhs.startAt ?? .distantPast) < (rhs.startAt ?? .distantPast)
            }
    }

    private var matchingReservations: [Reservation] {
        let k = keyword
        return store.data.reservations
            .filter { item in
                guard item.deletedAt == nil, store.activeTripIDs.contains(item.tripID) else { return false }
                let tripTitle = store.trip(id: item.tripID)?.title ?? ""
                let fields = [
                    item.title, item.provider, item.confirmationNumber, item.locationName,
                    item.notes, item.kind.label, item.status.label, tripTitle
                ].joined(separator: " ")
                return matches(fields, k)
            }
            .sorted { $0.startAt < $1.startAt }
    }

    private var matchingMemos: [Memo] {
        let k = keyword
        return store.allMemos(includeArchived: true)
            .filter { memo in
                let tripTitle = store.trip(id: memo.tripID)?.title ?? "未归类"
                let items = memo.items.map { $0.text }.joined(separator: " ")
                let fields = [
                    memo.displayTitle, memo.plainBody, items, memo.kind.label, tripTitle
                ].joined(separator: " ")
                return matches(fields, k)
            }
    }

    private var resultCount: Int {
        matchingTrips.count + matchingEntries.count + matchingItinerary.count
            + matchingReservations.count + matchingMemos.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if keyword.isEmpty {
                    searchHint
                } else if resultCount == 0 {
                    EmptyStateView(
                        icon: "magnifyingglass",
                        title: "没有找到“\(keyword)”",
                        message: "换个关键词试试。可以搜索目的地、同行的人、标签、地点、备忘条目，或预订确认号。"
                    )
                    .cardSurface(padding: 8)
                    .padding(.top, 8)
                } else {
                    Text("找到 \(resultCount) 条与“\(keyword)”相关的内容")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    tripsSection
                    entriesSection
                    itinerarySection
                    reservationsSection
                    memosSection
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .screenBackground()
        .navigationTitle("搜索")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: Text("搜索旅程、记录、预订…")
        )
        .scrollDismissesKeyboard(.interactively)
    }

    private var searchHint: some View {
        VStack(spacing: 18) {
            EmptyStateView(
                icon: "magnifyingglass",
                title: "搜索你的旅行",
                message: "旅程、记录、行程、预订和备忘，都在这里找得到。"
            )
            .cardSurface(padding: 8)

            VStack(alignment: .leading, spacing: 10) {
                SectionHeading(title: "试试这样搜")
                hintRow(icon: "mappin.and.ellipse", text: "目的地或地点，例如“东京”“浅草”")
                hintRow(icon: "tag.fill", text: "记录里的标签，例如“美食”“散步”")
                hintRow(icon: "ticket.fill", text: "预订名称、确认号或确认号的后四位")
                hintRow(icon: "checklist", text: "备忘标题、正文或清单里的某一项")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(padding: 16)
        }
        .padding(.top, 6)
    }

    private func hintRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.primary)
                .frame(width: 18)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Result sections

    @ViewBuilder
    private var tripsSection: some View {
        if !matchingTrips.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading(title: "旅程", trailing: "\(matchingTrips.count) 段")
                ForEach(matchingTrips) { trip in
                    NavigationLink {
                        TripDetailView(tripID: trip.id)
                    } label: {
                        SearchResultRow(
                            icon: "suitcase.rolling.fill",
                            title: trip.title,
                            subtitle: [trip.destinationName, trip.dateRangeText, "\(trip.dayCount) 天"]
                                .filter { !$0.trimmed.isEmpty }
                                .joined(separator: " · "),
                            tint: TripPalette.palette(for: trip.colorToken).colors.first ?? Theme.primary
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var entriesSection: some View {
        if !matchingEntries.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading(title: "记录", trailing: "\(matchingEntries.count) 篇")
                ForEach(matchingEntries) { entry in
                    NavigationLink {
                        EntryDetailView(entryID: entry.id)
                    } label: {
                        EntryCard(entry: entry)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var itinerarySection: some View {
        if !matchingItinerary.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading(title: "行程", trailing: "\(matchingItinerary.count) 项")
                ForEach(matchingItinerary) { item in
                    if let trip = store.trip(id: item.tripID) {
                        NavigationLink {
                            TripDetailView(tripID: trip.id, initialSection: .itinerary)
                        } label: {
                            SearchResultRow(
                                icon: item.kind.symbol,
                                title: item.title,
                                subtitle: [
                                    trip.title,
                                    "\(trip.label(for: item.localDay)) · \(item.localDay.monthDayText)",
                                    item.timeRangeText,
                                    item.locationName.trimmed.isEmpty ? nil : item.locationName
                                ].compactMap { $0 }.joined(separator: " · ")
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var reservationsSection: some View {
        if !matchingReservations.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading(title: "预订", trailing: "\(matchingReservations.count) 项")
                ForEach(matchingReservations) { item in
                    NavigationLink {
                        ReservationDetailView(reservationID: item.id)
                    } label: {
                        SearchResultRow(
                            icon: item.kind.symbol,
                            title: item.title,
                            subtitle: reservationSubtitle(item),
                            tint: item.isActive ? Theme.primary : Theme.textSecondary
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func reservationSubtitle(_ item: Reservation) -> String {
        var parts: [String] = []
        if let trip = store.trip(id: item.tripID) { parts.append(trip.title) }
        if !item.provider.trimmed.isEmpty { parts.append(item.provider) }
        parts.append(item.timeRangeText)
        if let endZone = item.endTimeZoneID, item.endAt != nil {
            parts.append(AppTimeZones.label(endZone))
        }
        if !item.maskedConfirmation.isEmpty {
            parts.append("确认号 \(item.maskedConfirmation)")
        }
        if item.status == .cancelled { parts.append("已取消") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var memosSection: some View {
        if !matchingMemos.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading(title: "备忘", trailing: "\(matchingMemos.count) 条")
                ForEach(matchingMemos) { memo in
                    NavigationLink {
                        MemoDetailView(memoID: memo.id)
                    } label: {
                        SearchResultRow(
                            icon: memo.kind.symbol,
                            title: memo.displayTitle,
                            subtitle: memoSubtitle(memo)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func memoSubtitle(_ memo: Memo) -> String {
        var parts: [String] = []
        let tripTitle = store.trip(id: memo.tripID)?.title ?? "未归类"
        parts.append(tripTitle)
        parts.append(memo.kind.label)
        if memo.kind == .checklist { parts.append("已完成 \(memo.progressText) 项") }
        if memo.isPinned { parts.append("已置顶") }
        if memo.isArchived { parts.append("已归档") }
        return parts.joined(separator: " · ")
    }
}

struct SearchResultRow: View {
    let icon: String
    let title: String
    let subtitle: String
    var tint: Color = Theme.primary

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconBadge(systemName: icon, tint: tint, size: 38)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textSecondary.opacity(0.6))
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 13)
        .accessibilityElement(children: .combine)
    }
}
