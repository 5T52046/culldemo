import Foundation
import UniformTypeIdentifiers

/// 一个可被浏览、标记、删除的文件。
/// 注意：`id` 用 `url`，标记状态存在 `AppModel.marks` 里，
/// 而不是挂在 item 自身——排序变化时标记不会错位。
struct FileItem: Identifiable, Hashable {
    enum Kind: String, Hashable {
        case image
        case video
        case other
    }

    let url: URL
    let name: String
    let size: Int64
    let modified: Date
    let kind: Kind

    var id: URL { url }

    var displayName: String {
        name.isEmpty ? url.lastPathComponent : name
    }

    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    var modifiedText: String {
        modified.formatted(date: .abbreviated, time: .shortened)
    }

    var parentPathText: String {
        url.deletingLastPathComponent().path
    }
}

// MARK: - 排序

enum SortMode: String, CaseIterable, Identifiable {
    case name
    case modifiedNewest
    case modifiedOldest
    case sizeDescending
    case sizeAscending

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name: return "名称"
        case .modifiedNewest: return "修改日期（新 → 旧）"
        case .modifiedOldest: return "修改日期（旧 → 新）"
        case .sizeDescending: return "大小（大 → 小）"
        case .sizeAscending: return "大小（小 → 大）"
        }
    }

    var symbolName: String {
        switch self {
        case .name: return "textformat.abc"
        case .modifiedNewest, .modifiedOldest: return "calendar"
        case .sizeDescending, .sizeAscending: return "arrow.up.arrow.down"
        }
    }
}

enum Sorter {
    static func sorted(_ items: [FileItem], by mode: SortMode) -> [FileItem] {
        switch mode {
        case .name:
            return items.sorted {
                // localizedStandardCompare 才是 Finder 的自然排序：IMG_2 < IMG_10
                $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
            }
        case .modifiedNewest:
            return items.sorted { $0.modified > $1.modified }
        case .modifiedOldest:
            return items.sorted { $0.modified < $1.modified }
        case .sizeDescending:
            return items.sorted { $0.size > $1.size }
        case .sizeAscending:
            return items.sorted { $0.size < $1.size }
        }
    }
}