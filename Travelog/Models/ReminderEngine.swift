import Foundation
import UserNotifications

/// Read-only facts about the content a reminder points at. Resolution never
/// trusts identifiers saved in a notification: it always looks at current data.
struct ReminderTargetInfo: Equatable {
    let kind: ReminderTargetKind
    let id: UUID
    let title: String
    let tripID: UUID?
    let tripTitle: String
    let isActive: Bool
    let inactiveReason: String?
}

struct ReminderScheduleEntry: Equatable {
    let reminder: Reminder
    let target: ReminderTargetInfo
}

struct ReminderSchedulePlan: Equatable {
    let desired: [ReminderScheduleEntry]
    let activeCount: Int

    var overflowCount: Int { max(0, activeCount - desired.count) }
    var desiredIDs: Set<UUID> { Set(desired.map { $0.reminder.id }) }
}

enum ReminderDeliveryState: Equatable {
    case deleted
    case disabled
    case invalidRule
    case targetUnavailable(String)
    case expired
    case notificationsOff(isDenied: Bool)
    case scheduled
    case overflow
    case pending

    var label: String {
        switch self {
        case .deleted: return "已删除"
        case .disabled: return "已关闭"
        case .invalidRule: return "提醒规则无效"
        case .targetUnavailable(let reason): return reason
        case .expired: return "已过期"
        case .notificationsOff(let isDenied): return isDenied ? "通知已关闭" : "通知未开启"
        case .scheduled: return "已安排"
        case .overflow: return "待安排"
        case .pending: return "正在校对"
        }
    }

    var symbol: String {
        switch self {
        case .deleted: return "trash"
        case .disabled: return "bell.slash"
        case .invalidRule: return "exclamationmark.triangle"
        case .targetUnavailable: return "exclamationmark.circle"
        case .expired: return "clock.badge.exclamationmark"
        case .notificationsOff: return "bell.badge.slash"
        case .scheduled: return "checkmark.circle.fill"
        case .overflow: return "hourglass"
        case .pending: return "arrow.triangle.2.circlepath"
        }
    }

    var isScheduled: Bool {
        if case .scheduled = self { return true }
        return false
    }
}

// MARK: - Pure rules and scheduling plan

enum ReminderEngine {
    static let notificationIdentifierPrefix = "reminder."
    static let maxScheduledCount = 60

    // MARK: Target resolution

    /// Resolves the latest on-disk target. A soft-deleted target can still be
    /// described (so settings can explain why it is not scheduled), while a
    /// missing target returns `nil`.
    static func targetInfo(for kind: ReminderTargetKind, id: UUID, in data: AppData) -> ReminderTargetInfo? {
        switch kind {
        case .reservation:
            guard let reservation = data.reservations.first(where: { $0.id == id }) else { return nil }
            let trip = data.trips.first(where: { $0.id == reservation.tripID })
            let title = reservation.title.trimmed.isEmpty ? "未命名预订" : reservation.title.trimmed
            var inactiveReason: String?
            if reservation.deletedAt != nil {
                inactiveReason = "预订已删除"
            } else if !reservation.isActive {
                inactiveReason = "预订已取消"
            } else if trip == nil || trip?.deletedAt != nil {
                inactiveReason = "所属旅程已删除"
            }
            return ReminderTargetInfo(
                kind: kind,
                id: id,
                title: title,
                tripID: reservation.tripID,
                tripTitle: trip?.title.trimmed ?? "",
                isActive: inactiveReason == nil,
                inactiveReason: inactiveReason
            )

        case .itineraryItem:
            guard let item = data.itineraryItems.first(where: { $0.id == id }) else { return nil }
            let trip = data.trips.first(where: { $0.id == item.tripID })
            let title = item.title.trimmed.isEmpty ? "未命名行程" : item.title.trimmed
            var inactiveReason: String?
            if item.deletedAt != nil {
                inactiveReason = "行程已删除"
            } else if trip == nil || trip?.deletedAt != nil {
                inactiveReason = "所属旅程已删除"
            }
            return ReminderTargetInfo(
                kind: kind,
                id: id,
                title: title,
                tripID: item.tripID,
                tripTitle: trip?.title.trimmed ?? "",
                isActive: inactiveReason == nil,
                inactiveReason: inactiveReason
            )

        case .memo:
            guard let memo = data.memos.first(where: { $0.id == id }) else { return nil }
            let title = memo.displayTitle.trimmed
            let trip = memo.tripID.flatMap { tripID in data.trips.first(where: { $0.id == tripID }) }
            var inactiveReason: String?
            if memo.deletedAt != nil {
                inactiveReason = "备忘已删除"
            } else if memo.isArchived {
                inactiveReason = "备忘已归档"
            } else if memo.isComplete {
                inactiveReason = "清单已完成"
            } else if let ownerTripID = memo.tripID,
                      trip == nil || trip?.deletedAt != nil {
                inactiveReason = "所属旅程已删除"
            }
            return ReminderTargetInfo(
                kind: kind,
                id: id,
                title: title.isEmpty ? "未命名备忘" : title,
                tripID: memo.tripID,
                tripTitle: trip?.title.trimmed ?? "",
                isActive: inactiveReason == nil,
                inactiveReason: inactiveReason
            )
        }
    }

