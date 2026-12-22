import Foundation
import CoreLocation
import AMapFoundationKit
import AMapSearchKit
import MAMapKit

/// One-time SDK setup. No request is made until the user opens a map or
/// starts a place/route search, and an empty key never prevents the app from
/// launching or from using its local-only features.
@MainActor
enum AMapRuntime {
    private static var prepared = false
    private(set) static var isConfigured = false

    static func configure() {
        guard !prepared else { return }
        prepared = true
        MAMapView.updatePrivacyShow(.didShow, privacyInfo: .didContain)
        MAMapView.updatePrivacyAgree(.didAgree)
        AMapSearchAPI.updatePrivacyShow(.didShow, privacyInfo: .didContain)
        AMapSearchAPI.updatePrivacyAgree(.didAgree)
        guard AMapConfiguration.isConfigured else { return }
        AMapServices.shared().enableHTTPS = true
        AMapServices.shared().apiKey = AMapConfiguration.trimmedKey
        isConfigured = true
    }

    static let missingKeyMessage = "尚未配置高德地图 Key。请在 Travelog/Config/AMapConfiguration.swift 中填写 iOS 平台 Key，然后重新构建。"
}

struct AMapServiceError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct AMapRouteResult {
    let coordinates: [CLLocationCoordinate2D]
    let distanceMeters: Double
    let durationSeconds: Double
    let summary: String?
}

/// Main-thread adapter for AMapSearchKit. The SDK uses Objective-C delegates;
/// continuations let the SwiftUI layer await one result at a time without
/// blocking the UI. `AMapSearchAPI.delegate` is weak, so `search` is retained.
@MainActor
final class AMapClient: NSObject, AMapSearchDelegate {
    static let shared = AMapClient()

    private var search: AMapSearchAPI?
    private var routeWaiters: [ObjectIdentifier: CheckedContinuation<AMapRouteSearchResponse, Error>] = [:]
    private var poiWaiters: [ObjectIdentifier: CheckedContinuation<[PlaceLocation], Error>] = [:]
    private var geoWaiters: [ObjectIdentifier: CheckedContinuation<AMapReGeocodeSearchResponse, Error>] = [:]

    private override init() { super.init() }

    private func readyClient() throws -> AMapSearchAPI {
        AMapRuntime.configure()
        guard AMapRuntime.isConfigured else {
            throw AMapServiceError(message: AMapRuntime.missingKeyMessage)
        }
        if let search { return search }
        guard let client = AMapSearchAPI() else {
            throw AMapServiceError(message: "高德搜索服务初始化失败，请检查 Key 与网络后重试。")
        }
        client.delegate = self
        client.timeout = 20
        search = client
        return client
    }

