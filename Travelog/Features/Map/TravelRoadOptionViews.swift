import SwiftUI

/// Bottom-of-map controls for driving, walking and cycling. The map footer
/// stays compact: one leg at a time, the alternatives for that leg as a
/// horizontal picker, then the endpoint names and arrival estimate.
struct TravelMapRoadDock: View {
    let plan: TravelMapRoadPlan
    let onSelectOption: (String, Int) -> Void

    @State private var focusedLegID: String?

    private var legs: [TravelMapRoadLeg] {
        plan.legs.filter { $0.mode != .transit && $0.isRoadRoute }
    }

    private var focusedLeg: TravelMapRoadLeg? {
        guard let focusedLegID,
              let picked = legs.first(where: { $0.id == focusedLegID }) else {
            return legs.first
        }
        return picked
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if legs.count > 1 { legPicker }
            if let leg = focusedLeg {
                if leg.routeOptions.count > 1 {
                    TravelRoadOptionStrip(
                        options: leg.routeOptions,
                        selectedIndex: leg.selectedRouteOptionIndex,
                        mode: leg.mode,
                        onSelect: { index in onSelectOption(leg.id, index) }
                    )
                }
                TravelRoadDockSummary(leg: leg)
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

    private var header: some View {
        HStack(spacing: 6) {
            Label("\(plan.mode.label)方案", systemImage: plan.mode.symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
            if legs.count > 1 {
                Text("· 共 \(legs.count) 段")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 4)
            if plan.mode == .driving,
               focusedLeg?.selectedRouteOption?.hasTrafficData == true {
                Text("高德路况")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
            }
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
                            if let destination = leg.destinationName {
                                Text(destination)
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
                    .accessibilityLabel("第 \(index + 1) 段，前往 \(leg.destinationName ?? "终点")\(isFocused ? "，当前显示" : "")")
                }
            }
        }
    }
}

/// Alternative cards for a driving / walking / cycling leg. The layout is
/// intentionally the same as the transit option strip so switching a plan
/// feels familiar regardless of how the traveller is getting there.
private struct TravelRoadOptionStrip: View {
    let options: [AMapRouteOption]
    let selectedIndex: Int
    let mode: TravelMapTravelMode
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

    private func optionButton(_ option: AMapRouteOption, index: Int) -> some View {
        let isSelected = index == selectedIndex
        let duration = TransitText.duration(option.durationSeconds) ?? "方案 \(index + 1)"
        let distance = TransitText.distance(option.distanceMeters)
        let spokenDistance = distance.map { "，\($0)" } ?? ""
        let current = isSelected ? "，当前选中" : ""
        return Button {
            onSelect(index)
        } label: {
            HStack(spacing: 7) {
                Image(systemName: mode.symbol)
                    .font(.caption.weight(.semibold))
                    .opacity(0.9)
                VStack(alignment: .leading, spacing: 2) {
                    Text(duration)
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                    HStack(spacing: 4) {
                        Text("方案 \(index + 1)")
                        if let distance { Text("· \(distance)") }
                    }
                    .font(.caption2.weight(.medium))
                    .opacity(0.88)
                    .lineLimit(1)
                }
            }
            .foregroundStyle(isSelected ? Color.white : Theme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 48)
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
        .accessibilityLabel("方案 \(index + 1)，\(duration)\(spokenDistance)\(current)")
        .accessibilityHint("选择后地图会切换到这条路线")
    }
}

private struct TravelRoadDockSummary: View {
    let leg: TravelMapRoadLeg

    private var arrivalText: String? {
        TransitText.clock(after: leg.expectedTravelTime)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            TravelRoadEndpointsRow(
                originName: leg.originName,
                destinationName: leg.destinationName
            )
            Divider()
                .overlay(Theme.separator)
            HStack(alignment: .center, spacing: 7) {
                Image(systemName: leg.mode.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(roadAccent)
                Text(TransitText.duration(leg.expectedTravelTime) ?? "时长未知")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
                if let distance = TransitText.distance(leg.distanceMeters) {
                    Text(distance)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 5)
                if let arrivalText {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("预计到达")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                        Text(arrivalText)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(TransitPalette.blue)
                            .monospacedDigit()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("预计 \(arrivalText) 到达")
                }
            }
            TravelRoadLegend(leg: leg)
        }
    }

    private var roadAccent: Color {
        leg.mode == .driving
            ? Color(uiColor: TravelMapRoutePalette.line)
            : TransitPalette.blue
    }
}

private struct TravelRoadEndpointsRow: View {
    let originName: String?
    let destinationName: String?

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

    private var originLabel: String {
        let trimmed = originName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "起点" : trimmed
    }

    private var destinationLabel: String {
        let trimmed = destinationName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "终点" : trimmed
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

/// One compact, honest key for the two different line treatments. AMap's
/// driving paths supply TMC status; its transit response has no crowding
/// field, so public transit stays uniformly blue on the map.
private struct TravelRoadLegend: View {
    let leg: TravelMapRoadLeg

    var body: some View {
        if leg.mode == .driving {
            if leg.selectedRouteOption?.hasTrafficData == true {
                HStack(spacing: 10) {
                    trafficKey("畅通", .smooth)
                    trafficKey("缓行", .slow)
                    trafficKey("拥堵", .congested)
                    trafficKey("严重", .severe)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("路况颜色：绿色畅通，黄色缓行，橙色拥堵，红色严重拥堵")
            } else {
                Label("本次规划未返回路况色段，路线暂以蓝色显示。", systemImage: "info.circle")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(uiColor: TravelMapRoutePalette.lightRoute))
                    .frame(width: 22, height: 5)
                    .overlay(
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(Color.black.opacity(0.10), lineWidth: 0.5)
                    )
                Text("\(leg.mode.label)路线 · 浅蓝色")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 0)
            }
        }
    }

    private func trafficKey(_ title: String, _ level: AMapTrafficLevel) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Color(uiColor: TravelMapRoutePalette.trafficColor(level)))
                .frame(width: 14, height: 5)
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize()
        }
        .accessibilityHidden(true)
    }
}
