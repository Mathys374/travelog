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

/// A presentation-friendly explanation for an AMapSearch route failure.
/// The SDK reports its own NSError; this keeps both the original message and
/// the numeric code so the UI can point to the actual account/key setting
/// instead of showing an opaque SDK string on its own.
struct AMapRouteFailureInfo: Equatable {
    let code: Int?
    let rawMessage: String
    let title: String
    let guidance: String
    let isAuthenticationFailure: Bool
    let stopsRemainingRequests: Bool

    init(error: Error) {
        let nsError = error as NSError
        let numeric = Int(nsError.code)
        // Route calls in this client only throw AMapSearch NSErrors or our
        // own localized errors. Our errors bridge with a small Cocoa code,
        // whereas AMapSearch error codes live in the 1000...4001 range.
        let amapCode = (1000...4001).contains(numeric) ? numeric : nil
        let raw = nsError.localizedDescription
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let rawMessage = raw.isEmpty ? "高德路线请求失败，未返回详细原因" : raw
        let bundleID = Bundle.main.bundleIdentifier ?? "未知"
        var title = rawMessage
        var guidance = "点按「重试」；如果仍然失败，可查看诊断信息，并检查网络、高德 Key 配置和服务配额。"
        var isAuthenticationFailure = false
        var stopsRemainingRequests = false

        switch amapCode {
        case 1001:
            title = "高德路线服务签名校验失败"
            guidance = "请在高德控制台确认 iOS Key 与当前 Bundle ID（\(bundleID)）的绑定配置，然后重新打开 App。"
            isAuthenticationFailure = true
            stopsRemainingRequests = true
        case 1002:
            title = "高德 Key 无效或已过期"
            guidance = "请在高德控制台确认这个 iOS Key 仍然有效；如果更换了 Key，需要更新仓库 Secret 后重新构建。"
            isAuthenticationFailure = true
            stopsRemainingRequests = true
        case 1003:
            title = "当前高德 Key 没有路线规划权限"
            guidance = "请在高德控制台检查该 iOS Key 的搜索与路线规划服务权限、配额。"
            isAuthenticationFailure = true
            stopsRemainingRequests = true
        case 1004:
            title = "高德路线今日配额已用完"
            guidance = "请在高德控制台查看用量与配额，等待配额恢复后再试。"
            stopsRemainingRequests = true
        case 1005:
            title = "路线请求过于频繁"
            guidance = "请稍等片刻后点按「重试」。"
            stopsRemainingRequests = true
        case 1006:
            title = "高德 Key 的请求地址校验未通过"
            guidance = "请在高德控制台检查该 iOS Key 的绑定与安全设置。"
            isAuthenticationFailure = true
            stopsRemainingRequests = true
        case 1007:
            title = "高德 Key 的域名校验未通过"
            guidance = "请在高德控制台检查该 iOS Key 的绑定与安全设置。"
            isAuthenticationFailure = true
            stopsRemainingRequests = true
        case 1008:
            title = "高德 Key 鉴权未通过"
            guidance = "请在高德控制台确认这个 Key 为 iOS 平台，并把 Bundle ID 绑定为 \(bundleID)；重签名时也不要修改 Bundle ID。改绑后重新打开 App 再试。"
            isAuthenticationFailure = true
            stopsRemainingRequests = true
        case 1009:
            title = "高德 Key 与当前平台不匹配"
            guidance = "请在高德控制台为 iOS 平台创建或选择正确的 Key，而不是 Web 服务或 Android Key。"
            isAuthenticationFailure = true
            stopsRemainingRequests = true
        case 1010:
            title = "高德 Key 的请求频率已超限"
            guidance = "请稍后再试，或在高德控制台查看用量限制。"
            stopsRemainingRequests = true
        case 1011:
            title = "当前高德 Key 不支持 HTTPS 请求"
            guidance = "请在高德控制台检查该 iOS Key 的配置。"
            stopsRemainingRequests = true
        case 1012:
            title = "高德 Key 的权限不足"
            guidance = "请在高德控制台检查该 iOS Key 的路线规划服务和配额是否可用。"
            isAuthenticationFailure = true
            stopsRemainingRequests = true
        case 1013:
            title = "高德 Key 已被删除或回收"
            guidance = "请在高德控制台创建有效的 iOS Key，并更新仓库 Secret 后重新构建。"
            isAuthenticationFailure = true
            stopsRemainingRequests = true
        case 1102, 1103, 1802:
            title = "高德路线请求超时"
            guidance = "请检查网络连接后点按「重试」。"
        case 1804, 1805, 1806:
            title = "无法连接高德路线服务"
            guidance = "请检查网络连接后点按「重试」。"
        case 1100, 1101, 1203, 1800, 1801:
            title = "高德路线服务暂时不可用"
            guidance = "请稍后点按「重试」；如果持续出现，请查看诊断信息。"
        case 1200, 1201, 1202:
            title = "路线请求参数无效"
            guidance = "请检查行程点的坐标和出行方式后重试。"
        case 3000:
            title = "路线起点或终点不在高德路线服务范围内"
            guidance = "请检查行程点的地图位置；境外或超出高德路线覆盖范围的地点暂不支持。"
        case 3001:
            title = "起点或终点附近没有可用道路"
            guidance = "请检查并调整行程点的地图位置，然后重试。"
        case 3002:
            title = "高德未能算出可行路线"
            guidance = "请尝试切换出行方式，或调整行程点的位置和先后顺序后重试。"
        case 3003:
            title = "起点与终点距离过长"
            guidance = "请分段规划，或尝试其他出行方式。"
        default:
            break
        }

        self.code = amapCode
        self.rawMessage = rawMessage
        self.title = title
        self.guidance = guidance
        self.isAuthenticationFailure = isAuthenticationFailure
        self.stopsRemainingRequests = stopsRemainingRequests
    }

