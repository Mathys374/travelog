import SwiftUI

struct TripsHomeView: View {
    @EnvironmentObject private var store: AppStore
    @State private var isPresentingNewTrip = false
    @State private var isPresentingSearch = false

    private var today: LocalDate { LocalDate(Date(), in: TimeZone.current) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    introHeader

                    if store.activeTrips.isEmpty {
                        emptyState
                    } else {
                        overviewStrip
                        tripList
                        inboxCard
                    }
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 6)
                .padding(.bottom, 36)
            }
            .screenBackground()
            .navigationTitle("旅迹")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        isPresentingSearch = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("搜索")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isPresentingNewTrip = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("新建旅程")
                }
            }
            .navigationDestination(isPresented: $isPresentingSearch) {
                SearchView()
            }
            .sheet(isPresented: $isPresentingNewTrip) {
                NavigationStack {
                    TripEditorView()
                }
            }
        }
    }

    // MARK: Header

    private var introHeader: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(today.monthDayWeekdayText)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.primary)
            Text("把走过的路，\n慢慢记下来。")
                .font(.system(size: 30, weight: .bold, design: .serif))
                .foregroundStyle(Theme.textPrimary)
                .lineSpacing(3)
            Text("旅程、见闻和行李清单，都收在这本随身旅行手账里。")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    // MARK: Overview

    private var overviewStrip: some View {
        HStack(spacing: 10) {
            HomeStatCard(
                value: "\(store.activeTrips.count)",
                label: "段旅程",
                systemName: "suitcase.rolling.fill",
                tint: Theme.primary
            )
            HomeStatCard(
                value: "\(store.allLiveEntries.count)",
                label: "篇记录",
                systemName: "book.pages.fill",
                tint: Theme.accent
            )
            HomeStatCard(
                value: "\(store.allLiveEntries.reduce(0) { $0 + $1.imageIDs.count })",
                label: "张照片",
                systemName: "photo.fill",
                tint: Color(hex: 0x4E7FA8)
            )
        }
    }

    // MARK: Trips

    private var tripList: some View {
        let trips = store.tripsForHome(on: today)
        return VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "我的旅程", trailing: "\(trips.count) 段")
            ForEach(trips) { trip in
                NavigationLink {
                    TripDetailView(tripID: trip.id)
                } label: {
                    TripCard(
                        trip: trip,
                        today: today,
                        entryCount: store.entryCount(forTrip: trip.id),
                        photoCount: store.photoCount(forTrip: trip.id)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var inboxCard: some View {
        let entryCount = store.inboxEntries.count
        let memoCount = store.inboxMemos.count
        return Group {
            if entryCount > 0 || memoCount > 0 {
                NavigationLink {
                    InboxView()
                } label: {
                    HStack(spacing: 12) {
                        IconBadge(systemName: "tray.full.fill", tint: Theme.accent)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("未归类")
                                .font(.headline)
                                .foregroundStyle(Theme.textPrimary)
                            Text("\(entryCount) 篇记录 · \(memoCount) 条备忘，等你慢慢整理")
                                .font(.footnote)
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .cardSurface(padding: 14)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            EmptyStateView(
                icon: "suitcase.rolling.fill",
                title: "从第一段旅程开始",
                message: "创建一段旅程，记下目的地和日期。\n之后可以在这里添加行程、预订、日记和行李清单。",
                actionTitle: "新建旅程",
                action: { isPresentingNewTrip = true }
            )
            .cardSurface(padding: 6)

            Button {
                if store.loadSampleData() {
                    Haptics.success()
                }
            } label: {
                Label("载入示例旅程，先看看效果", systemImage: "sparkles")
            }
            .buttonStyle(SecondaryButtonStyle())

            NavigationLink {
                MoreView()
            } label: {
                Label("导入已有备份", systemImage: "square.and.arrow.down")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.primary)
            }
            .padding(.top, 2)
        }
    }
}

// MARK: - Home building blocks

private struct HomeStatCard: View {
    let value: String
    let label: String
    let systemName: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: systemName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 25, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.numericText())
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .stroke(Theme.separator.opacity(0.85), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}

struct TripCard: View {
    let trip: Trip
    let today: LocalDate
    let entryCount: Int
    var photoCount: Int = 0

    var body: some View {
        let palette = TripPalette.palette(for: trip.colorToken)
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                palette.gradient
                HStack {
                    Spacer()
                    Image(systemName: palette.symbol)
                        .font(.system(size: 104, weight: .bold))
                        .foregroundStyle(.white.opacity(0.17))
                        .offset(x: 12, y: 24)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(trip.destinationName.isEmpty ? "目的地未填写" : trip.destinationName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.18))
                        .clipShape(Capsule())
                    Text(trip.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(trip.dateRangeText)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white.opacity(0.92))
                }
                .padding(16)
            }
            .frame(height: 158)
            .clipped()

            HStack(spacing: 12) {
                Image(systemName: trip.status(on: today).symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.primary)
                Text(trip.statusLine(on: today))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.primary)
                Spacer(minLength: 4)
                Label("\(entryCount)", systemImage: "book.pages")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                if photoCount > 0 {
                    Label("\(photoCount)", systemImage: "photo")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Theme.surface)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .stroke(Theme.separator.opacity(0.85), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.04), radius: 8, x: 0, y: 3)
        .accessibilityElement(children: .combine)
        .accessibilityHint("打开旅程详情")
    }
}
