import AppKit
import Combine
import SwiftUI

/// 标记一条文件。`markedAt` 用于待删除列表的排序和展示。
struct Mark: Codable, Hashable {
    var markedAt: Date
}

/// 状态栏上的一条操作反馈。
/// 带 `id` 是为了让「连续标记同一批文件」时 SwiftUI 知道这是一条新提示，
/// 否则文字相同的两条会被判定为无变化，动画不触发。
struct ActionHint: Identifiable, Equatable {
    enum Tone: Equatable {
        case marked
        case unmarked
        case info
    }

    let id = UUID()
    let text: String
    let tone: Tone
}

enum BrowseFilter: String, CaseIterable, Identifiable {
    case all
    case marked

    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "全部"
        case .marked: return "已标记"
        }
    }
}

@MainActor
final class AppModel: ObservableObject {

    // MARK: - 文件夹与扫描

    @Published private(set) var folder: URL?
    @Published private(set) var allItems: [FileItem] = []
    @Published private(set) var displayItems: [FileItem] = []
    @Published private(set) var isScanning = false
    @Published private(set) var scannedCount = 0

    // MARK: - 浏览状态

    @Published var sortMode: SortMode = .name { didSet { if oldValue != sortMode { rebuildDisplayItems(preserving: currentItem?.url) } } }
    /// 切换会改变扫描结果的开关，直接触发重扫——以前要手动 ⌘R，界面上还看不出来。
    @Published var mediaOnly = true { didSet { if oldValue != mediaOnly { rescanIfPossible() } } }
    @Published var recursive = false { didSet { if oldValue != recursive { rescanIfPossible() } } }
    @Published var filter: BrowseFilter = .all { didSet { if oldValue != filter { rebuildDisplayItems(preserving: currentItem?.url) } } }
    @Published var autoAdvance = false
    @Published private(set) var currentIndex = 0

    // MARK: - 标记

    @Published private(set) var marks: [URL: Mark] = [:]

    // MARK: - 弹层 / 提示

    @Published var isTrashSheetPresented = false
    @Published var alertMessage: String?
    @Published var isProcessing = false
    @Published private(set) var hint: ActionHint?

    private var undoStack: [UndoEntry] = []
    private var scanTask: Task<Void, Never>?

    private enum UndoEntry {
        case mark(URL)
        case unmark(URL)
    }

    // MARK: - 派生

    var currentItem: FileItem? {
        guard displayItems.indices.contains(currentIndex) else { return nil }
        return displayItems[currentIndex]
    }

    var markedItems: [FileItem] {
        allItems
            .filter { marks[$0.url] != nil }
            .sorted { (marks[$0.url]?.markedAt ?? .distantPast) < (marks[$1.url]?.markedAt ?? .distantPast) }
    }

    // O(1)。`loadMarks()` 每次都按 `allItems` 过滤，`trash()` 也会移除成功项，
    // 所以能够保证 marks 里的 URL 一定还存在于 allItems，不用每次都去重算。
    var markedCount: Int { marks.count }

    var canUndo: Bool { !undoStack.isEmpty }

    var progressText: String {
        guard !displayItems.isEmpty else { return "—" }
        return "\(currentIndex + 1) / \(displayItems.count)"
    }

    var markedSizeText: String {
        let bytes = markedItems.reduce(Int64(0)) { $0 + $1.size }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    func isMarked(_ item: FileItem) -> Bool {
        marks[item.url] != nil
    }

    // MARK: - 打开文件夹

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "选择"
        panel.message = "选择要整理的文件夹"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(folder: url)
    }

