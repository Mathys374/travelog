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
}

/// All consecutive legs of the eligible daily routes. Distances and times
/// only add up successfully planned legs, never straight-line fallbacks.
struct TravelMapRoadPlan {
    let legs: [TravelMapRoadLeg]
    let mode: TravelMapTravelMode
    let errorMessages: [String]

    var roadLegCount: Int { legs.filter(\.isRoadRoute).count }

    var fallbackLegCount: Int { legs.filter { !$0.isRoadRoute }.count }

    var totalDistanceMeters: Double {
        legs.compactMap { $0.isRoadRoute ? $0.distanceMeters : nil }.reduce(0, +)
    }

    var totalExpectedTravelTime: TimeInterval {
        legs.compactMap { $0.isRoadRoute ? $0.expectedTravelTime : nil }.reduce(0, +)
    }

    var failureReason: String? { errorMessages.first }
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
        var errors: [String] = []

        for route in routes {
            guard route.coordinates.count >= 2 else { continue }
            for index in 0..<(route.coordinates.count - 1) {
                if Task.isCancelled {
                    return TravelMapRoadPlan(legs: legs, mode: mode, errorMessages: errors)
                }
                let origin = route.coordinates[index]
                let destination = route.coordinates[index + 1]
                let legID = "\(route.id)#\(index)"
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
                            summary: result.summary
                        )
                    )
                } catch {
                    if Task.isCancelled {
                        return TravelMapRoadPlan(legs: legs, mode: mode, errorMessages: errors)
                    }
                    let message = error.localizedDescription
                    if !errors.contains(message) { errors.append(message) }
                    legs.append(
                        TravelMapRoadLeg(
                            id: legID,
                            routeID: route.id,
                            localDay: route.localDay,
                            mode: mode,
                            coordinates: [origin, destination],
                            isRoadRoute: false,
                            distanceMeters: nil,
                            expectedTravelTime: nil,
                            summary: nil
                        )
                    )
                }
            }
        }
        return TravelMapRoadPlan(legs: legs, mode: mode, errorMessages: errors)
    }
}
