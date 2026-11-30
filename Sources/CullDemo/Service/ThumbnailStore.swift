import AppKit
import AVFoundation
import ImageIO

/// 缩略图 / 预览图缓存。
/// 后台并发解码（最多 4 条），结果回主线程；缓存键带尺寸档位，
/// 否则缩略图和 2K 预览会互相顶掉。
final class ThumbnailStore: @unchecked Sendable {
    static let shared = ThumbnailStore()

    private let cache = NSCache<NSString, NSImage>()
    private let queue = DispatchQueue(label: "culldemo.thumbs", qos: .userInitiated, attributes: .concurrent)
    private let semaphore = DispatchSemaphore(value: 4)

    private init() {
        cache.countLimit = 600
        cache.totalCostLimit = 300 * 1024 * 1024
    }

    private func key(_ url: URL, _ bucket: Int) -> NSString {
        "\(url.path)#\(bucket)" as NSString
    }

    /// 尺寸分档，避免为每个 maxPixel 值都建一份缓存。
    private func bucketize(_ maxPixel: Int) -> Int {
        if maxPixel <= 128 { return 128 }
        if maxPixel <= 320 { return 320 }
        if maxPixel <= 1024 { return 1024 }
        return 2560
    }

    func cached(_ url: URL, maxPixel: Int) -> NSImage? {
        cache.object(forKey: key(url, bucketize(maxPixel)))
    }

    /// 后台生成，完成后在主线程回调。
    func thumbnail(for url: URL, maxPixel: Int, completion: @escaping @Sendable (NSImage?) -> Void) {
        let bucket = bucketize(maxPixel)
        if let hit = cache.object(forKey: key(url, bucket)) {
            completion(hit)
            return
        }

        queue.async { [weak self] in
            guard let self else { return }
            self.semaphore.wait()
            let image = Self.makeThumbnail(url: url, maxPixel: bucket)
            self.semaphore.signal()

            if let image {
                self.cache.setObject(image, forKey: self.key(url, bucket), cost: Self.cost(of: image))
            }
            completion(image)
        }
    }

    /// 异步取一张图（若已缓存则立即返回）。
    func image(for url: URL, maxPixel: Int) async -> NSImage? {
        await withCheckedContinuation { continuation in
            thumbnail(for: url, maxPixel: maxPixel) { image in
                continuation.resume(returning: image)
            }
        }
    }

    // MARK: - 生成

    private static func makeThumbnail(url: URL, maxPixel: Int) -> NSImage? {
        let isVideo = (try? url.resourceValues(forKeys: [.contentTypeKey]))?
            .contentType?.conforms(to: .movie) ?? false

        if isVideo {
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: maxPixel, height: maxPixel)
            let time = CMTime(seconds: 0.5, preferredTimescale: 600)
            guard let cg = try? generator.copyCGImage(at: time, actualTime: nil) else { return nil }
            return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        }

        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    private static func cost(of image: NSImage) -> Int {
        guard let rep = image.representations.first else { return 0 }
        return rep.pixelsWide * rep.pixelsHigh * 4
    }
}