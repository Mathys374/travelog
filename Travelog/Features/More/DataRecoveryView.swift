import SwiftUI
import UniformTypeIdentifiers

/// Shown instead of the normal tabs whenever the database could not be read
/// safely. In this state the store refuses every write, so the only reliable
/// way back is importing a compatible backup or relaunching after fixing the
/// original problem (for example, freeing disk space).
struct DataRecoveryView: View {
    @EnvironmentObject private var store: AppStore
    @StateObject private var alerts = AppAlertCenter()
    @State private var isImporterPresented = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                hero
                if let notice = store.loadNotice, !notice.isEmpty {
                    noticeCard(notice)
                }
                explanationCard
                if store.canImportRecoveryBackup {
                    importSection
                } else {
                    unavailableCard
                }
                safetyCard
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 28)
            .padding(.bottom, 40)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .screenBackground()
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handlePickedFile(result)
        }
        .appAlerts(alerts)
    }

    // MARK: - Sections

    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Theme.warning)
                .frame(width: 62, height: 62)
                .background(Theme.warning.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            Text("数据保护模式")
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .foregroundStyle(Theme.textPrimary)
            Text("为了不丢失原数据，旅迹暂时停止写入。")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func noticeCard(_ notice: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("系统记录", systemImage: "info.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.warning)
            Text(notice)
                .font(.footnote)
                .foregroundStyle(Theme.textPrimary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.warning.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private var explanationCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("发生了什么")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
            Text("旅迹在读取或升级数据库时未能完成操作。原文件没有被删除，也不会被覆盖。常见原因是存储空间不足，或者备份来自不兼容的版本。")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            Divider().overlay(Theme.separator)

            Text("如何恢复")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            recoveryStep(number: "1", text: "如果手机存储空间不足：先腾出空间，然后完全关闭并重新打开旅迹。应用会再次尝试读取并迁移原数据库。")
            recoveryStep(number: "2", text: "如果有兼容的旅迹备份：选择下方的 .json 备份文件，校验并确认后合并导入。")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18)
    }

    private func recoveryStep(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Theme.primary)
                .clipShape(Circle())
            Text(text)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var importSection: some View {
        VStack(spacing: 10) {
            Button {
                isImporterPresented = true
            } label: {
                Label("选择备份文件并恢复", systemImage: "folder.badge.plus")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Theme.buttonFill)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            Text("支持旅迹导出的 .json 备份；导入前会先显示预览并请求你确认。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var unavailableCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("暂时不能导入备份", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.warning)
            Text("旅迹还没有为原数据库保存恢复副本，所以现在不会覆盖它。请先释放存储空间，再完全关闭并重新打开应用；应用会自动重试。")
                .font(.footnote)
                .foregroundStyle(Theme.textPrimary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.warning.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private var safetyCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label("你的原数据一直保留在本机", systemImage: "internaldrive.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            Text("保护模式期间，旅迹不会新增、修改、删除或清理任何数据。导入备份采用合并方式：本机已有内容不会因为导入而被整体删除；只有同一个项目在备份里的更新时间更晚时才会更新。")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 16)
    }

    // MARK: - Import

    private func handlePickedFile(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError {
                return
            }
            alerts.enqueue(AppAlert(
                title: "无法打开备份",
                message: error.localizedDescription
            ))

        case .success(let urls):
            guard let url = urls.first else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            defer {
                if accessing {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let bytes = try Data(contentsOf: url)
                let envelope = try AppStore.decodeBackup(bytes)
                alerts.enqueue(confirmationAlert(for: envelope))
            } catch let error as TravelogBackupError {
                alerts.enqueue(AppAlert(
                    title: "无法导入备份",
                    message: error.errorDescription ?? "这个备份无法读取。"
                ))
            } catch {
                alerts.enqueue(AppAlert(
                    title: "无法导入备份",
                    message: "无法读取这个文件：\(error.localizedDescription)"
                ))
            }
        }
    }

    private func confirmationAlert(for envelope: BackupEnvelope) -> AppAlert {
        let data = envelope.data
        let recordCount = data.trips.count + data.journalEntries.count + data.itineraryItems.count + data.reservations.count + data.memos.count
        let content: String
        if recordCount == 0 {
            content = "这个备份里没有可合并的记录。"
        } else {
            content = "备份包含 \(data.trips.count) 段旅程、\(data.journalEntries.count) 篇记录、\(data.itineraryItems.count) 条行程、\(data.reservations.count) 条预订、\(data.memos.count) 条备忘，以及 \(envelope.imageDictionary.count) 张照片。"
        }
        return AppAlert(
            title: "导入并恢复写入？",
            message: "\(content)\n\n导入采用合并方式：本机已有内容不会整体删除，只有备份里更新时间更晚的同一条记录才会更新。请确认这个备份来源可信。",
            primaryTitle: "导入并恢复",
            primaryAction: {
                performImport(envelope)
            },
            secondaryTitle: "取消"
        )
    }

    private func performImport(_ envelope: BackupEnvelope) {
        let summary = store.importBackup(envelope)
        if summary.saved {
            Haptics.success()
            let successMessage = "备份已成功导入，旅迹已恢复写入。\n\(summary.message)"
            let targetStore = store
            // Let the current confirmation alert finish dismissing before
            // RootView presents the data notice on the restored main screen.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
                targetStore.loadNotice = successMessage
            }
        } else {
            Haptics.light()
            alerts.enqueue(AppAlert(title: "导入失败", message: summary.message))
        }
    }
}
