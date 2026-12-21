import SwiftUI

private enum FootprintsActiveSheet: String, Identifiable {
    case newTrip
    case map

    var id: String { rawValue }
}

struct FootprintsView: View {
    @EnvironmentObject private var store: AppStore

    @State private var selectedYear: Int?
    @State private var activeSheet: FootprintsActiveSheet?

    private var today: LocalDate { LocalDate(Date(), in: TimeZone.current) }

    private var completedTrips: [Trip] {
        store.activeTrips.filter { $0.status(on: today) != .upcoming }
    }

    private var plannedTrips: [Trip] {
        store.activeTrips.filter { $0.status(on: today) == .upcoming }
    }

    private var years: [Int] {
        Array(Set(store.activeTrips.map { $0.startLocalDate.year })).sorted(by: >)
    }

    private var filteredTrips: [Trip] {
        let base: [Trip]
        if let year = selectedYear {
            base = store.activeTrips.filter { $0.startLocalDate.year == year }
        } else {
            base = store.activeTrips
        }
        return base.sorted { $0.startLocalDate > $1.startLocalDate }
    }

    private var totalDays: Int {
        completedTrips.reduce(0) { $0 + $1.dayCount }
    }

    private var destinationCount: Int {
        Set(completedTrips.map { $0.destinationName.trimmed }.filter { !$0.isEmpty }).count
    }

    private var entryCount: Int {
        store.allLiveEntries.count
    }

    private var photoCount: Int {
        store.allLiveEntries.reduce(0) { $0 + $1.imageIDs.count }
    }

