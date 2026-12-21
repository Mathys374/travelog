import Foundation

// MARK: - Reminder target

enum ReminderTargetKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case reservation
    case itineraryItem
    case memo

    var id: String { rawValue }

    var label: String {
        switch self {
        case .reservation: return "预订"
        case .itineraryItem: return "行程"
        case .memo: return "备忘"
        }
    }

    var symbol: String {
        switch self {
        case .reservation: return "ticket.fill"
        case .itineraryItem: return "signpost.right.fill"
        case .memo: return "checklist"
        }
    }
}

// MARK: - Reminder rule

/// The editable definition behind a reminder. The materialised absolute time is
/// stored separately as `Reminder.fireAt`, so notification delivery never has to
/// interpret this rule again.
enum ReminderRule: Hashable, Codable {
    /// A fixed duration before the reservation start (exact elapsed time).
    case reservationBefore(minutes: Int)
    /// A local calendar time before the reservation's local start date.
    case reservationCalendar(daysBefore: Int, hour: Int, minute: Int)
    /// A fixed duration before an itinerary item's start time.
    case itineraryBefore(minutes: Int)
    /// A local calendar time relative to an itinerary item's local start date.
    case itineraryCalendar(daysBefore: Int, hour: Int, minute: Int)
    /// A local calendar time relative to the trip's start date.
    case tripStart(daysOffset: Int, hour: Int, minute: Int)
    /// A local calendar time relative to the trip's end date.
    case tripEnd(daysOffset: Int, hour: Int, minute: Int)

    static let minutesRange = 1...43_200
    static let daysRange = 0...365
    static let dayOffsetsRange = -365...365

    var isValid: Bool {
        switch self {
        case .reservationBefore(let minutes):
            return ReminderRule.minutesRange.contains(minutes)
        case .reservationCalendar(let days, let hour, let minute):
            return ReminderRule.daysRange.contains(days)
                && (0...23).contains(hour)
                && (0...59).contains(minute)
        case .itineraryBefore(let minutes):
            return ReminderRule.minutesRange.contains(minutes)
        case .itineraryCalendar(let days, let hour, let minute):
            return ReminderRule.daysRange.contains(days)
                && (0...23).contains(hour)
                && (0...59).contains(minute)
        case .tripStart(let offset, let hour, let minute),
             .tripEnd(let offset, let hour, let minute):
            return ReminderRule.dayOffsetsRange.contains(offset)
                && (0...23).contains(hour)
                && (0...59).contains(minute)
        }
    }

    func isApplicable(to kind: ReminderTargetKind) -> Bool {
        switch self {
        case .reservationBefore, .reservationCalendar:
            return kind == .reservation
        case .itineraryBefore, .itineraryCalendar:
            return kind == .itineraryItem
        case .tripStart, .tripEnd:
            return true
        }
    }

    var title: String {
        switch self {
        case .reservationBefore: return "预订开始前"
        case .reservationCalendar: return "预订日前"
        case .itineraryBefore: return "行程开始前"
        case .itineraryCalendar: return "行程开始日前"
        case .tripStart: return "旅程开始前后"
        case .tripEnd: return "旅程结束前后"
        }
    }

    /// A short, time-zone independent explanation for lists and settings.
    var detailText: String {
        switch self {
        case .reservationBefore(let minutes):
            return "预订开始前 \(ReminderRule.durationText(minutes: minutes))"
        case .reservationCalendar(let daysBefore, let hour, let minute):
            let dayText = daysBefore == 0 ? "预订开始当天" : "预订开始前 \(daysBefore) 天"
            return "\(dayText) \(ReminderRule.clockText(hour: hour, minute: minute))"
        case .itineraryBefore(let minutes):
            return "行程开始前 \(ReminderRule.durationText(minutes: minutes))"
        case .itineraryCalendar(let daysBefore, let hour, let minute):
            let dayText = daysBefore == 0 ? "行程开始当天" : "行程开始前 \(daysBefore) 天"
            return "\(dayText) \(ReminderRule.clockText(hour: hour, minute: minute))"
        case .tripStart(let offset, let hour, let minute):
            return "\(ReminderRule.offsetText(prefix: "旅程开始", offset: offset)) \(ReminderRule.clockText(hour: hour, minute: minute))"
        case .tripEnd(let offset, let hour, let minute):
            return "\(ReminderRule.offsetText(prefix: "旅程结束", offset: offset)) \(ReminderRule.clockText(hour: hour, minute: minute))"
        }
    }

    static func durationText(minutes: Int) -> String {
        if minutes % 1_440 == 0 { return "\(minutes / 1_440) 天" }
        if minutes % 60 == 0 { return "\(minutes / 60) 小时" }
        if minutes > 60 { return "\(minutes / 60) 小时 \(minutes % 60) 分钟" }
        return "\(minutes) 分钟"
    }

    static func clockText(hour: Int, minute: Int) -> String {
        String(format: "%02d:%02d", hour, minute)
    }

    static func offsetText(prefix: String, offset: Int) -> String {
        if offset == 0 { return "\(prefix)当天" }
        return offset < 0 ? "\(prefix)前 \(-offset) 天" : "\(prefix)后 \(offset) 天"
    }

    // MARK: Codable helpers for Reminder.ruleJSON

    func encodedJSON() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func decoded(from json: String) -> ReminderRule? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(ReminderRule.self, from: data)
    }
}

// MARK: - Reminder

struct Reminder: Identifiable, Codable, Hashable {
    var id: UUID
    var targetKind: ReminderTargetKind
    var targetID: UUID
    /// Absolute instant calculated from the rule (or selected directly for an
    /// absolute reminder). Delivery uses this value only.
    var fireAt: Date
    var timeZoneID: String
    /// `nil` means a fixed absolute date/time. A non-nil value is the JSON
    /// encoding of `ReminderRule`.
    var ruleJSON: String?
    var isEnabled: Bool
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        targetKind: ReminderTargetKind,
        targetID: UUID,
        fireAt: Date = Date(),
        timeZoneID: String = TimeZone.current.identifier,
        ruleJSON: String? = nil,
        isEnabled: Bool = true,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.targetKind = targetKind
        self.targetID = targetID
        self.fireAt = fireAt
        self.timeZoneID = timeZoneID
        self.ruleJSON = ruleJSON
        self.isEnabled = isEnabled
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    var rule: ReminderRule? {
        guard let ruleJSON else { return nil }
        return ReminderRule.decoded(from: ruleJSON)
    }

    var hasInvalidRule: Bool {
        ruleJSON != nil && rule == nil
    }

    var timeZone: TimeZone? {
        TimeZone(identifier: timeZoneID)
    }

    var ruleDisplayText: String {
        if let rule {
            return rule.detailText
        }
        return ruleJSON == nil ? "固定日期时间" : "规则无法解析"
    }
}
