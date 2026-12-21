import Foundation

// MARK: - Shared helpers

extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// A tiny set of text helpers used for previews and for stripping common
/// Markdown markers without adding a third-party parser.
enum MarkdownLite {
    static func plain(_ markdown: String) -> String {
        let normalized = markdown.replacingOccurrences(of: "\r\n", with: "\n")
        var pieces: [String] = []
        for rawLine in normalized.components(separatedBy: "\n") {
            var line = rawLine.trimmed
            if line.hasPrefix("#") {
                while line.hasPrefix("#") { line.removeFirst() }
                line = line.trimmed
            } else if line.hasPrefix(">") {
                line = String(line.dropFirst()).trimmed
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                line = String(line.dropFirst(2)).trimmed
            }
            guard !line.isEmpty else { continue }
            line = line
                .replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "__", with: "")
                .replacingOccurrences(of: "`", with: "")
                .replacingOccurrences(
                    of: #"\[([^\]]+)\]\([^)]+\)"#,
                    with: "$1",
                    options: .regularExpression
                )
            if !line.isEmpty { pieces.append(line) }
        }
        return pieces.joined(separator: " ")
    }
}

// MARK: - Trips

enum TripStatus: String {
    case ongoing
    case upcoming
    case ended

    var label: String {
        switch self {
        case .ongoing: return "进行中"
        case .upcoming: return "即将出发"
        case .ended: return "已结束"
        }
    }

    var symbol: String {
        switch self {
        case .ongoing: return "location.fill"
        case .upcoming: return "clock.fill"
        case .ended: return "checkmark.seal.fill"
        }
    }
}

struct Trip: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var destinationName: String
    var startLocalDate: LocalDate
    var endLocalDate: LocalDate
    var timeZoneID: String
    var companions: String
    var summary: String
    var colorToken: String
    var placeLocation: PlaceLocation?
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        title: String,
        destinationName: String,
        startLocalDate: LocalDate,
        endLocalDate: LocalDate,
        timeZoneID: String,
        companions: String = "",
        summary: String = "",
        colorToken: String = "teal",
        placeLocation: PlaceLocation? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.destinationName = destinationName
        self.startLocalDate = startLocalDate
        self.endLocalDate = endLocalDate
        self.timeZoneID = timeZoneID
        self.companions = companions
        self.summary = summary
        self.colorToken = colorToken
        self.placeLocation = placeLocation
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? TimeZone.current }

    var dayCount: Int { max(1, startLocalDate.days(to: endLocalDate) + 1) }

    var allDates: [LocalDate] {
        let count = min(dayCount, 370)
        return (0..<count).map { startLocalDate.adding(days: $0) }
    }

    func contains(_ day: LocalDate) -> Bool {
        day >= startLocalDate && day <= endLocalDate
    }

    func status(on today: LocalDate) -> TripStatus {
        if today < startLocalDate { return .upcoming }
        if today > endLocalDate { return .ended }
        return .ongoing
    }

    func dayNumber(on day: LocalDate) -> Int {
        startLocalDate.days(to: day) + 1
    }

    func statusLine(on today: LocalDate) -> String {
        switch status(on: today) {
        case .upcoming:
            let days = today.days(to: startLocalDate)
            return days == 1 ? "明天出发" : "还有 \(days) 天出发"
        case .ongoing:
            return "第 \(dayNumber(on: today)) 天 · 共 \(dayCount) 天"
        case .ended:
            return "已结束 · 共 \(dayCount) 天"
        }
    }

    func label(for day: LocalDate) -> String {
        let toStart = startLocalDate.days(to: day)
        if toStart < 0 { return "行前 \(abs(toStart)) 天" }
        if day > endLocalDate { return "行后 \(endLocalDate.days(to: day)) 天" }
        return "第 \(toStart + 1) 天"
    }

    var dateRangeText: String {
        if startLocalDate.year == endLocalDate.year {
            if startLocalDate.month == endLocalDate.month {
                return "\(startLocalDate.year)年\(startLocalDate.month)月\(startLocalDate.day)日 – \(endLocalDate.day)日"
            }
            return "\(startLocalDate.year)年\(startLocalDate.month)月\(startLocalDate.day)日 – \(endLocalDate.month)月\(endLocalDate.day)日"
        }
        return "\(startLocalDate.fullDateText) – \(endLocalDate.fullDateText)"
    }

    var compactDateRange: String {
        "\(startLocalDate.shortDateText) – \(endLocalDate.shortDateText)"
    }
}

