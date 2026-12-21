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

    let databaseURL: URL

    init(databaseURL: URL = AppPaths.databaseURL) {
        AppPaths.prepare()
        self.databaseURL = databaseURL
        let loaded = Self.read(from: databaseURL)
        self.data = loaded.data
        self.loadNotice = loaded.notice
        purgeExpiredTrash()
        cleanupOrphanImages()
    }

    // MARK: Persistence

    private static func read(from url: URL) -> (data: AppData, notice: String?) {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else { return (AppData(), nil) }
        do {
            let raw = try Data(contentsOf: url)
            if raw.isEmpty { return (AppData(), nil) }
            let decoded = try AppCoding.decoder().decode(AppData.self, from: raw)
            guard decoded.schemaVersion == 1 else {
                return (AppData(), "本地数据版本为 \(decoded.schemaVersion)，当前版本只支持数据版本 1。原文件已保留。")
            }
            return (decoded, nil)
        } catch {
            let stamp = Int(Date().timeIntervalSince1970)
            let recoveryURL = url.deletingLastPathComponent()
                .appendingPathComponent("travelog.recovery-\(stamp).json")
            try? fileManager.copyItem(at: url, to: recoveryURL)
            return (
                AppData(),
                "读取本地数据失败，已保留恢复副本 \(recoveryURL.lastPathComponent)。你可以在设置中导入备份。"
            )
        }
    }

    func persist() {
        do {
            let directory = databaseURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoded = try AppCoding.encoder().encode(data)
            try encoded.write(to: databaseURL, options: .atomic)
            saveError = nil
        } catch {
            saveError = "保存失败：\(error.localizedDescription)"
        }
    }

    /// Deletes image files that are no longer referenced by any record,
    /// including records that are still in the trash.
    func cleanupOrphanImages() {
        let referenced = Set(data.journalEntries.flatMap { $0.imageIDs })
        ImageStore.shared.deleteOrphans(referenced: referenced)
    }

    /// Permanently removes items that have been in the trash for over 30 days.
    /// Runs at launch and whenever the store is asked to refresh expired trash.
    func purgeExpiredTrash(now: Date = Date()) {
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

        if mutated {
            persist()
            cleanupOrphanImages()
        }
    }

    func clearAllData() {
        data = AppData()
        persist()
        cleanupOrphanImages()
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
        guard let index = data.trips.firstIndex(where: { $0.id == trip.id }) else { return }
        var value = trip
        value.createdAt = data.trips[index].createdAt
        value.deletedAt = data.trips[index].deletedAt
        value.updatedAt = Date()
        data.trips[index] = value
        persist()
    }

    func softDeleteTrip(_ id: UUID) {
        guard let index = data.trips.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        data.trips[index].deletedAt = now
        data.trips[index].updatedAt = now
        persist()
    }

    // MARK: Entry mutations

    @discardableResult
    func addEntry(_ entry: JournalEntry) -> UUID {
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
        guard let index = data.journalEntries.firstIndex(where: { $0.id == entry.id }) else { return }
        var value = entry
        value.createdAt = data.journalEntries[index].createdAt
        value.deletedAt = data.journalEntries[index].deletedAt
        value.updatedAt = Date()
        data.journalEntries[index] = value
        persist()
        cleanupOrphanImages()
    }

    func toggleFavorite(_ id: UUID) {
        guard let index = data.journalEntries.firstIndex(where: { $0.id == id }) else { return }
        data.journalEntries[index].isFavorite.toggle()
        data.journalEntries[index].updatedAt = Date()
        persist()
    }

    func softDeleteEntry(_ id: UUID) {
        guard let index = data.journalEntries.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        data.journalEntries[index].deletedAt = now
        data.journalEntries[index].updatedAt = now
        persist()
    }

    func assignEntry(_ id: UUID, to tripID: UUID?) {
        guard let index = data.journalEntries.firstIndex(where: { $0.id == id }) else { return }
        if let tripID, !activeTripIDs.contains(tripID) { return }
        data.journalEntries[index].tripID = tripID
        data.journalEntries[index].updatedAt = Date()
        persist()
    }

    // MARK: Itinerary mutations

    @discardableResult
    func addItinerary(_ item: ItineraryItem) -> UUID {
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
        guard let index = data.itineraryItems.firstIndex(where: { $0.id == item.id }) else { return }
        var value = item
        value.createdAt = data.itineraryItems[index].createdAt
        value.deletedAt = data.itineraryItems[index].deletedAt
        value.updatedAt = Date()
        data.itineraryItems[index] = value
        persist()
    }

    func softDeleteItinerary(_ id: UUID) {
        guard let index = data.itineraryItems.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        data.itineraryItems[index].deletedAt = now
        data.itineraryItems[index].updatedAt = now
        persist()
    }

    // MARK: Reservation mutations

    @discardableResult
    func addReservation(_ item: Reservation) -> UUID {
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
        guard let index = data.reservations.firstIndex(where: { $0.id == item.id }) else { return }
        var value = item
        value.createdAt = data.reservations[index].createdAt
        value.deletedAt = data.reservations[index].deletedAt
        value.updatedAt = Date()
        data.reservations[index] = value
        persist()
    }

    func setReservationStatus(_ id: UUID, _ status: ReservationStatus) {
        guard let index = data.reservations.firstIndex(where: { $0.id == id }) else { return }
        data.reservations[index].status = status
        data.reservations[index].updatedAt = Date()
        persist()
    }

    func softDeleteReservation(_ id: UUID) {
        guard let index = data.reservations.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        data.reservations[index].deletedAt = now
        data.reservations[index].updatedAt = now
        persist()
    }

    // MARK: Memo mutations

    @discardableResult
    func addMemo(_ memo: Memo) -> UUID {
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
        guard let index = data.memos.firstIndex(where: { $0.id == memo.id }) else { return }
        var value = memo
        value.createdAt = data.memos[index].createdAt
        value.deletedAt = data.memos[index].deletedAt
        value.updatedAt = Date()
        data.memos[index] = value
        persist()
    }

    func toggleMemoPinned(_ id: UUID) {
        guard let index = data.memos.firstIndex(where: { $0.id == id }) else { return }
        data.memos[index].isPinned.toggle()
        data.memos[index].updatedAt = Date()
        persist()
    }

    func toggleMemoArchived(_ id: UUID) {
        guard let index = data.memos.firstIndex(where: { $0.id == id }) else { return }
        data.memos[index].isArchived.toggle()
        data.memos[index].updatedAt = Date()
        persist()
    }

    func assignMemo(_ id: UUID, to tripID: UUID?) {
        guard let index = data.memos.firstIndex(where: { $0.id == id }) else { return }
        if let tripID, !activeTripIDs.contains(tripID) { return }
        data.memos[index].tripID = tripID
        data.memos[index].updatedAt = Date()
        persist()
    }

    func softDeleteMemo(_ id: UUID) {
        guard let index = data.memos.firstIndex(where: { $0.id == id }) else { return }
        let now = Date()
        data.memos[index].deletedAt = now
        data.memos[index].updatedAt = now
        persist()
    }

    func addChecklistItem(to memoID: UUID, text: String) {
        let trimmed = text.trimmed
        guard !trimmed.isEmpty,
              let index = data.memos.firstIndex(where: { $0.id == memoID }) else { return }
        data.memos[index].items.append(ChecklistItem(text: trimmed))
        data.memos[index].updatedAt = Date()
        persist()
    }

    func toggleChecklistItem(memoID: UUID, itemID: UUID) {
        guard let memoIndex = data.memos.firstIndex(where: { $0.id == memoID }),
              let itemIndex = data.memos[memoIndex].items.firstIndex(where: { $0.id == itemID }) else { return }
        data.memos[memoIndex].items[itemIndex].isDone.toggle()
        data.memos[memoIndex].items[itemIndex].completedAt =
            data.memos[memoIndex].items[itemIndex].isDone ? Date() : nil
        data.memos[memoIndex].updatedAt = Date()
        persist()
    }

    func deleteChecklistItem(memoID: UUID, itemID: UUID) {
        guard let memoIndex = data.memos.firstIndex(where: { $0.id == memoID }) else { return }
        data.memos[memoIndex].items.removeAll { $0.id == itemID }
        data.memos[memoIndex].updatedAt = Date()
        persist()
    }

    // MARK: Trash mutations

    func restoreTrashItem(_ item: TrashItem) {
        let now = Date()
        switch item.kind {
        case .trip:
            guard let index = data.trips.firstIndex(where: { $0.id == item.entityID }) else { return }
            data.trips[index].deletedAt = nil
            data.trips[index].updatedAt = now
        case .entry:
            guard let index = data.journalEntries.firstIndex(where: { $0.id == item.entityID }) else { return }
            data.journalEntries[index].deletedAt = nil
            data.journalEntries[index].updatedAt = now
        case .itinerary:
            guard let index = data.itineraryItems.firstIndex(where: { $0.id == item.entityID }) else { return }
            data.itineraryItems[index].deletedAt = nil
            data.itineraryItems[index].updatedAt = now
        case .reservation:
            guard let index = data.reservations.firstIndex(where: { $0.id == item.entityID }) else { return }
            data.reservations[index].deletedAt = nil
            data.reservations[index].updatedAt = now
        case .memo:
            guard let index = data.memos.firstIndex(where: { $0.id == item.entityID }) else { return }
            data.memos[index].deletedAt = nil
            data.memos[index].updatedAt = now
        }
        persist()
    }

    /// Permanently removes one trash entry. Deleting a trip also removes all
    /// records that belong to it, exactly like emptying that group from trash.
    func purgeTrashItem(_ item: TrashItem) {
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
        persist()
        cleanupOrphanImages()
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
        guard envelope.schemaVersion == 1, envelope.data.schemaVersion == 1 else {
            throw TravelogBackupError.unsupportedVersion
        }
        return envelope
    }

    /// Merge-only import. A record is replaced only by an incoming record with a
    /// strictly newer updatedAt; everything else on this phone is preserved.
    func importBackup(_ envelope: BackupEnvelope) -> ImportSummary {
        let trips = Self.merge(&data.trips, incoming: envelope.data.trips, id: { $0.id }, updatedAt: { $0.updatedAt })
        let entries = Self.merge(&data.journalEntries, incoming: envelope.data.journalEntries, id: { $0.id }, updatedAt: { $0.updatedAt })
        let itinerary = Self.merge(&data.itineraryItems, incoming: envelope.data.itineraryItems, id: { $0.id }, updatedAt: { $0.updatedAt })
        let reservations = Self.merge(&data.reservations, incoming: envelope.data.reservations, id: { $0.id }, updatedAt: { $0.updatedAt })
        let memos = Self.merge(&data.memos, incoming: envelope.data.memos, id: { $0.id }, updatedAt: { $0.updatedAt })

        var added = 0
        var updated = 0
        var skipped = 0
        for counts in [trips, entries, itinerary, reservations, memos] {
            added += counts.added
            updated += counts.updated
            skipped += counts.skipped
        }

        var imagesAdded = 0
        var imagesFailed = 0
        for (id, bytes) in envelope.imageDictionary where !ImageStore.shared.exists(id: id) {
            do {
                try ImageStore.shared.writeJPEG(bytes, id: id)
                imagesAdded += 1
            } catch {
                imagesFailed += 1
            }
        }

        persist()
        cleanupOrphanImages()
        return ImportSummary(
            added: added,
            updated: updated,
            skipped: skipped,
            imagesAdded: imagesAdded,
            imagesFailed: imagesFailed
        )
    }

    private static func merge<T>(
        _ local: inout [T],
        incoming: [T],
        id: (T) -> UUID,
        updatedAt: (T) -> Date
    ) -> (added: Int, updated: Int, skipped: Int) {
        var added = 0
        var updated = 0
        var skipped = 0
        for candidate in incoming {
            let candidateID = id(candidate)
            if let index = local.firstIndex(where: { id($0) == candidateID }) {
                if updatedAt(candidate) > updatedAt(local[index]) {
                    local[index] = candidate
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
