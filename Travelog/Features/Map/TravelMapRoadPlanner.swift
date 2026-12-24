import Foundation
import CoreLocation

/// How the traveller wants to move between the eligible stops of a day.
enum TravelMapTravelMode: String, CaseIterable, Identifiable {
    static let storageKey = "travelMapTravelMode"

    case driving
    case transit
    case walking
    case riding

    var id: String { rawValue }

    var label: String {
        switch self {
        case .driving: "驾车"
        case .transit: "公共交通"
        case .walking: "步行"
        case .riding: "骑行"
        }
    }

    var symbol: String {
        switch self {
        case .driving: "car.fill"
        case .transit: "bus.fill"
        case .walking: "figure.walk"
        case .riding: "bicycle"
        }
    }
}

/// One consecutive pair of itinerary stops after AMap route planning. A leg
/// that could not be planned keeps its two original endpoints as a visibly
/// different fallback.
struct TravelMapRoadLeg: Identifiable {
    let id: String
    let routeID: String
    let localDay: LocalDate
    let mode: TravelMapTravelMode
    let coordinates: [CLLocationCoordinate2D]
    let isRoadRoute: Bool
    let distanceMeters: Double?
    let expectedTravelTime: TimeInterval?
    let summary: String?
    /// Every alternative AMap returned for this leg. Driving/walking/riding
    /// leave this empty. The map line and the duration shown on the card are
    /// always derived from the option at `selectedTransitOptionIndex`.
    let transitOptions: [AMapTransitOption]
    let selectedTransitOptionIndex: Int
    /// All usable driving / walking / riding alternatives returned for this
    /// leg. Transit options use `transitOptions` instead.
    var routeOptions: [AMapRouteOption] = []
    var selectedRouteOptionIndex: Int = 0
    /// Names of this pair's endpoints, from the ordered daily itinerary.
    var originName: String? = nil
    var destinationName: String? = nil

    var selectedTransitOption: AMapTransitOption? {
        guard mode == .transit, transitOptions.indices.contains(selectedTransitOptionIndex) else {
            return nil
        }
        return transitOptions[selectedTransitOptionIndex]
    }

    /// The plan for the currently displayed alternative; kept as a computed
    /// property so existing summaries do not need to know about option state.
    var transitPlan: AMapTransitPlan? { selectedTransitOption?.plan }

    var selectedRouteOption: AMapRouteOption? {
        guard mode != .transit, routeOptions.indices.contains(selectedRouteOptionIndex) else {
            return nil
        }
        return routeOptions[selectedRouteOptionIndex]
    }

    func selectingTransitOption(_ index: Int) -> TravelMapRoadLeg {
        guard let option = mode == .transit && transitOptions.indices.contains(index)
            ? transitOptions[index] : nil else { return self }
        return TravelMapRoadLeg(
            id: id,
            routeID: routeID,
            localDay: localDay,
            mode: mode,
            coordinates: option.coordinates,
            isRoadRoute: isRoadRoute,
            distanceMeters: option.plan.totalDistanceMeters ?? distanceMeters,
            expectedTravelTime: option.plan.totalDurationSeconds ?? expectedTravelTime,
            summary: option.plan.headline,
            transitOptions: transitOptions,
            selectedTransitOptionIndex: index,
            routeOptions: routeOptions,
            selectedRouteOptionIndex: selectedRouteOptionIndex,
            originName: originName,
            destinationName: destinationName
        )
    }

    func selectingRouteOption(_ index: Int) -> TravelMapRoadLeg {
        guard mode != .transit, routeOptions.indices.contains(index) else { return self }
        let option = routeOptions[index]
        return TravelMapRoadLeg(
            id: id,
            routeID: routeID,
            localDay: localDay,
            mode: mode,
            coordinates: option.coordinates,
            isRoadRoute: isRoadRoute,
            distanceMeters: option.distanceMeters,
            expectedTravelTime: option.durationSeconds,
            summary: summary,
            transitOptions: transitOptions,
            selectedTransitOptionIndex: selectedTransitOptionIndex,
            routeOptions: routeOptions,
            selectedRouteOptionIndex: index,
            originName: originName,
            destinationName: destinationName
        )
    }
}

/// All consecutive legs of the eligible daily routes. Distances and times
/// only add up successfully planned legs, never straight-line fallbacks.
struct TravelMapRoadPlan {
    let legs: [TravelMapRoadLeg]
    let mode: TravelMapTravelMode
    let issues: [AMapRouteFailureInfo]

    var roadLegCount: Int { legs.filter(\.isRoadRoute).count }

    var fallbackLegCount: Int { legs.filter { !$0.isRoadRoute }.count }

    var totalDistanceMeters: Double {
        legs.compactMap { $0.isRoadRoute ? $0.distanceMeters : nil }.reduce(0, +)
    }

    var totalExpectedTravelTime: TimeInterval {
        legs.compactMap { $0.isRoadRoute ? $0.expectedTravelTime : nil }.reduce(0, +)
    }

    var primaryIssue: AMapRouteFailureInfo? { issues.first }

    var errorMessages: [String] { issues.map(\.rawMessage) }

    var failureReason: String? { primaryIssue?.titleWithCode }