// MARK: - Journal

enum Mood: String, CaseIterable, Codable, Identifiable {
    case happy
    case calm
    case excited
    case tired
    case surprised
    case grateful
    case mixed

    var id: String { rawValue }

    var label: String {
        switch self {
        case .happy: return "开心"
        case .calm: return "平静"
        case .excited: return "兴奋"
        case .tired: return "疲惫"
        case .surprised: return "惊喜"
        case .grateful: return "感激"
        case .mixed: return "复杂"
        }
    }

    var symbol: String {
        switch self {
        case .happy: return "sun.max.fill"
        case .calm: return "leaf.fill"
        case .excited: return "sparkles"
        case .tired: return "moon.stars.fill"
        case .surprised: return "star.fill"
        case .grateful: return "heart.fill"
        case .mixed: return "cloud.sun.fill"
        }
    }
}

struct JournalEntry: Identifiable, Codable, Hashable {
    var id: UUID
    var tripID: UUID?
    var title: String
    var bodyMarkdown: String
    var occurredAt: Date
    var localDay: LocalDate
    var timeZoneID: String
    var locationName: String
    var placeLocation: PlaceLocation?
    var mood: Mood?
    var tags: [String]
    var isFavorite: Bool
    var imageIDs: [UUID]
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        tripID: UUID? = nil,
        title: String = "",
        bodyMarkdown: String = "",
        occurredAt: Date = Date(),
        localDay: LocalDate? = nil,
        timeZoneID: String = TimeZone.current.identifier,
        locationName: String = "",
        placeLocation: PlaceLocation? = nil,
        mood: Mood? = nil,
        tags: [String] = [],
        isFavorite: Bool = false,
        imageIDs: [UUID] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.tripID = tripID
        self.title = title
        self.bodyMarkdown = bodyMarkdown
        self.occurredAt = occurredAt
        self.localDay = localDay ?? LocalDate(occurredAt, in: TimeZone(identifier: timeZoneID) ?? TimeZone.current)
        self.timeZoneID = timeZoneID
        self.locationName = locationName
        self.placeLocation = placeLocation
        self.mood = mood
        self.tags = tags
        self.isFavorite = isFavorite
        self.imageIDs = imageIDs
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? TimeZone.current }

    var displayTitle: String {
        let value = title.trimmed
        return value.isEmpty ? "无题记录" : value
    }

    var plainBody: String { MarkdownLite.plain(bodyMarkdown) }

    var hasContent: Bool {
        !title.trimmed.isEmpty || !plainBody.trimmed.isEmpty || !imageIDs.isEmpty
    }
}

// MARK: - Itinerary

enum ItineraryKind: String, CaseIterable, Codable, Identifiable {
    case transport
    case stay
    case food
    case activity
    case note
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .transport: return "交通"
        case .stay: return "住宿"
        case .food: return "餐饮"
        case .activity: return "活动"
        case .note: return "备注"
        case .other: return "其他"
        }
    }

    var symbol: String {
        switch self {
        case .transport: return "tram.fill"
        case .stay: return "bed.double.fill"
        case .food: return "fork.knife"
        case .activity: return "figure.walk"
        case .note: return "note.text"
        case .other: return "circle.grid.2x2.fill"
        }
    }
}

