import SwiftUI
import UIKit
import CoreLocation
import MAMapKit

/// Plain value types keep the SwiftUI map layer independent from MapKit.
struct TravelMapViewport: Equatable {
    var center: CLLocationCoordinate2D
    var latitudeDelta: CLLocationDegrees
    var longitudeDelta: CLLocationDegrees

    static func == (lhs: TravelMapViewport, rhs: TravelMapViewport) -> Bool {
        abs(lhs.center.latitude - rhs.center.latitude) < 0.000001
            && abs(lhs.center.longitude - rhs.center.longitude) < 0.000001
            && abs(lhs.latitudeDelta - rhs.latitudeDelta) < 0.000001
            && abs(lhs.longitudeDelta - rhs.longitudeDelta) < 0.000001
    }

    static func around(
        _ coordinates: [CLLocationCoordinate2D],
        fallback: CLLocationCoordinate2D
    ) -> TravelMapViewport {
        let valid = coordinates.filter(CLLocationCoordinate2DIsValid)
        guard let first = valid.first else {
            return TravelMapViewport(center: fallback, latitudeDelta: 0.35, longitudeDelta: 0.35)
        }
        var minLat = first.latitude
        var maxLat = first.latitude
        var minLon = first.longitude
        var maxLon = first.longitude
        for coordinate in valid.dropFirst() {
            minLat = min(minLat, coordinate.latitude)
            maxLat = max(maxLat, coordinate.latitude)
            minLon = min(minLon, coordinate.longitude)
            maxLon = max(maxLon, coordinate.longitude)
        }
        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLon + maxLon) / 2
        )
        return TravelMapViewport(
            center: center,
            latitudeDelta: max(0.02, (maxLat - minLat) * 1.45 + 0.02),
            longitudeDelta: max(0.02, (maxLon - minLon) * 1.45 + 0.02)
        )
    }
}

struct TravelMapMarker: Identifiable {
    let id: String
    let coordinate: CLLocationCoordinate2D
    let symbol: String
    let tint: UIColor
    let isSelected: Bool
    /// When present, draw this short text in a solid wayfinding badge instead
    /// of the usual white SF-symbol pin (for example 起 / 终 / 上 / 下).
    var badge: String? = nil
    /// Bus/metro stop name for an 上 or 下 wayfinding badge. It is shown as a
    /// black caption beside the badge only after the map is zoomed in far
    /// enough for station names to be useful without covering the overview.
    var stationName: String? = nil
}

struct TravelMapPolylineStyle: Identifiable {
    let id: String
    let coordinates: [CLLocationCoordinate2D]
    let color: UIColor
    let width: CGFloat
    let isDashed: Bool
}

/// Offline fallback behind the map. It also keeps the screen readable while
/// an empty API key or a tiles/network error prevents map rendering.
struct TravelMapBackdrop: View {
    let tint: Color

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [tint.opacity(0.18), Color(red: 0.93, green: 0.94, blue: 0.90)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Canvas { context, size in
                var path = Path()
                for index in 0..<8 {
                    let y = size.height * CGFloat(index + 1) / 9
                    path.move(to: CGPoint(x: 0, y: y + 16))
                    path.addCurve(
                        to: CGPoint(x: size.width, y: y - 8),
                        control1: CGPoint(x: size.width * 0.30, y: y - 18),
                        control2: CGPoint(x: size.width * 0.68, y: y + 18)
                    )
                }
                context.stroke(path, with: .color(tint.opacity(0.13)), lineWidth: 1)
            }
        }
        .accessibilityHidden(true)
    }
}

private final class TravelogMapAnnotation: MAPointAnnotation {
    var marker: TravelMapMarker?
}

/// AMap is used exclusively for map rendering here. No network call happens
/// until the map screen is on the hierarchy and the Map SDK requests tiles.
struct AMapOverview: UIViewRepresentable {
    var markers: [TravelMapMarker]
    var polylines: [TravelMapPolylineStyle]
    var viewport: TravelMapViewport
    var mode: TravelMapDisplayMode
    var showsUserLocation: Bool
    var allowsInteraction: Bool
    var onSelectMarker: (String) -> Void
    var onMapTap: ((CLLocationCoordinate2D) -> Void)?
    /// Fixed zoom is useful for small place previews: fitting equal latitude
    /// and longitude spans to a wide, short card zooms out too far.
    var focusZoomLevel: CGFloat? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MAMapView {
        AMapRuntime.configure()
        let mapView = MAMapView(frame: .zero)
        mapView.delegate = context.coordinator
        mapView.showsCompass = true
        mapView.showsScale = true
        mapView.isZoomEnabled = allowsInteraction
        mapView.isScrollEnabled = allowsInteraction
        mapView.isRotateEnabled = allowsInteraction
        mapView.showsUserLocation = showsUserLocation
        context.coordinator.onMapTap = onMapTap
        context.coordinator.applyMode(mode, to: mapView)
        context.coordinator.applyViewportIfNeeded(viewport, to: mapView, animated: false)
        context.coordinator.syncAnnotations(markers, on: mapView)
        context.coordinator.syncPolylines(polylines, on: mapView)
        return mapView
    }

