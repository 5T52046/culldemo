import AppKit
import Quartz

/// 空格键 Quick Look 预览，复用系统面板。
@MainActor
final class QuickLookService: NSObject {
    static let shared = QuickLookService()

    private var currentURL: URL?

    func toggle(url: URL) {
        currentURL = url
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.delegate = self
        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            panel.reloadData()
            panel.makeKeyAndOrderFront(nil)
        }
    }

    /// 预览开着的时候翻页：跟着换图，而不是停在旧画面上。
    /// 空格打开 Quick Look 后 ←/→ 会被 KeyMonitor 吞掉，所以必须由这里主动刷新。
    func follow(url: URL) {
        guard currentURL != url else { return }
        currentURL = url
        guard let panel = QLPreviewPanel.shared(), panel.isVisible else { return }
        panel.reloadData()
        panel.refreshCurrentPreviewItem()
    }

    var isVisible: Bool {
        QLPreviewPanel.shared()?.isVisible ?? false
    }

    func close() {
        QLPreviewPanel.shared()?.orderOut(nil)
    }
}

extension QuickLookService: @preconcurrency QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        currentURL == nil ? 0 : 1
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        currentURL as NSURL?
    }
}