struct ItineraryItem: Identifiable, Codable, Hashable {
    var id: UUID
    var tripID: UUID
    var localDay: LocalDate
    var title: String
    var kind: ItineraryKind
    var isAllDay: Bool
    var startAt: Date?
    var endAt: Date?
    var timeZoneID: String
    var locationName: String
    var placeLocation: PlaceLocation?
    var notes: String
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        tripID: UUID,
        localDay: LocalDate,
        title: String,
        kind: ItineraryKind = .activity,
        isAllDay: Bool = false,
        startAt: Date? = nil,
        endAt: Date? = nil,
        timeZoneID: String = TimeZone.current.identifier,
        locationName: String = "",
        placeLocation: PlaceLocation? = nil,
        notes: String = "",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.tripID = tripID
        self.localDay = localDay
        self.title = title
        self.kind = kind
        self.isAllDay = isAllDay
        self.startAt = startAt
        self.endAt = endAt
        self.timeZoneID = timeZoneID
        self.locationName = locationName
        self.placeLocation = placeLocation
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? TimeZone.current }

    var timeText: String {
        if isAllDay { return "全天" }
        guard let startAt else { return "待定" }
        return DateText.time(startAt, timeZoneID: timeZoneID)
    }

    var timeRangeText: String {
        if isAllDay { return "全天" }
        guard let startAt else { return "时间待定" }
        let start = DateText.time(startAt, timeZoneID: timeZoneID)
        guard let endAt else { return start }
        let endDay = LocalDate(endAt, in: timeZone)
        let suffix = endDay == localDay ? "" : "（\(endDay.shortDateText)）"
        return "\(start) – \(DateText.time(endAt, timeZoneID: timeZoneID))\(suffix)"
    }
}

// MARK: - Reservations

enum ReservationKind: String, CaseIterable, Codable, Identifiable {
    case flight
    case train
    case hotel
    case car
    case restaurant
    case ticket
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .flight: return "航班"
        case .train: return "火车"
        case .hotel: return "住宿"
        case .car: return "租车"
        case .restaurant: return "餐厅"
        case .ticket: return "门票"
        case .other: return "其他"
        }
    }

    var symbol: String {
        switch self {
        case .flight: return "airplane"
        case .train: return "tram.fill"
        case .hotel: return "bed.double.fill"
        case .car: return "car.fill"
        case .restaurant: return "fork.knife"
        case .ticket: return "ticket.fill"
        case .other: return "square.grid.2x2.fill"
        }
    }
}

enum ReservationStatus: String, Codable {
    case active
    case cancelled

    var label: String {
        self == .active ? "有效" : "已取消"
    }
}

struct Reservation: Identifiable, Codable, Hashable {
    var id: UUID
    var tripID: UUID
    var kind: ReservationKind
    var title: String
    var provider: String
    var confirmationNumber: String
    var startAt: Date
    var startTimeZoneID: String
    var endAt: Date?
    var endTimeZoneID: String?
    var locationName: String
    var placeLocation: PlaceLocation?
    var notes: String
    var status: ReservationStatus
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        tripID: UUID,
        kind: ReservationKind = .hotel,
        title: String,
        provider: String = "",
        confirmationNumber: String = "",
        startAt: Date,
        startTimeZoneID: String,
        endAt: Date? = nil,
        endTimeZoneID: String? = nil,
        locationName: String = "",
        placeLocation: PlaceLocation? = nil,
        notes: String = "",
        status: ReservationStatus = .active,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.tripID = tripID
        self.kind = kind
        self.title = title
        self.provider = provider
        self.confirmationNumber = confirmationNumber
        self.startAt = startAt
        self.startTimeZoneID = startTimeZoneID
        self.endAt = endAt
        self.endTimeZoneID = endTimeZoneID
        self.locationName = locationName
        self.placeLocation = placeLocation
        self.notes = notes
        self.status = status
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    var startTimeZone: TimeZone { TimeZone(identifier: startTimeZoneID) ?? TimeZone.current }
    var endTimeZone: TimeZone {
        TimeZone(identifier: endTimeZoneID ?? startTimeZoneID) ?? TimeZone.current
    }

    var startLocalDay: LocalDate { LocalDate(startAt, in: startTimeZone) }

    var isActive: Bool { status == .active }

    /// Cards and rows never show the full confirmation number.
    var maskedConfirmation: String {
        let value = confirmationNumber.trimmed
        guard !value.isEmpty else { return "" }
        if value.count >= 6 {
            return "•••• \(value.suffix(4))"
        }
        return String(repeating: "•", count: max(1, value.count))
    }

