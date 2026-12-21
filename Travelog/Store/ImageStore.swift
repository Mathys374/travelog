import UIKit
import ImageIO

/// App-private folders. Nothing here is shared with other apps or uploaded.
enum AppPaths {
    static let supportDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Travelog", isDirectory: true)
    }()

    static let databaseURL = supportDirectory.appendingPathComponent("travelog.json")
    static let imagesDirectory = supportDirectory.appendingPathComponent("Images", isDirectory: true)

    static func prepare() {
        try? FileManager.default.createDirectory(at: supportDirectory, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
    }
}

/// Pure image processing that is safe to call off the main thread. The original
/// photo is never copied; only a downscaled JPEG without EXIF metadata is kept.
enum ImagePipeline {
    static func processForStorage(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2560,
            kCGImageSourceShouldCacheImmediately: false
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let image = UIImage(cgImage: cgImage)
        return image.jpegData(compressionQuality: 0.82)
    }
}

final class ImageStore {
    static let shared = ImageStore()

    private let cache = NSCache<NSString, UIImage>()
    private let fileManager = FileManager.default

    private init() {
        AppPaths.prepare()
        cache.totalCostLimit = 96 * 1024 * 1024
    }

    func url(for id: UUID) -> URL {
        AppPaths.imagesDirectory.appendingPathComponent(id.uuidString).appendingPathExtension("jpg")
    }

    func exists(id: UUID) -> Bool {
        fileManager.fileExists(atPath: url(for: id).path)
    }

    @discardableResult
    func saveJPEG(_ data: Data) throws -> UUID {
        let id = UUID()
        try writeJPEG(data, id: id)
        return id
    }

    func writeJPEG(_ data: Data, id: UUID) throws {
        AppPaths.prepare()
        try data.write(to: url(for: id), options: .atomic)
        cache.removeObject(forKey: id.uuidString as NSString)
    }

    func delete(_ ids: [UUID]) {
        for id in ids {
            cache.removeObject(forKey: id.uuidString as NSString)
            try? fileManager.removeItem(at: url(for: id))
        }
    }

    func allStoredImageIDs() -> Set<UUID> {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: AppPaths.imagesDirectory,
            includingPropertiesForKeys: nil
        ) else { return [] }
        return Set(urls.compactMap { UUID(uuidString: $0.deletingPathExtension().lastPathComponent) })
    }

    func deleteOrphans(referenced: Set<UUID>) {
        for id in allStoredImageIDs() where !referenced.contains(id) {
            delete([id])
        }
    }

    func loadImage(id: UUID, maxPixelSize: CGFloat) -> UIImage? {
        let cacheKey = "\(id.uuidString)-\(Int(maxPixelSize))" as NSString
        if let cached = cache.object(forKey: cacheKey) { return cached }

        let fileURL = url(for: id)
        guard fileManager.fileExists(atPath: fileURL.path),
              let source = CGImageSourceCreateWithURL(fileURL as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxPixelSize)
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let image = UIImage(cgImage: cgImage)
        cache.setObject(image, forKey: cacheKey, cost: cgImage.bytesPerRow * cgImage.height)
        return image
    }
}
