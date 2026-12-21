import SwiftUI

// MARK: - Memo card

struct MemoCard: View {
    let memo: Memo
    var tripTitle: String? = nil

    private var tint: Color {
        memo.kind == .checklist ? Theme.primary : Theme.accent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 11) {
                IconBadge(systemName: memo.kind.symbol, tint: tint, size: 38)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        if memo.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.caption)
                                .foregroundStyle(Theme.accent)
                                .accessibilityLabel("已置顶")
                        }
                        Text(memo.displayTitle)
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                    }

                    if let tripTitle, !tripTitle.trimmed.isEmpty {
                        Label(tripTitle, systemImage: "suitcase")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if memo.kind == .checklist, memo.totalCount > 0 {
                    ProgressRing(
                        fraction: memo.progressFraction,
                        tint: memo.isComplete ? Theme.success : Theme.primary,
                        size: 38
                    )
                }
            }

            if memo.kind == .checklist, memo.totalCount > 0 {
                ProgressBar(
                    fraction: memo.progressFraction,
                    tint: memo.isComplete ? Theme.success : Theme.primary
                )
                HStack {
                    Text("已完成 \(memo.doneCount)/\(memo.totalCount) 项")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    if memo.isComplete {
                        Label("全部完成", systemImage: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.success)
                    }
                }
            }

            if !memo.plainBody.isEmpty {
                Text(memo.plainBody)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }

            if memo.isArchived {
                Label("已归档", systemImage: "archivebox.fill")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 14)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Memo detail

