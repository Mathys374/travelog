import Foundation
import CoreLocation

/// The drawable part of one public-transit step. Walking is drawn separately
/// from rides so the map can match the itinerary: dense blue chevrons for
/// walking and a solid blue line for buses, metro, rail and taxi segments.
/// Ride tracks retain their stop names so the map can label boarding and
/// alighting points without guessing where a coordinate belongs in the plan.
struct AMapTransitTrack {
    let kind: AMapTransitPlan.Step.Kind
    let coordinates: [CLLocationCoordinate2D]
    var boardingStop: String? = nil
    var alightingStop: String? = nil
}

/// One complete alternative returned by AMap. A response commonly contains
/// several options for the same origin/destination pair; each option needs its
/// own geometry and itinerary so switching the chosen card also switches the
/// blue/grey lines drawn on the map.
struct AMapTransitOption {
    let id: Int
    let plan: AMapTransitPlan
    let coordinates: [CLLocationCoordinate2D]
    let tracks: [AMapTransitTrack]
}

/// Presentation-safe transit directions derived from one AMapTransit option.
/// The route result owns plain values, so neither the planner nor the views
/// have to depend on a particular AMap SDK model.
struct AMapTransitPlan: Equatable {
    struct Step: Identifiable, Equatable {
        enum Kind: String, Equatable {
            case walking
            case bus
            case metro
            case railway
            case taxi

            var isRide: Bool {
                switch self {
                case .bus, .metro, .railway, .taxi: return true
                case .walking: return false
                }
            }

            var symbol: String {
                switch self {
                case .walking: return "figure.walk"
                case .bus: return "bus.fill"
                case .metro: return "tram.fill"
                case .railway: return "train.side.front.car"
                case .taxi: return "car.fill"
                }
            }
        }

        let id: Int
        let kind: Kind
        let title: String
        let detail: String?
        let durationSeconds: TimeInterval?
        let distanceMeters: Double?

        /// Terminal station for a bus/metro line, used for the "往…方向" label.
        let direction: String?
        let boardingStop: String?
        let alightingStop: String?
        /// Only the stops between boarding and alighting, never the endpoints.
        let viaStopNames: [String]
        /// AMap's `viaNum`, i.e. how many stops the traveller rides.
        let stopCount: Int?
        let serviceHours: String?
    }

    let steps: [Step]
    let costYuan: Double?
    let totalWalkingDistanceMeters: Double?
    let isNightService: Bool
    let totalDurationSeconds: TimeInterval?
    let totalDistanceMeters: Double?

    var rideSteps: [Step] {
        steps.filter { $0.kind.isRide }
    }

    var lineNames: [String] {
        rideSteps.map(\.title)
    }

    /// Names of the lines to take, in travel order, for a compact summary.
    var headline: String {
        let names = lineNames
        guard !names.isEmpty else { return "公共交通方案" }
        return names.joined(separator: " → ")
    }

    var transferCount: Int {
        max(rideSteps.count - 1, 0)
    }

    var transferSummary: String {
        if rideSteps.isEmpty { return "步行方案" }
        return rideSteps.count == 1 ? "直达" : "换乘 \(transferCount) 次"
    }
}