    /// The trip that scopes a reminder's thread and rule calculation.
    static func tripID(for kind: ReminderTargetKind, id: UUID, in data: AppData) -> UUID? {
        switch kind {
        case .reservation:
            return data.reservations.first(where: { $0.id == id })?.tripID
        case .itineraryItem:
            return data.itineraryItems.first(where: { $0.id == id })?.tripID
        case .memo:
            return data.memos.first(where: { $0.id == id })?.tripID
        }
    }

    // MARK: Rule resolution

    /// Converts an editable rule into an absolute instant. Calendar-based rules
    /// take the reservation's local start date (or the trip's stored local
    /// dates) as their day baseline and interpret the chosen clock time in the
    /// reminder's explicit time zone.
    static func resolveFireAt(
        rule: ReminderRule,
        timeZoneID: String,
        targetKind: ReminderTargetKind,
        targetID: UUID,
        in data: AppData
    ) -> Date? {
        guard rule.isValid, rule.isApplicable(to: targetKind),
              let zone = TimeZone(identifier: timeZoneID) else { return nil }

        switch rule {
        case .reservationBefore(let minutes):
            guard targetKind == .reservation,
                  let reservation = data.reservations.first(where: { $0.id == targetID }) else { return nil }
            return reservation.startAt.addingTimeInterval(-Double(minutes) * 60)

        case .reservationCalendar(let daysBefore, let hour, let minute):
            guard targetKind == .reservation,
                  let reservation = data.reservations.first(where: { $0.id == targetID }) else { return nil }
            let startZone = TimeZone(identifier: reservation.startTimeZoneID) ?? zone
            let baseline = LocalDate(reservation.startAt, in: startZone).adding(days: -daysBefore)
            return baseline.date(in: zone, hour: hour, minute: minute)

        case .itineraryBefore(let minutes):
            guard targetKind == .itineraryItem,
                  let item = data.itineraryItems.first(where: { $0.id == targetID }),
                  let startAt = item.startAt else { return nil }
            return startAt.addingTimeInterval(-Double(minutes) * 60)

        case .itineraryCalendar(let daysBefore, let hour, let minute):
            guard targetKind == .itineraryItem,
                  let item = data.itineraryItems.first(where: { $0.id == targetID }),
                  let startAt = item.startAt else { return nil }
            let startZone = TimeZone(identifier: item.timeZoneID) ?? zone
            let baseline = LocalDate(startAt, in: startZone).adding(days: -daysBefore)
            return baseline.date(in: zone, hour: hour, minute: minute)

        case .tripStart(let offset, let hour, let minute),
             .tripEnd(let offset, let hour, let minute):
            guard let ownerTripID = tripID(for: targetKind, id: targetID, in: data),
                  let trip = data.trips.first(where: { $0.id == ownerTripID }) else { return nil }
            let baseline: LocalDate
            switch rule {
            case .tripStart: baseline = trip.startLocalDate
            case .tripEnd: baseline = trip.endLocalDate
            default: return nil
            }
            return baseline.adding(days: offset).date(in: zone, hour: hour, minute: minute)
        }
    }