struct MemoDetailView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let memoID: UUID

    @State private var isPresentingEditor = false
    @State private var showDeleteConfirmation = false
    @State private var newItemText = ""
    @State private var reminderEditorDraft: ReminderDraft?

    var body: some View {
        Group {
            if let memo = store.memo(id: memoID) {
                content(memo)
            } else {
                MissingRecordView(message: "这条备忘已被删除，或所属旅程已不在。你可以在「最近删除」中恢复。")
            }
        }
        .screenBackground()
        .reminderStoredEditor(
            editorDraft: $reminderEditorDraft,
            targetKind: .memo,
            targetID: memoID
        )
        .navigationTitle("备忘详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let memo = store.memo(id: memoID) {
                    Button {
                        isPresentingEditor = true
                    } label: {
                        Image(systemName: "pencil")
                    }
                    .accessibilityLabel("编辑备忘")

                    Menu {
                        Button {
                            store.toggleMemoPinned(memoID)
                            Haptics.selection()
                        } label: {
                            Label(memo.isPinned ? "取消置顶" : "置顶", systemImage: "pin")
                        }
                        Button {
                            store.toggleMemoArchived(memoID)
                            Haptics.selection()
                        } label: {
                            Label(
                                memo.isArchived ? "取消归档" : "归档",
                                systemImage: memo.isArchived ? "archivebox.fill" : "archivebox"
                            )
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
            if let latest = store.memo(id: memoID) {
                NavigationStack {
                    MemoEditorView(memo: latest)
                }
            }
        }
        .confirmationDialog(
            "删除这条备忘？",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("移到最近删除", role: .destructive) {
                store.softDeleteMemo(memoID)
                if store.saveError == nil { dismiss() }
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text("备忘会移到最近删除，30 天内可以恢复。")
        }
    }

    private func tint(for memo: Memo) -> Color {
        memo.kind == .checklist ? Theme.primary : Theme.accent
    }

    private func content(_ memo: Memo) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(memo)
                if memo.kind == .checklist {
                    checklistSection(memo)
                }
                if !memo.bodyMarkdown.trimmed.isEmpty {
                    noteSection(memo)
                }
                ReminderDetailSection(
                    targetKind: .memo,
                    targetID: memo.id,
                    editorDraft: $reminderEditorDraft
                )
                Text("更新于 \(DateText.yearMonthDay(memo.updatedAt))")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
    }

    private func header(_ memo: Memo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                IconBadge(systemName: memo.kind.symbol, tint: tint(for: memo), size: 46)
                VStack(alignment: .leading, spacing: 5) {
                    Text(memo.displayTitle)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 10) {
                        if memo.isPinned {
                            Label("已置顶", systemImage: "pin.fill")
                        }
                        if memo.isArchived {
                            Label("已归档", systemImage: "archivebox.fill")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)

                    if let trip = store.trip(id: memo.tripID) {
                        Label(trip.title, systemImage: "suitcase")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        Label("未归类", systemImage: "tray")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if memo.kind == .checklist, memo.totalCount > 0 {
                ProgressBar(
                    fraction: memo.progressFraction,
                    tint: memo.isComplete ? Theme.success : Theme.primary
                )
                Text("已完成 \(memo.doneCount)/\(memo.totalCount) 项")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private func checklistSection(_ memo: Memo) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "清单", trailing: "\(memo.doneCount)/\(memo.totalCount)")

            if memo.items.isEmpty {
                Text("还没有条目，在下面添加第一项。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 0) {
                    ForEach(memo.items) { item in
                        checklistRow(item)
                        if item.id != memo.items.last?.id {
                            Divider().overlay(Theme.separator)
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                TextField("添加一项…", text: $newItemText)
                    .submitLabel(.done)
                    .onSubmit { addItem(to: memo.id) }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Theme.surfaceAlt)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))

                Button {
                    addItem(to: memo.id)
                } label: {
                    Image(systemName: "plus")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Theme.buttonFill)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(newItemText.trimmed.isEmpty)
                .opacity(newItemText.trimmed.isEmpty ? 0.4 : 1)
                .accessibilityLabel("添加清单条目")
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private func checklistRow(_ item: ChecklistItem) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Button {
                store.toggleChecklistItem(memoID: memoID, itemID: item.id)
                Haptics.light()
            } label: {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isDone ? Theme.success : Theme.primary)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.isDone ? "标记为未完成" : "标记为已完成")

            Text(item.text)
                .font(.body)
                .foregroundStyle(item.isDone ? Theme.textSecondary : Theme.textPrimary)
                .strikethrough(item.isDone, color: Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 3)

            Button(role: .destructive) {
                store.deleteChecklistItem(memoID: memoID, itemID: item.id)
                Haptics.light()
            } label: {
                Image(systemName: "trash")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary.opacity(0.8))
                    .frame(width: 30, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("删除清单条目")
        }
    }

    private func noteSection(_ memo: Memo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: memo.kind == .checklist ? "备注" : "笔记")
            Text(memo.bodyMarkdown)
                .font(.body)
                .foregroundStyle(Theme.textPrimary)
                .lineSpacing(5)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .cardSurface()
    }

    private func addItem(to id: UUID) {
        let text = newItemText.trimmed
        guard !text.isEmpty else { return }
        store.addChecklistItem(to: id, text: text)
        guard store.saveError == nil else { return }
        newItemText = ""
        Haptics.light()
    }
}

// MARK: - Memo editor

struct MemoEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    private let original: Memo?
    private let draftID: UUID

    @State private var kind: MemoKind
    @State private var title: String
    @State private var bodyMarkdown: String
    @State private var tripID: UUID?
    @State private var isPinned: Bool
    @State private var items: [ChecklistItem]
    @State private var newItemText = ""
    @State private var validationMessage: String?
    @State private var reminderDrafts: [ReminderDraft] = []
    @State private var reminderEditorDraft: ReminderDraft?
    @State private var didLoadReminders = false

    init(memo: Memo? = nil, tripID: UUID? = nil, kind: MemoKind = .checklist) {
        self.original = memo
        self.draftID = memo?.id ?? UUID()
        _kind = State(initialValue: memo?.kind ?? kind)
        _title = State(initialValue: memo?.title ?? "")
        _bodyMarkdown = State(initialValue: memo?.bodyMarkdown ?? "")
        _tripID = State(initialValue: memo?.tripID ?? tripID)
        _isPinned = State(initialValue: memo?.isPinned ?? false)
        _items = State(initialValue: memo?.items ?? [])
    }

    var body: some View {
        Form {
            Section("类型") {
                Picker("种类", selection: $kind) {
                    ForEach(MemoKind.allCases) { value in
                        Label(value.label, systemImage: value.symbol).tag(value)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("内容") {
                TextField("标题（可选）", text: $title)
                TextField("正文或补充说明（可选）", text: $bodyMarkdown, axis: .vertical)
                    .lineLimit(4...10)
            }

            if kind == .checklist {
                checklistEditor
            }

            Section("归属与整理") {
                Picker("所属旅程", selection: $tripID) {
                    Text("未归类").tag(UUID?.none)
                    ForEach(store.activeTrips.sorted { $0.startLocalDate < $1.startLocalDate }) { trip in
                        Text(trip.title).tag(Optional(trip.id))
                    }
                }
                Toggle("置顶", isOn: $isPinned)
            }

            ReminderSection(
                drafts: $reminderDrafts,
                targetKind: .memo,
                targetID: draftID,
                tripID: tripID,
                suggestedTimeZoneID: store.trip(id: tripID)?.timeZoneID ?? TimeZone.current.identifier,
                editorDraft: $reminderEditorDraft
            )
        }
        .themedForm()
        .reminderDraftEditor(
            editorDraft: $reminderEditorDraft,
            drafts: $reminderDrafts,
            targetKind: .memo,
            targetID: draftID,
            tripID: tripID
        )
        .navigationTitle(original == nil ? "新建备忘" : "编辑备忘")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") { save() }
                    .fontWeight(.semibold)
            }
        }
        .alert("还不能保存", isPresented: validationPresented) {
            Button("好", role: .cancel) { validationMessage = nil }
        } message: {
            Text(validationMessage ?? "")
        }
        .onAppear {
            guard !didLoadReminders else { return }
            didLoadReminders = true
            reminderDrafts = store.reminders(for: .memo, targetID: draftID)
                .map(ReminderDraft.init(reminder:))
        }
    }

    private var checklistEditor: some View {
        Section {
            if items.isEmpty {
                Text("暂时没有条目，可以在下面添加。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                ForEach(items) { item in
                    HStack(alignment: .top, spacing: 10) {
                        Button {
                            toggleLocalItem(item.id)
                        } label: {
                            Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(item.isDone ? Theme.success : Theme.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.isDone ? "标记为未完成" : "标记为已完成")

                        Text(item.text)
                            .foregroundStyle(item.isDone ? Theme.textSecondary : Theme.textPrimary)
                            .strikethrough(item.isDone, color: Theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Button(role: .destructive) {
                            items.removeAll { $0.id == item.id }
                        } label: {
                            Image(systemName: "trash")
                                .font(.footnote)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("移除这一项")
                    }
                }
            }

            HStack(spacing: 10) {
                TextField("添加清单条目…", text: $newItemText)
                    .submitLabel(.done)
                    .onSubmit { addLocalItem() }
                Button("添加") { addLocalItem() }
                    .fontWeight(.semibold)
                    .disabled(newItemText.trimmed.isEmpty)
            }
        } header: {
            Text("清单条目")
        } footer: {
            Text("轻点圆圈可标记完成。也可以先保存，再在详情页逐项勾选。")
        }
    }

    private var validationPresented: Binding<Bool> {
        Binding(
            get: { validationMessage != nil },
            set: { presented in if !presented { validationMessage = nil } }
        )
    }

    private func toggleLocalItem(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isDone.toggle()
        items[index].completedAt = items[index].isDone ? Date() : nil
        Haptics.light()
    }

    private func addLocalItem() {
        let text = newItemText.trimmed
        guard !text.isEmpty else { return }
        items.append(ChecklistItem(text: text))
        newItemText = ""
        Haptics.light()
    }

    private func save() {
        let cleanTitle = title.trimmed
        let cleanBody = bodyMarkdown.trimmed
        let finalItems: [ChecklistItem]
        if kind == .checklist {
            finalItems = items.compactMap { item in
                var copy = item
                copy.text = item.text.trimmed
                return copy.text.isEmpty ? nil : copy
            }
        } else {
            finalItems = []
        }

        guard !cleanTitle.isEmpty || !cleanBody.isEmpty || !finalItems.isEmpty else {
            validationMessage = "请至少填写标题、正文或一个清单条目。"
            return
        }

        let saved = store.performBatch {
            if var updated = original {
                updated.kind = kind
                updated.title = cleanTitle
                updated.bodyMarkdown = cleanBody
                updated.tripID = tripID
                updated.isPinned = isPinned
                updated.items = finalItems
                store.updateMemo(updated)
            } else {
                let memo = Memo(
                    id: draftID,
                    tripID: tripID,
                    kind: kind,
                    title: cleanTitle,
                    bodyMarkdown: cleanBody,
                    isPinned: isPinned,
                    items: finalItems
                )
                store.addMemo(memo)
            }
            let reminders = reminderDrafts.map {
                $0.materialized(for: .memo, targetID: draftID)
            }
            store.replaceReminders(for: .memo, targetID: draftID, with: reminders)
        }
        if let message = store.takeSaveError() {
            validationMessage = message
            return
        }
        guard saved else {
            validationMessage = "保存失败，请重试。"
            return
        }
        Haptics.success()
        dismiss()
    }
}

// MARK: - All memos

struct AllMemosView: View {
    @EnvironmentObject private var store: AppStore

    @State private var includeArchived = false
    @State private var isPresentingNew = false

    private var memos: [Memo] {
        store.allMemos(includeArchived: includeArchived)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    FilterChip(title: "进行中", isSelected: !includeArchived) {
                        includeArchived = false
                    }
                    FilterChip(title: "含归档", isSelected: includeArchived) {
                        includeArchived = true
                    }
                    Spacer()
                }

                if memos.isEmpty {
                    EmptyStateView(
                        icon: "checklist",
                        title: includeArchived ? "这里还没有备忘" : "没有进行中的备忘",
                        message: includeArchived
                            ? "把要带的东西、临时的想法记在这里，需要时随时翻看。"
                            : "所有备忘都已完成并归档，或者你还没有创建备忘。",
                        actionTitle: "新建备忘",
                        action: { isPresentingNew = true }
                    )
                    .cardSurface(padding: 8)
                } else {
                    ForEach(memos) { memo in
                        NavigationLink {
                            MemoDetailView(memoID: memo.id)
                        } label: {
                            MemoCard(memo: memo, tripTitle: store.trip(id: memo.tripID)?.title)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
        .screenBackground()
        .navigationTitle("全部备忘")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isPresentingNew = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("新建备忘")
            }
        }
        .sheet(isPresented: $isPresentingNew) {
            NavigationStack {
                MemoEditorView(tripID: nil)
            }
        }
    }
}