    private static func geoPoint(_ coordinate: CLLocationCoordinate2D) -> AMapGeoPoint {
        AMapGeoPoint.location(withLatitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    // MARK: Route planning

    func route(
        from origin: CLLocationCoordinate2D,
        to destination: CLLocationCoordinate2D,
        mode: TravelMapTravelMode
    ) async throws -> AMapRouteResult {
        let client = try readyClient()
        switch mode {
        case .driving:
            let request = AMapDrivingRouteSearchRequest()
            request.origin = Self.geoPoint(origin)
            request.destination = Self.geoPoint(destination)
            request.requireExtension = true
            let response = try await runRoute(request, client: client)
            return try Self.parse(response, mode: mode)
        case .walking:
            let request = AMapWalkingRouteSearchRequest()
            request.origin = Self.geoPoint(origin)
            request.destination = Self.geoPoint(destination)
            // AMapSearch 9.4+ returns extended fields only when requested.
            request.showFieldsType = .all
            let response = try await runRoute(request, client: client)
            return try Self.parse(response, mode: mode)
        case .riding:
            let request = AMapRidingRouteSearchRequest()
            request.origin = Self.geoPoint(origin)
            request.destination = Self.geoPoint(destination)
            request.showFieldsType = .all
            let response = try await runRoute(request, client: client)
            return try Self.parse(response, mode: mode)
        case .transit:
            let originCity = try await cityCode(for: origin)
            guard let originCity, !originCity.isEmpty else {
                throw AMapServiceError(message: "无法识别公交规划的起点城市")
            }
            // Transit planning is intercity when these differ. Resolve the
            // destination independently instead of assuming both ends match.
            let destinationCity = try await cityCode(for: destination) ?? originCity
            let request = AMapTransitRouteSearchRequest()
            request.city = originCity
            request.destinationCity = destinationCity
            request.origin = Self.geoPoint(origin)
            request.destination = Self.geoPoint(destination)
            request.showFieldsType = .all
            let response = try await runRoute(request, client: client)
            return try Self.parse(response, mode: mode)
        }
    }

    private func runRoute(
        _ request: AMapRouteSearchBaseRequest,
        client: AMapSearchAPI
    ) async throws -> AMapRouteSearchResponse {
        try await withCheckedThrowingContinuation { continuation in
            routeWaiters[ObjectIdentifier(request)] = continuation
            if let driving = request as? AMapDrivingRouteSearchRequest {
                client.aMapDrivingRouteSearch(driving)
            } else if let walking = request as? AMapWalkingRouteSearchRequest {
                client.aMapWalkingRouteSearch(walking)
            } else if let riding = request as? AMapRidingRouteSearchRequest {
                client.aMapRidingRouteSearch(riding)
            } else if let transit = request as? AMapTransitRouteSearchRequest {
                client.aMapTransitRouteSearch(transit)
            } else {
                routeWaiters.removeValue(forKey: ObjectIdentifier(request))?
                    .resume(throwing: AMapServiceError(message: "不支持的路线类型"))
            }
        }
    }

    // MARK: Place search and reverse geocoding

    func searchPlaces(query: String, near center: CLLocationCoordinate2D?) async throws -> [PlaceLocation] {
        let client = try readyClient()
        let request = AMapPOIKeywordsSearchRequest()
        request.keywords = query
        request.offset = 15
        request.page = 1
        if let center, CLLocationCoordinate2DIsValid(center) {
            request.location = Self.geoPoint(center)
        }
        return try await withCheckedThrowingContinuation { continuation in
            poiWaiters[ObjectIdentifier(request)] = continuation
            client.aMapPOIKeywordsSearch(request)
        }
    }

    func reverseGeocode(_ coordinate: CLLocationCoordinate2D) async throws -> PlaceLocation? {
        let response = try await reverseResponse(for: coordinate)
        guard let regeocode = response.regeocode else { return nil }
        return Self.place(from: regeocode, coordinate: coordinate)
    }

    func cityCode(for coordinate: CLLocationCoordinate2D) async throws -> String? {
        let response = try await reverseResponse(for: coordinate)
        guard let regeocode = response.regeocode else { return nil }
        guard let component = regeocode.addressComponent else { return nil }
        // AMap accepts citycode, adcode or a city name here. Some regions do
        // not publish a citycode (and overseas points may have neither), so
        // falling back to adcode avoids breaking otherwise valid plans.
        for code in [component.citycode, component.adcode] {
            if let code, !code.isEmpty { return code }
        }
        return nil
    }

    private func reverseResponse(for coordinate: CLLocationCoordinate2D) async throws -> AMapReGeocodeSearchResponse {
        let client = try readyClient()
        let request = AMapReGeocodeSearchRequest()
        request.location = Self.geoPoint(coordinate)
        request.requireExtension = true
        return try await withCheckedThrowingContinuation { continuation in
            geoWaiters[ObjectIdentifier(request)] = continuation
            client.aMapReGoecodeSearch(request)
        }
    }

    // MARK: AMapSearchDelegate

    func onRouteSearchDone(_ request: AMapRouteSearchBaseRequest!, response: AMapRouteSearchResponse!) {
        guard let request else { return }
        routeWaiters.removeValue(forKey: ObjectIdentifier(request))?
            .resume(returning: response)
    }

    func onPOISearchDone(_ request: AMapPOISearchBaseRequest!, response: AMapPOISearchResponse!) {
        guard let request else { return }
        let waiter = poiWaiters.removeValue(forKey: ObjectIdentifier(request))
        guard let waiter else { return }
        let pois: [AMapPOI] = response.pois ?? []
        waiter.resume(returning: pois.compactMap(Self.place(from:)))
    }

    func onReGeocodeSearchDone(_ request: AMapReGeocodeSearchRequest!, response: AMapReGeocodeSearchResponse!) {
        guard let request else { return }
        geoWaiters.removeValue(forKey: ObjectIdentifier(request))?
            .resume(returning: response)
    }

    func aMapSearchRequest(_ request: Any!, didFailWithError error: Error!) {
        let key = ObjectIdentifier(request as AnyObject)
        let failure: Error = error ?? AMapServiceError(message: "高德地图请求失败，请检查网络、Key 和应用配置")
        if let waiter = routeWaiters.removeValue(forKey: key) {
            waiter.resume(throwing: failure)
        } else if let waiter = poiWaiters.removeValue(forKey: key) {
            waiter.resume(throwing: failure)
        } else if let waiter = geoWaiters.removeValue(forKey: key) {
            waiter.resume(throwing: failure)
        }
    }

    // MARK: Response conversion

    private static func parse(
        _ response: AMapRouteSearchResponse,
        mode: TravelMapTravelMode
    ) throws -> AMapRouteResult {
        guard let route = response.route else {
            throw AMapServiceError(message: "没有可用的路线结果")
        }
        if mode == .transit {
            let transits: [AMapTransit] = route.transits ?? []
            guard let transit = transits.first else {
                throw AMapServiceError(message: "没有找到公共交通方案")
            }
            let coordinates = transitCoordinates(transit)
            guard coordinates.count >= 2 else {
                throw AMapServiceError(message: "公共交通方案没有可绘制的轨迹")
            }
            var names: [String] = []
            if let segments = transit.segments {
                for segment in segments {
                    if let lines = segment.buslines {
                        for line in lines {
                            if let name = line.name, !name.isEmpty { names.append(name) }
                        }
                    }
                }
            }
            let cleanNames = names.reduce(into: [String]()) { result, name in
                if result.last != name { result.append(name) }
            }
            let summary = cleanNames.isEmpty ? nil : cleanNames.prefix(3).joined(separator: " → ")
            return AMapRouteResult(
                coordinates: coordinates,
                distanceMeters: Double(transit.distance),
                durationSeconds: Double(transit.duration),
                summary: summary
            )
        }
        let paths: [AMapPath] = route.paths ?? []
        guard let path = paths.first else {
            throw AMapServiceError(message: "没有可用的\(mode.label)路线")
        }
        let coordinates = pathCoordinates(path)
        guard coordinates.count >= 2 else {
            throw AMapServiceError(message: "\(mode.label)路线没有可绘制的轨迹")
        }
        return AMapRouteResult(
            coordinates: coordinates,
            distanceMeters: Double(path.distance),
            durationSeconds: Double(path.duration),
            summary: nil
        )
    }

    private static func pathCoordinates(_ path: AMapPath) -> [CLLocationCoordinate2D] {
        var coordinates: [CLLocationCoordinate2D] = []
        if let steps = path.steps {
            for step in steps { coordinates.append(contentsOf: decodePolyline(step.polyline)) }
        }
        return coordinates
    }

    private static func transitCoordinates(_ transit: AMapTransit) -> [CLLocationCoordinate2D] {
        var coordinates: [CLLocationCoordinate2D] = []
        guard let segments = transit.segments else { return coordinates }
        for segment in segments {
            if let walking = segment.walking, let steps = walking.steps {
                for step in steps { coordinates.append(contentsOf: decodePolyline(step.polyline)) }
            }
            if let lines = segment.buslines {
                for line in lines { coordinates.append(contentsOf: decodePolyline(line.polyline)) }
            }
            if let taxi = segment.taxi {
                coordinates.append(contentsOf: decodePolyline(taxi.polyline))
            }
        }
        return coordinates
    }

    /// AMap encodes points as "longitude,latitude;longitude,latitude". Drop
    /// malformed pieces rather than handing invalid values to the renderer.
    static func decodePolyline(_ text: String?) -> [CLLocationCoordinate2D] {
        guard let text, !text.isEmpty else { return [] }
        var output: [CLLocationCoordinate2D] = []
        for piece in text.split(separator: ";") {
            let fields = piece.split(separator: ",")
            guard fields.count >= 2,
                  let longitude = Double(fields[0]),
                  let latitude = Double(fields[1]) else { continue }
            let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            if latitude.isFinite, longitude.isFinite, CLLocationCoordinate2DIsValid(coordinate) {
                output.append(coordinate)
            }
        }
        return output
    }

    private static func place(from poi: AMapPOI) -> PlaceLocation? {
        guard let location = poi.location else { return nil }
        let latitude = Double(location.latitude)
        let longitude = Double(location.longitude)
        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        guard latitude.isFinite, longitude.isFinite, CLLocationCoordinate2DIsValid(coordinate) else {
            return nil
        }
        let name = (poi.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        var components: [String] = []
        for value in [poi.province, poi.city, poi.district, poi.address] {
            guard let part = value?.trimmingCharacters(in: .whitespacesAndNewlines), !part.isEmpty else { continue }
            if components.last != part { components.append(part) }
        }
        return PlaceLocation(
            name: name,
            address: components.joined(),
            latitude: latitude,
            longitude: longitude
        )
    }

    private static func place(
        from regeocode: AMapReGeocode,
        coordinate: CLLocationCoordinate2D
    ) -> PlaceLocation? {
        let formatted = (regeocode.formattedAddress ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var name = formatted
        if let pois = regeocode.pois, let first = pois.first, let poiName = first.name, !poiName.isEmpty {
            name = poiName
        }
        guard !name.isEmpty else { return nil }
        let component = regeocode.addressComponent
        let address: String
        if !formatted.isEmpty {
            address = formatted
        } else {
            address = [component?.province, component?.city, component?.district]
                .compactMap { $0 }
                .joined()
        }
        let latitude = coordinate.latitude
        let longitude = coordinate.longitude
        return PlaceLocation(
            name: String(name.prefix(60)),
            address: address,
            latitude: latitude,
            longitude: longitude
        )
    }
}
