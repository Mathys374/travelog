import SwiftUI
import CoreLocation
import UIKit

enum MapLauncher {
    @MainActor
    static func open(_ place: PlaceLocation) {
        guard place.isValidCoordinate else { return }
        var components = URLComponents(string: "https://uri.amap.com/marker")
        components?.queryItems = [
            URLQueryItem(name: "position", value: "\(place.longitude),\(place.latitude)"),
            URLQueryItem(name: "name", value: place.displayName),
            URLQueryItem(name: "coordinate", value: "gaode"),
            URLQueryItem(name: "callnative", value: "1")
        ]
        guard let url = components?.url else { return }
        UIApplication.shared.open(url)
    }
}

/// A compact circular pin used for map annotations. Its size and colour make
/// the selected place stand out without covering much of the map.
struct MapPinBadge: View {
    let symbol: String
    var tint: Color = Theme.accent
    var isSelected: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(tint)
                Image(systemName: symbol)
                    .font(.system(size: isSelected ? 17 : 14, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: isSelected ? 42 : 34, height: isSelected ? 42 : 34)
            .overlay(Circle().stroke(Color.white, lineWidth: 3))
            .shadow(color: Color.black.opacity(0.22), radius: 4, x: 0, y: 2)

            Image(systemName: "triangle.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
                .rotationEffect(.degrees(180))
                .offset(y: -2)
                .shadow(color: Color.black.opacity(0.16), radius: 2, x: 0, y: 2)
        }
        .frame(width: 48, height: 54, alignment: .bottom)
        .scaleEffect(isSelected ? 1.06 : 1.0)
        .animation(.spring(response: 0.28, dampingFraction: 0.72), value: isSelected)
        .accessibilityHidden(true)
    }
}

// MARK: - Read-only map cards and preview

struct PlaceStaticMapView: View {
    let place: PlaceLocation
    var height: CGFloat = 138

    var body: some View {
        AMapOverview(
            markers: [
                TravelMapMarker(
                    id: "place.card",
                    coordinate: place.coordinate,
                    symbol: "mappin",
                    tint: UIColor(Theme.accent),
                    isSelected: true
                )
            ],
            polylines: [],
            viewport: TravelMapViewport(
                center: place.coordinate,
                latitudeDelta: 0.012,
                longitudeDelta: 0.012
            ),
            mode: .standard,
            showsUserLocation: false,
            allowsInteraction: false,
            onSelectMarker: { _ in },
            onMapTap: nil,
            focusZoomLevel: 15
        )
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.separator, lineWidth: 1)
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { AMapRuntime.configure() }
    }
}

struct PlacePreviewView: View {
    @Environment(\.dismiss) private var dismiss
    let place: PlaceLocation
    @State private var viewport: TravelMapViewport

    init(place: PlaceLocation) {
        self.place = place
        _viewport = State(
            initialValue: TravelMapViewport(
                center: place.coordinate,
                latitudeDelta: 0.018,
                longitudeDelta: 0.018
            )
        )
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                AMapOverview(
                    markers: [
                        TravelMapMarker(
                            id: "place.preview",
                            coordinate: place.coordinate,
                            symbol: "mappin",
                            tint: UIColor(Theme.accent),
                            isSelected: true
                        )
                    ],
                    polylines: [],
                    viewport: viewport,
                    mode: .standard,
                    showsUserLocation: false,
                    allowsInteraction: true,
                    onSelectMarker: { _ in },
                    onMapTap: nil,
                    focusZoomLevel: 15.2
                )
                .ignoresSafeArea(edges: .bottom)

                VStack(alignment: .leading, spacing: 9) {
                    Text(place.displayName)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Text(place.displayAddress)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(place.coordinateText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                    Button {
                        MapLauncher.open(place)
                    } label: {
                        Label("在高德地图中打开", systemImage: "map")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                .padding(16)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: Theme.sheetRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.sheetRadius, style: .continuous)
                        .stroke(Theme.separator.opacity(0.85), lineWidth: 1)
                )
                .padding(Theme.pagePadding)
            }
            .background(Theme.background.ignoresSafeArea())
            .onAppear { AMapRuntime.configure() }
            .navigationTitle("地图位置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

/// A read-only location card used in the journal, itinerary and reservation
/// detail screens. It shows the pinned area first through the AMap tile view;
/// opening a place in the full map app uses AMap's URL scheme.
struct PlaceDetailCard: View {
    let place: PlaceLocation
    var tint: Color = Theme.accent

    @State private var showPreview = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                IconBadge(systemName: "mappin.circle.fill", tint: tint, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text(place.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(place.displayAddress)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            PlaceStaticMapView(place: place)

            HStack(spacing: 12) {
                Button {
                    showPreview = true
                } label: {
                    Label("查看地图", systemImage: "map")
                }
                Spacer()
                Button {
                    MapLauncher.open(place)
                } label: {
                    Label("高德地图", systemImage: "arrow.up.right.square")
                }
            }
            .font(.footnote.weight(.semibold))
            .buttonStyle(.borderless)
            .foregroundStyle(Theme.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 14)
        .sheet(isPresented: $showPreview) {
            PlacePreviewView(place: place)
                .presentationDragIndicator(.visible)
        }
    }
}

// MARK: - Reusable form field

/// A location text field plus optional coordinate association. Editors keep
/// using their original `locationName` property, while this field adds the map
/// picker and clears a stale coordinate when the user types a different name.
struct PlaceLocationField: View {
    let placeholder: String
    @Binding var locationName: String
    @Binding var placeLocation: PlaceLocation?
    let suggestedCenter: CLLocationCoordinate2D?

    @State private var showPicker = false

    init(
        placeholder: String,
        locationName: Binding<String>,
        placeLocation: Binding<PlaceLocation?>,
        suggestedCenter: CLLocationCoordinate2D? = nil
    ) {
        self.placeholder = placeholder
        self._locationName = locationName
        self._placeLocation = placeLocation
        self.suggestedCenter = suggestedCenter
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(placeholder, text: $locationName)

            if let place = placeLocation, place.isValidCoordinate {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "mappin.circle.fill")
                        .foregroundStyle(Theme.accent)
                        .padding(.top, 1)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.displayName)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(place.displayAddress)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.surfaceAlt)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                HStack(spacing: 12) {
                    Button {
                        showPicker = true
                    } label: {
                        Label("更换地点", systemImage: "mappin.and.ellipse")
                    }
                    Spacer()
                    Button(role: .destructive) {
                        placeLocation = nil
                    } label: {
                        Label("移除地图位置", systemImage: "xmark.circle")
                    }
                }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.borderless)
                .foregroundStyle(Theme.primary)

                Text("已关联地图坐标。修改上方地点名称会清除坐标，重新选点即可更新。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Button {
                    showPicker = true
                } label: {
                    Label("在地图中选点 / 搜索地点", systemImage: "mappin.and.ellipse")
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderless)
                .foregroundStyle(Theme.primary)
            }
        }
        .onChange(of: locationName) { _, newValue in
            guard let place = placeLocation else { return }
            if newValue.trimmed != place.displayName {
                placeLocation = nil
            }
        }
        .sheet(isPresented: $showPicker) {
            LocationPickerView(
                initialPlace: placeLocation,
                suggestedCenter: suggestedCenter
            ) { selected in
                placeLocation = selected
                locationName = selected.displayName
            }
            .presentationDragIndicator(.visible)
        }
    }
}
