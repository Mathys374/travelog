import Foundation
import CoreLocation
import MapKit

/// One consecutive pair of itinerary stops after road planning. A leg that
/// could not be planned keeps the two original endpoints as a visibly
/// different straight-line fallback.
struct TravelMapRoadLeg: Identifiable {
    let id: String
    let coordinates: [CLLocationCoordinate2D]
    let isRoadRoute: Bool
    let distanceMeters: Double?
    let expectedTravelTime: TimeInterval?
}

/// All consecutive legs of the eligible daily routes. Distances and times
/// only add up road-planned legs, never straight-line fallbacks.
struct TravelMapRoadPlan {
    let legs: [TravelMapRoadLeg]

    var roadLegCount: Int {
        legs.filter(\.isRoadRoute).count
    }

    var fallbackLegCount: Int {
        legs.filter { !$0.isRoadRoute }.count
    }

    var totalDistanceMeters: Double {
        legs.compactMap { $0.isRoadRoute ? $0.distanceMeters : nil }.reduce(0, +)
    }

    var totalExpectedTravelTime: TimeInterval {
        legs.compactMap { $0.isRoadRoute ? $0.expectedTravelTime : nil }.reduce(0, +)
    }
}

/// Plans only the existing daily stop pairs. Locations, modes and the
/// decision about which stops qualify stay in `TravelMapRouteData`; this
/// type only talks to Apple's directions service and never mutates trip data.
@MainActor
enum TravelMapRoadPlanner {
    static func plan(routes: [TravelMapRoute]) async -> TravelMapRoadPlan {
        var legs: [TravelMapRoadLeg] = []

        for route in routes {
            guard route.coordinates.count >= 2 else { continue }
            for index in 0..<(route.coordinates.count - 1) {
                if Task.isCancelled {
                    return TravelMapRoadPlan(legs: legs)
                }

                let origin = route.coordinates[index]
                let destination = route.coordinates[index + 1]
                let legID = "\(route.id)#\(index)"

                do {
                    let road = try await drivingLeg(from: origin, to: destination)
                    legs.append(
                        TravelMapRoadLeg(
                            id: legID,
                            coordinates: road.coordinates,
                            isRoadRoute: true,
                            distanceMeters: road.distanceMeters,
                            expectedTravelTime: road.expectedTravelTime
                        )
                    )
                } catch {
                    // A missing road result must not hide the rest of the day
                    // or block the map. Keep a clearly marked endpoint sketch
                    // for this leg so the user can tell it was not planned.
                    legs.append(
                        TravelMapRoadLeg(
                            id: legID,
                            coordinates: [origin, destination],
                            isRoadRoute: false,
                            distanceMeters: nil,
                            expectedTravelTime: nil
                        )
                    )
                }
            }
        }

        return TravelMapRoadPlan(legs: legs)
    }

    private struct DrivingLeg {
        let coordinates: [CLLocationCoordinate2D]
        let distanceMeters: Double?
        let expectedTravelTime: TimeInterval?
    }

    private static func drivingLeg(
        from origin: CLLocationCoordinate2D,
        to destination: CLLocationCoordinate2D
    ) async throws -> DrivingLeg {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination))
        request.transportType = .automobile
        request.requestsAlternateRoutes = false

        let directions = MKDirections(request: request)
        let response = try await directions.calculate()
        guard let route = response.routes.first else {
            throw TravelMapRoadPlanningError.noRoute
        }

        let polyline = route.polyline
        guard polyline.pointCount >= 2 else {
            throw TravelMapRoadPlanningError.emptyGeometry
        }
        var coordinates = [CLLocationCoordinate2D](
            repeating: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            count: polyline.pointCount
        )
        polyline.getCoordinates(
            &coordinates,
            range: NSRange(location: 0, length: polyline.pointCount)
        )
        guard coordinates.allSatisfy({
            $0.latitude.isFinite
                && $0.longitude.isFinite
                && CLLocationCoordinate2DIsValid($0)
        }) else {
            throw TravelMapRoadPlanningError.invalidGeometry
        }

        let distance = route.distance.isFinite && route.distance >= 0
            ? route.distance
            : nil
        let travelTime = route.expectedTravelTime.isFinite && route.expectedTravelTime >= 0
            ? route.expectedTravelTime
            : nil
        return DrivingLeg(
            coordinates: coordinates,
            distanceMeters: distance,
            expectedTravelTime: travelTime
        )
    }
}

private enum TravelMapRoadPlanningError: Error {
    case noRoute
    case emptyGeometry
    case invalidGeometry
}