    var titleWithCode: String {
        guard let code else { return title }
        return "\(title)（\(code)）"
    }
}

struct AMapRouteResult {
    let coordinates: [CLLocationCoordinate2D]
    let distanceMeters: Double
    let durationSeconds: Double
    let summary: String?
    let transitPlan: AMapTransitPlan?
    /// Every valid AMap transit alternative, in AMap's recommended order.
    /// Other modes leave this empty.
    let transitOptions: [AMapTransitOption]
    /// Every usable driving / walking / riding alternative in AMap's order.
    let routeOptions: [AMapRouteOption]
}

/// Main-thread adapter for AMapSearchKit. The SDK uses Objective-C delegates;
/// continuations let the SwiftUI layer await one result at a time without
/// blocking the UI. `AMapSearchAPI.delegate` is weak, so `search` is retained.
@MainActor
final class AMapClient: NSObject, AMapSearchDelegate {
    static let shared = AMapClient()

    private var search: AMapSearchAPI?
    private var routeWaiters: [ObjectIdentifier: CheckedContinuation<AMapRouteSearchResponse, Error>] = [:]
    private var routeTimeouts: [ObjectIdentifier: Task<Void, Never>] = [:]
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
            // AMap's current driving planner uses strategy 32 (recommended by
            // AMap, the same choice as the Gaode app). Try it first so the
            // primary route and alternatives follow the same modern plan.
            let current = AMapDrivingCalRouteSearchRequest()
            current.origin = Self.geoPoint(origin)
            current.destination = Self.geoPoint(destination)
            current.strategy = 32
            current.showFieldType = .all
            do {
                let response = try await runRoute(current, client: client)
                return try Self.parse(response, mode: mode)
            } catch {
                // Some iOS keys (including the one this app was configured
                // with) cannot call the v2 endpoint and return 1012/1003.
                // Keep driving usable by falling back only for that explicit
                // permission response; offline, timeout or bad-parameter
                // errors are surfaced as usual rather than retried.
                let code = AMapRouteFailureInfo(error: error).code
                guard code == 1012 || code == 1003 else { throw error }
            }

