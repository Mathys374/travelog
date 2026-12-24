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
    }

    /// Returns one three-point "V" per chevron, each pointing along the route.
    /// The spacing follows the total length so the fitted route gets about the
    /// same visual cadence from a short walk to a long cross-city path.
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
        for (start, end) in zip(points, points.dropFirst()) {
            let dx = end.x - start.x
            let dy = end.y - start.y
            let length = hypot(dx, dy)
            // Ignore repeated and numerically noisy coordinates.
            if length.isFinite, length > 0.05 {
                segments.append(Segment(start: start, end: end, length: length))
            }
        }
        let total = segments.reduce(0.0) { $0 + $1.length }
        guard total.isFinite, total > 1 else { return [] }

        let spacing = max(36.0, total / 30.0)
        let chevronLength = spacing * 0.66
        let halfWidth = spacing * 0.40
        var arrows: [[CLLocationCoordinate2D]] = []
        var passed = 0.0
        var nextCenter = spacing * 0.55

        func coordinate(_ point: Point) -> CLLocationCoordinate2D {
            CLLocationCoordinate2D(
                latitude: origin.latitude + point.y / metersPerLatitude,
                longitude: origin.longitude + point.x / metersPerLongitude
            )
        }

        for segment in segments {
            let segmentEnd = passed + segment.length
            while nextCenter + chevronLength / 2 <= total, nextCenter <= segmentEnd {
                let dx = segment.end.x - segment.start.x
                let dy = segment.end.y - segment.start.y
                let ux = dx / segment.length
                let uy = dy / segment.length
                let nx = -uy
                let ny = ux
                let advance = nextCenter - passed
                let center = Point(
                    x: segment.start.x + ux * advance,
                    y: segment.start.y + uy * advance
                )
                let tip = Point(
                    x: center.x + ux * chevronLength / 2,
                    y: center.y + uy * chevronLength / 2
                )
                let back = Point(
                    x: center.x - ux * chevronLength / 2,
                    y: center.y - uy * chevronLength / 2
                )
                let left = Point(x: back.x + nx * halfWidth, y: back.y + ny * halfWidth)
                let right = Point(x: back.x - nx * halfWidth, y: back.y - ny * halfWidth)
                arrows.append([coordinate(left), coordinate(tip), coordinate(right)])
                nextCenter += spacing
                guard arrows.count < 96 else { return arrows }
            }
            passed = segmentEnd
        }
        return arrows
    }
}
