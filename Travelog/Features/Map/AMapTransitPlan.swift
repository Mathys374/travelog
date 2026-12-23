import Foundation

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
    }

    let steps: [Step]
    let costYuan: Double?
    let totalWalkingDistanceMeters: Double?
    let isNightService: Bool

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
