import SwiftUI
import UIKit
import CoreLocation

// MARK: - Map data model

enum TravelMapPointKind: String, CaseIterable, Identifiable, Hashable {
    case trip
    case journal
    case itinerary
    case reservation

    var id: String { rawValue }

    var label: String {
        switch self {
        case .trip: return "目的地"
        case .journal: return "记录"
        case .itinerary: return "行程"
        case .reservation: return "预订"
        }
    }

    var symbol: String {
        switch self {
        case .trip: return "flag.fill"
        case .journal: return "book.fill"
        case .itinerary: return "list.bullet"
        case .reservation: return "ticket.fill"
        }
    }

    var tint: Color {
        switch self {
        case .trip: return Theme.primary
        case .journal: return Theme.accent
        case .itinerary: return Theme.success
        case .reservation: return Theme.warning
        }
    }
}

struct TravelMapPoint: Identifiable {
    let id: String
    let kind: TravelMapPointKind
    let title: String
    let subtitle: String
    let place: PlaceLocation
    let tripID: UUID?
    let tripTitle: String
    let recordID: UUID
    let year: Int

    var coordinate: CLLocationCoordinate2D { place.coordinate }

    var detailTitle: String {
        switch kind {
        case .trip: return "查看旅程"
        case .journal: return "查看记录"
        case .itinerary: return "打开行程"
        case .reservation: return "查看预订"
        }
    }
}

/// Collects every valid coordinate from live records only. Deleted trips,
/// entries, itinerary items and reservations never show up on the map.
enum TravelMapData {
    static func points(forTrip trip: Trip, store: AppStore) -> [TravelMapPoint] {
        // Destination pins belong to the year in which the trip starts. All
        // other pins keep the year of their own local occurrence date, so a
        // trip that crosses New Year's Eve is split correctly by the filter.
        let destinationYear = trip.startLocalDate.year
        var points: [TravelMapPoint] = []

        if let place = trip.placeLocation, place.isValidCoordinate {
            let destination = trip.destinationName.trimmed
            let subtitle = destination.isEmpty ? "旅程目的地" : "旅程目的地 · \(destination)"
            points.append(
                TravelMapPoint(
                    id: "trip-\(trip.id.uuidString)",
                    kind: .trip,
                    title: trip.title,
                    subtitle: subtitle,
                    place: place,
                    tripID: trip.id,
                    tripTitle: trip.title,
                    recordID: trip.id,
                    year: destinationYear
                )
            )
        }

        for entry in store.entries(forTrip: trip.id) {
            if let point = entryPoint(entry, tripTitle: trip.title) {
                points.append(point)
            }
        }

        for item in store.itinerary(forTrip: trip.id) {
            guard let place = item.placeLocation, place.isValidCoordinate else { continue }
            points.append(
                TravelMapPoint(
                    id: "itinerary-\(item.id.uuidString)",
                    kind: .itinerary,
                    title: item.title,
                    subtitle: "\(item.localDay.shortDateText) · \(item.timeRangeText) · \(item.kind.label)",
                    place: place,
                    tripID: trip.id,
                    tripTitle: trip.title,
                    recordID: item.id,
                    year: item.localDay.year
                )
            )
        }

        for reservation in store.reservations(forTrip: trip.id) {
            guard let place = reservation.placeLocation, place.isValidCoordinate else { continue }
            let date = DateText.monthDay(
                reservation.startAt,
                timeZoneID: reservation.startTimeZoneID
            )
            points.append(
                TravelMapPoint(
                    id: "reservation-\(reservation.id.uuidString)",
                    kind: .reservation,
                    title: reservation.title,
                    subtitle: "\(date) · \(reservation.kind.label) · \(reservation.status.label)",
                    place: place,
                    tripID: trip.id,
                    tripTitle: trip.title,
                    recordID: reservation.id,
                    year: reservation.startLocalDay.year
                )
            )
        }

        return points
    }

    static func allPoints(store: AppStore) -> [TravelMapPoint] {
        let activeTrips = store.activeTrips
        var points: [TravelMapPoint] = activeTrips.flatMap {
            TravelMapData.points(forTrip: $0, store: store)
        }
        let activeTripIDs = Set(activeTrips.map(\.id))

        for entry in store.allLiveEntries {
            let belongsToActiveTrip: Bool = {
                guard let tripID = entry.tripID else { return false }
                return activeTripIDs.contains(tripID)
            }()
            guard !belongsToActiveTrip else { continue }
            guard let place = entry.placeLocation, place.isValidCoordinate else { continue }
            let date = DateText.monthDay(entry.occurredAt, timeZoneID: entry.timeZoneID)
            points.append(
                TravelMapPoint(
                    id: "journal-\(entry.id.uuidString)",
                    kind: .journal,
                    title: entry.displayTitle,
                    subtitle: "\(date) · 旅行记录",
                    place: place,
                    tripID: entry.tripID,
                    tripTitle: "",
                    recordID: entry.id,
                    year: entry.localDay.year
                )
            )
        }

        return points
    }

    private static func entryPoint(
        _ entry: JournalEntry,
        tripTitle: String
    ) -> TravelMapPoint? {
        guard let place = entry.placeLocation, place.isValidCoordinate else { return nil }
        let date = DateText.monthDay(entry.occurredAt, timeZoneID: entry.timeZoneID)
        return TravelMapPoint(
            id: "journal-\(entry.id.uuidString)",
            kind: .journal,
            title: entry.displayTitle,
            subtitle: "\(date) · 旅行记录",
            place: place,
            tripID: entry.tripID,
            tripTitle: tripTitle,
            recordID: entry.id,
            year: entry.localDay.year
        )
    }
}