            // Compatibility planner: 10 asks for several alternatives while
            // taking traffic into account. `requireExtension` also requests
            // step geometry and TMC pieces for the colour-coded trace.
            let legacy = AMapDrivingRouteSearchRequest()
            legacy.origin = Self.geoPoint(origin)
            legacy.destination = Self.geoPoint(destination)
            legacy.strategy = 10
            legacy.requireExtension = true
            let legacyResponse = try await runRoute(legacy, client: client)
            return try Self.parse(legacyResponse, mode: mode)
        case .walking:
            let request = AMapWalkingRouteSearchRequest()
            request.origin = Self.geoPoint(origin)
            request.destination = Self.geoPoint(destination)
            // AMapSearch 9.4+ returns extended fields only when requested.
            request.showFieldsType = .all
            request.alternativeRoute = 3
            let response = try await runRoute(request, client: client)
            return try Self.parse(response, mode: mode)
        case .riding:
            let request = AMapRidingRouteSearchRequest()
            request.origin = Self.geoPoint(origin)
            request.destination = Self.geoPoint(destination)
            request.showFieldsType = .all
            request.alternativeRoute = 3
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
            request.alternativeRoute = 5
            let response = try await runRoute(request, client: client)
            return try Self.parse(response, mode: mode)
        }
    }

    private func runRoute(
        _ request: AMapRouteSearchBaseRequest,
        client: AMapSearchAPI
    ) async throws -> AMapRouteSearchResponse {
        try await withCheckedThrowingContinuation { continuation in
            let key = ObjectIdentifier(request)
            routeWaiters[key] = continuation
            // A dropped delegate callback must not leave the planner loading
            // forever. This also covers SDKs that ignore `client.timeout`.
            let timeout = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 25_000_000_000)
                guard !Task.isCancelled else { return }
                self?.expireRoute(key)
            }
            routeTimeouts[key] = timeout
            if let currentDriving = request as? AMapDrivingCalRouteSearchRequest {
                client.aMapDrivingV2RouteSearch(currentDriving)
            } else if let driving = request as? AMapDrivingRouteSearchRequest {
                client.aMapDrivingRouteSearch(driving)
            } else if let walking = request as? AMapWalkingRouteSearchRequest {
                client.aMapWalkingRouteSearch(walking)
            } else if let riding = request as? AMapRidingRouteSearchRequest {
                client.aMapRidingRouteSearch(riding)
            } else if let transit = request as? AMapTransitRouteSearchRequest {
                client.aMapTransitRouteSearch(transit)
            } else {
                completeRoute(key, with: .failure(AMapServiceError(message: "不支持的路线类型")))
            }
        }
    }

    private func completeRoute(_ key: ObjectIdentifier, with result: Result<AMapRouteSearchResponse, Error>) {
        guard let waiter = routeWaiters.removeValue(forKey: key) else { return }
        routeTimeouts.removeValue(forKey: key)?.cancel()
        waiter.resume(with: result)
    }

    private func expireRoute(_ key: ObjectIdentifier) {
        completeRoute(key, with: .failure(AMapServiceError(message: "路线规划请求超时，请检查网络后重试。")))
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
        guard let response else {
            if let request { failRoute(ObjectIdentifier(request), message: "高德路线服务没有返回结果") }
            return
        }
        if let request {
            let key = ObjectIdentifier(request)
            if routeWaiters[key] != nil {
                completeRoute(key, with: .success(response))
                return
            }
        }
        // Some SDK builds return a wrapper instead of the submitted request.
        // Route requests are correlated here by the single outstanding wait.
        if routeWaiters.count == 1, let only = routeWaiters.first {
            completeRoute(only.key, with: .success(response))
        }
    }

    private func failRoute(_ key: ObjectIdentifier, message: String) {
        completeRoute(key, with: .failure(AMapServiceError(message: message)))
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
        if routeWaiters[key] != nil {
            completeRoute(key, with: .failure(failure))
        } else if request is AMapRouteSearchBaseRequest, routeWaiters.count == 1,
                  let only = routeWaiters.first {
            completeRoute(only.key, with: .failure(failure))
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
            guard !transits.isEmpty else {
                throw AMapServiceError(message: "没有找到公共交通方案")
            }
            let wholeRoute = normalized(decodePolyline(route.polyline))
            // `route.polyline` is the aggregate trace for the whole transit
            // response, not a particular alternative. Each card keeps its own
            // coordinates and per-step tracks. Retain every usable option in
            // AMap's order instead of discarding all but the first one.
            var options: [AMapTransitOption] = []
            for (index, candidate) in transits.enumerated() {
                let ownCoordinates = transitCoordinates(candidate)
                let coordinates = ownCoordinates.count >= 2 ? ownCoordinates : wholeRoute
                guard coordinates.count >= 2,
                      let directions = transitPlan(candidate) else { continue }
                var tracks = transitTracks(candidate)
                if tracks.isEmpty {
                    tracks = [
                        AMapTransitTrack(
                            kind: directions.rideSteps.first?.kind ?? .walking,
                            coordinates: coordinates
                        )
                    ]
                }
                options.append(
                    AMapTransitOption(
                        id: index,
                        plan: directions,
                        coordinates: coordinates,
                        tracks: tracks
                    )
                )
            }
            guard let first = options.first else {
                throw AMapServiceError(message: "没有找到可用的公共交通方案")
            }
            return AMapRouteResult(
                coordinates: first.coordinates,
                distanceMeters: first.plan.totalDistanceMeters ?? 0,
                durationSeconds: first.plan.totalDurationSeconds ?? 0,
                summary: first.plan.headline,
                transitPlan: first.plan,
                transitOptions: options,
                routeOptions: []
            )
        }
        let paths: [AMapPath] = route.paths ?? []
        var options: [AMapRouteOption] = []
        let fallbackCoordinates = normalized(decodePolyline(route.polyline))
        for (index, path) in paths.enumerated() {
            // Geometry belongs to the same path whose distance and duration
            // are shown. Older/newer SDK responses can place the trace at
            // different levels, so try path, steps, then the aggregate trace.
            var coordinates = pathCoordinates(path)
            if coordinates.count < 2 {
                coordinates = normalized(decodePolyline(path.polyline))
            }
            if coordinates.count < 2 { continue }
            let traffic = mode == .driving ? trafficSegments(for: path) : []
            options.append(
                AMapRouteOption(
                    id: index,
                    coordinates: coordinates,
                    distanceMeters: max(Double(path.distance), 0),
                    durationSeconds: max(Double(path.duration), 0),
                    trafficSegments: traffic
                )
            )
        }
        if options.isEmpty, fallbackCoordinates.count >= 2 {
            options = [
                AMapRouteOption(
                    id: 0,
                    coordinates: fallbackCoordinates,
                    distanceMeters: 0,
                    durationSeconds: 0,
                    trafficSegments: []
                )
            ]
        }
        guard let first = options.first else {
            throw AMapServiceError(message: "没有可用的\(mode.label)路线")
        }
        return AMapRouteResult(
            coordinates: first.coordinates,
            distanceMeters: first.distanceMeters,
            durationSeconds: first.durationSeconds,
            summary: nil,
            transitPlan: nil,
            transitOptions: [],
            routeOptions: options
        )
    }

    /// Driving steps can contain a TMC list describing traffic on consecutive
    /// sub-segments. Some sparse responses include only step or path geometry;
    /// in that case there is no truthfully colour-able traffic data and the
    /// caller draws the route in a neutral colour instead.
    private static func trafficSegments(for path: AMapPath) -> [AMapTrafficSegment] {
        var segments: [AMapTrafficSegment] = []
        var seen = Set<String>()
        guard let steps = path.steps else { return [] }
        for step in steps {
            guard let tmcs = step.tmcs else { continue }
            for tmc in tmcs {
                let coordinates = normalized(decodePolyline(tmc.polyline))
                guard coordinates.count >= 2 else { continue }
                let level = AMapTrafficLevel(rawValue: Int(cleanText(tmc.status) ?? "") ?? 0) ?? .unknown
                let distance = tmc.distance > 0 ? Double(tmc.distance) : nil
                let identity = "\(tmc.status ?? "")|\(distance ?? 0)|\(tmc.polyline ?? "")"
                guard seen.insert(identity).inserted else { continue }
                segments.append(
                    AMapTrafficSegment(
                        id: segments.count,
                        coordinates: coordinates,
                        distanceMeters: distance,
                        level: level
                    )
                )
            }
        }
        return segments
    }

    private static func pathCoordinates(_ path: AMapPath) -> [CLLocationCoordinate2D] {
        var coordinates: [CLLocationCoordinate2D] = []
        if let steps = path.steps {
            for step in steps { coordinates.append(contentsOf: decodePolyline(step.polyline)) }
        }
        let fromSteps = normalized(coordinates)
        if fromSteps.count >= 2 { return fromSteps }
        // The path-level trace is returned by AMapSearch 9.4+ when steps do
        // not carry an extended polyline of their own.
        return normalized(decodePolyline(path.polyline))
    }

    private static func transitCoordinates(_ transit: AMapTransit) -> [CLLocationCoordinate2D] {
        normalized(transitTracks(transit).flatMap(\.coordinates))
    }

    /// Preserve the order of AMap's walking, bus/metro, taxi and railway
    /// sections while keeping their map geometry separated. The old helper
    /// flattened them into one line, which made a walk indistinguishable from
    /// a ride. Only the first bus line in a segment belongs to this option;
    /// the other lines are alternatives for that same transfer, not extra
    /// legs the traveller can take together.
    private static func transitTracks(_ transit: AMapTransit) -> [AMapTransitTrack] {
        guard let segments = transit.segments, !segments.isEmpty else { return [] }
        var tracks: [AMapTransitTrack] = []
        var connector: [CLLocationCoordinate2D] = []

        func appendTrack(
            _ kind: AMapTransitPlan.Step.Kind,
            _ raw: [CLLocationCoordinate2D],
            boardingStop: String? = nil,
            alightingStop: String? = nil
        ) {
            let trace = normalized(raw)
            guard trace.count >= 2 else { return }
            tracks.append(
                AMapTransitTrack(
                    kind: kind,
                    coordinates: trace,
                    boardingStop: boardingStop,
                    alightingStop: alightingStop
                )
            )
        }

        for segment in segments {
            if let start = geoCoordinate(segment.enterLocation) {
                connector.append(start)
            }

            if let walking = segment.walking {
                var points = connector
                if let start = geoCoordinate(walking.origin) { points.append(start) }
                if let steps = walking.steps {
                    for step in steps { points.append(contentsOf: decodePolyline(step.polyline)) }
                }
                if let end = geoCoordinate(walking.destination) { points.append(end) }
                if normalized(points).count >= 2 {
                    appendTrack(.walking, points)
                    connector.removeAll(keepingCapacity: true)
                }
            }

            if let lines = segment.buslines, let line = lines.first {
                let kind: AMapTransitPlan.Step.Kind = isRapidTransit(cleanText(line.type))
                    ? .metro : .bus
                var points = decodePolyline(line.polyline)
                if points.count < 2 {
                    points.removeAll(keepingCapacity: true)
                    if let start = geoCoordinate(line.departureStop?.location) { points.append(start) }
                    if let stops = line.viaBusStops {
                        for stop in stops {
                            if let point = geoCoordinate(stop.location) { points.append(point) }
                        }
                    }
                    if let end = geoCoordinate(line.arrivalStop?.location) { points.append(end) }
                }
                appendTrack(
                    kind,
                    points,
                    boardingStop: cleanText(line.departureStop?.name),
                    alightingStop: cleanText(line.arrivalStop?.name)
                )
                connector.removeAll(keepingCapacity: true)
            }

            if let taxi = segment.taxi {
                appendTrack(
                    .taxi,
                    decodePolyline(taxi.polyline),
                    boardingStop: cleanText(taxi.sname),
                    alightingStop: cleanText(taxi.tname)
                )
                connector.removeAll(keepingCapacity: true)
            }

            if let railway = segment.railway {
                // Railway sections have no polyline; connect their stations
                // so an intercity train leg remains visible on the map.
                var points: [CLLocationCoordinate2D] = []
                if let stops = railway.viaStops, !stops.isEmpty {
                    for stop in stops {
                        if let point = geoCoordinate(stop.location) { points.append(point) }
                    }
                } else {
                    if let start = geoCoordinate(railway.departureStation?.location) { points.append(start) }
                    if let end = geoCoordinate(railway.arrivalStation?.location) { points.append(end) }
                }
                appendTrack(
                    .railway,
                    points,
                    boardingStop: cleanText(railway.departureStation?.name),
                    alightingStop: cleanText(railway.arrivalStation?.name)
                )
                connector.removeAll(keepingCapacity: true)
            }

            if let end = geoCoordinate(segment.exitLocation) {
                connector.append(end)
            }
        }

        if normalized(connector).count >= 2 {
            appendTrack(.walking, connector)
        }
        return tracks
    }

    // MARK: Transit directions

    /// Convert AMap's nested segment model into a small, ordered direction
    /// list. A transit option has one segment per transfer: walking to a stop,
    /// the selected bus/metro/train/taxi ride, then walking to the next one.
    private static func transitPlan(_ transit: AMapTransit) -> AMapTransitPlan? {
        guard let segments = transit.segments, !segments.isEmpty else { return nil }
        var steps: [AMapTransitPlan.Step] = []
        var nextID = 0

        func append(
            _ kind: AMapTransitPlan.Step.Kind,
            title: String,
            detailParts: [String],
            durationSeconds: Double?,
            distanceMeters: Double?,
            direction: String? = nil,
            boardingStop: String? = nil,
            alightingStop: String? = nil,
            viaStopNames: [String] = [],
            stopCount: Int? = nil,
            serviceHours: String? = nil
        ) {
            let detail = detailParts
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            steps.append(
                AMapTransitPlan.Step(
                    id: nextID,
                    kind: kind,
                    title: title,
                    detail: detail.isEmpty ? nil : detail,
                    durationSeconds: positiveMetric(durationSeconds),
                    distanceMeters: positiveMetric(distanceMeters),
                    direction: direction,
                    boardingStop: boardingStop,
                    alightingStop: alightingStop,
                    viaStopNames: viaStopNames,
                    stopCount: stopCount,
                    serviceHours: serviceHours
                )
            )
            nextID += 1
        }

        func hoursText(_ start: String?, _ end: String?) -> String? {
            switch (cleanText(start), cleanText(end)) {
            case let (start?, end?) where start != end:
                return "首末班 \(start) – \(end)"
            case let (start?, _):
                return "首班 \(start)"
            case let (nil, end?):
                return "末班 \(end)"
            default:
                return nil
            }
        }

        for segment in segments {
            if let walking = segment.walking {
                let distance = positiveMetric(Double(walking.distance))
                let duration = positiveMetric(Double(walking.duration))
                if distance != nil || duration != nil {
                    let instruction = cleanText(walking.steps?.first?.instruction)
                    append(
                        .walking,
                        title: "步行",
                        detailParts: instruction.map { [$0] } ?? [],
                        durationSeconds: Double(walking.duration),
                        distanceMeters: Double(walking.distance)
                    )
                }
            }

            if let line = segment.buslines?.first {
                let lineType = cleanText(line.type)
                let kind: AMapTransitPlan.Step.Kind = isRapidTransit(lineType) ? .metro : .bus
                let title = cleanText(line.name) ?? lineType ?? "公交线路"
                var detail: [String] = []
                if let lineType { detail.append(lineType) }
                let from = cleanText(line.departureStop?.name)
                let to = cleanText(line.arrivalStop?.name)
                if from != nil || to != nil {
                    detail.append("\(from ?? "起点") 上车 → \(to ?? "终点") 下车")
                }
                if line.viaNum > 0 { detail.append("途经 \(line.viaNum) 站") }
                // The SDK explicitly separates the stops before arrival from
                // both endpoints. Filter endpoints defensively in case a
                // particular service includes them in viaBusStops as well.
                let viaNames = (line.viaBusStops ?? []).compactMap { stop -> String? in
                    guard let name = cleanText(stop.name), name != from, name != to else { return nil }
                    return name
                }
                append(
                    kind,
                    title: title,
                    detailParts: detail,
                    durationSeconds: Double(line.duration),
                    distanceMeters: Double(line.distance),
                    direction: cleanText(line.endStop),
                    boardingStop: from,
                    alightingStop: to,
                    viaStopNames: viaNames,
                    stopCount: line.viaNum > 0 ? Int(line.viaNum) : nil,
                    serviceHours: hoursText(line.startTime, line.endTime)
                )
            }

            if let taxi = segment.taxi {
                let from = cleanText(taxi.sname)
                let to = cleanText(taxi.tname)
                var detail: [String] = []
                if from != nil || to != nil { detail.append("\(from ?? "上车点") → \(to ?? "下车点")") }
                if let price = cleanText(taxi.price) { detail.append("预估 \(price) 元") }
                append(
                    .taxi,
                    title: "出租车",
                    detailParts: detail,
                    durationSeconds: Double(taxi.duration),
                    distanceMeters: Double(taxi.distance),
                    boardingStop: from,
                    alightingStop: to
                )
            }

            if let railway = segment.railway {
                let trip = cleanText(railway.trip)
                let name = cleanText(railway.name)
                let title = trip ?? name ?? "火车"
                var detail: [String] = []
                if let type = cleanText(railway.type), type != title { detail.append(type) }
                let from = cleanText(railway.departureStation?.name)
                let to = cleanText(railway.arrivalStation?.name)
                if from != nil || to != nil { detail.append("\(from ?? "出发站") → \(to ?? "到达站")") }
                let viaNames = (railway.viaStops ?? []).compactMap { cleanText($0.name) }
                append(
                    .railway,
                    title: title,
                    detailParts: detail,
                    durationSeconds: Double(railway.time),
                    distanceMeters: Double(railway.distance),
                    boardingStop: from,
                    alightingStop: to,
                    viaStopNames: viaNames
                )
            }
        }

        guard !steps.isEmpty else { return nil }
        return AMapTransitPlan(
            steps: steps,
            costYuan: positiveMetric(Double(transit.cost)),
            totalWalkingDistanceMeters: positiveMetric(Double(transit.walkingDistance)),
            isNightService: transit.nightflag,
            totalDurationSeconds: positiveMetric(Double(transit.duration)),
            totalDistanceMeters: positiveMetric(Double(transit.distance))
        )
    }

    private static func cleanText(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { return nil }
        return value
    }

    private static func positiveMetric(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value > 0 else { return nil }
        return value
    }

    /// AMap reports rail modes in the bus-line result, for example 地铁 or
    /// 轻轨. Keep those visually distinct from ordinary bus lines.
    private static func isRapidTransit(_ type: String?) -> Bool {
        guard let type else { return false }
        return ["地铁", "轨道", "轻轨", "有轨", "磁浮", "磁悬浮"].contains { type.contains($0) }
    }

    private static func geoCoordinate(_ point: AMapGeoPoint?) -> CLLocationCoordinate2D? {
        guard let point else { return nil }
        let coordinate = CLLocationCoordinate2D(
            latitude: Double(point.latitude),
            longitude: Double(point.longitude)
        )
        guard coordinate.latitude.isFinite, coordinate.longitude.isFinite,
              CLLocationCoordinate2DIsValid(coordinate) else { return nil }
        return coordinate
    }

    /// Join individually decoded step traces while removing duplicate joins.
    private static func normalized(_ coordinates: [CLLocationCoordinate2D]) -> [CLLocationCoordinate2D] {
        var result: [CLLocationCoordinate2D] = []
        result.reserveCapacity(coordinates.count)
        for coordinate in coordinates {
            guard coordinate.latitude.isFinite, coordinate.longitude.isFinite,
                  CLLocationCoordinate2DIsValid(coordinate) else { continue }
            if let last = result.last,
               abs(last.latitude - coordinate.latitude) < 0.0000001,
               abs(last.longitude - coordinate.longitude) < 0.0000001 {
                continue
            }
            result.append(coordinate)
        }
        return result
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
