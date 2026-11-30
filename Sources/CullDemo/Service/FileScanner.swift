import Foundation
import UniformTypeIdentifiers

enum FileScanner {
    static let resourceKeys: [URLResourceKey] = [
        .isRegularFileKey,
        .isDirectoryKey,
        .isPackageKey,
        .isHiddenKey,
        .fileSizeKey,
        .contentModificationDateKey,
        .contentTypeKey,
        .nameKey
    ]

    /// 同步枚举文件夹内容，请在后台线程调用。
    /// - Parameters:
    ///   - recursive: 是否递归子文件夹
    ///   - mediaOnly: 只保留图片 / 视频
    ///   - progress: 每发现一批文件回调一次（在调用线程上）
    static func scan(
        folder: URL,
        recursive: Bool,
        mediaOnly: Bool,
        progress: (Int) -> Void = { _ in }
    ) -> [FileItem] {
        let keys = Set(resourceKeys)
        var options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles, .skipsPackageDescendants]
        if !recursive { options.insert(.skipsSubdirectoryDescendants) }

        guard let enumerator = FileManager.default.enumerator(
            at: folder,
            includingPropertiesForKeys: resourceKeys,
            options: options,
            errorHandler: { _, _ in true }
        ) else { return [] }

        var items: [FileItem] = []
        items.reserveCapacity(512)

        while let url = enumerator.nextObject() as? URL {
            guard let values = try? url.resourceValues(forKeys: keys) else { continue }
            guard values.isRegularFile == true, values.isDirectory != true else { continue }
            guard values.isPackage != true, values.isHidden != true else { continue }

            let kind = kindOf(values.contentType)
            if mediaOnly, kind == .other { continue }

            items.append(FileItem(
                url: url,
                name: values.name ?? url.lastPathComponent,
                size: Int64(values.fileSize ?? 0),
                modified: values.contentModificationDate ?? .distantPast,
                kind: kind
            ))

            if items.count % 200 == 0 { progress(items.count) }
        }

        progress(items.count)
        return items
    }

    private static func kindOf(_ type: UTType?) -> FileItem.Kind {
        guard let type else { return .other }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
        return .other
    }
}