    var timeRangeText: String {
        let start = DateText.monthDayTime(startAt, timeZoneID: startTimeZoneID)
        guard let endAt else { return start }
        let end = DateText.monthDayTime(endAt, timeZoneID: endTimeZoneID ?? startTimeZoneID)
        return "\(start) – \(end)"
    }
}

// MARK: - Memos

enum MemoKind: String, CaseIterable, Codable, Identifiable {
    case checklist
    case note

    var id: String { rawValue }

    var label: String {
        self == .checklist ? "待办清单" : "笔记"
    }

    var symbol: String {
        self == .checklist ? "checklist" : "note.text"
    }
}

struct ChecklistItem: Identifiable, Codable, Hashable {
    var id: UUID
    var text: String
    var isDone: Bool
    var completedAt: Date?
    var createdAt: Date

    init(
        id: UUID = UUID(),
        text: String,
        isDone: Bool = false,
        completedAt: Date? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.text = text
        self.isDone = isDone
        self.completedAt = completedAt
        self.createdAt = createdAt
    }
}

struct Memo: Identifiable, Codable, Hashable {
    var id: UUID
    var tripID: UUID?
    var kind: MemoKind
    var title: String
    var bodyMarkdown: String
    var isPinned: Bool
    var isArchived: Bool
    var items: [ChecklistItem]
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        tripID: UUID? = nil,
        kind: MemoKind = .checklist,
        title: String = "",
        bodyMarkdown: String = "",
        isPinned: Bool = false,
        isArchived: Bool = false,
        items: [ChecklistItem] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.tripID = tripID
        self.kind = kind
        self.title = title
        self.bodyMarkdown = bodyMarkdown
        self.isPinned = isPinned
        self.isArchived = isArchived
        self.items = items
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    var displayTitle: String {
        let value = title.trimmed
        if !value.isEmpty { return value }
        if kind == .note {
            let plain = MarkdownLite.plain(bodyMarkdown)
            if !plain.isEmpty { return plain }
        }
        return kind == .checklist ? "未命名清单" : "无题笔记"
    }

    var doneCount: Int { items.filter { $0.isDone }.count }
    var totalCount: Int { items.count }
    var progressFraction: Double {
        guard totalCount > 0 else { return 0 }
        return Double(doneCount) / Double(totalCount)
    }
    var progressText: String { "\(doneCount)/\(totalCount)" }
    var isComplete: Bool { totalCount > 0 && doneCount == totalCount }
    var plainBody: String { MarkdownLite.plain(bodyMarkdown) }
}

// MARK: - On-disk state

struct AppData: Codable {
    static let currentSchemaVersion = 3

    var schemaVersion: Int
    var trips: [Trip]
    var journalEntries: [JournalEntry]
    var itineraryItems: [ItineraryItem]
    var reservations: [Reservation]
    var memos: [Memo]
    var reminders: [Reminder]

    init(
        schemaVersion: Int = AppData.currentSchemaVersion,
        trips: [Trip] = [],
        journalEntries: [JournalEntry] = [],
        itineraryItems: [ItineraryItem] = [],
        reservations: [Reservation] = [],
        memos: [Memo] = [],
        reminders: [Reminder] = []
    ) {
        self.schemaVersion = schemaVersion
        self.trips = trips
        self.journalEntries = journalEntries
        self.itineraryItems = itineraryItems
        self.reservations = reservations
        self.memos = memos
        self.reminders = reminders
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.trips = try container.decodeIfPresent([Trip].self, forKey: .trips) ?? []
        self.journalEntries = try container.decodeIfPresent([JournalEntry].self, forKey: .journalEntries) ?? []
        self.itineraryItems = try container.decodeIfPresent([ItineraryItem].self, forKey: .itineraryItems) ?? []
        self.reservations = try container.decodeIfPresent([Reservation].self, forKey: .reservations) ?? []
        self.memos = try container.decodeIfPresent([Memo].self, forKey: .memos) ?? []
        self.reminders = try container.decodeIfPresent([Reminder].self, forKey: .reminders) ?? []
    }

    var isEmpty: Bool {
        trips.isEmpty && journalEntries.isEmpty && itineraryItems.isEmpty
            && reservations.isEmpty && memos.isEmpty && reminders.isEmpty
    }
}