    func updateUIView(_ mapView: MAMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        coordinator.onMapTap = onMapTap
        coordinator.applyMode(mode, to: mapView)
        mapView.showsUserLocation = showsUserLocation
        mapView.isZoomEnabled = allowsInteraction
        mapView.isScrollEnabled = allowsInteraction
        mapView.isRotateEnabled = allowsInteraction
        coordinator.syncAnnotations(markers, on: mapView)
        coordinator.syncPolylines(polylines, on: mapView)
        coordinator.applyViewportIfNeeded(viewport, to: mapView, animated: true)
        coordinator.refreshStationLabels(in: mapView)
    }

    final class Coordinator: NSObject, MAMapViewDelegate {
        var parent: AMapOverview
        var onMapTap: ((CLLocationCoordinate2D) -> Void)?
        private var markerSignature = ""
        private var polylineSignature = ""
        private var lastViewport: TravelMapViewport?
        private var lastFocusZoomLevel: CGFloat?
        private var viewportRevision = 0
        private var loadedViewportRevision = -1
        private var ourAnnotations: [TravelogMapAnnotation] = []
        private var ourOverlays: [MAPolyline] = []
        private var stationViews: [ObjectIdentifier: MAAnnotationView] = [:]
        private static let stationLabelTag = 74_131
        private static let stationLabelZoomLevel: CGFloat = 17.0

        init(_ parent: AMapOverview) {
            self.parent = parent
        }

        func applyMode(_ mode: TravelMapDisplayMode, to mapView: MAMapView) {
            switch mode {
            case .standard:
                mapView.mapType = .standard
                mapView.isShowTraffic = false
            case .satellite:
                mapView.mapType = .satellite
                mapView.isShowTraffic = false
            case .traffic:
                mapView.mapType = .standard
                mapView.isShowTraffic = true
            }
        }

        func applyViewportIfNeeded(
            _ viewport: TravelMapViewport,
            to mapView: MAMapView,
            animated: Bool
        ) {
            let focusZoomLevel = parent.focusZoomLevel
            let zoomChanged: Bool
            if let oldZoom = lastFocusZoomLevel, let focusZoomLevel {
                zoomChanged = abs(oldZoom - focusZoomLevel) > 0.00001
            } else {
                zoomChanged = (lastFocusZoomLevel != nil) != (focusZoomLevel != nil)
            }
            if !zoomChanged, let last = lastViewport,
               abs(last.center.latitude - viewport.center.latitude) < 0.00001,
               abs(last.center.longitude - viewport.center.longitude) < 0.00001,
               abs(last.latitudeDelta - viewport.latitudeDelta) < 0.00001,
               abs(last.longitudeDelta - viewport.longitudeDelta) < 0.00001 {
                return
            }
            lastViewport = viewport
            lastFocusZoomLevel = focusZoomLevel
            viewportRevision += 1
            loadedViewportRevision = -1
            let revision = viewportRevision
            applyViewport(viewport, zoomLevel: focusZoomLevel, to: mapView, animated: animated)
            // In makeUIView the view still has a zero frame and AMap may drop
            // that first camera update. Reapply once layout has produced a
            // real size, and again when the map first finishes loading.
            reapplyViewportWhenReady(
                viewport,
                zoomLevel: focusZoomLevel,
                to: mapView,
                revision: revision,
                attempt: 0
            )
        }

        private func applyViewport(
            _ viewport: TravelMapViewport,
            zoomLevel: CGFloat?,
            to mapView: MAMapView,
            animated: Bool
        ) {
            let center = CLLocationCoordinate2D(
                latitude: viewport.center.latitude,
                longitude: viewport.center.longitude
            )
            if let zoomLevel {
                mapView.setCenter(center, animated: false)
                mapView.setZoomLevel(zoomLevel, animated: false)
                return
            }
            let region = MACoordinateRegion(
                center: center,
                span: MACoordinateSpan(
                    latitudeDelta: viewport.latitudeDelta,
                    longitudeDelta: viewport.longitudeDelta
                )
            )
            mapView.setRegion(region, animated: animated)
        }