    func open(folder url: URL) {
        scanTask?.cancel()
        saveMarks()                 // 先把上一个目录的标记写回它自己的桶里
        let previousFolder = folder
        self.folder = url
        allItems = []
        displayItems = []
        // 同目录重扫（切换「只看媒体 / 子文件夹」）时保留标记，
        // 换目录则必须清空：否则上个目录的标记会留在内存里，
        // 徽标显示旧数量，下一次 saveMarks() 还会把它写进新目录的桶。
        if previousFolder != url {
            marks = [:]
            undoStack.removeAll()
            hint = nil
        }
        currentIndex = 0
        scannedCount = 0
        isScanning = true
        UserDefaults.standard.set(url.path, forKey: "lastFolder")

        let recursive = self.recursive
        let mediaOnly = self.mediaOnly

        scanTask = Task { [weak self] in
            // 进度回调在后台线程触发，这里用一个 @Sendable 闭包把计数搬回主线程。
            let progress: @Sendable (Int) -> Void = { [weak self] count in
                Task { @MainActor in
                    guard let self, self.folder == url, self.isScanning else { return }
                    self.scannedCount = count
                }
            }
            let items = await Task.detached(priority: .userInitiated) {
                FileScanner.scan(
                    folder: url,
                    recursive: recursive,
                    mediaOnly: mediaOnly,
                    progress: progress
                )
            }.value

            guard let self, !Task.isCancelled else { return }
            self.allItems = items
            self.isScanning = false
            self.scannedCount = items.count
            self.rebuildDisplayItems(preserving: nil)
            self.loadMarks()
        }
    }

    func rescan() {
        guard let folder else { return }
        open(folder: folder)
    }

    /// 开关一改就重扫。`open()` 会 cancel 掉上一个 scanTask，
    /// 所以扫描途中再切开关也只是从头再来，不会出现两条扫描互相覆盖结果。
    ///
    /// 挪到下一个 runloop 再执行：didSet 可能正发生在 SwiftUI 的视图更新里，
    /// 同步改一堆 @Published 会触发 "Publishing changes from within view updates"。
    private func rescanIfPossible() {
        guard folder != nil else { return }
        Task { @MainActor [weak self] in
            self?.rescan()
        }
    }

    // MARK: - 排序 / 过滤

    private func rebuildDisplayItems(preserving url: URL?) {
        let sorted = Sorter.sorted(allItems, by: sortMode)
        let filtered: [FileItem]
        switch filter {
        case .all: filtered = sorted
        case .marked: filtered = sorted.filter { marks[$0.url] != nil }
        }

        let previous = url ?? currentItem?.url
        displayItems = filtered
        if let previous, let index = filtered.firstIndex(where: { $0.url == previous }) {
            currentIndex = index
        } else {
            currentIndex = min(currentIndex, max(0, filtered.count - 1))
        }
    }

    // MARK: - 左右切换（允许按键连发）

    func goNext() {
        guard !displayItems.isEmpty else { return }
        currentIndex = (currentIndex + 1) % displayItems.count
    }

    func goPrevious() {
        guard !displayItems.isEmpty else { return }
        currentIndex = (currentIndex - 1 + displayItems.count) % displayItems.count
    }

    func select(url: URL) {
        guard let index = displayItems.firstIndex(where: { $0.url == url }) else { return }
        currentIndex = index
    }

    // MARK: - 标记 / 撤销（必须过滤 isARepeat）

    func markCurrent() {
        guard let item = currentItem else { return }
        mark(item)
    }

    func mark(_ item: FileItem) {
        guard marks[item.url] == nil else {
            // 幂等：重复标记不产生新记录
            if autoAdvance { goNext() }
            return
        }
        marks[item.url] = Mark(markedAt: Date())
        undoStack.append(.mark(item.url))
        saveMarks()
        showHint("已标记：\(item.displayName)", tone: .marked)
        if filter == .marked { rebuildDisplayItems(preserving: nil) }
        if autoAdvance { goNext() }
    }

    func unmarkCurrent() {
        guard let item = currentItem else { return }
        unmark(item)
    }

    func unmark(_ item: FileItem) {
        guard marks.removeValue(forKey: item.url) != nil else { return }
        undoStack.append(.unmark(item.url))
        saveMarks()
        showHint("已撤销：\(item.displayName)", tone: .unmarked)
        if filter == .marked { rebuildDisplayItems(preserving: nil) }
    }

    /// ⌘Z：按操作顺序回退一步。
    func undoLast() {
        guard let entry = undoStack.popLast() else { return }
        switch entry {
        case .mark(let url):
            if let item = allItems.first(where: { $0.url == url }) {
                marks.removeValue(forKey: url)
                showHint("撤销标记：\(item.displayName)", tone: .unmarked)
            }
        case .unmark(let url):
            if let item = allItems.first(where: { $0.url == url }) {
                marks[url] = Mark(markedAt: Date())
                showHint("恢复标记：\(item.displayName)", tone: .marked)
            }
        }
        saveMarks()
        if filter == .marked { rebuildDisplayItems(preserving: nil) }
    }

