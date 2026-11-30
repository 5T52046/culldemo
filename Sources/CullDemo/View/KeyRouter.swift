import AppKit

/// 键盘路由。
///
/// 为什么不用 SwiftUI 的 `.onKeyPress`：List / ScrollView / 搜索框会先截获方向键，
/// 事件到不了你的处理函数。用 `NSEvent` 本地监听最稳。
///
/// 三条规则：
/// 1. 焦点在文本输入控件里时，全部放行（否则在搜索框按 ↑ 会误标文件）；
/// 2. ←/→ 允许按键连发 —— 按住快速翻页；
/// 3. ↑/↓/Delete/⌘Z 会改状态，必须过滤 `isARepeat`，并且要**吞掉**事件（返回 true）
///    而不是放回系统，否则会 beep 或者让底层 ScrollView 滚动。
@MainActor
enum KeyMonitor {
    private static var monitor: Any?

    static func install(model: AppModel) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let key = KeyPress(event: event)
            let consumed = MainActor.assumeIsolated {
                KeyHandling.handle(key, model: model)
            }
            return consumed ? nil : event
        }
    }

    static func remove() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

/// 把 NSEvent 压成可跨隔离传递的纯值类型，避免 Swift 6 的 Sendable 警告。
struct KeyPress {
    let keyCode: UInt16
    let isRepeat: Bool
    let flags: NSEvent.ModifierFlags
    let characters: String?

    init(event: NSEvent) {
        keyCode = event.keyCode
        isRepeat = event.isARepeat
        flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        characters = event.charactersIgnoringModifiers
    }

    var isCommand: Bool { flags.contains(.command) }
    var hasOtherModifiers: Bool {
        flags.contains(.command) || flags.contains(.option) || flags.contains(.control)
    }
}

@MainActor
enum KeyHandling {
    /// 当前是否有文本框 / 搜索框处于编辑状态。
    static func isEditingText(in window: NSWindow?) -> Bool {
        guard let responder = window?.firstResponder else { return false }
        if responder is NSTextView { return true }
        if let field = responder as? NSTextField, field.isEditable { return true }
        return false
    }

    /// 返回 true 表示事件已被消费。
    static func handle(_ key: KeyPress, model: AppModel?) -> Bool {
        guard let model else { return false }

        // 输入框里打字：全部放行
        if isEditingText(in: NSApp.keyWindow) { return false }

        // 待删除面板打开时，方向键留给面板自己用
        guard !model.isTrashSheetPresented else { return false }

        // ⌘Z：全局撤销栈。撤销属于改状态，同样不允许连发。
        if key.isCommand, key.characters?.lowercased() == "z" {
            guard !key.isRepeat else { return true }
            model.undoLast()
            return true
        }

        // 其它带修饰键的组合交还给系统（⌘O / ⌘Q / ⌥ 等）
        guard !key.hasOtherModifiers else { return false }

        switch key.keyCode {
        case 123:                                    // ← 上一个（允许连发）
            guard !model.isProcessing else { return true }
            model.goPrevious()
            syncQuickLook(model)
            return true

        case 124:                                    // → 下一个（允许连发）
            guard !model.isProcessing else { return true }
            model.goNext()
            syncQuickLook(model)
            return true

        case 126:                                    // ↑ 标记删除
            guard !key.isRepeat else { return true } // 吞掉连发，但不执行
            model.markCurrent()
            return true

        case 125:                                    // ↓ 撤销标记
            guard !key.isRepeat else { return true }
            model.unmarkCurrent()
            return true

        case 51, 117:                                // Delete / Forward Delete 别名
            guard !key.isRepeat else { return true }
            model.markCurrent()
            return true

        case 49:                                     // 空格 Quick Look
            guard !key.isRepeat else { return true }
            if let item = model.currentItem {
                QuickLookService.shared.toggle(url: item.url)
            }
            return true

        case 36:                                     // ⏎ 用默认程序打开
            guard !key.isRepeat else { return true }
            if let item = model.currentItem {
                model.openWithDefaultApp(item)
            }
            return true

        default:
            return false
        }
    }

    /// Quick Look 开着时，翻页要带着预览一起走。
    /// 不开判定的话空格面板会停在旧图上，底下的选中项已经换了。
    private static func syncQuickLook(_ model: AppModel) {
        guard QuickLookService.shared.isVisible, let item = model.currentItem else { return }
        QuickLookService.shared.follow(url: item.url)
    }
}