    /// Recalculates every valid rule in place before a save. Returns true when
    /// at least one `fireAt` changed. Absolute reminders are untouched and past
    /// reminders remain in storage (they are simply not scheduled).
    @discardableResult
    static func recalculateRules(in data: inout AppData, now: Date = Date()) -> Bool {
        var changed = false
        for index in data.reminders.indices {
            let reminder = data.reminders[index]
            guard reminder.deletedAt == nil, let rule = reminder.rule else { continue }
            guard rule.isValid, rule.isApplicable(to: reminder.targetKind) else { continue }
            guard let resolved = resolveFireAt(
                rule: rule,
                timeZoneID: reminder.timeZoneID,
                targetKind: reminder.targetKind,
                targetID: reminder.targetID,
                in: data
            ) else { continue }
            if abs(resolved.timeIntervalSince(reminder.fireAt)) >= 0.5 {
                data.reminders[index].fireAt = resolved
                if data.reminders[index].updatedAt < now {
                    data.reminders[index].updatedAt = now
                }
                changed = true
            }
        }
        return changed
    }

    // MARK: Schedule plan

    /// Active future reminders, sorted by fire time then id, capped at 60. This
    /// is the single source of truth for both adding and reconciling pending
    /// notification requests.
    static func schedulePlan(in data: AppData, now: Date = Date()) -> ReminderSchedulePlan {
        var active: [ReminderScheduleEntry] = []
        for reminder in data.reminders {
            guard reminder.deletedAt == nil, reminder.isEnabled,
                  reminder.timeZone != nil else { continue }
            if reminder.hasInvalidRule { continue }
            var effective = reminder
            if let rule = reminder.rule {
                guard rule.isValid, rule.isApplicable(to: reminder.targetKind) else { continue }
                guard let resolved = resolveFireAt(
                    rule: rule,
                    timeZoneID: reminder.timeZoneID,
                    targetKind: reminder.targetKind,
                    targetID: reminder.targetID,
                    in: data
                ) else { continue }
                effective.fireAt = resolved
            }
            guard effective.fireAt > now else { continue }
            guard let info = targetInfo(for: reminder.targetKind, id: reminder.targetID, in: data),
                  info.isActive else { continue }
            active.append(ReminderScheduleEntry(reminder: effective, target: info))
        }
        active.sort {
            if $0.reminder.fireAt != $1.reminder.fireAt {
                return $0.reminder.fireAt < $1.reminder.fireAt
            }
            return $0.reminder.id.uuidString < $1.reminder.id.uuidString
        }
        return ReminderSchedulePlan(
            desired: Array(active.prefix(maxScheduledCount)),
            activeCount: active.count
        )
    }

    static func notificationIdentifier(for reminderID: UUID) -> String {
        notificationIdentifierPrefix + reminderID.uuidString.lowercased()
    }

    static func threadIdentifier(forTripID tripID: UUID?) -> String {
        guard let tripID else { return "travelog.inbox" }
        return "trip." + tripID.uuidString.lowercased()
    }

    static func deliveryState(
        for reminder: Reminder,
        in data: AppData,
        now: Date = Date(),
        authorizationStatus: UNAuthorizationStatus,
        scheduledIDs: Set<UUID>
    ) -> ReminderDeliveryState {
        if reminder.deletedAt != nil { return .deleted }
        if !reminder.isEnabled { return .disabled }
        if reminder.hasInvalidRule { return .invalidRule }
        if let rule = reminder.rule, (!rule.isValid || !rule.isApplicable(to: reminder.targetKind)) {
            return .invalidRule
        }
        guard reminder.timeZone != nil else { return .invalidRule }
        guard let info = targetInfo(for: reminder.targetKind, id: reminder.targetID, in: data) else {
            return .targetUnavailable("目标已删除")
        }
        if !info.isActive {
            return .targetUnavailable(info.inactiveReason ?? "目标不可用")
        }
        let effectiveFireAt: Date
        if let rule = reminder.rule {
            guard let resolved = resolveFireAt(
                rule: rule,
                timeZoneID: reminder.timeZoneID,
                targetKind: reminder.targetKind,
                targetID: reminder.targetID,
                in: data
            ) else {
                return .targetUnavailable("缺少可用的开始时间")
            }
            effectiveFireAt = resolved
        } else {
            effectiveFireAt = reminder.fireAt
        }
        if effectiveFireAt <= now { return .expired }
        let allowed = notificationsAllowed(authorizationStatus)
        if !allowed {
            return .notificationsOff(isDenied: authorizationStatus == .denied)
        }
        let plan = schedulePlan(in: data, now: now)
        if !plan.desiredIDs.contains(reminder.id) { return .overflow }
        if scheduledIDs.contains(reminder.id) { return .scheduled }
        return .pending
    }

