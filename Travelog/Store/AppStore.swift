import Foundation
import SwiftUI

// MARK: - Trash

struct TrashItem: Identifiable {
    enum Kind: String {
        case trip
        case entry
        case itinerary
        case reservation
        case memo

        var label: String {
            switch self {
            case .trip: return "旅程"
            case .entry: return "记录"
            case .itinerary: return "行程"
            case .reservation: return "预订"
            case .memo: return "备忘"
            }
        }

        var symbol: String {
            switch self {
            case .trip: return "suitcase.rolling.fill"
            case .entry: return "book.pages.fill"
            case .itinerary: return "calendar.day.timeline.left"
            case .reservation: return "ticket.fill"
            case .memo: return "checklist"
            }
        }
    }

    let kind: Kind
    let entityID: UUID
    let title: String
    let subtitle: String
    let deletedAt: Date

    var id: String { "\(kind.rawValue)-\(entityID.uuidString)" }
}

// MARK: - Store

/// The single source of truth for the app. Every mutation updates the in-memory
/// value, writes the JSON database atomically, and publishes the change to SwiftUI.
final class AppStore: ObservableObject {
    static let trashRetentionDays = 30
    static let trashLifetime: TimeInterval = TimeInterval(trashRetentionDays) * 24 * 60 * 60

    @Published private(set) var data: AppData
    @Published var saveError: String?
    @Published var loadNotice: String?
    /// The database could not be loaded or safely migrated. The original file
    /// is kept intact, and every ordinary mutation is rejected while this is
    /// true. A validated backup import is the only write allowed to leave this
    /// mode, and only when a verified recovery copy of the original exists.
    @Published private(set) var isReadOnly = false

    let databaseURL: URL
    private var allowsProtectedDatabaseReplacement = false
    /// Last state known to be on disk. A failed write restores this snapshot so
    /// the UI never keeps a mutation that the database rejected.
    private var lastSavedData: AppData
    private var isBatchingChanges = false

    static let readOnlyMessage = "当前为数据保护模式，未写入本机数据库。原文件已保留，请先导入兼容的备份。"

    /// True while the recovery screen can safely replace the protected
    /// database. A verified copy of the original file is required first so a
    /// failed migration or unsupported-version database is never lost.
    var canImportRecoveryBackup: Bool {
        !isReadOnly || allowsProtectedDatabaseReplacement
    }

    init(databaseURL: URL = AppPaths.databaseURL) {
        AppPaths.prepare()
        self.databaseURL = databaseURL
        let loaded = Self.read(from: databaseURL)
        self.data = loaded.data
        self.lastSavedData = loaded.data
        self.loadNotice = loaded.notice
        self.isReadOnly = loaded.isProtected
        self.allowsProtectedDatabaseReplacement = loaded.allowsReplacement
        if !loaded.isProtected {
            purgeExpiredTrash()
            cleanupOrphanImages()
        }
    }

    // MARK: Persistence

    private static func read(from url: URL) -> (
        data: AppData,
        notice: String?,
        isProtected: Bool,
        allowsReplacement: Bool
    ) {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else { return (AppData(), nil, false, false) }
        do {
            let raw = try Data(contentsOf: url)
            if raw.isEmpty { return (AppData(), nil, false, false) }
            let decoded = try AppCoding.decoder().decode(AppData.self, from: raw)
            guard (1...AppData.currentSchemaVersion).contains(decoded.schemaVersion) else {
                // Keep a verified recovery copy before allowing a compatible
                // backup import to replace the original database.
                let recoveryURL = Self.makeRecoveryCopy(of: url, prefix: "unsupported")
                let notice: String
                if let recoveryURL {
                    notice = "本地数据版本为 \(decoded.schemaVersion)，当前版本支持数据版本 1 到 \(AppData.currentSchemaVersion)。原文件已保留，并另存了恢复副本 \(recoveryURL.lastPathComponent)。本次不会自动写入；请导入兼容的备份恢复。"
                } else {
                    notice = "本地数据版本为 \(decoded.schemaVersion)，当前版本支持数据版本 1 到 \(AppData.currentSchemaVersion)。原文件已保留，但未能另存恢复副本；为保护原文件，本次不会写入，也暂不允许导入覆盖。请先释放存储空间后重新打开 App。"
                }
                return (
                    AppData(),
                    notice,
                    true,
                    recoveryURL != nil
                )
            }
            if decoded.schemaVersion < AppData.currentSchemaVersion {
                var migrated = decoded
                migrated.schemaVersion = AppData.currentSchemaVersion
                ReminderEngine.recalculateRules(in: &migrated)
                guard let backupURL = Self.makeRecoveryCopy(of: url, prefix: "pre-v\(decoded.schemaVersion)") else {
                    return (
                        decoded,
                        "已读取版本 \(decoded.schemaVersion) 数据，但未能保存升级前副本。为保护原文件，本次不升级、不清理照片，也不允许用导入覆盖原数据库。请先释放存储空间后重新打开 App 再试。",
                        true,
                        false
                    )
                }
                do {
                    let encoded = try AppCoding.encoder().encode(migrated)
                    try encoded.write(to: url, options: .atomic)
                } catch {
                    return (
                        migrated,
                        "已读取本机数据，但升级到版本 \(AppData.currentSchemaVersion) 时写入失败：\(error.localizedDescription)。原文件保持不变，已保留升级前副本 \(backupURL.lastPathComponent)，本次不会写入新的修改；可以导入兼容的备份恢复。",
                        true,
                        true
                    )
                }
                return (migrated, nil, false, false)
            }
            return (decoded, nil, false, false)
        } catch {
            let recoveryURL = Self.makeRecoveryCopy(of: url, prefix: "recovery")
            if let recoveryURL {
                return (
                    AppData(),
                    "读取本地数据失败，已保留恢复副本 \(recoveryURL.lastPathComponent)。为避免覆盖原文件，本次不清理照片；你可以导入兼容的备份恢复。",
                    true,
                    true
                )
            }
            return (
                AppData(),
                "读取本地数据失败，且未能另存恢复副本。为避免覆盖唯一原文件，本次不会写入或清理照片，也暂不允许导入覆盖。请先释放存储空间后重新打开 App。",
                true,
                false
            )
        }
    }

