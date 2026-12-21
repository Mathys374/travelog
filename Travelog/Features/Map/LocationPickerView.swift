import SwiftUI
import MapKit
import CoreLocation
import Combine

// MARK: - System place lookup

/// Thin wrappers around Apple's local search and reverse geocoding. MapKit is
/// free on iOS and needs neither an API key nor a third-party account.
@MainActor
enum PlaceSearchService {
    private static let geocoder = CLGeocoder()

    static func search(query: String, near center: CLLocationCoordinate2D?) async throws -> [PlaceLocation] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if let center, CLLocationCoordinate2DIsValid(center) {
            request.region = MKCoordinateRegion(
                center: center,
                latitudinalMeters: 60_000,
                longitudinalMeters: 60_000
            )
        }
        let search = MKLocalSearch(request: request)
        let response = try await search.start()

        var places: [PlaceLocation] = []
        for item in response.mapItems {
            if let place = place(from: item) {
                places.append(place)
            }
            if places.count >= 12 { break }
        }
        return places
    }

    static func reverseGeocode(_ coordinate: CLLocationCoordinate2D) async throws -> PlaceLocation? {
        guard CLLocationCoordinate2DIsValid(coordinate) else { return nil }
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let placemarks = try await geocoder.reverseGeocodeLocation(
            location,
            preferredLocale: Locale(identifier: "zh_CN")
        )
        guard let placemark = placemarks.first else { return nil }
        return place(from: placemark, coordinate: coordinate)
    }

    /// Stops an in-flight lookup so rapid map taps do not pile up geocode
    /// requests (Apple rate-limits them). The next tap starts a fresh lookup.
    static func cancelReverseGeocode() {
        geocoder.cancelGeocode()
    }

    private static func place(from mapItem: MKMapItem) -> PlaceLocation? {
        let mark = mapItem.placemark
        let detailedAddress = address(from: mark)
        let itemName = mapItem.name?.trimmed ?? ""
        let markName = mark.name?.trimmed ?? ""
        let rawName = itemName.isEmpty ? markName : itemName
        let name = rawName.isEmpty ? (detailedAddress.isEmpty ? "地图上的地点" : detailedAddress) : rawName
        let address = detailedAddress == name ? "" : detailedAddress
        return makePlace(name: name, address: address, coordinate: mark.coordinate)
    }

    private static func place(from placemark: CLPlacemark, coordinate: CLLocationCoordinate2D) -> PlaceLocation? {
        let detailedAddress = address(from: placemark)
        let markName = placemark.name?.trimmed ?? ""
        let areaName = placemark.locality?.trimmed ?? placemark.administrativeArea?.trimmed ?? ""
        let rawName = markName.isEmpty ? areaName : markName
        let name = rawName.isEmpty ? (detailedAddress.isEmpty ? "地图上的地点" : detailedAddress) : rawName
        let address = detailedAddress == name ? "" : detailedAddress
        return makePlace(name: name, address: address, coordinate: coordinate)
    }

    private static func makePlace(name: String, address: String, coordinate: CLLocationCoordinate2D) -> PlaceLocation? {
        guard coordinate.latitude.isFinite, coordinate.longitude.isFinite, CLLocationCoordinate2DIsValid(coordinate) else {
            return nil
        }
        let place = PlaceLocation(
            name: name,
            address: address,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
        return place.isValidCoordinate ? place : nil
    }

    private static func address(from placemark: CLPlacemark) -> String {
        let components: [String?] = [
            placemark.country,
            placemark.administrativeArea,
            placemark.locality ?? placemark.subAdministrativeArea,
            placemark.subLocality,
            placemark.thoroughfare,
            placemark.subThoroughfare,
        ]
        var seen = Set<String>()
        var parts: [String] = []
        for component in components {
            let value = component?.trimmed ?? ""
            guard !value.isEmpty, seen.insert(value).inserted else { continue }
            parts.append(value)
        }
        return parts.joined(separator: " ")
    }
}

// MARK: - One-shot current location

