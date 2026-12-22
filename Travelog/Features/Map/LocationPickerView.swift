import SwiftUI
import CoreLocation
import Combine

// MARK: - AMap place lookup

/// The picker's search entry point. AMap handles keywords and reverse
/// geocoding; in-flight UI tasks are invalidated by the picker's own tokens.
@MainActor
enum PlaceSearchService {
    static func search(query: String, near center: CLLocationCoordinate2D?) async throws -> [PlaceLocation] {
        try await AMapClient.shared.searchPlaces(query: query, near: center)
    }

    static func reverseGeocode(_ coordinate: CLLocationCoordinate2D) async throws -> PlaceLocation? {
        guard CLLocationCoordinate2DIsValid(coordinate) else { return nil }
        return try await AMapClient.shared.reverseGeocode(coordinate)
    }

    static func cancelReverseGeocode() {}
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

/// Search with AMap or tap anywhere on the AMap map to associate a coordinate
/// with an app record. An empty key is shown inline; manual coordinate
/// selection still works and naming can be edited by hand.
struct LocationPickerView: View {
    @Environment(\.dismiss) private var dismiss

    let initialPlace: PlaceLocation?
    let onSelect: (PlaceLocation) -> Void

    @State private var viewport: TravelMapViewport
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
        let span: CLLocationDegrees = validInitial == nil ? 0.45 : 0.04
        _viewport = State(
            initialValue: TravelMapViewport(
                center: center,
                latitudeDelta: span,
                longitudeDelta: span
            )
        )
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
            .onAppear { AMapRuntime.configure() }
            .onReceive(locationProvider.$location.compactMap { $0 }) { location in
                handleCurrentLocation(location)
            }
            .onDisappear {
                cancelPendingSearch()
                reverseTask?.cancel()
                lookupToken = UUID()
                isResolving = false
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

    private var mapMarkers: [TravelMapMarker] {
        guard let coordinate = selectedCoordinate else { return [] }
        return [
            TravelMapMarker(
                id: "picker.pin",
                coordinate: coordinate,
                symbol: "mappin",
                tint: UIColor(Theme.accent),
                isSelected: true
            )
        ]
    }

    private var mapArea: some View {
        ZStack {
            TravelMapBackdrop(tint: Theme.primary)
            AMapOverview(
                markers: mapMarkers,
                polylines: [],
                viewport: viewport,
                mode: .standard,
                showsUserLocation: false,
                allowsInteraction: true,
                onSelectMarker: { _ in },
                onMapTap: { coordinate in
                    chooseCoordinate(coordinate)
                }
            )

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
                if !AMapConfiguration.isConfigured {
                    Text(AMapRuntime.missingKeyMessage)
                        .font(.caption2)
                        .foregroundStyle(Theme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 240, alignment: .leading)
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
        guard AMapConfiguration.isConfigured else {
            results = []
            searchMessage = AMapRuntime.missingKeyMessage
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
            searchMessage = error.localizedDescription
        }
    }

    private func applyCandidate(_ place: PlaceLocation) {
        guard place.isValidCoordinate else { return }
        lookupToken = UUID()
        reverseTask?.cancel()
        isResolving = false
        reverseMessage = nil
        selectedCoordinate = place.coordinate
        placeName = place.name
        placeAddress = place.address
        placeNameRevision = UUID()
        placeAddressRevision = UUID()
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
                    useCoordinateFallback(
                        for: coordinate,
                        nameWasEdited: nameWasEdited,
                        addressWasEdited: addressWasEdited
                    )
                }
            } catch {
                guard !Task.isCancelled, lookupToken == token else { return }
                isResolving = false
                let nameWasEdited = placeNameRevision != nameRevisionAtRequest
                let addressWasEdited = placeAddressRevision != addressRevisionAtRequest
                useCoordinateFallback(
                    for: coordinate,
                    nameWasEdited: nameWasEdited,
                    addressWasEdited: addressWasEdited
                )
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
        reverseMessage = AMapConfiguration.isConfigured
            ? "暂时无法识别地点名称，可直接修改名称，或使用坐标。"
            : "高德地图 Key 尚未配置，已用坐标作为地址。可直接修改名称。"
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
        viewport = TravelMapViewport(
            center: coordinate,
            latitudeDelta: span,
            longitudeDelta: span
        )
    }

    private func coordinateText(_ coordinate: CLLocationCoordinate2D) -> String {
        String(format: "%.5f, %.5f", coordinate.latitude, coordinate.longitude)
    }
}