enum TravelMapGeometry {
    static let defaultCenter = CLLocationCoordinate2D(latitude: 35.86166, longitude: 104.195397)

    static func region(
        forPlaces places: [PlaceLocation],
        fallback: CLLocationCoordinate2D? = nil
    ) -> TravelMapViewport {
        let validPlaces = places.filter { $0.isValidCoordinate }
        guard !validPlaces.isEmpty else {
            if let fallback, isValid(fallback) {
                return TravelMapViewport(
                    center: fallback,
                    latitudeDelta: 0.08,
                    longitudeDelta: 0.08
                )
            }
            return TravelMapViewport(
                center: defaultCenter,
                latitudeDelta: 26,
                longitudeDelta: 26
            )
        }

        if validPlaces.count == 1, let only = validPlaces.first {
            return TravelMapViewport(
                center: only.coordinate,
                latitudeDelta: 0.035,
                longitudeDelta: 0.035
            )
        }

        let latitudes = validPlaces.map(\.latitude)
        guard let minLat = latitudes.min(), let maxLat = latitudes.max() else {
            return TravelMapViewport(
                center: validPlaces[0].coordinate,
                latitudeDelta: 0.035,
                longitudeDelta: 0.035
            )
        }

        // Longitude wraps at the antimeridian. Sort the points on a
        // 0...360 circle, leave out the widest empty gap, and fit a camera
        // around that shortest covering arc. Taking a plain min/max would put
        // two points at 178°E and 172°W on opposite edges of the world.
        let normalizedLongitudes = validPlaces.map { place -> Double in
            var value = place.longitude.truncatingRemainder(dividingBy: 360)
            if value < 0 { value += 360 }
            return value
        }.sorted()
        var widestGap = normalizedLongitudes[0] + 360 - normalizedLongitudes[normalizedLongitudes.count - 1]
        var arcStartIndex = 0
        for index in 0..<(normalizedLongitudes.count - 1) {
            let gap = normalizedLongitudes[index + 1] - normalizedLongitudes[index]
            if gap > widestGap {
                widestGap = gap
                arcStartIndex = index + 1
            }
        }
        let coveringArc = 360 - widestGap
        let rawCenterLongitude = normalizedLongitudes[arcStartIndex] + coveringArc / 2
        var centerLongitude = rawCenterLongitude.truncatingRemainder(dividingBy: 360)
        if centerLongitude > 180 { centerLongitude -= 360 }
        if centerLongitude < -180 { centerLongitude += 360 }
        let longitudeDelta = min(max(coveringArc * 1.6, 0.05), 360)

        // Near-global latitude spans fall back to an equator-centred world
        // view instead of keeping an arbitrary midpoint while clipping the
        // span (which would leave the outermost points off-screen).
        let paddedLatitudeDelta = max((maxLat - minLat) * 1.6, 0.05)
        let centerLatitude: Double
        let latitudeDelta: Double
        if paddedLatitudeDelta > 170 {
            centerLatitude = 0
            latitudeDelta = 175
        } else {
            centerLatitude = (minLat + maxLat) / 2
            latitudeDelta = paddedLatitudeDelta
        }

        let center = CLLocationCoordinate2D(
            latitude: centerLatitude,
            longitude: centerLongitude
        )
        return TravelMapViewport(
            center: center,
            latitudeDelta: latitudeDelta,
            longitudeDelta: longitudeDelta
        )
    }

    static func region(
        forPoints points: [TravelMapPoint],
        fallback: CLLocationCoordinate2D? = nil
    ) -> TravelMapViewport {
        region(forPlaces: points.map(\.place), fallback: fallback)
    }

    /// Frame a just-planned route at street scale. A point-set camera keeps a
    /// wide minimum span for browsing pins, which can leave a 700 m walk tiny
    /// on a tall phone screen. Route fitting accounts for that portrait aspect
    /// ratio, fits every leg, and leaves a small margin for the endpoint pins.
    static func routeViewport(
        for coordinates: [CLLocationCoordinate2D]
    ) -> TravelMapViewport? {
        let valid = coordinates.filter(isValid)
        guard !valid.isEmpty else { return nil }
        guard let minLat = valid.map(\.latitude).min(),
              let maxLat = valid.map(\.latitude).max(),
              let minLon = valid.map(\.longitude).min(),
              let maxLon = valid.map(\.longitude).max() else { return nil }

        let centerLatitude = (minLat + maxLat) / 2
        let centerLongitude = (minLon + maxLon) / 2
        let latitudeSpan = maxLat - minLat
        let longitudeSpan = maxLon - minLon
        let longitudeDelta = min(max(longitudeSpan * 1.40, 0.0045), 345)
        let longitudeScale = max(0.20, cos(centerLatitude * .pi / 180))
        // Portrait map views need extra latitude for a wide route to reach
        // both screen edges at a usable street-level zoom.
        let latitudeForWidth = longitudeDelta * longitudeScale / 0.48
        let latitudeDelta = min(max(latitudeSpan * 1.65, latitudeForWidth), 170)
        return TravelMapViewport(
            center: CLLocationCoordinate2D(
                latitude: max(-85, min(85, centerLatitude)),
                longitude: centerLongitude
            ),
            latitudeDelta: latitudeDelta,
            longitudeDelta: longitudeDelta
        )
    }