    /// Copies a database that cannot be safely opened. A unique suffix avoids
    /// overwriting an earlier recovery copy created during the same second.
    private static func makeRecoveryCopy(of url: URL, prefix: String) -> URL? {
        let stamp = Int(Date().timeIntervalSince1970)
        let suffix = UUID().uuidString.prefix(8).lowercased()
        let destination = url.deletingLastPathComponent()
            .appendingPathComponent("travelog.\(prefix)-\(stamp)-\(suffix).json")
        do {
            try FileManager.default.copyItem(at: url, to: destination)
            return destination
        } catch {
            return nil
        }
    }

    /// Call at the start of every mutation, before touching in-memory data.
    private func ensureWritable() -> Bool {
        guard !isReadOnly else {
            saveError = Self.readOnlyMessage
            return false
        }
        return true
    }

    @discardableResult
    func persist() -> Bool {
        if isBatchingChanges { return true }
        guard !isReadOnly else {
            saveError = Self.readOnlyMessage
            return false
        }
        do {
            // Derived reminder times are part of the saved state. Recalculating
            // before encoding keeps the database and the notification plan in
            // sync after an anchor changed. A failed write restores the
            // previous snapshot below, including the previous fire times.
            ReminderEngine.recalculateRules(in: &data)
            let directory = databaseURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoded = try AppCoding.encoder().encode(data)
            try encoded.write(to: databaseURL, options: .atomic)
            saveError = nil
            lastSavedData = data
            NotificationCenter.default.post(name: .travelogDataDidChange, object: nil)
            return true
        } catch {
            data = lastSavedData
            saveError = "保存失败：\(error.localizedDescription)"
            return false
        }
    }

    /// Takes the latest write error so the editor that triggered it can show
    /// the message in its own alert without also raising the root alert.
    @discardableResult
    func takeSaveError() -> String? {
        guard let message = saveError else { return nil }
        saveError = nil
        return message
    }

    /// Runs several mutations as one atomic unit: intermediate `persist()` calls
    /// are held in memory and the database is written once at the end. A failed
    /// write restores the snapshot from before the batch.
    @discardableResult
    func performBatch(_ updates: () -> Void) -> Bool {
        guard ensureWritable() else { return false }
        guard !isBatchingChanges else {
            updates()
            return saveError == nil
        }
        let original = data
        isBatchingChanges = true
        updates()
        isBatchingChanges = false
        guard persist() else {
            data = original
            return false
        }
        return true
    }

    /// Deletes image files that are no longer referenced by any record,
    /// including records that are still in the trash.
    func cleanupOrphanImages() {
        guard !isReadOnly else { return }
        let referenced = Set(data.journalEntries.flatMap { $0.imageIDs })
        ImageStore.shared.deleteOrphans(referenced: referenced)
    }

    /// Permanently removes items that have been in the trash for over 30 days.
    /// Runs at launch and whenever the store is asked to refresh expired trash.
    func purgeExpiredTrash(now: Date = Date()) {
        guard ensureWritable() else { return }
        let cutoff = now.addingTimeInterval(-Self.trashLifetime)
        var mutated = false

        let expiredTripIDs = Set(data.trips.compactMap { trip -> UUID? in
            guard let deletedAt = trip.deletedAt, deletedAt < cutoff else { return nil }
            return trip.id
        })
        if !expiredTripIDs.isEmpty {
            data.trips.removeAll { expiredTripIDs.contains($0.id) }
            data.journalEntries.removeAll { item in
                guard let tripID = item.tripID else { return false }
                return expiredTripIDs.contains(tripID)
            }
            data.itineraryItems.removeAll { expiredTripIDs.contains($0.tripID) }
            data.reservations.removeAll { expiredTripIDs.contains($0.tripID) }
            data.memos.removeAll { item in
                guard let tripID = item.tripID else { return false }
                return expiredTripIDs.contains(tripID)
            }
            mutated = true
        }

        func isExpired(_ deletedAt: Date?) -> Bool {
            guard let deletedAt else { return false }
            return deletedAt < cutoff
        }

        let entriesBefore = data.journalEntries.count
        data.journalEntries.removeAll { isExpired($0.deletedAt) }
        if data.journalEntries.count != entriesBefore { mutated = true }

        let itineraryBefore = data.itineraryItems.count
        data.itineraryItems.removeAll { isExpired($0.deletedAt) }
        if data.itineraryItems.count != itineraryBefore { mutated = true }

        let reservationsBefore = data.reservations.count
        data.reservations.removeAll { isExpired($0.deletedAt) }
        if data.reservations.count != reservationsBefore { mutated = true }

        let memosBefore = data.memos.count
        data.memos.removeAll { isExpired($0.deletedAt) }
        if data.memos.count != memosBefore { mutated = true }

        if removeOrphanReminders() { mutated = true }

        if mutated, persist() {
            cleanupOrphanImages()
        }
    }

