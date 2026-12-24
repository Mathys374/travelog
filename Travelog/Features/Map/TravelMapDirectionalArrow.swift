import Foundation
import CoreLocation

/// Small wayfinding chevrons for walking stretches. AMapKit's arrow-line style
/// is a 3-D extruded ribbon; drawing our own polyline chevrons keeps them blue
/// at every zoom level and avoids the pale side faces of that effect.
enum TravelMapDirectionalArrow {
    private struct Point {
        var x: Double
        var y: Double
    }

    private struct Segment {
        var start: Point
        var end: Point
        var length: Double
        var startDistance: Double
    }

    /// Returns one three-point "V" per chevron, each pointing along the route.
    /// Centers are sampled by distance along the complete polyline (not once
    /// per source segment), so arrows keep the same small footprint and do not
    /// vanish at bends between two short walking steps.
    static func chevrons(along coordinates: [CLLocationCoordinate2D]) -> [[CLLocationCoordinate2D]] {
        let valid = coordinates.filter { coordinate in
            coordinate.latitude.isFinite && coordinate.longitude.isFinite
                && CLLocationCoordinate2DIsValid(coordinate)
        }
        guard let origin = valid.first else { return [] }

        let metersPerLatitude = 111_320.0
        let metersPerLongitude = max(1.0, metersPerLatitude * cos(origin.latitude * .pi / 180))
        let points = valid.map { coordinate in
            Point(
                x: (coordinate.longitude - origin.longitude) * metersPerLongitude,
                y: (coordinate.latitude - origin.latitude) * metersPerLatitude
            )
        }

        var segments: [Segment] = []
        var travelled = 0.0
        for (start, end) in zip(points, points.dropFirst()) {
            let dx = end.x - start.x
            let dy = end.y - start.y
            let length = hypot(dx, dy)
            // Ignore repeated and numerically noisy coordinates.
            if length.isFinite, length > 0.05 {
                segments.append(
                    Segment(start: start, end: end, length: length, startDistance: travelled)
                )
                travelled += length
            }
        }
        let total = travelled
        guard total.isFinite, total > 1 else { return [] }

        // Match AMap's map-rendered walk guidance: a dense chain of compact,
        // fat blue chevrons rather than a handful of large road-sign arrows.
        // Twelve metres is the floor for street-scale walks; up to 80 arrows
        // are distributed evenly when a walking stretch is much longer.
        let nominalSpacing = max(12.0, total / 80.0)
        let spacing = min(nominalSpacing, max(total * 0.48, 1.0))
        let chevronLength = min(
            min(max(6.2, spacing * 0.68), 11.0),
            max(total * 0.42, 1.0)
        )
        let halfWidth = chevronLength * 0.44
        let extentForward = chevronLength * 0.54
        let extentBackward = chevronLength * 0.40
        var arrows: [[CLLocationCoordinate2D]] = []
        var centerDistance = spacing * 0.55

        func coordinate(_ point: Point) -> CLLocationCoordinate2D {
            CLLocationCoordinate2D(
                latitude: origin.latitude + point.y / metersPerLatitude,
                longitude: origin.longitude + point.x / metersPerLongitude
            )
        }

        func point(at distance: Double) -> Point? {
            let clamped = min(max(distance, 0), total)
            for (index, segment) in segments.enumerated() {
                let segmentEnd = segment.startDistance + segment.length
                guard clamped <= segmentEnd || index == segments.count - 1 else { continue }
                let ratio = min(max((clamped - segment.startDistance) / segment.length, 0), 1)
                return Point(
                    x: segment.start.x + (segment.end.x - segment.start.x) * ratio,
                    y: segment.start.y + (segment.end.y - segment.start.y) * ratio
                )
            }
            return nil
        }

        while centerDistance + extentForward <= total, arrows.count < 160 {
            guard let center = point(at: centerDistance),
                  let behind = point(at: centerDistance - chevronLength * 0.62),
                  let ahead = point(at: centerDistance + chevronLength * 0.48) else { break }
            let dx = ahead.x - behind.x
            let dy = ahead.y - behind.y
            let chord = hypot(dx, dy)
            if chord.isFinite, chord > 0.0001 {
                let ux = dx / chord
                let uy = dy / chord
                let nx = -uy
                let ny = ux
                let tip = Point(
                    x: center.x + ux * extentForward,
                    y: center.y + uy * extentForward
                )
                let back = Point(
                    x: center.x - ux * extentBackward,
                    y: center.y - uy * extentBackward
                )
                // A narrower V than 0.8.1 keeps its arms inside the road and
                // reads as a direction along the walk, rather than a lane.
                let left = Point(x: back.x + nx * halfWidth, y: back.y + ny * halfWidth)
                let right = Point(x: back.x - nx * halfWidth, y: back.y - ny * halfWidth)
                arrows.append([coordinate(left), coordinate(tip), coordinate(right)])
            }
            centerDistance += spacing
        }
        return arrows
    }
}
