import Foundation

/// A calendar day with no time zone attached.
///
/// Trips use calendar days for their start and end, while journal entries and
/// itinerary items also keep a time zone so an absolute moment can be mapped
/// back to the day it happened for the traveller.
struct LocalDate: Hashable, Comparable, Codable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init(_ date: Date, in timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.year = components.year ?? 1970
        self.month = components.month ?? 1
        self.day = components.day ?? 1
    }

    init?(_ iso: String) {
        let parts = iso.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]),
              LocalDate.isValid(year: year, month: month, day: day) else {
            return nil
        }
        self.init(year: year, month: month, day: day)
    }

    static func today(in timeZone: TimeZone) -> LocalDate {
        LocalDate(Date(), in: timeZone)
    }

    var isoString: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    var description: String { isoString }

    var monthDayText: String { "\(month)月\(day)日" }
    var shortDateText: String { "\(month)/\(day)" }
    var fullDateText: String { "\(year)年\(month)月\(day)日" }
    var yearMonthText: String { "\(year)年\(month)月" }

    var weekdayName: String {
        let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let index = max(0, min(names.count - 1, weekdayIndex - 1))
        return names[index]
    }

    var monthDayWeekdayText: String { "\(month)月\(day)日 \(weekdayName)" }

    /// 1 = Sunday, 7 = Saturday.
    private var weekdayIndex: Int {
        LocalDate.utcCalendar.component(.weekday, from: utcNoon)
    }

    private var utcNoon: Date {
        LocalDate.utcCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
            ?? Date(timeIntervalSince1970: 0)
    }

    func date(in timeZone: TimeZone, hour: Int = 0, minute: Int = 0) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
    }

    func adding(days: Int) -> LocalDate {
        guard let base = date(in: LocalDate.utc, hour: 12),
              let shifted = LocalDate.utcCalendar.date(byAdding: .day, value: days, to: base) else {
            return self
        }
        return LocalDate(shifted, in: LocalDate.utc)
    }

    /// Number of calendar days from this date to `other`.
    func days(to other: LocalDate) -> Int {
        guard let from = date(in: LocalDate.utc, hour: 12),
              let to = other.date(in: LocalDate.utc, hour: 12) else { return 0 }
        return LocalDate.utcCalendar.dateComponents([.day], from: from, to: to).day ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(isoString)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let value = LocalDate(raw) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "无效日期：\(raw)")
        }
        self = value
    }

    static func < (lhs: LocalDate, rhs: LocalDate) -> Bool {
        if lhs.year != rhs.year { return lhs.year < rhs.year }
        if lhs.month != rhs.month { return lhs.month < rhs.month }
        return lhs.day < rhs.day
    }

    private static let utc: TimeZone = {
        TimeZone(secondsFromGMT: 0) ?? TimeZone.current
    }()

    private static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return calendar
    }()

    private static func isValid(year: Int, month: Int, day: Int) -> Bool {
        guard (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day) else {
            return false
        }
        let components = DateComponents(year: year, month: month, day: day)
        guard let date = utcCalendar.date(from: components) else {
            return false
        }
        let roundTrip = utcCalendar.dateComponents([.year, .month, .day], from: date)
        return roundTrip.year == year && roundTrip.month == month && roundTrip.day == day
    }
}

/// Date formatting helpers. Every user-facing time is rendered in the time zone
/// that belongs to the record, never implicitly in the device's zone.
enum DateText {
    static func time(_ date: Date, timeZoneID: String) -> String {
        string(date, format: "HH:mm", timeZoneID: timeZoneID)
    }

    static func monthDay(_ date: Date, timeZoneID: String) -> String {
        string(date, format: "M月d日", timeZoneID: timeZoneID)
    }

    static func monthDayTime(_ date: Date, timeZoneID: String) -> String {
        string(date, format: "M月d日 HH:mm", timeZoneID: timeZoneID)
    }

    static func fullDateTime(_ date: Date, timeZoneID: String) -> String {
        string(date, format: "yyyy年M月d日 HH:mm", timeZoneID: timeZoneID)
    }

    static func yearMonthDay(_ date: Date) -> String {
        string(date, format: "yyyy年M月d日", timeZoneID: TimeZone.current.identifier)
    }

    private static func string(_ date: Date, format: String, timeZoneID: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: timeZoneID) ?? TimeZone.current
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}

/// Friendly labels for the time zones most travellers pick from. The full
/// identifier stays visible so there is never any ambiguity.
enum AppTimeZones {
    static let common: [String] = [
        "Asia/Shanghai",
        "Asia/Hong_Kong",
        "Asia/Taipei",
        "Asia/Tokyo",
        "Asia/Seoul",
        "Asia/Singapore",
        "Asia/Bangkok",
        "Asia/Kolkata",
        "Asia/Dubai",
        "Europe/London",
        "Europe/Paris",
        "Europe/Rome",
        "Europe/Athens",
        "Europe/Istanbul",
        "Europe/Moscow",
        "Africa/Cairo",
        "America/New_York",
        "America/Chicago",
        "America/Denver",
        "America/Los_Angeles",
        "America/Vancouver",
        "America/Mexico_City",
        "America/Sao_Paulo",
        "Australia/Perth",
        "Australia/Sydney",
        "Pacific/Auckland",
        "Pacific/Honolulu"
    ]

    private static let aliases: [String: String] = [
        "Asia/Shanghai": "北京时间",
        "Asia/Hong_Kong": "香港时间",
        "Asia/Taipei": "台北时间",
        "Asia/Tokyo": "日本时间",
        "Asia/Seoul": "韩国时间",
        "Asia/Singapore": "新加坡时间",
        "Asia/Bangkok": "泰国时间",
        "Asia/Kolkata": "印度时间",
        "Asia/Dubai": "迪拜时间",
        "Europe/London": "伦敦时间",
        "Europe/Paris": "巴黎时间",
        "Europe/Rome": "罗马时间",
        "Europe/Athens": "雅典时间",
        "Europe/Istanbul": "伊斯坦布尔时间",
        "Europe/Moscow": "莫斯科时间",
        "Africa/Cairo": "开罗时间",
        "America/New_York": "纽约时间",
        "America/Chicago": "芝加哥时间",
        "America/Denver": "丹佛时间",
        "America/Los_Angeles": "洛杉矶时间",
        "America/Vancouver": "温哥华时间",
        "America/Mexico_City": "墨西哥城时间",
        "America/Sao_Paulo": "圣保罗时间",
        "Australia/Perth": "珀斯时间",
        "Australia/Sydney": "悉尼时间",
        "Pacific/Auckland": "新西兰时间",
        "Pacific/Honolulu": "夏威夷时间"
    ]

    static func label(_ id: String) -> String {
        if let alias = aliases[id] { return "\(alias) · \(id)" }
        return id
    }

    static func shortLabel(_ id: String) -> String {
        aliases[id] ?? id
    }

    /// Common choices, with the currently selected zone kept available even if
    /// it is not part of the short list.
    static func options(including id: String) -> [String] {
        var values = common
        if !values.contains(id) { values.insert(id, at: 0) }
        return values
    }
}
