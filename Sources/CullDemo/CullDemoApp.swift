import SwiftUI

@main
struct CullDemoApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .newItem) {
                Button("选择文件夹…") { model.chooseFolder() }
                    .keyboardShortcut("o", modifiers: .command)

                Button("重新扫描") { model.rescan() }
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(model.folder == nil)
            }

            CommandGroup(replacing: .undoRedo) {
                Button("撤销标记") { model.undoLast() }
                    .keyboardShortcut("z", modifiers: .command)
                    .disabled(!model.canUndo)
            }

            CommandMenu("浏览") {
                Button("上一个") { model.goPrevious() }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                Button("下一个") { model.goNext() }
                    .keyboardShortcut(.rightArrow, modifiers: [])

                Divider()

                Button("标记删除") { model.markCurrent() }
                    .keyboardShortcut(.upArrow, modifiers: [])
                Button("撤销标记") { model.unmarkCurrent() }
                    .keyboardShortcut(.downArrow, modifiers: [])

                Divider()

                Toggle("标记后自动前进", isOn: $model.autoAdvance)

                Divider()

                Button("待删除列表…") { model.isTrashSheetPresented = true }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                    .disabled(model.markedCount == 0)
            }
        }
    }
}