        private func reapplyViewportWhenReady(
            _ viewport: TravelMapViewport,
            zoomLevel: CGFloat?,
            to mapView: MAMapView,
            revision: Int,
            attempt: Int
        ) {
            guard viewportRevision == revision else { return }
            let ready = mapView.bounds.width > 1 && mapView.bounds.height > 1
            if ready {
                applyViewport(viewport, zoomLevel: zoomLevel, to: mapView, animated: false)
                return
            }
            guard attempt < 20 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self, weak mapView] in
                guard let self, let mapView, self.viewportRevision == revision else { return }
                self.reapplyViewportWhenReady(
                    viewport,
                    zoomLevel: zoomLevel,
                    to: mapView,
                    revision: revision,
                    attempt: attempt + 1
                )
            }
        }

        func mapViewDidFinishLoadingMap(_ mapView: MAMapView!) {
            guard let mapView, mapView.bounds.width > 1, mapView.bounds.height > 1,
                  let viewport = lastViewport, loadedViewportRevision != viewportRevision else { return }
            loadedViewportRevision = viewportRevision
            applyViewport(viewport, zoomLevel: lastFocusZoomLevel, to: mapView, animated: false)
            refreshStationLabels(in: mapView)
        }

        func syncAnnotations(_ markers: [TravelMapMarker], on mapView: MAMapView) {
            let signature = markers.map {
                "\($0.id)|\($0.coordinate.latitude)|\($0.coordinate.longitude)|\($0.symbol)|\($0.isSelected)|\($0.badge ?? "")|\($0.stationName ?? "")"
            }.joined(separator: "||")
            guard signature != markerSignature else { return }
            markerSignature = signature
            if !ourAnnotations.isEmpty {
                stationViews.removeAll()
                mapView.removeAnnotations(ourAnnotations)
                ourAnnotations.removeAll()
            }
            let annotations: [TravelogMapAnnotation] = markers.map { marker in
                let annotation = TravelogMapAnnotation()
                annotation.coordinate = marker.coordinate
                annotation.title = marker.symbol
                annotation.marker = marker
                return annotation
            }
            ourAnnotations = annotations
            if !annotations.isEmpty { mapView.addAnnotations(annotations) }
        }

        func syncPolylines(_ polylines: [TravelMapPolylineStyle], on mapView: MAMapView) {
            let signature = polylines.map { style -> String in
                let trace = style.coordinates
                    .map { "\($0.latitude),\($0.longitude)" }
                    .joined(separator: ";")
                return "\(style.id)|\(style.width)|\(style.isDashed)|\(style.color.description)|\(trace)"
            }.joined(separator: "||")
            guard signature != polylineSignature else { return }
            polylineSignature = signature
            if !ourOverlays.isEmpty {
                mapView.removeOverlays(ourOverlays)
                ourOverlays.removeAll()
            }
            for style in polylines where style.coordinates.count >= 2 {
                var coordinates = style.coordinates
                if let line = MAPolyline(coordinates: &coordinates, count: UInt(coordinates.count)) {
                    ourOverlays.append(line)
                }
            }
            if !ourOverlays.isEmpty { mapView.addOverlays(ourOverlays) }
        }

        func mapView(_ mapView: MAMapView!, viewFor annotation: MAAnnotation!) -> MAAnnotationView? {
            guard let markerAnnotation = annotation as? TravelogMapAnnotation,
                  let marker = markerAnnotation.marker else { return nil }
            let identifier = "travelog.marker"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier)
                ?? MAAnnotationView(annotation: annotation, reuseIdentifier: identifier)!
            view.annotation = annotation
            view.image = Self.markerImage(
                symbol: marker.symbol,
                tint: marker.tint,
                selected: marker.isSelected,
                badge: marker.badge
            )
            view.centerOffset = .zero
            view.canShowCallout = false
            view.clipsToBounds = false
            configureStationLabel(
                on: view,
                marker: marker,
                revealed: stationLabelsAreRevealed(in: mapView)
            )
            stationViews[ObjectIdentifier(markerAnnotation)] = view
            return view
        }

        /// MAAnnotationView is reused for every pin. Keep a tagged caption on
        /// the view, clear it for ordinary pins, and position it directly below
        /// the 上 / 下 badge. Text stays black and gains a white halo so it
        /// remains legible over roads, parks and labels on the basemap.
        @discardableResult
        private func configureStationLabel(
            on view: MAAnnotationView,
            marker: TravelMapMarker,
            revealed: Bool
        ) -> UILabel {
            let label: UILabel
            if let existing = view.viewWithTag(Self.stationLabelTag) as? UILabel {
                label = existing
            } else {
                let created = UILabel()
                created.tag = Self.stationLabelTag
                created.backgroundColor = .clear
                created.numberOfLines = 1
                created.lineBreakMode = .byTruncatingTail
                created.textAlignment = .center
                created.isUserInteractionEnabled = false
                created.layer.shadowColor = UIColor.white.cgColor
                created.layer.shadowOpacity = 1
                created.layer.shadowRadius = 2.5
                created.layer.shadowOffset = .zero
                view.addSubview(created)
                label = created
            }
            guard let stationName = marker.stationName?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                !stationName.isEmpty
            else {
                label.text = nil
                label.isHidden = true
                return label
            }
            let font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
            label.font = font
            label.textColor = .black
            label.text = stationName
            let side: CGFloat = marker.badge == nil
                ? (marker.isSelected ? 44 : 34)
                : (marker.isSelected ? 38 : 34)
            let naturalWidth = (stationName as NSString)
                .size(withAttributes: [.font: font]).width
            let width = min(ceil(naturalWidth) + 2, 220)
            let height = ceil(font.lineHeight) + 2
            label.frame = CGRect(
                x: (side - width) / 2,
                y: side / 2 + 6,
                width: width,
                height: height
            )
            view.bringSubviewToFront(label)
            label.isHidden = !revealed
            return label
        }

        private func stationLabelsAreRevealed(in mapView: MAMapView) -> Bool {
            mapView.zoomLevel >= Self.stationLabelZoomLevel
        }

        func refreshStationLabels(in mapView: MAMapView) {
            let revealed = stationLabelsAreRevealed(in: mapView)
            for view in stationViews.values {
                guard let annotation = view.annotation as? TravelogMapAnnotation,
                      let marker = annotation.marker else { continue }
                configureStationLabel(on: view, marker: marker, revealed: revealed)
            }
        }

        func mapView(_ mapView: MAMapView!, regionDidChangeAnimated animated: Bool) {
            refreshStationLabels(in: mapView)
        }

        func mapView(_ mapView: MAMapView!, rendererFor overlay: MAOverlay!) -> MAOverlayRenderer! {
            guard let polyline = overlay as? MAPolyline,
                  let index = ourOverlays.firstIndex(where: { $0 === polyline }) else {
                return nil
            }
            let matching = parent.polylines.filter { $0.coordinates.count >= 2 }
            let style = index < matching.count ? matching[index] : nil
            // AMapKit headers do not declare nullability for this initializer.
            // Make the optional type explicit so it is safe under either import.
            let renderer: MAPolylineRenderer? = MAPolylineRenderer(polyline: polyline)
            renderer?.strokeColor = style?.color ?? .systemTeal
            renderer?.lineWidth = style?.width ?? 4
            renderer?.lineJoinType = kMALineJoinRound
            renderer?.lineCapType = kMALineCapRound
            if style?.isDashed == true {
                renderer?.lineDashType = kMALineDashTypeSquare
            }
            return renderer
        }

        func mapView(_ mapView: MAMapView!, didSelect view: MAAnnotationView!) {
            guard let markerAnnotation = view.annotation as? TravelogMapAnnotation,
                  let marker = markerAnnotation.marker else { return }
            parent.onSelectMarker(marker.id)
            mapView.deselectAnnotation(view.annotation, animated: false)
        }

        func mapView(_ mapView: MAMapView!, didSingleTappedAt coordinate: CLLocationCoordinate2D) {
            onMapTap?(coordinate)
        }

        private static func markerImage(
            symbol: String,
            tint: UIColor,
            selected: Bool,
            badge: String? = nil
        ) -> UIImage? {
            let side: CGFloat = badge == nil ? (selected ? 44 : 34) : (selected ? 38 : 34)
            let size = CGSize(width: side, height: side)
            let renderer = UIGraphicsImageRenderer(size: size)
            return renderer.image { _ in
                if let badge, !badge.isEmpty {
                    let circle = UIBezierPath(ovalIn: CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2))
                    tint.setFill()
                    circle.fill()
                    UIColor.white.setStroke()
                    circle.lineWidth = 2.5
                    circle.stroke()
                    let attributes: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: selected ? 18 : 17, weight: .heavy),
                        .foregroundColor: UIColor.white
                    ]
                    let text = badge as NSString
                    let textSize = text.size(withAttributes: attributes)
                    text.draw(
                        at: CGPoint(x: (side - textSize.width) / 2, y: (side - textSize.height) / 2),
                        withAttributes: attributes
                    )
                    return
                }
                let background = UIBezierPath(ovalIn: CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2))
                (selected ? UIColor.systemYellow : UIColor.white).setFill()
                background.fill()
                tint.withAlphaComponent(selected ? 0.52 : 0.26).setStroke()
                background.lineWidth = selected ? 3 : 1.5
                background.stroke()
                let configuration = UIImage.SymbolConfiguration(
                    pointSize: selected ? 20 : 15,
                    weight: .semibold
                )
                guard let glyph = UIImage(systemName: symbol, withConfiguration: configuration)?
                    .withTintColor(tint, renderingMode: .alwaysOriginal) else { return }
                let glyphSize = glyph.size
                glyph.draw(in: CGRect(
                    x: (side - glyphSize.width) / 2,
                    y: (side - glyphSize.height) / 2,
                    width: glyphSize.width,
                    height: glyphSize.height
                ))
            }
        }
    }
}