    @discardableResult
    func clearAllData() -> Bool {
        guard ensureWritable() else { return false }
        let original = data
        data = AppData()
        guard persist() else {
            data = original
            return false
        }
        cleanupOrphanImages()
        return true
    }

    // MARK: Visibility and read helpers

    private func isHiddenByParent(_ tripID: UUID?, activeIDs: Set<UUID>) -> Bool {
        guard let tripID else { return false }
        return !activeIDs.contains(tripID)
    }

    var activeTrips: [Trip] { data.trips.filter { $0.deletedAt == nil } }
    var activeTripIDs: Set<UUID> { Set(activeTrips.map { $0.id }) }

    /// Active trips ordered for the home screen: ongoing, upcoming, then ended;
    /// within each group the nearest / most recent trip comes first.
    func tripsForHome(on today: LocalDate) -> [Trip] {
        activeTrips.sorted { lhs, rhs in
            let leftOrder = Self.statusOrder(lhs.status(on: today))
            let rightOrder = Self.statusOrder(rhs.status(on: today))
            if leftOrder != rightOrder { return leftOrder < rightOrder }
            switch lhs.status(on: today) {
            case .upcoming: return lhs.startLocalDate < rhs.startLocalDate
            case .ended: return lhs.endLocalDate > rhs.endLocalDate
            case .ongoing: return lhs.startLocalDate < rhs.startLocalDate
            }
        }
    }

    private static func statusOrder(_ status: TripStatus) -> Int {
        switch status {
        case .ongoing: return 0
        case .upcoming: return 1
        case .ended: return 2
        }
    }

    func trip(id: UUID?) -> Trip? {
        guard let id else { return nil }
        return activeTrips.first { $0.id == id }
    }

    // Entries

    var allLiveEntries: [JournalEntry] {
        let activeIDs = activeTripIDs
        return data.journalEntries.filter { !isHiddenByParent($0.tripID, activeIDs: activeIDs) && $0.deletedAt == nil }
    }

    var inboxEntries: [JournalEntry] {
        data.journalEntries
            .filter { $0.deletedAt == nil && $0.tripID == nil }
            .sorted { $0.occurredAt > $1.occurredAt }
    }

    var favoriteEntries: [JournalEntry] {
        allLiveEntries
            .filter { $0.isFavorite }
            .sorted { $0.occurredAt > $1.occurredAt }
    }

    func entries(forTrip tripID: UUID) -> [JournalEntry] {
        data.journalEntries
            .filter { $0.deletedAt == nil && $0.tripID == tripID }
            .sorted { $0.occurredAt > $1.occurredAt }
    }

    func entry(id: UUID) -> JournalEntry? {
        guard let entry = data.journalEntries.first(where: { $0.id == id }), entry.deletedAt == nil else {
            return nil
        }
        if let tripID = entry.tripID, !activeTripIDs.contains(tripID) { return nil }
        return entry
    }

    func entryCount(forTrip tripID: UUID) -> Int {
        data.journalEntries.filter { $0.deletedAt == nil && $0.tripID == tripID }.count
    }

    func photoCount(forTrip tripID: UUID) -> Int {
        data.journalEntries
            .filter { $0.deletedAt == nil && $0.tripID == tripID }
            .reduce(0) { $0 + $1.imageIDs.count }
    }

    // Itinerary

    func itinerary(forTrip tripID: UUID) -> [ItineraryItem] {
        data.itineraryItems
            .filter { $0.deletedAt == nil && $0.tripID == tripID }
            .sorted(by: Self.itinerarySort)
    }

    private static func itinerarySort(_ lhs: ItineraryItem, _ rhs: ItineraryItem) -> Bool {
        if lhs.localDay != rhs.localDay { return lhs.localDay < rhs.localDay }
        if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
        let left = lhs.startAt ?? Date.distantPast
        let right = rhs.startAt ?? Date.distantPast
        if left != right { return left < right }
        return lhs.createdAt < rhs.createdAt
    }

    func itineraryItem(id: UUID) -> ItineraryItem? {
        guard let item = data.itineraryItems.first(where: { $0.id == id }), item.deletedAt == nil,
              activeTripIDs.contains(item.tripID) else { return nil }
        return item
    }

    // Reservations

    func reservations(forTrip tripID: UUID) -> [Reservation] {
        data.reservations
            .filter { $0.deletedAt == nil && $0.tripID == tripID }
            .sorted { $0.startAt < $1.startAt }
    }

    func reservation(id: UUID) -> Reservation? {
        guard let item = data.reservations.first(where: { $0.id == id }), item.deletedAt == nil,
              activeTripIDs.contains(item.tripID) else { return nil }
        return item
    }

    // Memos

    private static func memoSort(_ lhs: Memo, _ rhs: Memo) -> Bool {
        if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
        if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
        return lhs.createdAt > rhs.createdAt
    }