/// Requests a single location fix only when the user taps the location button.
final class UserLocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var authorizationStatus: CLAuthorizationStatus
    @Published var location: CLLocation?
    @Published var errorMessage: String?
    @Published var isRequesting = false

    private let manager = CLLocationManager()
    private var pendingRequest = false

    override init() {
        authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func requestLocation() {
        errorMessage = nil
        guard CLLocationManager.locationServicesEnabled() else {
            isRequesting = false
            errorMessage = "定位服务未开启。请在系统设置中开启，或直接搜索、点按地图选点。"
            return
        }
        switch manager.authorizationStatus {
        case .notDetermined:
            pendingRequest = true
            isRequesting = true
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            isRequesting = true
            manager.requestLocation()
        case .denied, .restricted:
            isRequesting = false
            errorMessage = "定位权限未开启。仍可搜索地点，或直接点按地图选点。"
        @unknown default:
            isRequesting = false
            errorMessage = "暂时无法使用定位。仍可搜索地点，或直接点按地图选点。"
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        guard pendingRequest else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            pendingRequest = false
            isRequesting = true
            manager.requestLocation()
        case .denied, .restricted:
            pendingRequest = false
            isRequesting = false
            errorMessage = "定位权限未开启。仍可搜索地点，或直接点按地图选点。"
        case .notDetermined:
            break
        @unknown default:
            pendingRequest = false
            isRequesting = false
            errorMessage = "暂时无法使用定位。仍可搜索地点，或直接点按地图选点。"
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        isRequesting = false
        guard let latest = locations.last else {
            errorMessage = "暂时没有获取到当前位置，请稍后重试，或直接搜索、点按地图选点。"
            return
        }
        location = latest
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        isRequesting = false
        let code = (error as? CLError)?.code
        if code == .denied {
            errorMessage = "定位权限未开启。仍可搜索地点，或直接点按地图选点。"
        } else if code == .locationUnknown {
            errorMessage = "暂时没有获取到当前位置，请稍后重试，或直接搜索、点按地图选点。"
        } else {
            errorMessage = "无法获取当前位置。仍可搜索地点，或直接点按地图选点。"
        }
    }
}

// MARK: - Picker

/// Search Apple Maps or tap anywhere on the map to associate a coordinate with
/// an app record. No account, key, or network request happens until the user
/// opens this screen and searches, geocodes, or localizes.
struct LocationPickerView: View {
    @Environment(\.dismiss) private var dismiss

    let initialPlace: PlaceLocation?
    let onSelect: (PlaceLocation) -> Void

    @State private var cameraPosition: MapCameraPosition
    @State private var selectedCoordinate: CLLocationCoordinate2D?
    @State private var placeName: String
    @State private var placeAddress: String
    @State private var query = ""
    @State private var results: [PlaceLocation] = []
    @State private var isSearching = false
    @State private var searchMessage: String?
    @State private var isResolving = false
    @State private var reverseMessage: String?
    @State private var validationMessage: String?
    @State private var lookupToken = UUID()
    @State private var searchToken = UUID()
    @State private var searchTask: Task<Void, Never>?
    @State private var reverseTask: Task<Void, Never>?
    @State private var placeNameRevision = UUID()
    @State private var placeAddressRevision = UUID()
    @StateObject private var locationProvider = UserLocationProvider()
    @FocusState private var isSearchFieldFocused: Bool

    private let referenceCenter: CLLocationCoordinate2D

    init(
        initialPlace: PlaceLocation?,
        suggestedCenter: CLLocationCoordinate2D? = nil,
        onSelect: @escaping (PlaceLocation) -> Void
    ) {
        self.initialPlace = initialPlace
        self.onSelect = onSelect

        let validInitial: PlaceLocation? = {
            guard let initialPlace, initialPlace.isValidCoordinate else { return nil }
            return initialPlace
        }()
        let validSuggestion: CLLocationCoordinate2D? = {
            guard let suggestedCenter, CLLocationCoordinate2DIsValid(suggestedCenter) else { return nil }
            guard suggestedCenter.latitude.isFinite, suggestedCenter.longitude.isFinite else { return nil }
            return suggestedCenter
        }()
        let center = validInitial?.coordinate ?? validSuggestion ?? TravelMapGeometry.defaultCenter
        referenceCenter = center

        let span = validInitial == nil
            ? MKCoordinateSpan(latitudeDelta: 0.45, longitudeDelta: 0.45)
            : MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
        _cameraPosition = State(initialValue: .region(MKCoordinateRegion(center: center, span: span)))
        _selectedCoordinate = State(initialValue: validInitial?.coordinate)
        _placeName = State(initialValue: validInitial?.name ?? "")
        _placeAddress = State(initialValue: validInitial?.address ?? "")
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchBar
                searchFeedback
                mapArea
                selectionPanel
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("地图选点")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .onReceive(locationProvider.$location.compactMap { $0 }) { location in
                handleCurrentLocation(location)
            }
            .onDisappear {
                cancelPendingSearch()
                reverseTask?.cancel()
                lookupToken = UUID()
                isResolving = false
                PlaceSearchService.cancelReverseGeocode()
            }
            .alert("还不能使用这个地点", isPresented: validationPresented) {
                Button("好", role: .cancel) {}
            } message: {
                Text(validationMessage ?? "")
            }
        }
    }

    private var validationPresented: Binding<Bool> {
        Binding(
            get: { validationMessage != nil },
            set: { if !$0 { validationMessage = nil } }
        )
    }

    // Programmatic fills (search results, reverse geocoding) must not count
    // as manual edits. Only text typed through these bindings bumps a revision.
    private var placeNameBinding: Binding<String> {
        Binding(
            get: { placeName },
            set: { newValue in
                guard placeName != newValue else { return }
                placeName = newValue
                placeNameRevision = UUID()
            }
        )
    }

    private var placeAddressBinding: Binding<String> {
        Binding(
            get: { placeAddress },
            set: { newValue in
                guard placeAddress != newValue else { return }
                placeAddress = newValue
                placeAddressRevision = UUID()
            }
        )
    }

    // MARK: Search bar and result list

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
            TextField("搜索地点、景点或地址", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($isSearchFieldFocused)
                .onSubmit { beginSearch() }
                .onChange(of: query) { _, _ in
                    queryDidChange()
                }
            if !query.isEmpty {
                Button {
                    resetSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.textSecondary.opacity(0.7))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("清除搜索内容")
            }
            Button("搜索") { beginSearch() }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderless)
                .foregroundStyle(Theme.primary)
                .disabled(isSearching)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous)
                .stroke(Theme.separator, lineWidth: 1)
        )
        .padding(.horizontal, Theme.pagePadding)
        .padding(.vertical, 8)
        .background(Theme.background)
    }

    @ViewBuilder
    private var searchFeedback: some View {
        if isSearching {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("正在搜索地点…")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 8)
        } else if let searchMessage {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.circle")
                    .foregroundStyle(Theme.warning)
                Text(searchMessage)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.bottom, 8)
        } else if !results.isEmpty {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(results, id: \.self) { place in
                        Button {
                            applyCandidate(place)
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "mappin.and.ellipse")
                                    .foregroundStyle(Theme.accent)
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(place.displayName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                        .multilineTextAlignment(.leading)
                                    Text(place.displayAddress)
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.textSecondary.opacity(0.55))
                                    .padding(.top, 3)
                            }
                            .padding(.horizontal, Theme.pagePadding)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider()
                            .overlay(Theme.separator)
                            .padding(.leading, 42)
                    }
                }
            }
            .frame(maxHeight: 188)
            .background(Theme.surface)
        }
    }

    // MARK: Map

    private var mapArea: some View {
        ZStack {
            MapReader { proxy in
                Map(position: $cameraPosition, interactionModes: [.pan, .zoom]) {
                    if let coordinate = selectedCoordinate {
                        Annotation("已选位置", coordinate: coordinate, anchor: .bottom) {
                            MapPinBadge(symbol: "mappin", tint: Theme.accent, isSelected: true)
                        }
                    }
                }
                .mapStyle(.standard(elevation: .flat))
                .onTapGesture { screenPoint in
                    if let coordinate = proxy.convert(screenPoint, from: .local) {
                        chooseCoordinate(coordinate)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 8) {
                Text("点按地图任意位置选点")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Button {
                    locationProvider.requestLocation()
                } label: {
                    Label(
                        locationProvider.isRequesting ? "正在定位…" : "使用当前位置",
                        systemImage: "location.fill"
                    )
                    .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Theme.primary)
                .disabled(locationProvider.isRequesting)
                if let message = locationProvider.errorMessage {
                    Text(message)
                        .font(.caption2)
                        .foregroundStyle(Theme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 220, alignment: .leading)
                }
                if isResolving {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.mini)
                        Text("正在识别地点…")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .padding(10)
            .background(.thinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minHeight: 170)
    }

    // MARK: Bottom selection panel

    private var selectionPanel: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: selectedCoordinate == nil ? "mappin.slash" : "mappin.circle.fill")
                    .foregroundStyle(selectedCoordinate == nil ? Theme.textSecondary : Theme.accent)
                Text(selectedCoordinate == nil ? "尚未选择地点" : "已选择位置")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                if let coordinate = selectedCoordinate {
                    Text(coordinateText(coordinate))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }

            if selectedCoordinate != nil {
                TextField("地点名称", text: placeNameBinding)
                    .textFieldStyle(.roundedBorder)
                TextField("地址或补充说明（可选）", text: placeAddressBinding)
                    .textFieldStyle(.roundedBorder)
                if let reverseMessage {
                    Text(reverseMessage)
                        .font(.caption)
                        .foregroundStyle(Theme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 12) {
                    Button("清除") { clearSelection() }
                        .font(.subheadline.weight(.medium))
                        .buttonStyle(.borderless)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Button {
                        confirmSelection()
                    } label: {
                        Label("使用这个地点", systemImage: "checkmark")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(maxWidth: 190)
                }
            } else {
                Text("可以搜索地点，或直接在上方地图上点一下，把图钉放到正确的位置。")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(Theme.surface)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Theme.separator)
                .frame(height: 1)
        }
    }

    // MARK: Actions

    /// Invalidates any running search and restores the idle state. A task only
    /// publishes its outcome when it is still the latest request for the exact
    /// text in the field.
    private func cancelPendingSearch() {
        searchTask?.cancel()
        searchTask = nil
        searchToken = UUID()
        isSearching = false
    }

    private func queryDidChange() {
        cancelPendingSearch()
        results = []
        searchMessage = nil
    }

    private func resetSearch() {
        query = ""
        cancelPendingSearch()
        results = []
        searchMessage = nil
    }

    private func beginSearch() {
        let text = query.trimmed
        guard !text.isEmpty else {
            cancelPendingSearch()
            results = []
            searchMessage = "请输入地点名称、景点或地址。"
            return
        }
        isSearchFieldFocused = false
        cancelPendingSearch()
        results = []
        searchMessage = nil
        isSearching = true
        let token = UUID()
        searchToken = token
        searchTask = Task { @MainActor in
            await performSearch(text, token: token)
        }
    }

    @MainActor
    private func performSearch(_ text: String, token: UUID) async {
        do {
            let found = try await PlaceSearchService.search(
                query: text,
                near: selectedCoordinate ?? referenceCenter
            )
            guard !Task.isCancelled, searchToken == token, query.trimmed == text else { return }
            results = found
            isSearching = false
            searchMessage = found.isEmpty
                ? "没有找到匹配的地点。可以换个关键词，或直接点按地图选点。"
                : nil
        } catch {
            guard !Task.isCancelled, searchToken == token, query.trimmed == text else { return }
            isSearching = false
            searchMessage = "搜索没有完成，请检查网络后重试，或直接点按地图选点。"
        }
    }

    private func applyCandidate(_ place: PlaceLocation) {
        guard place.isValidCoordinate else { return }
        lookupToken = UUID()
        reverseTask?.cancel()
        PlaceSearchService.cancelReverseGeocode()
        isResolving = false
        reverseMessage = nil
        selectedCoordinate = place.coordinate
        placeName = place.name
        placeAddress = place.address
        results = []
        searchMessage = nil
        query = place.displayName
        isSearchFieldFocused = false
        centerCamera(on: place.coordinate, span: 0.03)
        Haptics.selection()
    }

    private func chooseCoordinate(_ coordinate: CLLocationCoordinate2D) {
        guard coordinate.latitude.isFinite, coordinate.longitude.isFinite,
              CLLocationCoordinate2DIsValid(coordinate) else { return }
        lookupToken = UUID()
        let token = lookupToken
        let nameRevisionAtRequest = placeNameRevision
        let addressRevisionAtRequest = placeAddressRevision
        selectedCoordinate = coordinate
        reverseTask?.cancel()
        PlaceSearchService.cancelReverseGeocode()
        reverseMessage = nil
        validationMessage = nil
        placeName = ""
        placeAddress = ""
        isResolving = true
        centerCamera(on: coordinate, span: 0.03)
        Haptics.selection()

        reverseTask = Task { @MainActor in
            do {
                let resolved = try await PlaceSearchService.reverseGeocode(coordinate)
                guard !Task.isCancelled, lookupToken == token else { return }
                isResolving = false
                let nameWasEdited = placeNameRevision != nameRevisionAtRequest
                let addressWasEdited = placeAddressRevision != addressRevisionAtRequest
                if let resolved, resolved.isValidCoordinate {
                    if !nameWasEdited { placeName = resolved.name }
                    if !addressWasEdited { placeAddress = resolved.address }
                } else {
                    useCoordinateFallback(for: coordinate, nameWasEdited: nameWasEdited, addressWasEdited: addressWasEdited)
                }
            } catch {
                guard !Task.isCancelled, lookupToken == token else { return }
                isResolving = false
                let nameWasEdited = placeNameRevision != nameRevisionAtRequest
                let addressWasEdited = placeAddressRevision != addressRevisionAtRequest
                useCoordinateFallback(for: coordinate, nameWasEdited: nameWasEdited, addressWasEdited: addressWasEdited)
            }
        }
    }

    private func useCoordinateFallback(
        for coordinate: CLLocationCoordinate2D,
        nameWasEdited: Bool,
        addressWasEdited: Bool
    ) {
        if !nameWasEdited { placeName = "地图上的地点" }
        if !addressWasEdited { placeAddress = coordinateText(coordinate) }
        reverseMessage = "暂时无法识别地点名称，可直接修改名称，或使用坐标。"
    }

    private func handleCurrentLocation(_ location: CLLocation) {
        let coordinate = location.coordinate
        guard coordinate.latitude.isFinite, coordinate.longitude.isFinite,
              CLLocationCoordinate2DIsValid(coordinate) else { return }
        chooseCoordinate(coordinate)
    }

    private func clearSelection() {
        lookupToken = UUID()
        reverseTask?.cancel()
        PlaceSearchService.cancelReverseGeocode()
        selectedCoordinate = nil
        placeName = ""
        placeAddress = ""
        isResolving = false
        reverseMessage = nil
    }

    private func confirmSelection() {
        guard let coordinate = selectedCoordinate else {
            validationMessage = "请先搜索地点，或在上方地图上点一下选点。"
            return
        }
        let trimmedName = placeName.trimmed
        guard !trimmedName.isEmpty else {
            validationMessage = "请填写地点名称，或点按「使用当前位置」、搜索地点自动识别。"
            return
        }
        let place = PlaceLocation(
            name: trimmedName,
            address: placeAddress.trimmed,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
        guard place.isValidCoordinate else {
            validationMessage = "这个位置无效，请重新选点。"
            return
        }
        onSelect(place)
        Haptics.success()
        dismiss()
    }

    private func centerCamera(on coordinate: CLLocationCoordinate2D, span: CLLocationDegrees) {
        withAnimation(.easeInOut(duration: 0.3)) {
            cameraPosition = .region(
                MKCoordinateRegion(
                    center: coordinate,
                    span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span)
                )
            )
        }
    }

    private func coordinateText(_ coordinate: CLLocationCoordinate2D) -> String {
        String(format: "%.5f, %.5f", coordinate.latitude, coordinate.longitude)
    }
}
