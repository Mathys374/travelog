import SwiftUI
import PhotosUI

// MARK: - Entry card

struct EntryCard: View {
    @EnvironmentObject private var store: AppStore

    let entry: JournalEntry
    var showsTrip: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if entry.mood != nil || entry.isFavorite {
                HStack(spacing: 6) {
                    if let mood = entry.mood {
                        HStack(spacing: 4) {
                            Image(systemName: mood.symbol)
                            Text(mood.label)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                    }
                    Spacer(minLength: 0)
                    if entry.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.warning)
                            .accessibilityLabel("已收藏")
                    }
                }
            }

            Text(entry.displayTitle)
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.leading)

            if !entry.plainBody.isEmpty {
                Text(entry.plainBody)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .lineSpacing(3)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }

            if !entry.imageIDs.isEmpty {
                photoStrip
            }

            if !entry.tags.isEmpty {
                Text(entry.tags.map { "#\($0)" }.joined(separator: "  "))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.primary)
                    .lineLimit(1)
            }

            HStack(spacing: 10) {
                Label(
                    DateText.monthDayTime(entry.occurredAt, timeZoneID: entry.timeZoneID),
                    systemImage: "clock"
                )
                if showsTrip, let trip = store.trip(id: entry.tripID) {
                    Label(trip.title, systemImage: "suitcase")
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 15)
        .accessibilityElement(children: .combine)
    }

    private var photoStrip: some View {
        HStack(spacing: 4) {
            ForEach(Array(entry.imageIDs.prefix(3).enumerated()), id: \.element) { index, imageID in
                StoredImageView(imageID: imageID, maxPixelSize: 360)
                    .frame(maxWidth: .infinity)
                    .frame(height: 106)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(alignment: .bottomTrailing) {
                        if index == 2, entry.imageIDs.count > 3 {
                            Text("+\(entry.imageIDs.count - 3)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(.black.opacity(0.58))
                                .clipShape(Capsule())
                                .padding(5)
                        }
                    }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Journal list

private enum EntryFilter: String, CaseIterable, Identifiable {
    case all
    case linked
    case inbox
    case favorites

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .linked: return "已关联旅程"
        case .inbox: return "未归类"
        case .favorites: return "收藏"
        }
    }

    var icon: String {
        switch self {
        case .all: return "book.closed"
        case .linked: return "suitcase"
        case .inbox: return "tray"
        case .favorites: return "star"
        }
    }

    var emptyTitle: String {
        switch self {
        case .all: return "还没有旅行记录"
        case .linked: return "还没有关联旅程的记录"
        case .inbox: return "没有未归类的记录"
        case .favorites: return "还没有收藏的记录"
        }
    }

    var emptyMessage: String {
        switch self {
        case .all:
            return "把今天遇见的人和事写下来。哪怕只是一句话、一张照片，日后都会是一份礼物。"
        case .linked:
            return "在写记录时选择一个所属旅程，或编辑已有记录来关联旅程。"
        case .inbox:
            return "所有记录都已经找到自己的旅程了。写一条还没有归属的想法，也会先放在这里。"
        case .favorites:
            return "在记录详情里轻点星标，把舍不得忘记的瞬间收藏起来。"
        }
    }
}

struct JournalListView: View {
    @EnvironmentObject private var store: AppStore

    @State private var filter: EntryFilter = .all
    @State private var isPresentingNew = false

    private var entries: [JournalEntry] {
        let base: [JournalEntry]
        switch filter {
        case .all:
            base = store.allLiveEntries
        case .linked:
            base = store.allLiveEntries.filter { $0.tripID != nil }
        case .inbox:
            base = store.inboxEntries
        case .favorites:
            base = store.allLiveEntries.filter { $0.isFavorite }
        }
        return base.sorted { $0.occurredAt > $1.occurredAt }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(EntryFilter.allCases) { option in
                                FilterChip(title: option.title, isSelected: filter == option) {
                                    filter = option
                                }
                            }
                        }
                        .padding(.horizontal, 1)
                    }

                    if entries.isEmpty {
                        EmptyStateView(
                            icon: filter.icon,
                            title: filter.emptyTitle,
                            message: filter.emptyMessage,
                            actionTitle: "写一篇记录",
                            action: { isPresentingNew = true }
                        )
                        .cardSurface(padding: 6)
                    } else {
                        ForEach(entries) { entry in
                            NavigationLink {
                                EntryDetailView(entryID: entry.id)
                            } label: {
                                EntryCard(entry: entry)
                            }
                            .buttonStyle(.plain)
                        }

                        Text("共 \(entries.count) 篇记录")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .padding(.top, 2)
                    }
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 6)
                .padding(.bottom, 32)
            }
            .screenBackground()
            .navigationTitle("记录")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    NavigationLink {
                        SearchView()
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("搜索")

                    Button {
                        isPresentingNew = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("写一篇新记录")
                }
            }
            .sheet(isPresented: $isPresentingNew) {
                EntryEditorSheet()
            }
        }
    }
}