    func memos(inTrip tripID: UUID, includeArchived: Bool = false) -> [Memo] {
        data.memos
            .filter { $0.deletedAt == nil && $0.tripID == tripID && (includeArchived || !$0.isArchived) }
            .sorted(by: Self.memoSort)
    }

    var inboxMemos: [Memo] {
        data.memos
            .filter { $0.deletedAt == nil && $0.tripID == nil && !$0.isArchived }
            .sorted(by: Self.memoSort)
    }

    func allMemos(includeArchived: Bool = false) -> [Memo] {
        let activeIDs = activeTripIDs
        return data.memos
            .filter {
                $0.deletedAt == nil
                    && !isHiddenByParent($0.tripID, activeIDs: activeIDs)
                    && (includeArchived || !$0.isArchived)
            }
            .sorted(by: Self.memoSort)
    }

    func memo(id: UUID) -> Memo? {
        guard let memo = data.memos.first(where: { $0.id == id }), memo.deletedAt == nil else { return nil }
        if let tripID = memo.tripID, !activeTripIDs.contains(tripID) { return nil }
        return memo
    }

    // Reminders

    var allReminders: [Reminder] {
        data.reminders
            .filter { $0.deletedAt == nil }
            .sorted { ($0.fireAt, $0.id.uuidString) < ($1.fireAt, $1.id.uuidString) }
    }

    func reminders(for targetKind: ReminderTargetKind, targetID: UUID) -> [Reminder] {
        data.reminders
            .filter { $0.deletedAt == nil && $0.targetKind == targetKind && $0.targetID == targetID }
            .sorted { ($0.fireAt, $0.id.uuidString) < ($1.fireAt, $1.id.uuidString) }
    }

    func reminder(id: UUID) -> Reminder? {
        guard let reminder = data.reminders.first(where: { $0.id == id }), reminder.deletedAt == nil else {
            return nil
        }
        return reminder
    }

    // Trash

    var trashItems: [TrashItem] {
        let activeIDs = activeTripIDs
        var result: [TrashItem] = []

        for trip in data.trips {
            if let deletedAt = trip.deletedAt {
                result.append(TrashItem(
                    kind: .trip,
                    entityID: trip.id,
                    title: trip.title,
                    subtitle: "\(trip.dateRangeText) · 旅程及其全部内容",
                    deletedAt: deletedAt
                ))
            }
        }

        for entry in data.journalEntries {
            guard let deletedAt = entry.deletedAt,
                  !isHiddenByParent(entry.tripID, activeIDs: activeIDs) else { continue }
            var place = "未归类"
            if let tripID = entry.tripID, let trip = activeTrips.first(where: { $0.id == tripID }) {
                place = trip.title
            }
            result.append(TrashItem(
                kind: .entry,
                entityID: entry.id,
                title: entry.displayTitle,
                subtitle: "记录 · \(place)",
                deletedAt: deletedAt
            ))
        }

        for item in data.itineraryItems {
            guard let deletedAt = item.deletedAt, activeIDs.contains(item.tripID) else { continue }
            let tripTitle = activeTrips.first(where: { $0.id == item.tripID })?.title ?? "未知旅程"
            result.append(TrashItem(
                kind: .itinerary,
                entityID: item.id,
                title: item.title,
                subtitle: "行程 · \(tripTitle)",
                deletedAt: deletedAt
            ))
        }

        for item in data.reservations {
            guard let deletedAt = item.deletedAt, activeIDs.contains(item.tripID) else { continue }
            let tripTitle = activeTrips.first(where: { $0.id == item.tripID })?.title ?? "未知旅程"
            result.append(TrashItem(
                kind: .reservation,
                entityID: item.id,
                title: item.title,
                subtitle: "预订 · \(tripTitle)",
                deletedAt: deletedAt
            ))
        }

        for memo in data.memos {
            guard let deletedAt = memo.deletedAt, !isHiddenByParent(memo.tripID, activeIDs: activeIDs) else { continue }
            var place = "未归类"
            if let tripID = memo.tripID, let trip = activeTrips.first(where: { $0.id == tripID }) {
                place = trip.title
            }
            result.append(TrashItem(
                kind: .memo,
                entityID: memo.id,
                title: memo.displayTitle,
                subtitle: "\(memo.kind.label) · \(place)",
                deletedAt: deletedAt
            ))
        }

        return result.sorted { $0.deletedAt > $1.deletedAt }
    }

    // MARK: Trip mutations

    @discardableResult
    func addTrip(_ trip: Trip) -> UUID {
        guard ensureWritable() else { return trip.id }
        var value = trip
        let now = Date()
        value.createdAt = now
        value.updatedAt = now
        value.deletedAt = nil
        data.trips.append(value)
        persist()
        return value.id
    }

    func updateTrip(_ trip: Trip) {
        guard ensureWritable() else { return }
        guard let index = data.trips.firstIndex(where: { $0.id == trip.id }) else { return }
        var value = trip
        value.createdAt = data.trips[index].createdAt
        value.deletedAt = data.trips[index].deletedAt
        value.updatedAt = Date()
        data.trips[index] = value
        persist()
    }