    /// Structured walking / bus / metro / rail directions for the selected
    /// public-transit option of each successfully planned leg. Other travel
    /// modes do not populate this and keep their existing summary UI.
    var transitPlans: [AMapTransitPlan] { legs.compactMap(\.transitPlan) }

    var transitLegs: [TravelMapRoadLeg] {
        legs.filter { $0.mode == .transit && $0.transitPlan != nil }
    }

    func selectingTransitOption(_ index: Int, forLegID legID: String) -> TravelMapRoadPlan {
        TravelMapRoadPlan(
            legs: legs.map { $0.id == legID ? $0.selectingTransitOption(index) : $0 },
            mode: mode,
            issues: issues
        )
    }

    func selectingRouteOption(_ index: Int, forLegID legID: String) -> TravelMapRoadPlan {
        TravelMapRoadPlan(
            legs: legs.map { $0.id == legID ? $0.selectingRouteOption(index) : $0 },
            mode: mode,
            issues: issues
        )
    }
}

/// Plans only the existing daily stop pairs. Locations, ordering and the
/// decision about which stops qualify stay in `TravelMapRouteData`; this type
/// talks to AMap and never mutates trip data. A failed leg is kept as a
/// straight endpoint sketch so the rest of the day is still useful.
@MainActor
enum TravelMapRoadPlanner {
    static func plan(
        routes: [TravelMapRoute],
        mode: TravelMapTravelMode
    ) async -> TravelMapRoadPlan {
        var legs: [TravelMapRoadLeg] = []
        var issues: [AMapRouteFailureInfo] = []
        var blockingIssue: AMapRouteFailureInfo?

        for route in routes {
            guard route.coordinates.count >= 2 else { continue }
            for index in 0..<(route.coordinates.count - 1) {
                if Task.isCancelled {
                    return TravelMapRoadPlan(legs: legs, mode: mode, issues: issues)
                }
                let origin = route.coordinates[index]
                let destination = route.coordinates[index + 1]
                let legID = "\(route.id)#\(index)"
                let originName = route.stopNames.indices.contains(index) ? route.stopNames[index] : nil
                let destinationName = route.stopNames.indices.contains(index + 1)
                    ? route.stopNames[index + 1] : nil
                // Once AMap rejects the key, service permission or quota,
                // retrying every remaining leg cannot succeed and would only
                // send more doomed requests. Keep the same orange straight
                // fallback for the rest of the day without calling the SDK.
                if blockingIssue != nil {
                    legs.append(
                        fallbackLeg(
                            id: legID,
                            route: route,
                            mode: mode,
                            origin: origin,
                            destination: destination
                        )
                    )
                    continue
                }
                do {
                    let result = try await AMapClient.shared.route(
                        from: origin,
                        to: destination,
                        mode: mode
                    )
                    guard result.coordinates.count >= 2 else { continue }
                    legs.append(
                        TravelMapRoadLeg(
                            id: legID,
                            routeID: route.id,
                            localDay: route.localDay,
                            mode: mode,
                            coordinates: result.coordinates,
                            isRoadRoute: true,
                            distanceMeters: result.distanceMeters.isFinite
                                && result.distanceMeters >= 0 ? result.distanceMeters : nil,
                            expectedTravelTime: result.durationSeconds.isFinite
                                && result.durationSeconds >= 0 ? result.durationSeconds : nil,
                            summary: result.summary,
                            transitOptions: result.transitOptions,
                            selectedTransitOptionIndex: 0,
                            routeOptions: result.routeOptions,
                            selectedRouteOptionIndex: 0,
                            originName: originName,
                            destinationName: destinationName
                        )
                    )
                } catch {
                    if Task.isCancelled {
                        return TravelMapRoadPlan(legs: legs, mode: mode, issues: issues)
                    }
                    let issue = AMapRouteFailureInfo(error: error)
                    if !issues.contains(issue) { issues.append(issue) }
                    if issue.stopsRemainingRequests { blockingIssue = issue }
                    legs.append(
                        fallbackLeg(
                            id: legID,
                            route: route,
                            mode: mode,
                            origin: origin,
                            destination: destination
                        )
                    )
                }
            }
        }
        return TravelMapRoadPlan(legs: legs, mode: mode, issues: issues)
    }

    private static func fallbackLeg(
        id: String,
        route: TravelMapRoute,
        mode: TravelMapTravelMode,
        origin: CLLocationCoordinate2D,
        destination: CLLocationCoordinate2D
    ) -> TravelMapRoadLeg {
        let index = Int(id.split(separator: "#").last ?? "") ?? 0
        let originName = route.stopNames.indices.contains(index) ? route.stopNames[index] : nil
        let destinationName = route.stopNames.indices.contains(index + 1)
            ? route.stopNames[index + 1] : nil
        return TravelMapRoadLeg(
            id: id,
            routeID: route.id,
            localDay: route.localDay,
            mode: mode,
            coordinates: [origin, destination],
            isRoadRoute: false,
            distanceMeters: nil,
            expectedTravelTime: nil,
            summary: nil,
            transitOptions: [],
            selectedTransitOptionIndex: 0,
            routeOptions: [],
            selectedRouteOptionIndex: 0,
            originName: originName,
            destinationName: destinationName
        )
    }
}
