import AppKit

/// 批量删除服务。
/// 默认走废纸篓（可恢复）；只有用户显式选择"永久删除"才真正调用 removeItem。
/// 另外会把每次删除的原路径写进文件夹里的清单 JSON，作为最后一道安全网。
enum TrashService {
    struct Outcome {
        var trashed: [URL: URL] = [:]      // 原 URL -> 废纸篓里的新 URL
        var failed: [URL: String] = [:]
    }

    /// 移入废纸篓。
    static func moveToTrash(_ urls: [URL]) -> Outcome {
        var outcome = Outcome()
        for url in urls {
            var resultingURL: NSURL?
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
                outcome.trashed[url] = (resultingURL as URL?) ?? url
            } catch {
                // 外置卷没有废纸篓时，退化为：同目录下建 .Trash 再移动
                if let fallback = fallbackTrash(url) {
                    outcome.trashed[url] = fallback
                } else {
                    outcome.failed[url] = error.localizedDescription
                }
            }
        }
        return outcome
    }

    /// 永久删除。
    static func deletePermanently(_ urls: [URL]) -> Outcome {
        var outcome = Outcome()
        for url in urls {
            do {
                try FileManager.default.removeItem(at: url)
                outcome.trashed[url] = url
            } catch {
                outcome.failed[url] = error.localizedDescription
            }
        }
        return outcome
    }

    private static func fallbackTrash(_ url: URL) -> URL? {
        let dir = url.deletingLastPathComponent()
        let trash = dir.appendingPathComponent(".Trash", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
            var target = trash.appendingPathComponent(url.lastPathComponent)
            var index = 1
            while FileManager.default.fileExists(atPath: target.path) {
                target = trash.appendingPathComponent("\(url.deletingPathExtension().lastPathComponent) \(index).\(url.pathExtension)")
                index += 1
            }
            try FileManager.default.moveItem(at: url, to: target)
            return target
        } catch {
            return nil
        }
    }

    /// 把删除记录写到批处理根目录，便于事后追溯。
    static func writeAuditLog(_ records: [AuditRecord], folder: URL) {
        guard !records.isEmpty else { return }
        let formatter = ISO8601DateFormatter()
        let payload: [[String: Any]] = records.map { record in
            [
                "originalPath": record.originalPath,
                "resultPath": record.resultPath,
                "name": record.name,
                "size": record.size,
                "deletedAt": formatter.string(from: record.deletedAt),
                "permanent": record.permanent
            ]
        }
        let stamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let logURL = folder.appendingPathComponent("CullDemo-删除记录-\(stamp).json")
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) else { return }
        try? data.write(to: logURL, options: .atomic)
    }

    struct AuditRecord {
        let originalPath: String
        let resultPath: String
        let name: String
        let size: Int64
        let deletedAt: Date
        let permanent: Bool
    }
}