    func softDeleteTrip(_ id: UUID) {
        guard ensureWritable() else { return }
        guard let index = data.trips.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        data.trips[index].deletedAt = now
        data.trips[index].updatedAt = now
        persist()
    }

    // MARK: Entry mutations

    @discardableResult
    func addEntry(_ entry: JournalEntry) -> UUID {
        guard ensureWritable() else { return entry.id }
        var value = entry
        let now = Date()
        value.createdAt = now
        value.updatedAt = now
        value.deletedAt = nil
        data.journalEntries.append(value)
        persist()
        return value.id
    }

    func updateEntry(_ entry: JournalEntry) {
        guard ensureWritable() else { return }
        guard let index = data.journalEntries.firstIndex(where: { $0.id == entry.id }) else { return }
        var value = entry
        value.createdAt = data.journalEntries[index].createdAt
        value.deletedAt = data.journalEntries[index].deletedAt
        value.updatedAt = Date()
        data.journalEntries[index] = value
        if persist() {
            cleanupOrphanImages()
        }
    }

    func toggleFavorite(_ id: UUID) {
        guard ensureWritable() else { return }
        guard let index = data.journalEntries.firstIndex(where: { $0.id == id }) else { return }
        data.journalEntries[index].isFavorite.toggle()
        data.journalEntries[index].updatedAt = Date()
        persist()
    }

    func softDeleteEntry(_ id: UUID) {
        guard ensureWritable() else { return }
        guard let index = data.journalEntries.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        data.journalEntries[index].deletedAt = now
        data.journalEntries[index].updatedAt = now
        persist()
    }

    func assignEntry(_ id: UUID, to tripID: UUID?) {
        guard ensureWritable() else { return }
        guard let index = data.journalEntries.firstIndex(where: { $0.id == id }) else { return }
        if let tripID, !activeTripIDs.contains(tripID) { return }
        data.journalEntries[index].tripID = tripID
        data.journalEntries[index].updatedAt = Date()
        persist()
    }

    // MARK: Itinerary mutations

    @discardableResult
    func addItinerary(_ item: ItineraryItem) -> UUID {
        guard ensureWritable() else { return item.id }
        var value = item
        let now = Date()
        value.createdAt = now
        value.updatedAt = now
        value.deletedAt = nil
        data.itineraryItems.append(value)
        persist()
        return value.id
    }

    func updateItinerary(_ item: ItineraryItem) {
        guard ensureWritable() else { return }
        guard let index = data.itineraryItems.firstIndex(where: { $0.id == item.id }) else { return }
        var value = item
        value.createdAt = data.itineraryItems[index].createdAt
        value.deletedAt = data.itineraryItems[index].deletedAt
        value.updatedAt = Date()
        data.itineraryItems[index] = value
        persist()
    }

    func softDeleteItinerary(_ id: UUID) {
        guard ensureWritable() else { return }
        guard let index = data.itineraryItems.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        data.itineraryItems[index].deletedAt = now
        data.itineraryItems[index].updatedAt = now
        persist()
    }

    // MARK: Reservation mutations

    @discardableResult
    func addReservation(_ item: Reservation) -> UUID {
        guard ensureWritable() else { return item.id }
        var value = item
        let now = Date()
        value.createdAt = now
        value.updatedAt = now
        value.deletedAt = nil
        data.reservations.append(value)
        persist()
        return value.id
    }

    func updateReservation(_ item: Reservation) {
        guard ensureWritable() else { return }
        guard let index = data.reservations.firstIndex(where: { $0.id == item.id }) else { return }
        var value = item
        value.createdAt = data.reservations[index].createdAt
        value.deletedAt = data.reservations[index].deletedAt
        value.updatedAt = Date()
        data.reservations[index] = value
        persist()
    }

    func setReservationStatus(_ id: UUID, _ status: ReservationStatus) {
        guard ensureWritable() else { return }
        guard let index = data.reservations.firstIndex(where: { $0.id == id }) else { return }
        data.reservations[index].status = status
        data.reservations[index].updatedAt = Date()
        persist()
    }

    func softDeleteReservation(_ id: UUID) {
        guard ensureWritable() else { return }
        guard let index = data.reservations.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        data.reservations[index].deletedAt = now
        data.reservations[index].updatedAt = now
        persist()
    }

    // MARK: Memo mutations

    @discardableResult
    func addMemo(_ memo: Memo) -> UUID {
        guard ensureWritable() else { return memo.id }
        var value = memo
        let now = Date()
        value.createdAt = now
        value.updatedAt = now
        value.deletedAt = nil
        data.memos.append(value)
        persist()
        return value.id
    }

    func updateMemo(_ memo: Memo) {
        guard ensureWritable() else { return }
        guard let index = data.memos.firstIndex(where: { $0.id == memo.id }) else { return }
        var value = memo
        value.createdAt = data.memos[index].createdAt
        value.deletedAt = data.memos[index].deletedAt
        value.updatedAt = Date()
        data.memos[index] = value
        persist()
    }

    func toggleMemoPinned(_ id: UUID) {
        guard ensureWritable() else { return }
        guard let index = data.memos.firstIndex(where: { $0.id == id }) else { return }
        data.memos[index].isPinned.toggle()
        data.memos[index].updatedAt = Date()
        persist()
    }