    // MARK: - 操作反馈

    private func showHint(_ text: String, tone: ActionHint.Tone) {
        hint = ActionHint(text: text, tone: tone)
        let expected = hint?.id
        // 3 秒后自动淡出，但只清理「这一条」——
        // 连续快速标记时，旧提示的定时器不能把新提示抹掉。
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard let self, self.hint?.id == expected else { return }
            self.hint = nil
        }
    }

    // MARK: - 待删除列表操作

    func revealInFinder(_ item: FileItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    func openWithDefaultApp(_ item: FileItem) {
        NSWorkspace.shared.open(item.url)
    }

    /// 把指定文件移入废纸篓（或永久删除）。
    /// 注意：只处理传进来的这些，不会波及未选中的标记项。
    func trash(_ targets: [FileItem], permanent: Bool) async {
        guard !targets.isEmpty else { return }
        isProcessing = true
        defer { isProcessing = false }

        let urls = targets.map(\.url)
        let outcome = await Task.detached(priority: .userInitiated) {
            permanent ? TrashService.deletePermanently(urls) : TrashService.moveToTrash(urls)
        }.value

        let now = Date()
        let records = targets.compactMap { item -> TrashService.AuditRecord? in
            guard let resultURL = outcome.trashed[item.url] else { return nil }
            return TrashService.AuditRecord(
                originalPath: item.url.path,
                resultPath: resultURL.path,
                name: item.displayName,
                size: item.size,
                deletedAt: now,
                permanent: permanent
            )
        }
        if let folder {
            TrashService.writeAuditLog(records, folder: folder)
        }

        // 从内存里移除成功项，失败项留在列表里让用户看到
        let removed = Set(outcome.trashed.keys)
        allItems.removeAll { removed.contains($0.url) }
        for url in removed { marks.removeValue(forKey: url) }
        undoStack.removeAll()

        saveMarks()
        rebuildDisplayItems(preserving: nil)

        if outcome.failed.isEmpty {
            showHint(
                permanent ? "已永久删除 \(records.count) 个文件" : "已移入废纸篓 \(records.count) 个文件",
                tone: .info
            )
        } else {
            let detail = outcome.failed
                .prefix(5)
                .map { "\($0.key.lastPathComponent)：\($0.value)" }
                .joined(separator: "\n")
            alertMessage = "以下文件未能删除：\n\(detail)"
        }
    }

    // MARK: - 会话持久化

    private var marksFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CullDemo", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("marks.json")
    }

    func loadMarks() {
        guard let folder,
              let data = try? Data(contentsOf: marksFileURL),
              let root = try? JSONDecoder().decode([String: [String: Mark]].self, from: data) else {
            marks = [:]
            return
        }
        let bucket = root[folder.path] ?? [:]
        marks = Dictionary(uniqueKeysWithValues: bucket.compactMap { key, mark in
            let url = URL(fileURLWithPath: key)
            return allItems.contains(where: { $0.url == url }) ? (url, mark) : nil
        })
        rebuildDisplayItems(preserving: nil)
    }

    private func saveMarks() {
        guard let folder else { return }
        var root: [String: [String: Mark]] = [:]
        if let data = try? Data(contentsOf: marksFileURL),
           let decoded = try? JSONDecoder().decode([String: [String: Mark]].self, from: data) {
            root = decoded
        }
        root[folder.path] = Dictionary(uniqueKeysWithValues: marks.map { ($0.key.path, $0.value) })
        if let data = try? JSONEncoder().encode(root) {
            try? data.write(to: marksFileURL, options: .atomic)
        }
    }

    /// 启动时恢复上次打开的文件夹。
    func restoreLastFolderIfNeeded() {
        // 开发期用环境变量指定，方便自动化截图
        if let envFolder = ProcessInfo.processInfo.environment["CULL_FOLDER"] {
            open(folder: URL(fileURLWithPath: envFolder))
            return
        }
        guard folder == nil,
              let path = UserDefaults.standard.string(forKey: "lastFolder") else { return }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { return }
        open(folder: URL(fileURLWithPath: path))
    }
}