import Foundation
import CoreLocation

/// The eligible, ordered stops of one day's itinerary. This is the input to
/// road planning; the displayed line is built by `TravelMapRoadPlanner`.
struct TravelMapRoute: Identifiable {
    let localDay: LocalDate
    let coordinates: [CLLocationCoordinate2D]
    /// Display names in the same order as `coordinates`, for route endpoints
    /// and boarding / alighting labels on the map.
    var stopNames: [String] = []

    var id: String { localDay.isoString }
}

/// Derives trip-map lines from the itinerary without storing derived data.
enum TravelMapRouteData {
    static func routes(forTrip trip: Trip, store: AppStore) -> [TravelMapRoute] {
        routes(forTripID: trip.id, in: store.itinerary(forTrip: trip.id))
    }

    /// Only live itinerary items with a real start time and a valid map
    /// location join a route. A day needs at least two such stops. Items are
    /// grouped by their own localDay and ordered by absolute start time so
    /// the order stays correct even when a trip crosses time zones.
    static func routes(
        forTripID tripID: UUID,
        in items: [ItineraryItem]
    ) -> [TravelMapRoute] {
        let stops: [RouteStop] = items.compactMap { item in
            guard item.tripID == tripID,
                  item.deletedAt == nil,
                  !item.isAllDay,
                  item.startAt != nil,
                  let place = item.placeLocation,
                  place.isValidCoordinate else { return nil }
            return RouteStop(item: item, coordinate: place.coordinate)
        }

        let stopsByDay = Dictionary(grouping: stops) { $0.item.localDay }
        return stopsByDay.keys.sorted().compactMap { day in
            guard let dayStops = stopsByDay[day], dayStops.count >= 2 else { return nil }
            let ordered = dayStops.sorted(by: stopComesBefore)
            return TravelMapRoute(
                localDay: day,
                coordinates: ordered.map { $0.coordinate },
                stopNames: ordered.map { stop in
                    let name = stop.item.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    return name.isEmpty ? "未命名地点" : name
                }
            )
        }
    }

    private struct RouteStop {
        let item: ItineraryItem
        let coordinate: CLLocationCoordinate2D
    }

    private static func stopComesBefore(_ lhs: RouteStop, _ rhs: RouteStop) -> Bool {
        guard let leftStart = lhs.item.startAt, let rightStart = rhs.item.startAt else {
            return lhs.item.id.uuidString < rhs.item.id.uuidString
        }
        if leftStart != rightStart { return leftStart < rightStart }
        if lhs.item.createdAt != rhs.item.createdAt {
            return lhs.item.createdAt < rhs.item.createdAt
        }
        return lhs.item.id.uuidString < rhs.item.id.uuidString
    }
}