    func toggleMemoArchived(_ id: UUID) {
        guard ensureWritable() else { return }
        guard let index = data.memos.firstIndex(where: { $0.id == id }) else { return }
        data.memos[index].isArchived.toggle()
        data.memos[index].updatedAt = Date()
        persist()
    }

    func assignMemo(_ id: UUID, to tripID: UUID?) {
        guard ensureWritable() else { return }
        guard let index = data.memos.firstIndex(where: { $0.id == id }) else { return }
        if let tripID, !activeTripIDs.contains(tripID) { return }
        data.memos[index].tripID = tripID
        data.memos[index].updatedAt = Date()
        persist()
    }

    func softDeleteMemo(_ id: UUID) {
        guard ensureWritable() else { return }
        guard let index = data.memos.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        data.memos[index].deletedAt = now
        data.memos[index].updatedAt = now
        persist()
    }

    func addChecklistItem(to memoID: UUID, text: String) {
        guard ensureWritable() else { return }
        let trimmed = text.trimmed
        guard !trimmed.isEmpty,
              let index = data.memos.firstIndex(where: { $0.id == memoID }) else { return }
        data.memos[index].items.append(ChecklistItem(text: trimmed))
        data.memos[index].updatedAt = Date()
        persist()
    }

    func toggleChecklistItem(memoID: UUID, itemID: UUID) {
        guard ensureWritable() else { return }
        guard let memoIndex = data.memos.firstIndex(where: { $0.id == memoID }),
              let itemIndex = data.memos[memoIndex].items.firstIndex(where: { $0.id == itemID }) else { return }
        data.memos[memoIndex].items[itemIndex].isDone.toggle()
        data.memos[memoIndex].items[itemIndex].completedAt =
            data.memos[memoIndex].items[itemIndex].isDone ? Date() : nil
        data.memos[memoIndex].updatedAt = Date()
        persist()
    }

    func deleteChecklistItem(memoID: UUID, itemID: UUID) {
        guard ensureWritable() else { return }
        guard let memoIndex = data.memos.firstIndex(where: { $0.id == memoID }) else { return }
        data.memos[memoIndex].items.removeAll { $0.id == itemID }
        data.memos[memoIndex].updatedAt = Date()
        persist()
    }

    // MARK: Reminder mutations

    /// Creates or updates one reminder. A new reminder receives the normal
    /// timestamps; an existing one keeps its creation time and trash marker.
    func upsertReminder(_ reminder: Reminder) {
        guard ensureWritable() else { return }
        let now = Date()
        var value = reminder
        if let index = data.reminders.firstIndex(where: { $0.id == reminder.id }) {
            value.createdAt = data.reminders[index].createdAt
            value.deletedAt = data.reminders[index].deletedAt
            value.updatedAt = now
            data.reminders[index] = value
        } else {
            value.createdAt = now
            value.updatedAt = now
            value.deletedAt = nil
            data.reminders.append(value)
        }
        persist()
    }

    func setReminderEnabled(_ id: UUID, isEnabled: Bool) {
        guard ensureWritable() else { return }
        guard let index = data.reminders.firstIndex(where: { $0.id == id && $0.deletedAt == nil }) else { return }
        guard data.reminders[index].isEnabled != isEnabled else { return }
        data.reminders[index].isEnabled = isEnabled
        data.reminders[index].updatedAt = Date()
        persist()
    }

    func softDeleteReminder(_ id: UUID) {
        guard ensureWritable() else { return }
        guard let index = data.reminders.firstIndex(where: { $0.id == id && $0.deletedAt == nil }) else { return }
        let now = Date()
        data.reminders[index].deletedAt = now
        data.reminders[index].updatedAt = now
        persist()
    }

    /// Applies the editor's whole reminder list for one target: new drafts are
    /// inserted, edited drafts are updated in place and reminders missing from
    /// the drafts are soft-deleted. Call inside `performBatch` alongside the
    /// target mutation to make both writes atomic.
    @discardableResult
    func replaceReminders(for targetKind: ReminderTargetKind, targetID: UUID, with drafts: [Reminder]) -> Bool {
        guard ensureWritable() else { return false }
        let now = Date()
        let draftIDs = Set(drafts.map { $0.id })
        let existingIDs = data.reminders
            .filter { $0.targetKind == targetKind && $0.targetID == targetID && $0.deletedAt == nil }
            .map { $0.id }

        for var draft in drafts {
            draft.targetKind = targetKind
            draft.targetID = targetID
            draft.deletedAt = nil
            if let index = data.reminders.firstIndex(where: { $0.id == draft.id }) {
                draft.createdAt = data.reminders[index].createdAt
                var unchangedProbe = draft
                unchangedProbe.updatedAt = data.reminders[index].updatedAt
                if unchangedProbe != data.reminders[index] {
                    draft.updatedAt = now
                    data.reminders[index] = draft
                }
            } else {
                draft.createdAt = now
                draft.updatedAt = now
                data.reminders.append(draft)
            }
        }

        for existingID in existingIDs where !draftIDs.contains(existingID) {
            guard let index = data.reminders.firstIndex(where: { $0.id == existingID }) else { continue }
            data.reminders[index].deletedAt = now
            data.reminders[index].updatedAt = now
        }
        return persist()
    }