    private static func isValid(_ coordinate: CLLocationCoordinate2D) -> Bool {
        coordinate.latitude.isFinite
            && coordinate.longitude.isFinite
            && CLLocationCoordinate2DIsValid(coordinate)
    }
}

struct MapYearFilter {
    let years: [Int]
    let selection: Binding<Int?>
}

enum TravelMapDisplayMode: String, CaseIterable, Identifiable {
    static let storageKey = "travelMapDisplayMode"

    case standard
    case satellite
    case traffic

    var id: String { rawValue }

    var label: String {
        switch self {
        case .standard: return "标准"
        case .satellite: return "卫星"
        case .traffic: return "路况"
        }
    }

    var symbol: String {
        switch self {
        case .standard: return "map"
        case .satellite: return "globe"
        case .traffic: return "car.side.fill"
        }
    }
}

enum TravelMapRoutePalette {
    static let casing = UIColor(red: 18 / 255, green: 63 / 255, blue: 56 / 255, alpha: 1)
    static let line = UIColor(red: 1, green: 209 / 255, blue: 102 / 255, alpha: 1)
    static let fallbackLine = UIColor(red: 244 / 255, green: 162 / 255, blue: 97 / 255, alpha: 1)
    static let transitCasing = UIColor(hex: 0x0A4DB3)
    static let transitRide = UIColor(hex: 0x1877F2)
    static let transitWalk = UIColor(hex: 0x6B7785)
    static let transitWalkCasing = UIColor.white
    static let transitWalkArrow = UIColor(hex: 0x2E76ED)
    static let lightRoute = UIColor(hex: 0x57B8EC)
    static let lightRouteCasing = UIColor.white
    /// A route without usable traffic pieces uses the same blue as a transit
    /// ride, never a dark outline or a misleading traffic colour.
    static let trafficUnknown = UIColor(hex: 0x1877F2)
    static let startBadge = UIColor(hex: 0x179B70)
    static let endBadge = UIColor(hex: 0xE4474D)
    static let transferBadge = UIColor(hex: 0x25313B)

    static func trafficColor(_ level: AMapTrafficLevel) -> UIColor {
        switch level {
        case .smooth: return UIColor(hex: 0x20A866)
        case .slow: return UIColor(hex: 0xF4B629)
        case .congested: return UIColor(hex: 0xF07C32)
        case .severe: return UIColor(hex: 0xD23B3F)
        case .unknown: return trafficUnknown
        }
    }
}

// MARK: - Full-screen map

