import SwiftUI

// MARK: - Presentation helpers

/// Transit is blue throughout the map and its cards, like a metro wayfinding
/// system. Walking sections on the map are blue directional arrows; the ride
/// itself uses the brighter solid blue so the two remain easy to tell apart.
enum TransitPalette {
    static let blue = Color.adaptive(light: 0x146ADF, dark: 0x70B7FF)
    static let blueFill = Color(hex: 0x1268D8)
    static let blueTint = Color.adaptive(light: 0xEAF3FF, dark: 0x14263D)
    static let walking = Color.adaptive(light: 0x596876, dark: 0xB8C5D2)
    static let walkTint = Color.adaptive(light: 0xF0F3F6, dark: 0x252F38)
}

enum TransitText {
    static func duration(_ seconds: TimeInterval?) -> String? {
        guard let seconds, seconds.isFinite, seconds > 0 else { return nil }
        let minutes = max(1, Int(ceil(seconds / 60)))
        if minutes < 60 { return "\(minutes) 分钟" }
        let hours = minutes / 60
        let remainder = minutes % 60
        return remainder == 0 ? "\(hours) 小时" : "\(hours) 小时 \(remainder) 分钟"
    }

    static func shortDuration(_ seconds: TimeInterval?) -> String? {
        guard let seconds, seconds.isFinite, seconds > 0 else { return nil }
        let minutes = max(1, Int(ceil(seconds / 60)))
        if minutes < 60 { return "\(minutes)分" }
        let hours = minutes / 60
        let remainder = minutes % 60
        return remainder == 0 ? "\(hours)时" : "\(hours)时\(remainder)分"
    }

    static func distance(_ meters: Double?) -> String? {
        guard let meters, meters.isFinite, meters >= 1 else { return nil }
        if meters >= 1000 {
            return String(format: "%.1f 公里", meters / 1000)
        }
        return "\(Int(meters.rounded())) 米"
    }

    /// A local-time estimate, not live arrival data. Callers label it clearly.
    static func clock(after seconds: TimeInterval?, from date: Date = Date()) -> String? {
        guard let seconds, seconds.isFinite, seconds > 0 else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone.autoupdatingCurrent
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date.addingTimeInterval(seconds))
    }

    static func joined(_ parts: [String?]) -> String? {
        let values = parts.compactMap { value -> String? in
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }
        return values.isEmpty ? nil : values.joined(separator: " · ")
    }
}

extension AMapTransitPlan {
    var displayDurationSeconds: TimeInterval? {
        if let totalDurationSeconds, totalDurationSeconds.isFinite, totalDurationSeconds > 0 {
            return totalDurationSeconds
        }
        let sum = steps.compactMap(\.durationSeconds)
            .filter { $0.isFinite && $0 > 0 }
            .reduce(0, +)
        return sum > 0 ? sum : nil
    }

    var costText: String? {
        guard let costYuan, costYuan.isFinite, costYuan >= 0 else { return nil }
        if abs(costYuan.rounded() - costYuan) < 0.05 {
            return "¥\(Int(costYuan.rounded()))"
        }
        return String(format: "¥%.1f", costYuan)
    }

    var walkingText: String? {
        TransitText.distance(totalWalkingDistanceMeters)
    }

