import Foundation
import CoreLocation

/// AMap's driving traffic levels for one TMC sub-segment. Driving responses
/// are snapshots from the moment of planning, not a live-updating feed.
enum AMapTrafficLevel: Int {
    case unknown = 0
    case smooth = 1
    case slow = 2
    case congested = 3
    case severe = 4
}

/// One coloured piece of a driving alternative. TMC statuses are returned by
/// AMap only for driving paths; absence of data stays visible as `.unknown`.
struct AMapTrafficSegment: Identifiable {
    let id: Int
    let coordinates: [CLLocationCoordinate2D]
    let distanceMeters: Double?
    let level: AMapTrafficLevel
}

/// A driving, walking or riding alternative from one leg. Public transit keeps
/// its richer `AMapTransitOption` representation with individual ride tracks.
struct AMapRouteOption: Identifiable {
    let id: Int
    let coordinates: [CLLocationCoordinate2D]
    let distanceMeters: Double
    let durationSeconds: Double
    let trafficSegments: [AMapTrafficSegment]

    var hasTrafficData: Bool { !trafficSegments.isEmpty }
}