    static func notificationsAllowed(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }

    // MARK: Notification content

    /// The notification's title and body contain only a conservative time,
    /// place and title summary. Confirmation numbers, notes, addresses and
    /// attachment names never enter the notification payload.
    static func makeNotificationRequest(for entry: ReminderScheduleEntry, in data: AppData) -> UNNotificationRequest {
        let reminder = entry.reminder
        let target = entry.target
        let content = UNMutableNotificationContent()
        content.title = notificationTitle(tripTitle: target.tripTitle, targetTitle: target.title)
        content.body = notificationBody(for: reminder, target: target, in: data)
        content.sound = .default
        content.threadIdentifier = threadIdentifier(forTripID: target.tripID)
        var userInfo: [String: Any] = [
            "v": 1,
            "route": "reminder",
            "reminderID": reminder.id.uuidString,
            "targetKind": reminder.targetKind.rawValue,
            "targetID": reminder.targetID.uuidString
        ]
        if let tripID = target.tripID {
            userInfo["tripID"] = tripID.uuidString
        }
        content.userInfo = userInfo

        let zone = reminder.timeZone ?? TimeZone.current
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        var components = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: reminder.fireAt
        )
        components.calendar = calendar
        components.timeZone = zone
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(
            identifier: notificationIdentifier(for: reminder.id),
            content: content,
            trigger: trigger
        )
    }

    /// Body text is also used by previews. `data` is optional because the
    /// notification builder already resolved the target; preview callers can
    /// pass current data for the target's own time zone.
    static func notificationBody(for reminder: Reminder, target: ReminderTargetInfo, in data: AppData?) -> String {
        switch target.kind {
        case .reservation:
            guard let data,
                  let reservation = data.reservations.first(where: { $0.id == target.id }) else {
                return "请提前确认时间与地点。"
            }
            let zoneID = reservation.startTimeZoneID
            let time = "\(DateText.monthDayTime(reservation.startAt, timeZoneID: zoneID))（\(AppTimeZones.shortLabel(zoneID))）"
            let venue = shortened(reservation.locationName.trimmed, limit: 40)
            let place = venue.isEmpty ? "地点待确认" : venue
            return "\(time)，\(place)。请提前确认时间与地点。"

        case .itineraryItem:
            guard let data,
                  let item = data.itineraryItems.first(where: { $0.id == target.id }) else {
                return "出发前请确认行程安排。"
            }
            let when: String
            if item.isAllDay || item.startAt == nil {
                when = "\(item.localDay.monthDayText) 全天"
            } else if let startAt = item.startAt {
                when = "\(DateText.monthDayTime(startAt, timeZoneID: item.timeZoneID))（\(AppTimeZones.shortLabel(item.timeZoneID))）"
            } else {
                when = item.localDay.monthDayText
            }
            let place = shortened(item.locationName.trimmed, limit: 40)
            return place.isEmpty ? "\(when)，\(shortened(target.title, limit: 40))" : "\(when)，\(place)"

        case .memo:
            return shortened(target.title, limit: 60)
        }
    }

    static func notificationTitle(tripTitle: String, targetTitle: String) -> String {
        let cleanTrip = tripTitle.trimmed
        let trip = shortened(cleanTrip.isEmpty ? "旅迹" : cleanTrip, limit: 28)
        // " · " is three characters. Keep the trip name intact and use what is
        // left for the target, trimming the target first.
        let remaining = max(8, 60 - trip.count - 3)
        let target = shortened(targetTitle.trimmed.isEmpty ? "提醒" : targetTitle.trimmed, limit: remaining)
        return "\(trip) · \(target)"
    }

    private static func shortened(_ value: String, limit: Int) -> String {
        let singleLine = value
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard singleLine.count > limit, limit > 0 else { return singleLine }
        return String(singleLine.prefix(max(0, limit - 1))) + "…"
    }
}

extension Notification.Name {
    /// Posted after a successful database write (or a recovery import). Views
    /// use it to ask the reminder coordinator to reconcile system notifications.
    static let travelogDataDidChange = Notification.Name("travelog.dataDidChange")
}