    /// Compact recap below the line badges and option chips.
    var overviewText: String {
        var parts = [transferSummary]
        if let distance = TransitText.distance(totalDistanceMeters) {
            parts.append("全程 \(distance)")
        }
        if let walkingText { parts.append("步行 \(walkingText)") }
        if let costText { parts.append("约 \(costText)") }
        if isNightService { parts.append("含夜班车") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Shared route strip and option chips

/// Short visual sequence: [walk] [ride line] [walk]. It shows ride line names
/// prominently in blue and keeps walking in a muted grey capsule.
struct TravelTransitRouteStrip: View {
    let plan: AMapTransitPlan

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(plan.steps) { step in
                    TransitStepBadge(step: step)
                }
            }
            .padding(.vertical, 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("路线：" + plan.lineNames.joined(separator: "，"))
    }
}

private struct TransitStepBadge: View {
    let step: AMapTransitPlan.Step

    private var title: String {
        if step.kind.isRide { return step.title }
        if let short = TransitText.shortDuration(step.durationSeconds) {
            return "步行 \(short)"
        }
        return "步行"
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: step.kind.symbol)
                .font(.system(size: 10, weight: .bold))
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            if step.kind.isRide, let short = TransitText.shortDuration(step.durationSeconds) {
                Text(short)
                    .font(.caption2.weight(.semibold))
                    .opacity(0.86)
            }
        }
        .foregroundStyle(step.kind.isRide ? Color.white : TransitPalette.walking)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            step.kind.isRide ? TransitPalette.blueFill : TransitPalette.walkTint,
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// The horizontally scrolling time chips at the top of a transit card. Every
/// chip is one complete AMap alternative, ordered as returned.
struct TravelTransitOptionStrip: View {
    let options: [AMapTransitOption]
    let selectedIndex: Int
    let onSelect: (Int) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options.indices, id: \.self) { index in
                    if options.indices.contains(index) {
                        optionButton(options[index], index: index)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func optionButton(_ option: AMapTransitOption, index: Int) -> some View {
        let isSelected = index == selectedIndex
        let time = TransitText.duration(option.plan.displayDurationSeconds) ?? "方案 \(index + 1)"
        return Button {
            onSelect(index)
        } label: {
            VStack(spacing: 2) {
                Text(time)
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                Text(option.plan.headline)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.white : Theme.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minWidth: 78, maxWidth: 230, minHeight: 48)
            .background(
                isSelected ? TransitPalette.blueFill : Theme.surfaceAlt,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isSelected ? Color.clear : Theme.separator, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("方案 \(index + 1)，\(time)，\(option.plan.headline)\(isSelected ? "，当前选中" : "")")
        .accessibilityHint("选择后地图会切换到这条线路")
    }
}

// MARK: - Map footer

/// Compact panel above the bottom edge of the map. It mirrors the main
/// elements of a transit picker: alternatives in a horizontal strip, then a
/// selected-plan recap with a blue ride, grey walks and the fare/arrival. When
/// a day has several consecutive legs, a small leg picker keeps the footer
/// bounded instead of stacking every detailed itinerary on the map.
struct TravelMapTransitDock: View {
    let plan: TravelMapRoadPlan
    let onOpen: () -> Void
    let onSelectOption: (String, Int) -> Void

    @State private var focusedLegID: String?

    private var legs: [TravelMapRoadLeg] { plan.transitLegs }

    private var focusedLeg: TravelMapRoadLeg? {
        guard let focusedLegID,
              let picked = legs.first(where: { $0.id == focusedLegID }) else {
            return legs.first
        }
        return picked
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            dockHeader
            if legs.count > 1 { legPicker }
            if let leg = focusedLeg {
                if leg.transitOptions.count > 1 {
                    TravelTransitOptionStrip(
                        options: leg.transitOptions,
                        selectedIndex: leg.selectedTransitOptionIndex,
                        onSelect: { index in onSelectOption(leg.id, index) }
                    )
                }
                TravelTransitDockSummary(leg: leg, onOpen: onOpen)
            }
        }
        .padding(14)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Theme.separator, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.10), radius: 8, x: 0, y: 2)
    }

    private var dockHeader: some View {
        HStack(spacing: 6) {
            Label("公交方案", systemImage: "bus.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
            if let p = focusedLeg?.transitPlan {
                Text("· \(p.transferSummary)")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button(action: onOpen) {
                HStack(spacing: 3) {
                    Text("线路与站点")
                    Image(systemName: "chevron.up")
                        .font(.caption2.weight(.bold))
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(TransitPalette.blue)
            }
            .buttonStyle(.borderless)
            .accessibilityHint("查看完整步行、上下车和途经站点")
        }
    }

    private var legPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(Array(legs.enumerated()), id: \.element.id) { index, leg in
                    let isFocused = focusedLeg?.id == leg.id
                    Button {
                        focusedLegID = leg.id
                        Haptics.selection()
                    } label: {
                        HStack(spacing: 4) {
                            Text("第 \(index + 1) 段")
                                .font(.caption2.weight(.semibold))
                            if let p = leg.transitPlan {
                                Text(p.headline)
                                    .font(.caption2.weight(.medium))
                                    .lineLimit(1)
                            }
                        }
                        .foregroundStyle(isFocused ? Color.white : Theme.textPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            isFocused ? TransitPalette.blueFill : Theme.surfaceAlt,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("第 \(index + 1) 段，\(leg.transitPlan?.headline ?? "")\(isFocused ? "，当前显示" : "")")
                }
            }
        }
    }
}

private struct TravelTransitDockSummary: View {
    let leg: TravelMapRoadLeg
    let onOpen: () -> Void

    var body: some View {
        if let plan = leg.transitPlan {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 9) {
                    if leg.originName != nil || leg.destinationName != nil {
                        TravelTransitEndpointsRow(
                            originName: leg.originName,
                            destinationName: leg.destinationName
                        )
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(TransitText.duration(plan.displayDurationSeconds) ?? "公交方案")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Theme.textPrimary)
                            .monospacedDigit()
                        if let walk = plan.walkingText {
                            Text("步行 \(walk)")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer(minLength: 5)
                        if let arrival = TransitText.clock(after: plan.displayDurationSeconds) {
                            Text("预计 \(arrival) 到达")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(TransitPalette.blue)
                        }
                    }
                    TravelTransitRouteStrip(plan: plan)
                    HStack(spacing: 6) {
                        Text(plan.overviewText)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(2)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("起点 \(leg.originName ?? "起点")，终点 \(leg.destinationName ?? "终点")，\(plan.headline)，\(plan.overviewText)")
            .accessibilityHint("打开完整公交线路、步行指引与途经站点")
        }
    }
}

/// Mirrors the endpoint badges drawn at the first/last coordinates of the
/// selected transit option, with the full stop names from the itinerary.
private struct TravelTransitEndpointsRow: View {
    let originName: String?
    let destinationName: String?

    private var originLabel: String {
        let trimmed = originName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "起点" : trimmed
    }

    private var destinationLabel: String {
        let trimmed = destinationName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "终点" : trimmed
    }

    var body: some View {
        HStack(spacing: 5) {
            endpointBadge("起", color: Color(uiColor: TravelMapRoutePalette.startBadge))
            Text(originLabel)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
            Image(systemName: "arrow.right")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
            endpointBadge("终", color: Color(uiColor: TravelMapRoutePalette.endBadge))
            Text(destinationLabel)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("起点：\(originLabel)，终点：\(destinationLabel)")
    }

    private func endpointBadge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Color.white)
            .frame(width: 19, height: 19)
            .background(color, in: Circle())
            .accessibilityHidden(true)
    }
}

// MARK: - Full directions sheet

struct TravelMapTransitDetailsView: View {
    @Environment(\.dismiss) private var dismiss
    let plan: TravelMapRoadPlan
    let onSelectOption: (String, Int) -> Void

    private var transitLegs: [TravelMapRoadLeg] { plan.transitLegs }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    introCard
                    ForEach(Array(transitLegs.enumerated()), id: \.element.id) { index, leg in
                        TravelTransitLegCard(
                            leg: leg,
                            legNumber: index + 1,
                            showsLegNumber: transitLegs.count > 1,
                            onSelectOption: { optionIndex in
                                onSelectOption(leg.id, optionIndex)
                            }
                        )
                    }
                    disclaimer
                }
                .padding(Theme.pagePadding)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("公交线路详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 5) {
            Label("高德地图 · 公共交通", systemImage: "bus.fill")
                .font(.headline)
                .foregroundStyle(TransitPalette.blue)
            Text("点按时间胶囊切换其他方案，地图上的蓝色箭头步行段与蓝色乘车线路会随之更新。每个方案均标注起点、终点和预计到达时间；展开每一段，可查看线路方向、上下车站及途经站点。")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 16)
    }

    private var disclaimer: some View {
        Label(
            "路线信息由高德地图提供，仅供行程预览；预计到达时间按当前时刻与行程时长估算，不含实时到站、车辆位置或发车时刻。高德公交接口未返回实时拥挤度，乘车段统一用蓝色显示。实际线路、站点运营、票价与换乘请以高德地图 App 或现场信息为准。",
            systemImage: "info.circle"
        )
        .font(.footnote)
        .foregroundStyle(Theme.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct TravelTransitLegCard: View {
    let leg: TravelMapRoadLeg
    let legNumber: Int
    let showsLegNumber: Bool
    let onSelectOption: (Int) -> Void

    private var options: [AMapTransitOption] { leg.transitOptions }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showsLegNumber {
                Text("第 \(legNumber) 段行程")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(TransitPalette.blue)
            }
            if options.count > 1 {
                TravelTransitOptionStrip(
                    options: options,
                    selectedIndex: leg.selectedTransitOptionIndex,
                    onSelect: onSelectOption
                )
            }
            if let option = leg.selectedTransitOption {
                if leg.originName != nil || leg.destinationName != nil {
                    TravelTransitEndpointsRow(
                        originName: leg.originName,
                        destinationName: leg.destinationName
                    )
                }
                TravelTransitPlanHeader(plan: option.plan)
                Divider()
                    .overlay(Theme.separator)
                TravelTransitPlanTimeline(plan: option.plan)
            } else {
                Text("暂无可展示的公共交通线路")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 16)
    }
}

private struct TravelTransitPlanHeader: View {
    let plan: AMapTransitPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(TransitText.duration(plan.displayDurationSeconds) ?? "公交方案")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
                if let walkingText = plan.walkingText {
                    Text("步行 \(walkingText)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 6)
                if let arrival = TransitText.clock(after: plan.displayDurationSeconds) {
                    Text("预计 \(arrival) 到达")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(TransitPalette.blue)
                }
            }
            Text(plan.headline)
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            TravelTransitRouteStrip(plan: plan)
            Text(plan.overviewText)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct TravelTransitPlanTimeline: View {
    let plan: AMapTransitPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(plan.steps) { step in
                if step.kind == .walking {
                    TravelTransitWalkRow(step: step)
                } else {
                    TravelTransitRideBlock(step: step)
                }
            }
        }
    }
}

private struct TravelTransitWalkRow: View {
    let step: AMapTransitPlan.Step

    private var cleanDetail: String? {
        guard let raw = step.detail?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }
        return raw
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "figure.walk")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(TransitPalette.walking)
                .frame(width: 30, height: 30)
                .background(TransitPalette.walkTint, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("步行")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    if let distance = TransitText.distance(step.distanceMeters) {
                        Text(distance)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    if let duration = TransitText.duration(step.durationSeconds) {
                        Text("· \(duration)")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                if let cleanDetail {
                    Text(cleanDetail)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct TravelTransitRideBlock: View {
    let step: AMapTransitPlan.Step

    private var boardingStop: String? {
        clean(step.boardingStop)
    }

    private var alightingStop: String? {
        clean(step.alightingStop)
    }

    private var direction: String? {
        clean(step.direction)
    }

    private var serviceHours: String? {
        clean(step.serviceHours)
    }

    private var metrics: String? {
        var parts: [String] = []
        if let count = step.stopCount, count > 0 {
            parts.append("乘 \(count) 站")
        }
        if let duration = TransitText.duration(step.durationSeconds) {
            parts.append(duration)
        }
        if let distance = TransitText.distance(step.distanceMeters) {
            parts.append(distance)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let boardingStop {
                TravelTransitStationRow(label: "上车站", name: boardingStop, isBoarding: true)
            }
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    Circle()
                        .fill(TransitPalette.blueFill)
                        .frame(width: 30, height: 30)
                    Image(systemName: step.kind.symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.white)
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 7) {
                    Text(step.title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            TransitPalette.blueFill,
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                        .fixedSize(horizontal: false, vertical: true)
                    if let direction {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Image(systemName: "arrow.right")
                                .font(.caption2.weight(.bold))
                            Text("往 \(direction) 方向")
                                .font(.subheadline.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(Theme.textPrimary)
                    }
                    if let metrics {
                        Text(metrics)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let serviceHours {
                        Label(serviceHours, systemImage: "clock")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    TravelTransitViaStops(
                        stops: step.viaStopNames,
                        totalStops: step.stopCount
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(
                    TransitPalette.blueTint,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
            }
            if let alightingStop {
                TravelTransitStationRow(label: "下车站", name: alightingStop, isBoarding: false)
            }
        }
    }

    private func clean(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}

private struct TravelTransitStationRow: View {
    let label: String
    let name: String
    let isBoarding: Bool

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                if isBoarding {
                    Circle()
                        .fill(TransitPalette.blueFill)
                        .frame(width: 17, height: 17)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.88), lineWidth: 2)
                        )
                } else {
                    Circle()
                        .fill(Theme.surface)
                        .frame(width: 17, height: 17)
                        .overlay(
                            Circle()
                                .stroke(TransitPalette.blueFill, lineWidth: 3.5)
                        )
                }
            }
            .frame(width: 30, height: 30)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(TransitPalette.blue)
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label)：\(name)")
    }
}

private struct TravelTransitViaStops: View {
    let stops: [String]
    let totalStops: Int?

    private var names: [String] {
        stops.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        if !names.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Text("途经站")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(TransitPalette.blue)
                    if let totalStops, totalStops > 0 {
                        Text("共 \(totalStops) 站")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                    HStack(alignment: .top, spacing: 6) {
                        Circle()
                            .fill(TransitPalette.blueFill.opacity(0.72))
                            .frame(width: 5, height: 5)
                            .padding(.top, 5)
                        Text(name)
                            .font(.caption)
                            .foregroundStyle(Theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.top, 2)
            .accessibilityElement(children: .combine)
        } else if let totalStops, totalStops > 0 {
            Text("乘车 \(totalStops) 站；高德未返回具体途经站名")
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
    }
}