    /// Removes reminder records whose target no longer exists at all. Soft
    /// deletion alone is intentionally not enough: restoring a target from the
    /// trash should let its still-valid reminder be scheduled again.
    @discardableResult
    private func removeOrphanReminders() -> Bool {
        let reservationIDs = Set(data.reservations.map { $0.id })
        let itineraryIDs = Set(data.itineraryItems.map { $0.id })
        let memoIDs = Set(data.memos.map { $0.id })
        let before = data.reminders.count
        data.reminders.removeAll { reminder in
            switch reminder.targetKind {
            case .reservation: return !reservationIDs.contains(reminder.targetID)
            case .itineraryItem: return !itineraryIDs.contains(reminder.targetID)
            case .memo: return !memoIDs.contains(reminder.targetID)
            }
        }
        return data.reminders.count != before
    }

    // MARK: Trash mutations

    @discardableResult
    func restoreTrashItem(_ item: TrashItem) -> Bool {
        guard ensureWritable() else { return false }
        let now = Date()
        switch item.kind {
        case .trip:
            guard let index = data.trips.firstIndex(where: { $0.id == item.entityID }) else { return false }
            data.trips[index].deletedAt = nil
            data.trips[index].updatedAt = now
        case .entry:
            guard let index = data.journalEntries.firstIndex(where: { $0.id == item.entityID }) else { return false }
            data.journalEntries[index].deletedAt = nil
            data.journalEntries[index].updatedAt = now
        case .itinerary:
            guard let index = data.itineraryItems.firstIndex(where: { $0.id == item.entityID }) else { return false }
            data.itineraryItems[index].deletedAt = nil
            data.itineraryItems[index].updatedAt = now
        case .reservation:
            guard let index = data.reservations.firstIndex(where: { $0.id == item.entityID }) else { return false }
            data.reservations[index].deletedAt = nil
            data.reservations[index].updatedAt = now
        case .memo:
            guard let index = data.memos.firstIndex(where: { $0.id == item.entityID }) else { return false }
            data.memos[index].deletedAt = nil
            data.memos[index].updatedAt = now
        }
        return persist()
    }

    /// Permanently removes one trash entry. Deleting a trip also removes all
    /// records that belong to it, exactly like emptying that group from trash.
    @discardableResult
    func purgeTrashItem(_ item: TrashItem) -> Bool {
        guard ensureWritable() else { return false }
        switch item.kind {
        case .trip:
            let tripID = item.entityID
            data.trips.removeAll { $0.id == tripID }
            data.journalEntries.removeAll { $0.tripID == tripID }
            data.itineraryItems.removeAll { $0.tripID == tripID }
            data.reservations.removeAll { $0.tripID == tripID }
            data.memos.removeAll { $0.tripID == tripID }
        case .entry:
            data.journalEntries.removeAll { $0.id == item.entityID }
        case .itinerary:
            data.itineraryItems.removeAll { $0.id == item.entityID }
        case .reservation:
            data.reservations.removeAll { $0.id == item.entityID }
        case .memo:
            data.memos.removeAll { $0.id == item.entityID }
        }
        removeOrphanReminders()
        guard persist() else { return false }
        cleanupOrphanImages()
        return true
    }
}

// MARK: - Backup

extension AppStore {
    func makeBackupDocument() throws -> TravelogBackupDocument {
        let referenced = Set(data.journalEntries.flatMap { $0.imageIDs })
        var images: [UUID: Data] = [:]
        var unreadable = 0
        for id in referenced {
            do {
                images[id] = try Data(contentsOf: ImageStore.shared.url(for: id))
            } catch {
                unreadable += 1
            }
        }
        guard unreadable == 0 else {
            throw TravelogBackupError.imageReadFailed(unreadable)
        }
        let envelope = BackupEnvelope(data: data, images: images)
        let encoded = try AppCoding.encoder(pretty: true).encode(envelope)
        return TravelogBackupDocument(data: encoded)
    }

    static func decodeBackup(_ bytes: Data) throws -> BackupEnvelope {
        let envelope: BackupEnvelope
        do {
            envelope = try AppCoding.decoder().decode(BackupEnvelope.self, from: bytes)
        } catch {
            throw TravelogBackupError.invalidFormat
        }
        guard envelope.format == BackupEnvelope.formatIdentifier else {
            throw TravelogBackupError.invalidFormat
        }
        let supportedVersions = 1...AppData.currentSchemaVersion
        guard supportedVersions.contains(envelope.schemaVersion),
              supportedVersions.contains(envelope.data.schemaVersion) else {
            throw TravelogBackupError.unsupportedVersion
        }
        var migratedData = envelope.data
        // If either version marker describes a schema-1 payload, its missing
        // placeLocation values must not wipe coordinates on a schema-2 phone.
        let originalVersion = min(envelope.schemaVersion, envelope.data.schemaVersion)
        migratedData.schemaVersion = AppData.currentSchemaVersion
        return BackupEnvelope(
            data: migratedData,
            images: envelope.imageDictionary,
            exportedAt: envelope.exportedAt,
            sourceSchemaVersion: envelope.sourceSchemaVersion ?? originalVersion
        )
    }