/// Shared map surface for a single trip and for the global footprints map.
/// Rendering and route planning are provided by AMap; the screen never touches
/// or stores route results in the user's trip data.
struct TravelMapScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let title: String
    let emptyMessage: String
    let points: [TravelMapPoint]
    let routes: [TravelMapRoute]
    let fallbackCenter: CLLocationCoordinate2D?
    let yearFilter: MapYearFilter?

    @State private var viewport: TravelMapViewport
    @State private var selectedKind: TravelMapPointKind?
    @State private var selectedPointID: String?
    @AppStorage(TravelMapDisplayMode.storageKey)
    private var displayModeRaw = TravelMapDisplayMode.standard.rawValue
    @AppStorage(TravelMapTravelMode.storageKey)
    private var travelModeRaw = TravelMapTravelMode.driving.rawValue
    @State private var roadPlan: TravelMapRoadPlan?
    @State private var plannedRouteSignature: String?
    @State private var roadRetryToken = 0
    @State private var showsRouteDiagnostics = false
    @State private var showsTransitDetails = false

    init(
        title: String,
        emptyMessage: String,
        points: [TravelMapPoint],
        routes: [TravelMapRoute] = [],
        fallbackCenter: CLLocationCoordinate2D? = nil,
        yearFilter: MapYearFilter? = nil
    ) {
        self.title = title
        self.emptyMessage = emptyMessage
        self.points = points
        self.routes = routes
        self.fallbackCenter = fallbackCenter
        self.yearFilter = yearFilter
        // Use the itinerary's own endpoints as the first camera estimate. It
        // is replaced by the actual planned trace as soon as AMap responds.
        let routeSeed = routes.flatMap(\.coordinates)
        _viewport = State(
            initialValue: TravelMapGeometry.routeViewport(for: routeSeed)
                ?? TravelMapGeometry.region(forPoints: points, fallback: fallbackCenter)
        )
    }

    private var availableKinds: [TravelMapPointKind] {
        TravelMapPointKind.allCases.filter { kind in
            points.contains { $0.kind == kind }
        }
    }

    private var visiblePoints: [TravelMapPoint] {
        guard let selectedKind else { return points }
        return points.filter { $0.kind == selectedKind }
    }

    private var displayMode: TravelMapDisplayMode {
        TravelMapDisplayMode(rawValue: displayModeRaw) ?? .standard
    }

    private var travelMode: TravelMapTravelMode {
        TravelMapTravelMode(rawValue: travelModeRaw) ?? .driving
    }

    /// Route sketches belong to itinerary pins and disappear with that filter.
    private var visibleRoutes: [TravelMapRoute] {
        guard selectedKind == nil || selectedKind == .itinerary else { return [] }
        return routes
    }

    /// Coordinates in the signature make an edited place or time order reload.
    private var roadRouteSignature: String? {
        guard !visibleRoutes.isEmpty else { return nil }
        return routes.map { route in
            let positions = route.coordinates.map { coordinate in
                "\(coordinate.latitude),\(coordinate.longitude)"
            }.joined(separator: ";")
            return "\(route.id):\(positions):\(route.stopNames.joined(separator: "/"))"
        }.joined(separator: "|")
    }

    private var roadTaskKey: String {
        "\(roadRouteSignature ?? "hidden")|\(travelMode.rawValue)|\(roadRetryToken)"
    }

    private var visibleRoadPlan: TravelMapRoadPlan? {
        guard let roadPlan,
              let plannedRouteSignature,
              let roadRouteSignature,
              plannedRouteSignature == roadRouteSignature,
              roadPlan.mode == travelMode else { return nil }
        return roadPlan
    }

    private var visibleRoadLegs: [TravelMapRoadLeg] {
        visibleRoadPlan?.legs ?? []
    }

    private var selectedPoint: TravelMapPoint? {
        guard let selectedPointID else { return nil }
        return visiblePoints.first { $0.id == selectedPointID }
    }

    /// A map camera only needs to refit when a pin moves or the point set
    /// changes. Including the coordinates means editing the same record's
    /// location (same id) also brings the new place back into view.
    private var pointSignature: [String] {
        points.map { "\($0.id)|\($0.place.latitude)|\($0.place.longitude)" }
    }

    private var markers: [TravelMapMarker] {
        var result: [TravelMapMarker] = visiblePoints.map { point in
            TravelMapMarker(
                id: point.id,
                coordinate: point.coordinate,
                symbol: point.kind.symbol,
                tint: UIColor(point.kind.tint),
                isSelected: selectedPointID == point.id
            )
        }
        // Map wayfinding badges for the currently selected alternatives.
        // Ordinary catalog pins stay interactive; these endpoint markers share
        // the same layer so they zoom and pan together with the route.
        for leg in visibleRoadLegs where leg.coordinates.count >= 2 {
            guard let start = leg.coordinates.first, let end = leg.coordinates.last else { continue }
            result.append(
                TravelMapMarker(
                    id: "\(leg.id).route.start",
                    coordinate: start,
                    symbol: "circle.fill",
                    tint: TravelMapRoutePalette.startBadge,
                    isSelected: false,
                    badge: "起"
                )
            )
            result.append(
                TravelMapMarker(
                    id: "\(leg.id).route.end",
                    coordinate: end,
                    symbol: "circle.fill",
                    tint: TravelMapRoutePalette.endBadge,
                    isSelected: false,
                    badge: "终"
                )
            )
            if leg.mode == .transit, leg.isRoadRoute, let option = leg.selectedTransitOption {
                for (trackIndex, track) in option.tracks.enumerated()
                    where track.kind.isRide && track.coordinates.count >= 2 {
                    guard let boarding = track.coordinates.first,
                          let alighting = track.coordinates.last else { continue }
                    result.append(
                        TravelMapMarker(
                            id: "\(leg.id).route.board.\(trackIndex)",
                            coordinate: boarding,
                            symbol: "circle.fill",
                            tint: TravelMapRoutePalette.transferBadge,
                            isSelected: false,
                            badge: "上",
                            stationName: track.boardingStop
                        )
                    )
                    result.append(
                        TravelMapMarker(
                            id: "\(leg.id).route.alight.\(trackIndex)",
                            coordinate: alighting,
                            symbol: "circle.fill",
                            tint: TravelMapRoutePalette.transferBadge,
                            isSelected: false,
                            badge: "下",
                            stationName: track.alightingStop
                        )
                    )
                }
            }
        }
        return result
    }

    private var overlayPolylines: [TravelMapPolylineStyle] {
        var lines: [TravelMapPolylineStyle] = []
        for leg in visibleRoadLegs {
            // Public transit alternatives have their own geometry. Walking
            // sections are blue chevrons; rides use a blue line with a thin
            // darker blue edge.
            if leg.mode == .transit, leg.isRoadRoute,
               let option = leg.selectedTransitOption, !option.tracks.isEmpty {
                for (index, track) in option.tracks.enumerated() {
                    guard track.coordinates.count >= 2 else { continue }
                    if track.kind.isRide {
                        lines.append(
                            TravelMapPolylineStyle(
                                id: "\(leg.id).transit.\(index).casing",
                                coordinates: track.coordinates,
                                color: TravelMapRoutePalette.transitCasing,
                                width: 11,
                                isDashed: false
                            )
                        )
                        lines.append(
                            TravelMapPolylineStyle(
                                id: "\(leg.id).transit.\(index).ride",
                                coordinates: track.coordinates,
                                color: TravelMapRoutePalette.transitRide,
                                width: 7,
                                isDashed: false
                            )
                        )
                    } else {
                        let arrows = TravelMapDirectionalArrow.chevrons(along: track.coordinates)
                        for (arrowIndex, arrow) in arrows.enumerated() {
                            lines.append(
                                TravelMapPolylineStyle(
                                    id: "\(leg.id).transit.\(index).arrow.\(arrowIndex)",
                                    coordinates: arrow,
                                    color: TravelMapRoutePalette.transitWalkArrow,
                                    width: 4.4,
                                    isDashed: false
                                )
                            )
                        }
                    }
                }
                continue
            }
            if leg.isRoadRoute, leg.mode == .driving {
                // Keep the full outline blue first. Known TMC pieces are then
                // painted over it in traffic colours; missing/unknown pieces
                // stay the same clean blue while the full route stays visible.
                lines.append(
                    TravelMapPolylineStyle(
                        id: "\(leg.id).traffic.base",
                        coordinates: leg.coordinates,
                        color: TravelMapRoutePalette.transitRide,
                        width: 7,
                        isDashed: false
                    )
                )
                if let option = leg.selectedRouteOption, option.hasTrafficData {
                    for segment in option.trafficSegments where segment.level != .unknown {
                        lines.append(
                            TravelMapPolylineStyle(
                                id: "\(leg.id).traffic.\(segment.id)",
                                coordinates: segment.coordinates,
                                color: TravelMapRoutePalette.trafficColor(segment.level),
                                width: 7,
                                isDashed: false
                            )
                        )
                    }
                }
                continue
            }
            if leg.isRoadRoute, leg.mode == .walking || leg.mode == .riding {
                lines.append(
                    TravelMapPolylineStyle(
                        id: "\(leg.id).light.casing",
                        coordinates: leg.coordinates,
                        color: TravelMapRoutePalette.lightRouteCasing,
                        width: 9,
                        isDashed: false
                    )
                )
                lines.append(
                    TravelMapPolylineStyle(
                        id: "\(leg.id).light.line",
                        coordinates: leg.coordinates,
                        color: TravelMapRoutePalette.lightRoute,
                        width: 5.5,
                        isDashed: false
                    )
                )
                continue
            }
            lines.append(
                TravelMapPolylineStyle(
                    id: "\(leg.id).casing",
                    coordinates: leg.coordinates,
                    color: TravelMapRoutePalette.casing,
                    width: 6,
                    isDashed: false
                )
            )
            lines.append(
                TravelMapPolylineStyle(
                    id: "\(leg.id).line",
                    coordinates: leg.coordinates,
                    color: leg.isRoadRoute && leg.selectedRouteOption != nil
                        ? TravelMapRoutePalette.trafficUnknown
                        : TravelMapRoutePalette.fallbackLine,
                    width: leg.isRoadRoute && leg.selectedRouteOption != nil ? 4.5 : 3,
                    isDashed: !(leg.isRoadRoute && leg.selectedRouteOption != nil)
                )
            )
        }
        return lines
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TravelMapBackdrop(tint: Theme.primary)
                AMapOverview(
                    markers: markers,
                    polylines: overlayPolylines,
                    viewport: viewport,
                    mode: displayMode,
                    showsUserLocation: false,
                    allowsInteraction: true,
                    onSelectMarker: selectMarker,
                    onMapTap: nil
                )
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                topFilterBar
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottomBar
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    mapModeMenu
                }
            }
            .onAppear {
                AMapRuntime.configure()
            }
            .onChange(of: selectedKind) { _, newKind in
                selectedPointID = nil
                let filtered: [TravelMapPoint]
                if let newKind {
                    filtered = points.filter { $0.kind == newKind }
                } else {
                    filtered = points
                }
                fitCamera(to: filtered)
            }
            .onChange(of: pointSignature) { _, _ in
                selectedKind = nil
                selectedPointID = nil
                fitCamera(to: points)
            }
            .onChange(of: travelModeRaw) { _, _ in
                roadPlan = nil
                plannedRouteSignature = nil
            }
            .onChange(of: yearFilter?.years ?? []) { _, newYears in
                guard let yearFilter,
                      let selected = yearFilter.selection.wrappedValue,
                      !newYears.contains(selected) else { return }
                yearFilter.selection.wrappedValue = nil
            }
            .task(id: roadTaskKey) {
                await loadRoadPlanIfNeeded()
            }
            .sheet(isPresented: $showsRouteDiagnostics) {
                if let plan = visibleRoadPlan {
                    TravelMapRouteDiagnosticsView(plan: plan)
                }
            }
            .sheet(isPresented: $showsTransitDetails) {
                if let plan = visibleRoadPlan, !plan.transitPlans.isEmpty {
                    TravelMapTransitDetailsView(plan: plan, onSelectOption: selectTransitOption)
                }
            }
        }
    }

    private var mapModeMenu: some View {
        Menu {
            ForEach(TravelMapDisplayMode.allCases) { mode in
                Button {
                    displayModeRaw = mode.rawValue
                    Haptics.selection()
                } label: {
                    Label(
                        mode == displayMode ? "\(mode.label)（当前）" : mode.label,
                        systemImage: mode == displayMode ? "checkmark" : mode.symbol
                    )
                }
            }
        } label: {
            Label(displayMode.label, systemImage: displayMode.symbol)
        }
        .accessibilityLabel("地图模式")
        .accessibilityValue(displayMode.label)
        .accessibilityHint("选择标准、卫星或路况底图")
    }

    @ViewBuilder
    private var topFilterBar: some View {
        VStack(spacing: 0) {
            if let yearFilter, !yearFilter.years.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        FilterChip(
                            title: "全部年份",
                            isSelected: yearFilter.selection.wrappedValue == nil
                        ) {
                            yearFilter.selection.wrappedValue = nil
                        }
                        ForEach(yearFilter.years, id: \.self) { year in
                            FilterChip(
                                title: "\(year) 年",
                                isSelected: yearFilter.selection.wrappedValue == year
                            ) {
                                yearFilter.selection.wrappedValue = year
                            }
                        }
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.vertical, 8)
                }
                Divider()
                    .overlay(Theme.separator)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FilterChip(
                        title: "全部 \(points.count)",
                        isSelected: selectedKind == nil
                    ) {
                        selectedKind = nil
                        fitCamera(to: points)
                    }
                    ForEach(availableKinds) { kind in
                        let count = points.filter { $0.kind == kind }.count
                        FilterChip(
                            title: "\(kind.label) \(count)",
                            isSelected: selectedKind == kind
                        ) {
                            selectedKind = kind
                        }
                    }
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.vertical, 8)
            }

            if !routes.isEmpty {
                Divider()
                    .overlay(Theme.separator)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Label("路线", systemImage: "arrow.triangle.swap")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                        ForEach(TravelMapTravelMode.allCases) { mode in
                            FilterChip(
                                title: mode.label,
                                isSelected: travelMode == mode
                            ) {
                                travelModeRaw = mode.rawValue
                                Haptics.selection()
                            }
                        }
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.vertical, 8)
                }
                .disabled(visibleRoutes.isEmpty)
                .opacity(visibleRoutes.isEmpty ? 0.4 : 1)
            }

            if !AMapConfiguration.isConfigured {
                missingKeyNotice
            }
        }
        .background(Theme.background.opacity(0.96))
    }

    private var missingKeyNotice: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "key.slash.fill")
                .foregroundStyle(Theme.warning)
            VStack(alignment: .leading, spacing: 2) {
                Text("高德地图 Key 尚未配置")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("底图和路线暂不可用。请在 Travelog/Config/AMapConfiguration.swift 中填写 iOS Key 后重新构建。")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.vertical, 8)
        .background(Theme.warning.opacity(0.10))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var bottomBar: some View {
        if let selectedPoint {
            TravelMapPointCard(point: selectedPoint) {
                selectedPointID = nil
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Theme.background.opacity(0.96))
        } else if visiblePoints.isEmpty {
            Text(emptyMessage)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.pagePadding)
                .padding(.vertical, 12)
                .background(Theme.surface)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Theme.separator)
                        .frame(height: 1)
                }
        } else if let plan = visibleRoadPlan,
                  plan.mode == .transit,
                  plan.roadLegCount > 0,
                  plan.fallbackLegCount == 0,
                  !plan.transitLegs.isEmpty {
            TravelMapTransitDock(
                plan: plan,
                onOpen: { showsTransitDetails = true },
                onSelectOption: selectTransitOption
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        } else if let plan = visibleRoadPlan,
                  plan.mode != .transit,
                  plan.roadLegCount > 0,
                  plan.fallbackLegCount == 0 {
            TravelMapRoadDock(
                plan: plan,
                onSelectOption: selectRouteOption
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        } else {
            VStack(spacing: 5) {
                Label("点按地图标记查看详情", systemImage: "mappin.and.ellipse")
                    .font(.footnote.weight(.medium))
                if !visibleRoutes.isEmpty {
                    roadStatusContent
                }
            }
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.separator, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.08), radius: 6, x: 0, y: 2)
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 12)
        }
    }

    @ViewBuilder
    private var roadStatusContent: some View {
        if !AMapConfiguration.isConfigured {
            Label("配置高德地图 Key 后可生成\(travelMode.label)路线", systemImage: "key.slash")
                .font(.caption2.weight(.medium))
                .multilineTextAlignment(.center)
        } else if let plan = visibleRoadPlan {
            if plan.roadLegCount > 0, plan.fallbackLegCount == 0 {
                Label(roadSummary(for: plan), systemImage: plan.mode.symbol)
                    .font(.caption2.weight(.medium))
                Text("高德地图\(plan.mode.label)路线 · 时间与距离仅供参考")
                    .font(.caption2)
                    .multilineTextAlignment(.center)
            } else {
                VStack(spacing: 3) {
                    Label(
                        plan.roadLegCount == 0
                            ? "路线规划未完成，已用虚线作直线示意"
                            : "已规划 \(plan.roadLegCount)/\(plan.legs.count) 段路线，其余为虚线直线示意",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .multilineTextAlignment(.center)
                    if let reason = plan.failureReason {
                        Text(reason)
                            .font(.caption2.weight(.medium))
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                    }
                    if let issue = plan.primaryIssue {
                        Text(issue.guidance)
                            .font(.caption2)
                            .multilineTextAlignment(.center)
                            .lineLimit(4)
                    }
                    HStack(spacing: 18) {
                        Button("查看诊断") {
                            showsRouteDiagnostics = true
                        }
                        .accessibilityLabel("查看路线诊断信息")
                        Button("重试") {
                            retryRoadPlanning()
                        }
                        .accessibilityLabel("重新规划路线")
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Theme.primary)
                    if plan.mode == .transit, !plan.transitPlans.isEmpty {
                        Button("查看已规划的公交线路") {
                            showsTransitDetails = true
                        }
                        .font(.caption2.weight(.semibold))
                        .buttonStyle(.borderless)
                        .foregroundStyle(Theme.primary)
                    }
                }
                .font(.caption2)
            }
        } else {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.mini)
                Text("正在用高德地图规划\(travelMode.label)路线…")
                    .multilineTextAlignment(.center)
            }
            .font(.caption2)
            .accessibilityElement(children: .combine)
        }
    }

    private func roadSummary(for plan: TravelMapRoadPlan) -> String {
        var parts = ["高德\(plan.mode.label)路线", "\(plan.roadLegCount) 段"]
        let distance = plan.totalDistanceMeters
        if distance > 0 {
            if distance >= 1000 {
                parts.append(String(format: "%.1f 公里", distance / 1000))
            } else {
                parts.append("\(Int(distance.rounded())) 米")
            }
        }
        let seconds = plan.totalExpectedTravelTime
        if seconds > 0 {
            parts.append("约 \(roadDurationText(seconds))")
        }
        return parts.joined(separator: " · ")
    }

    private func roadDurationText(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int(ceil(seconds / 60)))
        if minutes < 60 { return "\(minutes) 分钟" }
        let hours = minutes / 60
        let remaining = minutes % 60
        return remaining == 0 ? "\(hours) 小时" : "\(hours) 小时 \(remaining) 分钟"
    }

    @MainActor
    private func loadRoadPlanIfNeeded() async {
        guard AMapConfiguration.isConfigured, let signature = roadRouteSignature else { return }
        let mode = travelMode
        if plannedRouteSignature == signature, roadPlan?.mode == mode { return }
        roadPlan = nil
        let pendingRoutes = routes
        let plan = await TravelMapRoadPlanner.plan(routes: pendingRoutes, mode: mode)
        guard !Task.isCancelled,
              roadRouteSignature == signature,
              travelMode == mode else { return }
        roadPlan = plan
        plannedRouteSignature = signature
        fitRouteCamera(plan)
    }

    private func retryRoadPlanning() {
        Haptics.selection()
        roadPlan = nil
        plannedRouteSignature = nil
        roadRetryToken += 1
    }

    /// Selecting a card replaces both the drawn line and the displayed totals.
    /// The choice is a view preference only; it never alters the trip's data.
    private func selectTransitOption(_ legID: String, _ optionIndex: Int) {
        guard let plan = visibleRoadPlan, plan.mode == .transit,
              let leg = plan.legs.first(where: { $0.id == legID }),
              leg.selectedTransitOptionIndex != optionIndex,
              leg.transitOptions.indices.contains(optionIndex) else { return }
        let updated = plan.selectingTransitOption(optionIndex, forLegID: legID)
        roadPlan = updated
        fitRouteCamera(updated)
        Haptics.selection()
    }

    /// Switching a driving / walking / riding alternative only changes the
    /// presented option. It never modifies the planned itinerary or its stops.
    private func selectRouteOption(_ legID: String, _ optionIndex: Int) {
        guard let plan = visibleRoadPlan, plan.mode != .transit,
              let leg = plan.legs.first(where: { $0.id == legID }),
              leg.selectedRouteOptionIndex != optionIndex,
              leg.routeOptions.indices.contains(optionIndex) else { return }
        let updated = plan.selectingRouteOption(optionIndex, forLegID: legID)
        roadPlan = updated
        fitRouteCamera(updated)
        Haptics.selection()
    }

    /// Refit only when a route is delivered or its alternative changes, so a
    /// later manual pan or pinch is never pulled back by a view update.
    private func fitRouteCamera(_ plan: TravelMapRoadPlan) {
        let coordinates = plan.legs.flatMap(\.coordinates)
        guard let fitted = TravelMapGeometry.routeViewport(for: coordinates) else { return }
        viewport = fitted
    }

    private func fitCamera(to list: [TravelMapPoint]) {
        viewport = TravelMapGeometry.region(forPoints: list, fallback: fallbackCenter)
    }

    private func selectMarker(_ id: String) {
        guard visiblePoints.contains(where: { $0.id == id }) else { return }
        selectedPointID = id
        Haptics.selection()
    }
}