    private var visitedPlaces: [String] {
        var seen = Set<String>()
        var places: [String] = []
        for entry in store.allLiveEntries {
            let place = entry.locationName.trimmed
            guard !place.isEmpty, seen.insert(place).inserted else { continue }
            places.append(place)
        }
        return places
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if store.activeTrips.isEmpty {
                        emptyState
                    } else {
                        heroCard
                        if visitedPlaces.count > 0 {
                            placesSection
                        }
                        if !years.isEmpty {
                            yearFilter
                        }
                        tripArchive
                    }
                    mapEntryCard
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 6)
                .padding(.bottom, 36)
            }
            .screenBackground()
            .navigationTitle("足迹")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        activeSheet = .newTrip
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("新建旅程")
                }
            }
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .newTrip:
                    NavigationStack {
                        TripEditorView()
                    }
                case .map:
                    FootprintsMapView()
                }
            }
        }
    }

    // MARK: Hero

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("我的旅行足迹")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                    Text(subtitleText)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.86))
                }
                Spacer()
                Image(systemName: "map.fill")
                    .font(.title2)
                    .foregroundStyle(.white.opacity(0.88))
            }

            HStack(alignment: .top, spacing: 0) {
                heroStat(value: "\(destinationCount)", unit: "个", label: "目的地")
                heroDivider
                heroStat(value: "\(totalDays)", unit: "天", label: "在路上")
                heroDivider
                heroStat(value: "\(entryCount)", unit: "篇", label: "旅行记录")
                heroDivider
                heroStat(value: "\(photoCount)", unit: "张", label: "照片")
            }
        }
        .padding(20)
        .background(
            LinearGradient(
                colors: [Color(hex: 0x2F7D74), Color(hex: 0x245C68), Color(hex: 0x344C7B)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Color(hex: 0x245C68).opacity(0.26), radius: 16, x: 0, y: 8)
    }

    private var subtitleText: String {
        if completedTrips.isEmpty {
            return plannedTrips.isEmpty ? "下一站，等你写下。" : "已在心里出发 \(plannedTrips.count) 次。"
        }
        if plannedTrips.isEmpty {
            return "每一段路，都算数。"
        }
        return "已走过 \(completedTrips.count) 段旅程，还有 \(plannedTrips.count) 段即将启程。"
    }

    private func heroStat(value: String, unit: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
                Text(unit)
                    .font(.caption.weight(.medium))
                    .opacity(0.8)
            }
            .foregroundStyle(.white)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.74))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var heroDivider: some View {
        Rectangle()
            .fill(.white.opacity(0.2))
            .frame(width: 1, height: 30)
            .padding(.trailing, 8)
    }

    // MARK: Places

    private var placesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "记录里的地点", trailing: "\(visitedPlaces.count) 处")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(visitedPlaces, id: \.self) { place in
                        HStack(spacing: 5) {
                            Image(systemName: "mappin")
                            Text(place)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.primary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Theme.primary.opacity(0.11))
                        .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 1)
            }
        }
    }

    // MARK: Year filter

    private var mapEntryCard: some View {
        let count = TravelMapData.allPoints(store: store).count
        return MapEntryCard(
            systemName: "globe.asia.australia.fill",
            title: "足迹地图",
            subtitle: count == 0
                ? "给旅程或记录选点，点亮第一处足迹"
                : "\(count) 个地点已点亮，轻点查看足迹地图",
            tint: Theme.accent
        ) {
            activeSheet = .map
        }
    }

    private var yearFilter: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(title: "全部年份", isSelected: selectedYear == nil) {
                    selectedYear = nil
                }
                ForEach(years, id: \.self) { year in
                    FilterChip(title: "\(year) 年", isSelected: selectedYear == year) {
                        selectedYear = year
                    }
                }
            }
            .padding(.horizontal, 1)
        }
    }

    // MARK: Archive

    private var tripArchive: some View {
        VStack(alignment: .leading, spacing: 13) {
            SectionHeading(title: "旅程档案", trailing: "\(filteredTrips.count) 段")
            if filteredTrips.isEmpty {
                Text("这一年还没有旅程。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface(padding: 15)
            } else {
                ForEach(filteredTrips) { trip in
                    NavigationLink {
                        TripDetailView(tripID: trip.id)
                    } label: {
                        FootprintTripCard(
                            trip: trip,
                            today: today,
                            entryCount: store.entryCount(forTrip: trip.id),
                            photoCount: store.photoCount(forTrip: trip.id),
                            itineraryCount: store.itinerary(forTrip: trip.id).count
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(spacing: 16) {
            EmptyStateView(
                icon: "map",
                title: "足迹还是一张白纸",
                message: "新建一段旅程，把想去的地方写下来。每一次到达，都会在这里留下痕迹。",
                actionTitle: "新建第一段旅程",
                action: { activeSheet = .newTrip }
            )
            .cardSurface(padding: 8)
            Text("也可以到「更多」里载入一段示例旅程，先看看完整的样子。")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
        }
        .padding(.top, 18)
    }
}

private struct FootprintTripCard: View {
    let trip: Trip
    let today: LocalDate
    let entryCount: Int
    let photoCount: Int
    let itineraryCount: Int

    var body: some View {
        let palette = TripPalette.palette(for: trip.colorToken)
        let status = trip.status(on: today)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(palette.gradient)
                    Image(systemName: palette.symbol)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 4) {
                    Text(trip.title)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.leading)
                    if !trip.destinationName.trimmed.isEmpty {
                        Label(trip.destinationName, systemImage: "mappin")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Text("\(trip.dateRangeText) · \(trip.dayCount) 天")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(status.label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(status == .ended ? Theme.textSecondary : Theme.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background((status == .ended ? Theme.textSecondary : Theme.primary).opacity(0.11))
                    .clipShape(Capsule())
            }

            HStack(spacing: 14) {
                statLabel(icon: "book.pages", text: "\(entryCount) 篇记录")
                statLabel(icon: "photo", text: "\(photoCount) 张照片")
                statLabel(icon: "map", text: "\(itineraryCount) 项行程")
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary.opacity(0.6))
            }
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 15)
        .accessibilityElement(children: .combine)
        .accessibilityHint("轻点查看旅程详情")
    }

    private func statLabel(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
            Text(text)
                .lineLimit(1)
        }
    }
}