    /// Merge-only import. A record is replaced only by an incoming record with a
    /// strictly newer updatedAt; everything else on this phone is preserved.
    func importBackup(_ envelope: BackupEnvelope) -> ImportSummary {
        let wasReadOnly = isReadOnly
        let originalAllowsReplacement = allowsProtectedDatabaseReplacement
        guard !wasReadOnly || originalAllowsReplacement else {
            return ImportSummary(
                saved: false,
                added: 0,
                updated: 0,
                skipped: 0,
                imagesAdded: 0,
                imagesFailed: 0,
                errorMessage: "当前处于只读保护模式，而且还没有为原数据库保存恢复副本，因此不会覆盖它。请先释放存储空间，再重新打开 App 后重试导入。"
            )
        }

        let originalData = data
        let originalSaveError = saveError
        let originalLoadNotice = loadNotice
        let isLegacyPayload = (envelope.sourceSchemaVersion ?? envelope.schemaVersion) < AppData.currentSchemaVersion
        let trips = Self.merge(
            &data.trips,
            incoming: envelope.data.trips,
            id: { $0.id },
            updatedAt: { $0.updatedAt },
            preserve: { candidate, existing in
                guard isLegacyPayload, candidate.placeLocation == nil else { return candidate }
                var merged = candidate
                merged.placeLocation = existing.placeLocation
                return merged
            }
        )
        let entries = Self.merge(
            &data.journalEntries,
            incoming: envelope.data.journalEntries,
            id: { $0.id },
            updatedAt: { $0.updatedAt },
            preserve: { candidate, existing in
                guard isLegacyPayload, candidate.placeLocation == nil else { return candidate }
                var merged = candidate
                merged.placeLocation = existing.placeLocation
                return merged
            }
        )
        let itinerary = Self.merge(
            &data.itineraryItems,
            incoming: envelope.data.itineraryItems,
            id: { $0.id },
            updatedAt: { $0.updatedAt },
            preserve: { candidate, existing in
                guard isLegacyPayload, candidate.placeLocation == nil else { return candidate }
                var merged = candidate
                merged.placeLocation = existing.placeLocation
                return merged
            }
        )
        let reservations = Self.merge(
            &data.reservations,
            incoming: envelope.data.reservations,
            id: { $0.id },
            updatedAt: { $0.updatedAt },
            preserve: { candidate, existing in
                guard isLegacyPayload, candidate.placeLocation == nil else { return candidate }
                var merged = candidate
                merged.placeLocation = existing.placeLocation
                return merged
            }
        )
        let memos = Self.merge(
            &data.memos,
            incoming: envelope.data.memos,
            id: { $0.id },
            updatedAt: { $0.updatedAt },
            preserve: { candidate, _ in candidate }
        )
        let reminders = Self.merge(
            &data.reminders,
            incoming: envelope.data.reminders,
            id: { $0.id },
            updatedAt: { $0.updatedAt },
            preserve: { candidate, _ in candidate }
        )

        var added = 0
        var updated = 0
        var skipped = 0
        for counts in [trips, entries, itinerary, reservations, memos, reminders] {
            added += counts.added
            updated += counts.updated
            skipped += counts.skipped
        }

        var imagesAdded = 0
        var imagesFailed = 0
        var writtenImageIDs: [UUID] = []
        for (id, bytes) in envelope.imageDictionary where !ImageStore.shared.exists(id: id) {
            do {
                try ImageStore.shared.writeJPEG(bytes, id: id)
                imagesAdded += 1
                writtenImageIDs.append(id)
            } catch {
                imagesFailed += 1
            }
        }

        // An explicit, validated import is the user's recovery path from the
        // read-only protection mode. Normalize the stored schema before the
        // write so a recovered database does not trigger migration again on
        // the next launch. If the write fails, roll back every in-memory and
        // on-disk change instead of reporting a successful import.
        data.schemaVersion = AppData.currentSchemaVersion
        isReadOnly = false
        let saved = persist()
        guard saved else {
            let failureMessage = saveError ?? "写入本机数据库失败。"
            data = originalData
            isReadOnly = wasReadOnly
            allowsProtectedDatabaseReplacement = originalAllowsReplacement
            saveError = originalSaveError
            loadNotice = originalLoadNotice
            ImageStore.shared.delete(writtenImageIDs)
            return ImportSummary(
                saved: false,
                added: 0,
                updated: 0,
                skipped: 0,
                imagesAdded: 0,
                imagesFailed: 0,
                errorMessage: "导入未写入，本机数据保持不变。\n\n\(failureMessage)"
            )
        }
        allowsProtectedDatabaseReplacement = false
        loadNotice = nil
        cleanupOrphanImages()
        return ImportSummary(
            saved: true,
            added: added,
            updated: updated,
            skipped: skipped,
            imagesAdded: imagesAdded,
            imagesFailed: imagesFailed,
            errorMessage: nil
        )
    }

    private static func merge<T>(
        _ local: inout [T],
        incoming: [T],
        id: (T) -> UUID,
        updatedAt: (T) -> Date,
        preserve: (T, T) -> T
    ) -> (added: Int, updated: Int, skipped: Int) {
        var added = 0
        var updated = 0
        var skipped = 0
        for candidate in incoming {
            let candidateID = id(candidate)
            if let index = local.firstIndex(where: { id($0) == candidateID }) {
                if updatedAt(candidate) > updatedAt(local[index]) {
                    local[index] = preserve(candidate, local[index])
                    updated += 1
                } else {
                    skipped += 1
                }
            } else {
                local.append(candidate)
                added += 1
            }
        }
        return (added, updated, skipped)
    }
}
