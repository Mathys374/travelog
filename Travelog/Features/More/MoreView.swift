import SwiftUI
import UniformTypeIdentifiers

// MARK: - More (settings, backup, about)

struct MoreView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var reminderCoordinator: ReminderCoordinator

    @AppStorage(AppearanceMode.storageKey) private var appearanceRaw = AppearanceMode.system.rawValue
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true

    @State private var isExporting = false
    @State private var exportDocument: TravelogBackupDocument?
    @State private var isImporting = false
    @StateObject private var alerts = AppAlertCenter()

    private var appearanceBinding: Binding<AppearanceMode> {
        Binding(
            get: { AppearanceMode(rawValue: appearanceRaw) ?? .system },
            set: { mode in
                appearanceRaw = mode.rawValue
                Haptics.selection()
            }
        )
    }

    private var storageDescription: String {
        let databaseBytes = Self.fileSize(at: store.databaseURL)
        let imageBytes = Self.directorySize(at: AppPaths.imagesDirectory)
        return ByteCountFormatter.string(fromByteCount: databaseBytes + imageBytes, countStyle: .file)
    }

    private var versionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.4.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "5"
        return "\(version)（\(build)）"
    }

    private var backupFileName: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyyMMdd-HHmm"
        return "Travelog-backup-\(formatter.string(from: Date()))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    brandCard
                    appearanceSection
                    dataSection
                    notificationSection
                    contentSection
                    aboutSection
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 6)
                .padding(.bottom, 40)
            }
            .screenBackground()
            .navigationTitle("更多")
            .navigationBarTitleDisplayMode(.large)
            .fileExporter(
                isPresented: $isExporting,
                document: exportDocument,
                contentType: .json,
                defaultFilename: backupFileName
            ) { result in
                handleExport(result)
            }
            .fileImporter(
                isPresented: $isImporting,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleImportSelection(result)
            }
            .appAlerts(alerts)
        }
    }

    // MARK: Brand card

    private var brandCard: some View {
        HStack(alignment: .center, spacing: 15) {
            ZStack {
                LinearGradient(
                    colors: [Color(hex: 0x2F7D74), Color(hex: 0x245C68), Color(hex: 0x344C7B)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: "airplane")
                    .font(.system(size: 27, weight: .semibold))
                    .foregroundStyle(.white)
                    .rotationEffect(.degrees(-20))
            }
            .frame(width: 62, height: 62)
            .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text("旅迹 Travelog")
                    .font(.system(.title3, design: .serif).weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("把走过的地方，慢慢收好。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                Text("版本 \(versionText)")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary.opacity(0.85))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 16)
    }

    // MARK: Appearance

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "外观与触感")
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 9) {
                    Text("外观")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Picker("外观", selection: appearanceBinding) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("外观")
                    Text("跟随系统，或固定使用浅色、深色。")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }

                Divider()
                    .background(Theme.separator)

                Toggle(isOn: $hapticsEnabled) {
                    HStack(spacing: 12) {
                        IconBadge(systemName: "iphone.gen3.radiowaves.left.and.right", tint: Theme.accent, size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("触感反馈")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text("保存、勾选和恢复时给出轻微震动。")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                .tint(Theme.primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(padding: 16)
        }
    }

    // MARK: Data and backup

    private var dataSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "数据与备份")

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Label("本机数据", systemImage: "internaldrive.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(storageDescription)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.primary)
                }
                Text("\(store.activeTrips.count) 段旅程 · \(store.allLiveEntries.count) 篇记录 · \(store.data.journalEntries.reduce(0) { $0 + $1.imageIDs.count }) 张照片")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                Text("数据保存在这台设备的应用专属目录，不需要账号，也不会自动上传到云端。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(padding: 16)

            Button {
                exportBackup()
            } label: {
                SettingsRowLabel(
                    icon: "square.and.arrow.up.fill",
                    title: "导出备份",
                    subtitle: "导出自包含的 JSON 文件，包含文字与照片",
                    tint: Theme.primary,
                    showsChevron: true
                )
            }
            .buttonStyle(.plain)
            .accessibilityHint("打开系统文件导出面板")

            Button {
                isImporting = true
            } label: {
                SettingsRowLabel(
                    icon: "square.and.arrow.down.fill",
                    title: "导入备份",
                    subtitle: "选择旅迹导出的 JSON 备份并合并到本机",
                    tint: Theme.primary,
                    showsChevron: true
                )
            }
            .buttonStyle(.plain)
            .accessibilityHint("打开系统文件选择器")

            NavigationLink {
                TrashView()
            } label: {
                SettingsRowLabel(
                    icon: "trash.fill",
                    title: "最近删除",
                    subtitle: "删除的内容保留 30 天，可恢复或彻底删除",
                    tint: Theme.danger,
                    trailing: store.trashItems.isEmpty ? nil : "\(store.trashItems.count) 项",
                    showsChevron: true
                )
            }
            .buttonStyle(.plain)

            Text("备份文件未加密，请妥善保管。导入只新增或更新较新的内容，不会清空本机已有数据。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, 4)
        }
    }

    // MARK: Content and sample data

    private var notificationSummary: String {
        switch reminderCoordinator.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return "通知已开启 · 已安排 \(reminderCoordinator.scheduledIDs.count) 条"
        case .denied:
            return "系统通知已关闭 · \(store.allReminders.count) 条提醒仍会保存"
        case .notDetermined:
            return store.allReminders.isEmpty ? "设置预订、行程和备忘的本地提醒" : "通知尚未开启 · \(store.allReminders.count) 条提醒待发送"
        @unknown default:
            return "查看通知权限与提醒状态"
        }
    }

    private var notificationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "提醒")

            NavigationLink {
                NotificationSettingsView()
            } label: {
                SettingsRowLabel(
                    icon: "bell.badge.fill",
                    title: "通知与提醒",
                    subtitle: notificationSummary,
                    tint: Theme.accent,
                    trailing: reminderCoordinator.overflowCount > 0 ? "\(reminderCoordinator.overflowCount) 条待安排" : nil,
                    showsChevron: true
                )
            }
            .buttonStyle(.plain)

            Text("提醒只在本机发送，不会上传。你可以在旅程详情、预订、行程或备忘中设置和管理提醒。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, 4)
        }
    }

    private var contentSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "内容与示例")

            NavigationLink {
                AllMemosView()
            } label: {
                SettingsRowLabel(
                    icon: "checklist",
                    title: "全部备忘",
                    subtitle: "查看进行中与已归档的清单、灵感和资料",
                    tint: Theme.accent,
                    showsChevron: true
                )
            }
            .buttonStyle(.plain)

            Button {
                alerts.enqueue(AppAlert(
                    title: "载入示例旅程？",
                    message: "会新增三段以今天为基准的示例旅程，以及其中的记录、行程、预订和备忘。不会删除你已有的内容。",
                    primaryTitle: "载入示例",
                    primaryAction: {
                        if store.loadSampleData() {
                            Haptics.success()
                            alerts.enqueue(AppAlert(
                                title: "已载入示例旅程",
                                message: "到「旅程」或「足迹」看看效果，也可以在最近删除中整理示例内容。"
                            ))
                        }
                    },
                    secondaryTitle: "取消"
                ))
            } label: {
                SettingsRowLabel(
                    icon: "sparkles",
                    title: "载入示例旅程",
                    subtitle: "添加三段示例旅程，快速了解各项功能",
                    tint: Theme.primary,
                    showsChevron: true
                )
            }
            .buttonStyle(.plain)

            Button {
                alerts.enqueue(AppAlert(
                    title: "清空全部数据？",
                    message: "这会永久删除本机的全部旅程、记录、照片、行程、预订、备忘和提醒，且无法撤销。最近删除里的内容也会一并清除。建议先导出备份。",
                    primaryTitle: "清空全部数据",
                    primaryDestructive: true,
                    primaryAction: {
                        if store.clearAllData() {
                            Haptics.success()
                            alerts.enqueue(AppAlert(
                                title: "本机数据已清空",
                                message: "所有旅行内容已移除。你可以新建旅程、载入示例，或从备份恢复。"
                            ))
                        }
                    },
                    secondaryTitle: "取消"
                ))
            } label: {
                SettingsRowLabel(
                    icon: "trash.slash.fill",
                    title: "清空全部数据",
                    subtitle: "永久移除本机所有旅行内容，无法撤销",
                    tint: Theme.danger,
                    showsChevron: true
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: About and privacy

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "隐私与关于")
            VStack(alignment: .leading, spacing: 12) {
                privacyRow(
                    icon: "lock.shield.fill",
                    title: "只保存在本机",
                    detail: "旅程和记录存放在应用沙盒。应用没有账号、广告或统计 SDK；只有当你主动使用地图搜索、选点与底图，或打开 Apple 地图时，系统地图服务才会联网。"
                )
                privacyRow(
                    icon: "photo.on.rectangle.angled",
                    title: "你选择的照片",
                    detail: "只导入你在系统照片选择器中确认的照片；保存时会压缩并移除 EXIF 元数据。"
                )
                privacyRow(
                    icon: "externaldrive.badge.exclamationmark",
                    title: "记得备份",
                    detail: "卸载应用或清除其数据会移除本机内容。请定期导出备份，备份文件不加密，请自行妥善保存。"
                )
                Divider()
                    .background(Theme.separator)
                HStack {
                    Text("版本")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text(versionText)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(padding: 16)

            Text("旅迹 · 0.4.0\n只做一本安静、属于你的旅行手账。")
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .multilineTextAlignment(.center)
                .padding(.top, 4)
        }
    }

    private func privacyRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.primary)
                .frame(width: 24)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)
            }
        }
    }

    // MARK: Backup actions

    private func exportBackup() {
        do {
            exportDocument = try store.makeBackupDocument()
            isExporting = true
        } catch {
            alerts.enqueue(AppAlert(
                title: "无法导出备份",
                message: "生成备份时遇到问题：\(error.localizedDescription)"
            ))
        }
    }

    private func handleExport(_ result: Result<URL, Error>) {
        exportDocument = nil
        switch result {
        case .success(let url):
            alerts.enqueue(AppAlert(
                title: "备份已导出",
                message: "文件已保存为「\(url.lastPathComponent)」。你可以在“文件”App 中把它移到 iCloud 云盘或其他安全的位置。"
            ))
        case .failure(let error):
            if (error as NSError).code == NSUserCancelledError { return }
            alerts.enqueue(AppAlert(
                title: "导出失败",
                message: error.localizedDescription
            ))
        }
    }

    private func handleImportSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            if (error as NSError).code == NSUserCancelledError { return }
            alerts.enqueue(AppAlert(
                title: "无法选择备份",
                message: error.localizedDescription
            ))
        case .success(let urls):
            guard let url = urls.first else { return }
            importBackup(at: url)
        }
    }

    private func importBackup(at url: URL) {
        let isAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if isAccessing { url.stopAccessingSecurityScopedResource() }
        }
        do {
            let raw = try Data(contentsOf: url)
            let envelope = try AppStore.decodeBackup(raw)
            let exportedAt = DateText.fullDateTime(envelope.exportedAt, timeZoneID: TimeZone.current.identifier)
            let imageCount = envelope.imageDictionary.count
            alerts.enqueue(AppAlert(
                title: "导入这份备份？",
                message: "备份生成于 \(exportedAt)，包含 \(envelope.data.trips.count) 段旅程、\(envelope.data.journalEntries.count) 篇记录和 \(imageCount) 张照片。\n\n备份中较新的内容会合并到本机，本机较新的同一条目会保留。导入不会清空已有数据。",
                primaryTitle: "合并导入",
                primaryAction: {
                    let summary = store.importBackup(envelope)
                    if summary.saved {
                        Haptics.success()
                        alerts.enqueue(AppAlert(title: "导入完成", message: summary.message))
                    } else {
                        Haptics.light()
                        alerts.enqueue(AppAlert(title: "导入失败", message: summary.message))
                    }
                },
                secondaryTitle: "取消"
            ))
        } catch {
            let message: String
            if let backupError = error as? TravelogBackupError {
                message = backupError.errorDescription ?? "这个文件无法导入。"
            } else {
                message = "读取备份时遇到问题：\(error.localizedDescription)"
            }
            alerts.enqueue(AppAlert(title: "无法导入备份", message: message))
        }
    }

    // MARK: Storage helpers

    private static func fileSize(at url: URL) -> Int64 {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
              let size = values.fileSize else { return 0 }
        return Int64(size)
    }

    private static func directorySize(at url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else { continue }
            total += Int64(values.fileSize ?? 0)
        }
        return total
    }
}

// MARK: - Supporting UI

private struct SettingsRowLabel: View {
    let icon: String
    let title: String
    let subtitle: String
    let tint: Color
    var trailing: String? = nil
    var showsChevron: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(systemName: icon, tint: tint, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let trailing {
                Text(trailing)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary.opacity(0.65))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 13)
        .contentShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