// MARK: - Route diagnostics

/// Read-only context for a failed route request. It deliberately shows only
/// the last four characters of the key: enough to correlate the embedded value
/// with the console entry without exposing the complete key in a screenshot.
struct TravelMapRouteDiagnosticsView: View {
    @Environment(\.dismiss) private var dismiss
    let plan: TravelMapRoadPlan
    @State private var didCopy = false

    private var bundleID: String {
        Bundle.main.bundleIdentifier ?? "未知"
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "未知"
        let build = info?["CFBundleVersion"] as? String ?? "未知"
        return "\(version) (\(build))"
    }

    private var keySummary: String {
        let key = AMapConfiguration.trimmedKey
        guard !key.isEmpty else { return "未配置" }
        return "已注入 · \(key.count) 位 · 末四位 \(String(key.suffix(4)))"
    }

    private var reportText: String {
        var lines = ["旅迹 Travelog · 高德路线诊断"]
        lines.append("App 版本：\(appVersion)")
        lines.append("Bundle ID：\(bundleID)")
        lines.append("高德 Key：\(keySummary)")
        lines.append("出行方式：\(plan.mode.label)")
        lines.append("路线段数：\(plan.legs.count)；道路轨迹成功：\(plan.roadLegCount)；虚线降级：\(plan.fallbackLegCount)")
        if plan.mode == .driving {
            lines.append("驾车请求：高德 iOS 路线搜索 v1（requireExtension）")
        }
        if plan.mode == .transit {
            lines.append("公共交通：\(plan.transitPlans.count) 段含结构化线路信息")
        }
        if let issue = plan.primaryIssue {
            lines.append("问题：\(issue.titleWithCode)")
            lines.append("错误码：\(issue.code.map { String($0) } ?? "无")")
            lines.append("SDK 原始信息：\(issue.rawMessage)")
            lines.append("处理建议：\(issue.guidance)")
        } else {
            lines.append("问题：高德路线没有返回可用结果")
        }
        return lines.joined(separator: "\n")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let issue = plan.primaryIssue {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(issue.titleWithCode, systemImage: "exclamationmark.triangle.fill")
                                .font(.headline)
                                .foregroundStyle(Theme.warning)
                            Text(issue.guidance)
                                .font(.subheadline)
                                .foregroundStyle(Theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .cardSurface(padding: 16)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("诊断信息")
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                        diagnosticRow("路线方式", plan.mode.label)
                        diagnosticRow(
                            "本段结果",
                            "\(plan.roadLegCount)/\(plan.legs.count) 段道路轨迹成功，\(plan.fallbackLegCount) 段虚线降级"
                        )
                        diagnosticRow("App 版本", appVersion)
                        diagnosticRow("Bundle ID", bundleID)
                        diagnosticRow("高德 Key", keySummary)
                        diagnosticRow("错误代码", plan.primaryIssue?.code.map { String($0) } ?? "无")
                        diagnosticRow("SDK 原始信息", plan.primaryIssue?.rawMessage ?? "无")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface(padding: 16)

                    Text("以上错误信息由本机安装包与高德 SDK 返回。诊断信息不包含完整 Key；复制后可以发送给开发者协助排查。")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        UIPasteboard.general.string = reportText
                        didCopy = true
                        Haptics.success()
                    } label: {
                        Label(didCopy ? "已复制，可粘贴发送" : "复制诊断信息", systemImage: didCopy ? "checkmark.circle.fill" : "doc.on.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.primary)
                    .accessibilityHint("复制错误码、Bundle ID、版本号和 Key 末四位")
                }
                .padding(Theme.pagePadding)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("路线诊断")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func diagnosticRow(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
            Text(value)
                .font(.footnote)
                .foregroundStyle(Theme.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Pin detail card

struct TravelMapPointCard: View {
    let point: TravelMapPoint
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                IconBadge(systemName: point.kind.symbol, tint: point.kind.tint, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(point.title)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                    Text(point.subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 4)
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Theme.textSecondary.opacity(0.7))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("关闭地点卡片")
            }

            Label(point.place.displayAddress, systemImage: "location")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                NavigationLink {
                    MapPointDestinationView(point: point)
                } label: {
                    Label(point.detailTitle, systemImage: "chevron.right.circle.fill")
                }
                Spacer()
                Button {
                    MapLauncher.open(point.place)
                } label: {
                    Label("高德地图", systemImage: "map")
                }
            }
            .font(.footnote.weight(.semibold))
            .buttonStyle(.borderless)
            .foregroundStyle(Theme.primary)
        }
        .padding(14)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .stroke(Theme.separator.opacity(0.85), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 4)
    }
}

struct MapPointDestinationView: View {
    @EnvironmentObject private var store: AppStore
    let point: TravelMapPoint

    @ViewBuilder
    var body: some View {
        switch point.kind {
        case .trip:
            if store.trip(id: point.recordID) != nil {
                TripDetailView(tripID: point.recordID)
            } else {
                missing("这段旅程可能已被移到最近删除。")
            }
        case .journal:
            if store.entry(id: point.recordID) != nil {
                EntryDetailView(entryID: point.recordID)
            } else {
                missing("这条旅行记录可能已被移到最近删除。")
            }
        case .itinerary:
            if let tripID = point.tripID,
               let trip = store.trip(id: tripID),
               let item = store.itineraryItem(id: point.recordID) {
                ItineraryEditorView(trip: trip, item: item)
            } else {
                missing("这条行程可能已被移到最近删除。")
            }
        case .reservation:
            if store.reservation(id: point.recordID) != nil {
                ReservationDetailView(reservationID: point.recordID)
            } else {
                missing("这条预订可能已被移到最近删除。")
            }
        }
    }

    private func missing(_ message: String) -> some View {
        MissingRecordView(message: message)
    }
}

// MARK: - Entry points for trip detail and footprints

struct MapEntryCard: View {
    let systemName: String
    let title: String
    let subtitle: String
    var tint: Color = Theme.primary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconBadge(systemName: systemName, tint: tint, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary.opacity(0.6))
            }
            .cardSurface(padding: 14)
            .contentShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title)，\(subtitle)")
        .accessibilityHint("轻点打开地图")
    }
}

