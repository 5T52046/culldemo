import AppKit
import CoreGraphics

/// 仅用于开发期自检：设置环境变量 `CULL_SNAPSHOT=/path/out.png` 启动，
/// 应用会把当前窗口画进一张 PNG 然后退出。不参与正常使用流程。
@MainActor
enum DebugSnapshot {
    static func startIfNeeded(model: AppModel) {
        let env = ProcessInfo.processInfo.environment
        guard let outPath = env["CULL_SNAPSHOT"] else { return }
        let delay = Double(env["CULL_SNAPSHOT_DELAY"] ?? "2.5") ?? 2.5

        Task {
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))

            if let markCount = Int(env["CULL_SNAPSHOT_MARK"] ?? "0"), markCount > 0 {
                for index in 0..<min(markCount, model.displayItems.count) {
                    model.mark(model.displayItems[index])
                }
                if !model.displayItems.isEmpty {
                    let target = min(2, model.displayItems.count - 1)
                    model.select(url: model.displayItems[target].url)
                }
                try? await Task.sleep(nanoseconds: 900_000_000)
            }

            if env["CULL_SNAPSHOT_SHEET"] == "1" {
                model.isTrashSheetPresented = true
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                capture(to: outPath.replacingOccurrences(of: ".png", with: "-sheet.png"))
                try? await Task.sleep(nanoseconds: 300_000_000)
            } else {
                capture(to: outPath)
            }

            try? await Task.sleep(nanoseconds: 200_000_000)
            NSApp.terminate(nil)
        }
    }

    private static func capture(to path: String) {
        // CGWindowListCreateImage 在 macOS 15 起被移除；直接让窗口自己把层级树
        // 画进 bitmap，既不需要录屏权限，也能抓到 SwiftUI 的 layer-backed 内容。
        let visible = NSApp.windows.filter { $0.isVisible && $0.frame.width > 400 && $0.frame.height > 200 }
        guard !visible.isEmpty else { return }

        for (index, window) in visible.enumerated() {
            guard let view = window.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            guard let data = rep.representation(using: .png, properties: [:]) else { continue }
            let target = index == 0 ? path : path.replacingOccurrences(of: ".png", with: "-\(index).png")
            try? data.write(to: URL(fileURLWithPath: target))
        }
    }
}