// MARK: - Entry detail

struct EntryDetailView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let entryID: UUID

    @State private var isPresentingEditor = false
    @State private var showDeleteConfirmation = false
    @State private var selectedImage: IdentifiedImage?
    @State private var selectedPhotoIndex = 0

    var body: some View {
        Group {
            if let entry = store.entry(id: entryID) {
                content(entry)
            } else {
                MissingRecordView(message: "这篇记录已被删除，或所属旅程已不在。你可以在「最近删除」中恢复。")
            }
        }
        .screenBackground()
        .navigationTitle("记录详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let entry = store.entry(id: entryID) {
                    Button {
                        store.toggleFavorite(entry.id)
                        Haptics.selection()
                    } label: {
                        Image(systemName: entry.isFavorite ? "star.fill" : "star")
                            .foregroundStyle(entry.isFavorite ? Theme.warning : Theme.primary)
                    }
                    .accessibilityLabel(entry.isFavorite ? "取消收藏" : "收藏")

                    Menu {
                        Button {
                            isPresentingEditor = true
                        } label: {
                            Label("编辑", systemImage: "pencil")
                        }
                        Divider()
                        Button(role: .destructive) {
                            showDeleteConfirmation = true
                        } label: {
                            Label("移到最近删除", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("更多操作")
                }
            }
        }
        .sheet(isPresented: $isPresentingEditor) {
            if let latest = store.entry(id: entryID) {
                EntryEditorSheet(entry: latest)
            }
        }
        .fullScreenCover(item: $selectedImage) { identified in
            ImageViewer(imageID: identified.id)
        }
        .confirmationDialog(
            "删除这篇记录？",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("移到最近删除", role: .destructive) {
                store.softDeleteEntry(entryID)
                if store.saveError == nil { dismiss() }
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text("记录会移到最近删除，30 天内可以恢复。")
        }
    }

    private func content(_ entry: JournalEntry) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(entry)
                if !entry.imageIDs.isEmpty {
                    gallery(entry)
                }
                if !entry.bodyMarkdown.trimmed.isEmpty {
                    bodyCard(entry)
                }
                if !entry.tags.isEmpty {
                    tagsView(entry)
                }
                infoCard(entry)
                if let place = entry.placeLocation, place.isValidCoordinate {
                    PlaceDetailCard(place: place, tint: Theme.accent)
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
    }

    private func header(_ entry: JournalEntry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if entry.mood != nil || entry.isFavorite {
                HStack(spacing: 8) {
                    if let mood = entry.mood {
                        TagPill(text: "心情 · \(mood.label)", tint: Theme.accent)
                    }
                    if entry.isFavorite {
                        TagPill(text: "收藏", tint: Theme.warning)
                    }
                    Spacer(minLength: 0)
                }
            }

            Text(entry.displayTitle)
                .font(.system(size: 28, weight: .bold, design: .serif))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            Label(
                DateText.fullDateTime(entry.occurredAt, timeZoneID: entry.timeZoneID),
                systemImage: "calendar"
            )
            .font(.subheadline)
            .foregroundStyle(Theme.textSecondary)

            if !entry.locationName.trimmed.isEmpty || entry.placeLocation != nil {
                Label(
                    entry.locationName.trimmed.isEmpty
                        ? (entry.placeLocation?.displayName ?? "地图位置")
                        : entry.locationName,
                    systemImage: entry.placeLocation == nil ? "mappin.and.ellipse" : "mappin.circle.fill"
                )
                    .font(.subheadline)
                    .foregroundStyle(entry.placeLocation == nil ? Theme.textSecondary : Theme.accent)
            }

            if let trip = store.trip(id: entry.tripID) {
                Label(trip.title, systemImage: "suitcase")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Label("未归类", systemImage: "tray")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18)
    }

    private func gallery(_ entry: JournalEntry) -> some View {
        TabView(selection: $selectedPhotoIndex) {
            ForEach(Array(entry.imageIDs.enumerated()), id: \.element) { index, imageID in
                Button {
                    selectedImage = IdentifiedImage(id: imageID)
                } label: {
                    StoredImageView(imageID: imageID, maxPixelSize: 1400)
                        .frame(maxWidth: .infinity)
                        .frame(height: 300)
                        .clipped()
                }
                .buttonStyle(.plain)
                .tag(index)
                .accessibilityLabel("第 \(index + 1) 张照片，轻点全屏查看")
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .onChange(of: entry.imageIDs) { _, newValue in
            if selectedPhotoIndex >= newValue.count {
                selectedPhotoIndex = 0
            }
        }
    }

    private func bodyCard(_ entry: JournalEntry) -> some View {
        Text(entry.bodyMarkdown)
            .font(.body)
            .foregroundStyle(Theme.textPrimary)
            .lineSpacing(6)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(padding: 18)
    }

    private func tagsView(_ entry: JournalEntry) -> some View {
        Text(entry.tags.map { "#\($0)" }.joined(separator: "  "))
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Theme.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }

    private func infoCard(_ entry: JournalEntry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "记录信息")
            if let trip = store.trip(id: entry.tripID) {
                InfoRow(label: "所属旅程", value: trip.title)
            } else {
                InfoRow(label: "所属旅程", value: "未归类")
            }
            InfoRow(
                label: "发生时间",
                value: DateText.fullDateTime(entry.occurredAt, timeZoneID: entry.timeZoneID)
            )
            InfoRow(label: "发生时区", value: AppTimeZones.label(entry.timeZoneID))
            if !entry.locationName.trimmed.isEmpty {
                InfoRow(label: "地点", value: entry.locationName)
            }
            InfoRow(label: "照片", value: entry.imageIDs.isEmpty ? "无" : "\(entry.imageIDs.count) 张")
            InfoRow(
                label: "最后修改",
                value: DateText.fullDateTime(entry.updatedAt, timeZoneID: TimeZone.current.identifier)
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
}

// MARK: - Entry editor

/// Owns the photos that an editor session wrote during this presentation.
/// Committed photos belong to the entry; anything still pending when the sheet
/// goes away (Cancel or an interactive swipe-down) is removed here instead of
/// from the editor's own `onDisappear`, which also fires on Picker pushes.
final class EntryPhotoSession: ObservableObject {
    private var pendingImageIDs: [UUID] = []

    func track(_ id: UUID) {
        pendingImageIDs.append(id)
    }

    func discard(_ id: UUID) {
        guard let index = pendingImageIDs.firstIndex(of: id) else { return }
        pendingImageIDs.remove(at: index)
        ImageStore.shared.delete([id])
    }

    func markCommitted() {
        pendingImageIDs.removeAll()
    }

    func cleanupIfNeeded() {
        guard !pendingImageIDs.isEmpty else { return }
        ImageStore.shared.delete(pendingImageIDs)
        pendingImageIDs.removeAll()
    }
}

/// The sheet's root stays mounted while a navigation-link Picker is pushed,
/// so this is the right level at which to clean up abandoned draft photos.
struct EntryEditorSheet: View {
    @StateObject private var photoSession = EntryPhotoSession()

    private let entry: JournalEntry?
    private let defaultTripID: UUID?

    init(entry: JournalEntry? = nil, defaultTripID: UUID? = nil) {
        self.entry = entry
        self.defaultTripID = defaultTripID
    }

    var body: some View {
        NavigationStack {
            EntryEditorView(entry: entry, defaultTripID: defaultTripID, photoSession: photoSession)
        }
        .onDisappear {
            photoSession.cleanupIfNeeded()
        }
    }
}

struct EntryEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    private let original: JournalEntry?
    private let photoSession: EntryPhotoSession

    @State private var didPrepare: Bool
    @State private var title: String
    @State private var bodyMarkdown: String
    @State private var tripID: UUID?
    @State private var occurredAt: Date
    @State private var timeZoneID: String
    @State private var locationName: String
    @State private var placeLocation: PlaceLocation?
    @State private var mood: Mood?
    @State private var tagsText: String
    @State private var isFavorite: Bool
    @State private var imageIDs: [UUID]
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isImportingPhotos = false
    @State private var photoError: String?
    @State private var validationMessage: String?

    init(entry: JournalEntry? = nil, defaultTripID: UUID? = nil, photoSession: EntryPhotoSession) {
        self.original = entry
        self.photoSession = photoSession
        _didPrepare = State(initialValue: entry != nil)
        _title = State(initialValue: entry?.title ?? "")
        _bodyMarkdown = State(initialValue: entry?.bodyMarkdown ?? "")
        _tripID = State(initialValue: entry?.tripID ?? defaultTripID)
        _occurredAt = State(initialValue: entry?.occurredAt ?? Date())
        _timeZoneID = State(initialValue: entry?.timeZoneID ?? TimeZone.current.identifier)
        _locationName = State(initialValue: entry?.locationName ?? "")
        _placeLocation = State(initialValue: entry?.placeLocation)
        _mood = State(initialValue: entry?.mood)
        _tagsText = State(initialValue: (entry?.tags ?? []).joined(separator: ", "))
        _isFavorite = State(initialValue: entry?.isFavorite ?? false)
        _imageIDs = State(initialValue: entry?.imageIDs ?? [])
    }

    private var currentZone: TimeZone {
        TimeZone(identifier: timeZoneID) ?? TimeZone.current
    }

    private var remainingPhotoSlots: Int {
        max(0, 9 - imageIDs.count)
    }

    var body: some View {
        Form {
            Section("写下此刻") {
                TextField("标题（可选）", text: $title)
                TextField("发生了什么？此刻在想什么？", text: $bodyMarkdown, axis: .vertical)
                    .lineLimit(6...14)
            }

            Section("时间与地点") {
                DatePicker("发生时间", selection: $occurredAt, displayedComponents: [.date, .hourAndMinute])
                    .environment(\.timeZone, currentZone)
                Picker("发生时区", selection: $timeZoneID) {
                    ForEach(AppTimeZones.options(including: timeZoneID), id: \.self) { id in
                        Text(AppTimeZones.label(id)).tag(id)
                    }
                }
                .pickerStyle(.navigationLink)
                PlaceLocationField(
                    placeholder: "地点（可选）",
                    locationName: $locationName,
                    placeLocation: $placeLocation,
                    suggestedCenter: store.trip(id: tripID)?.placeLocation?.coordinate
                )
            }

            Section("关联旅程") {
                Picker("所属旅程", selection: $tripID) {
                    Text("未归类").tag(UUID?.none)
                    ForEach(store.activeTrips.sorted { $0.startLocalDate < $1.startLocalDate }) { trip in
                        Text(trip.title).tag(Optional(trip.id))
                    }
                }
                .pickerStyle(.navigationLink)
            }

            Section("心情与标签") {
                Picker("心情", selection: $mood) {
                    Text("不选择").tag(Mood?.none)
                    ForEach(Mood.allCases) { value in
                        Text(value.label).tag(Optional(value))
                    }
                }
                TextField("标签（用逗号分隔，例如：美食, 散步）", text: $tagsText)
                Toggle("收藏这篇记录", isOn: $isFavorite)
            }

            Section {
                photosEditor
            } header: {
                Text("照片")
            } footer: {
                Text("照片只保存在这台 iPhone 上。导入时会压缩并移除 EXIF 元数据，最多 9 张。")
            }
        }
        .themedForm()
        .interactiveDismissDisabled(isImportingPhotos)
        .navigationTitle(original == nil ? "写记录" : "编辑记录")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") {
                    photoSession.cleanupIfNeeded()
                    dismiss()
                }
                    .disabled(isImportingPhotos)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") { save() }
                    .fontWeight(.semibold)
                    .disabled(isImportingPhotos)
            }
        }
        .onAppear { prepareIfNeeded() }
        .onChange(of: tripID) { _, newValue in
            adaptToSelectedTripIfNeeded(newValue)
        }
        .onChange(of: pickerItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            Task { await importPhotos(newItems) }
        }
        .alert("还不能保存", isPresented: validationPresented) {
            Button("好", role: .cancel) { validationMessage = nil }
        } message: {
            Text(validationMessage ?? "")
        }
    }

    @ViewBuilder
    private var photosEditor: some View {
        if imageIDs.isEmpty {
            Text("还没有照片。可以从系统相册选择最多 9 张。")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(imageIDs, id: \.self) { id in
                        ZStack(alignment: .topTrailing) {
                            StoredImageView(imageID: id, maxPixelSize: 360)
                                .frame(width: 88, height: 88)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Button {
                                removePhoto(id)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title3)
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .black.opacity(0.58))
                            }
                            .buttonStyle(.plain)
                            .padding(4)
                            .accessibilityLabel("移除这张照片")
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }

        HStack(spacing: 10) {
            PhotosPicker(
                selection: $pickerItems,
                maxSelectionCount: max(1, remainingPhotoSlots),
                matching: .images
            ) {
                Label("添加照片", systemImage: "photo.on.rectangle.angled")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Theme.primary.opacity(0.12))
                    .clipShape(Capsule())
            }
            .disabled(remainingPhotoSlots == 0 || isImportingPhotos)
            .opacity(remainingPhotoSlots == 0 ? 0.45 : 1)

            if isImportingPhotos {
                ProgressView()
                Text("正在导入…")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }

        if remainingPhotoSlots == 0 {
            Text("已添加 9 张照片，达到上限。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }

        if let photoError {
            Text(photoError)
                .font(.caption)
                .foregroundStyle(Theme.danger)
        }
    }

    private var validationPresented: Binding<Bool> {
        Binding(
            get: { validationMessage != nil },
            set: { presented in if !presented { validationMessage = nil } }
        )
    }

    private func prepareIfNeeded() {
        guard !didPrepare else { return }
        didPrepare = true
        guard original == nil, let id = tripID, let trip = store.trip(id: id) else { return }
        timeZoneID = trip.timeZoneID
        let today = LocalDate(Date(), in: trip.timeZone)
        if !trip.contains(today),
           let fallback = trip.startLocalDate.date(in: trip.timeZone, hour: 20, minute: 0) {
            occurredAt = fallback
        }
    }

    private func adaptToSelectedTripIfNeeded(_ newValue: UUID?) {
        guard original == nil, let newValue, let trip = store.trip(id: newValue) else { return }
        timeZoneID = trip.timeZoneID
        let today = LocalDate(Date(), in: trip.timeZone)
        if !trip.contains(today),
           let fallback = trip.startLocalDate.date(in: trip.timeZone, hour: 20, minute: 0) {
            occurredAt = fallback
        }
    }

    private func removePhoto(_ id: UUID) {
        imageIDs.removeAll { $0 == id }
        photoSession.discard(id)
        Haptics.light()
    }

    @MainActor
    private func importPhotos(_ items: [PhotosPickerItem]) async {
        guard !isImportingPhotos, !items.isEmpty else { return }
        isImportingPhotos = true
        photoError = nil
        var failedCount = 0

        for item in items {
            guard imageIDs.count < 9 else { break }
            do {
                guard let raw = try await item.loadTransferable(type: Data.self) else {
                    failedCount += 1
                    continue
                }
                let processed = await Task.detached(priority: .userInitiated) {
                    ImagePipeline.processForStorage(raw)
                }.value
                guard let processed else {
                    failedCount += 1
                    continue
                }
                let id = try ImageStore.shared.saveJPEG(processed)
                imageIDs.append(id)
                photoSession.track(id)
            } catch {
                failedCount += 1
            }
        }

        isImportingPhotos = false
        pickerItems = []
        if failedCount > 0 {
            photoError = "有 \(failedCount) 张照片未能导入，请换一张试试。"
        }
        if failedCount == 0, !items.isEmpty {
            Haptics.success()
        }
    }

    private func parsedTags(_ raw: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        let separators = CharacterSet(charactersIn: ",，、\n")
        for piece in raw.components(separatedBy: separators) {
            var tag = piece.trimmed
            while tag.hasPrefix("#") {
                tag.removeFirst()
                tag = tag.trimmed
            }
            guard !tag.isEmpty else { continue }
            if seen.insert(tag).inserted {
                result.append(tag)
            }
        }
        return result
    }

    private func save() {
        let cleanTitle = title.trimmed
        let cleanBody = bodyMarkdown.trimmed
        guard !cleanTitle.isEmpty || !cleanBody.isEmpty || !imageIDs.isEmpty else {
            validationMessage = "请写下标题或正文，或者添加一张照片。"
            return
        }

        let zone = currentZone
        let finalTripID: UUID? = {
            guard let id = tripID else { return nil }
            return store.trip(id: id)?.id
        }()
        let tags = parsedTags(tagsText)
        let localDay = LocalDate(occurredAt, in: zone)

        if var updated = original {
            updated.tripID = finalTripID
            updated.title = cleanTitle
            updated.bodyMarkdown = cleanBody
            updated.occurredAt = occurredAt
            updated.localDay = localDay
            updated.timeZoneID = zone.identifier
            updated.locationName = locationName.trimmed
            updated.placeLocation = placeLocation
            updated.mood = mood
            updated.tags = tags
            updated.isFavorite = isFavorite
            updated.imageIDs = imageIDs
            store.updateEntry(updated)
        } else {
            let entry = JournalEntry(
                tripID: finalTripID,
                title: cleanTitle,
                bodyMarkdown: cleanBody,
                occurredAt: occurredAt,
                localDay: localDay,
                timeZoneID: zone.identifier,
                locationName: locationName.trimmed,
                placeLocation: placeLocation,
                mood: mood,
                tags: tags,
                isFavorite: isFavorite,
                imageIDs: imageIDs
            )
            store.addEntry(entry)
        }
        // The failed write already rolled the store back. Show its message in
        // this editor's alert, keep the draft, and do not commit new photos.
        if let message = store.takeSaveError() {
            validationMessage = message
            return
        }
        photoSession.markCommitted()
        Haptics.success()
        dismiss()
    }
}

// MARK: - Inbox

struct InboxView: View {
    @EnvironmentObject private var store: AppStore

    @State private var isPresentingNewEntry = false
    @State private var isPresentingNewMemo = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("这里放着还没有关联到任何旅程的记录和备忘。打开一条，在编辑时选择所属旅程，就能把它归到对应的旅途中。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface(padding: 14)

                HStack(spacing: 10) {
                    Button {
                        isPresentingNewEntry = true
                    } label: {
                        Label("写记录", systemImage: "square.and.pencil")
                    }
                    .buttonStyle(SecondaryButtonStyle())

                    Button {
                        isPresentingNewMemo = true
                    } label: {
                        Label("新建备忘", systemImage: "checklist")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                entriesSection
                memosSection
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
        .screenBackground()
        .navigationTitle("未归类")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isPresentingNewEntry) {
            EntryEditorSheet()
        }
        .sheet(isPresented: $isPresentingNewMemo) {
            NavigationStack {
                MemoEditorView(tripID: nil)
            }
        }
    }

    @ViewBuilder
    private var entriesSection: some View {
        let entries = store.inboxEntries
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "未归类记录", trailing: "\(entries.count) 篇")
            if entries.isEmpty {
                Text("还没有未归类的记录。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface(padding: 14)
            } else {
                ForEach(entries) { entry in
                    NavigationLink {
                        EntryDetailView(entryID: entry.id)
                    } label: {
                        EntryCard(entry: entry, showsTrip: false)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var memosSection: some View {
        let memos = store.inboxMemos
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "未归类备忘", trailing: "\(memos.count) 条")
            if memos.isEmpty {
                Text("还没有未归类的备忘。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface(padding: 14)
            } else {
                ForEach(memos) { memo in
                    NavigationLink {
                        MemoDetailView(memoID: memo.id)
                    } label: {
                        MemoCard(memo: memo, tripTitle: nil)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
