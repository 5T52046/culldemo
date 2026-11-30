import AppKit
import SwiftUI

/// 把窗口尺寸钳制在屏幕可视区内，避免窗口被拉出屏幕后内容被系统裁切。
struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async { context.coordinator.attach(view.window) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { context.coordinator.attach(nsView.window) }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        private weak var window: NSWindow?
        private var screenObserver: NSObjectProtocol?
        private var parametersObserver: NSObjectProtocol?

        func attach(_ window: NSWindow?) {
            guard let window else { return }
            if self.window === window {
                apply(to: window)
                return
            }
            self.window = window
            window.minSize = NSSize(width: 860, height: 600)
            apply(to: window)

            if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeScreenNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                self?.apply(to: window)
            }

            if let parametersObserver { NotificationCenter.default.removeObserver(parametersObserver) }
            parametersObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.apply(to: window)
            }
        }

        private func apply(to window: NSWindow) {
            // 工具栏只保留图标：图标下方不显示文字，标题栏高度回到标准，
            // 窗口标题也会随系统垂直居中。
            if let toolbar = window.toolbar {
                toolbar.displayMode = .iconOnly
                toolbar.sizeMode = .regular
            }

            guard let screen = window.screen ?? NSScreen.main else { return }
            let visible = screen.visibleFrame

            window.maxSize = NSSize(width: visible.width, height: visible.height)

            var frame = window.frame
            var changed = false
            if frame.width > visible.width {
                frame.size.width = visible.width
                changed = true
            }
            if frame.height > visible.height {
                frame.size.height = visible.height
                changed = true
            }
            if !visible.contains(frame) {
                frame.origin.x = min(max(frame.origin.x, visible.minX), visible.maxX - frame.width)
                frame.origin.y = min(max(frame.origin.y, visible.minY), visible.maxY - frame.height)
                changed = true
            }
            if changed {
                window.setFrame(frame, display: true)
            }
        }
    }
}