struct TripMapView: View {
    @EnvironmentObject private var store: AppStore
    let tripID: UUID

    @ViewBuilder
    var body: some View {
        if let trip = store.trip(id: tripID) {
            TravelMapScreen(
                title: "旅程地图",
                emptyMessage: "这段旅程还没有地图位置。给记录、行程、预订或目的地选点后，它们会一起出现在这里。",
                points: TravelMapData.points(forTrip: trip, store: store),
                routes: TravelMapRouteData.routes(forTrip: trip, store: store),
                fallbackCenter: trip.placeLocation?.coordinate
            )
        } else {
            NavigationStack {
                MissingRecordView(message: "这段旅程可能已被移到最近删除。")
                    .navigationTitle("旅程地图")
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}

struct FootprintsMapView: View {
    @EnvironmentObject private var store: AppStore
    @State private var selectedYear: Int?

    var body: some View {
        let allPoints = TravelMapData.allPoints(store: store)
        let years = Array(Set(allPoints.map(\.year))).sorted(by: >)
        let filtered: [TravelMapPoint]
        if let selectedYear {
            filtered = allPoints.filter { $0.year == selectedYear }
        } else {
            filtered = allPoints
        }
        return TravelMapScreen(
            title: "足迹地图",
            emptyMessage: "还没有可以显示在地图上的地点。给记录、行程、预订或目的地选点，点亮第一处足迹。",
            points: filtered,
            fallbackCenter: nil,
            yearFilter: years.isEmpty ? nil : MapYearFilter(years: years, selection: $selectedYear)
        )
    }
}
