import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum AppCoding {
    static func encoder(pretty: Bool = false) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if pretty {
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        } else {
            encoder.outputFormatting = [.sortedKeys]
        }
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

/// A single-file JSON backup. Images are embedded as base64 Data, so the backup
/// is self-contained and can be moved through Files or AirDrop.
struct BackupEnvelope: Codable {
    static let formatIdentifier = "travelog.backup.json"
    static let generatorName = "旅迹 Travelog 0.2.0"

    let format: String
    let schemaVersion: Int
    let exportedAt: Date
    let generator: String
    let data: AppData
    let images: [String: Data]
    /// Schema version of the payload as it arrived. This is kept separately
    /// from the normalized `data.schemaVersion` so a schema-1 backup can be
    /// merged without erasing coordinates that only exist in schema 2.
    /// Backups exported by 0.1.0 don't contain this key; it's optional so they
    /// continue to decode with `nil`.
    let sourceSchemaVersion: Int?

    init(
        data: AppData,
        images: [UUID: Data],
        exportedAt: Date = Date(),
        sourceSchemaVersion: Int? = nil
    ) {
        self.format = BackupEnvelope.formatIdentifier
        self.schemaVersion = AppData.currentSchemaVersion
        self.exportedAt = exportedAt
        self.generator = BackupEnvelope.generatorName
        // Record the version of the payload we actually received. The writer
        // may normalize `data.schemaVersion` to the current schema, so using
        // that normalized value here would make an old payload look modern and
        // could bypass coordinate-preserving merge rules.
        self.sourceSchemaVersion = sourceSchemaVersion ?? data.schemaVersion
        var normalizedData = data
        normalizedData.schemaVersion = AppData.currentSchemaVersion
        self.data = normalizedData
        var encoded: [String: Data] = [:]
        for (id, bytes) in images { encoded[id.uuidString] = bytes }
        self.images = encoded
    }

    var imageDictionary: [UUID: Data] {
        var result: [UUID: Data] = [:]
        for (key, value) in images {
            if let id = UUID(uuidString: key) { result[id] = value }
        }
        return result
    }
}

enum TravelogBackupError: LocalizedError {
    case unreadableFile
    case invalidFormat
    case unsupportedVersion
    case imageReadFailed(Int)

    var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return "无法打开这个文件。请选择从旅迹导出的 JSON 备份。"
        case .invalidFormat:
            return "这个文件不是旅迹的备份，或内容已损坏。"
        case .unsupportedVersion:
            return "这个备份来自另一个数据版本，当前版本无法导入。"
        case .imageReadFailed(let count):
            return "有 \(count) 张照片文件无法读取，因此没有生成备份。请确认照片仍在本机后重试。"
        }
    }
}

struct ImportSummary {
    let saved: Bool
    let added: Int
    let updated: Int
    let skipped: Int
    let imagesAdded: Int
    let imagesFailed: Int
    let errorMessage: String?

    var message: String {
        guard saved else {
            return errorMessage ?? "导入未写入，本机数据保持不变。"
        }
        var lines: [String] = []
        if added == 0 && updated == 0 {
            lines.append("没有需要新增或更新的内容。")
        } else {
            lines.append("新增 \(added) 项，更新 \(updated) 项，保留本地较新的 \(skipped) 项。")
        }
        if imagesAdded > 0 {
            lines.append("写入了 \(imagesAdded) 张照片。")
        }
        if imagesFailed > 0 {
            lines.append("有 \(imagesFailed) 张照片写入失败。")
        }
        return lines.joined(separator: "\n")
    }
}

struct TravelogBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw TravelogBackupError.unreadableFile
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
