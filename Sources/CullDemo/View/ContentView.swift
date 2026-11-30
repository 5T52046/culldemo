import AppKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if model.folder == nil {
                WelcomeView()
            } else {
                BrowserView()
            }
        }
        .frame(minWidth: 860, minHeight: 600)
        .toolbar { toolbarContent }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .background(WindowConfigurator().frame(width: 0, height: 0))
        .sheet(isPresented: $model.isTrashSheetPresented) {
            TrashSheet()
                .environmentObject(model)
        }
        .alert("操作未完成", isPresented: alertBinding) {
            Button("好", role: .cancel) { model.alertMessage = nil }
        } message: {
            Text(model.alertMessage ?? "")
        }
        .onAppear {
            KeyMonitor.install(model: model)
            DebugSnapshot.startIfNeeded(model: model)
        }
        .task { model.restoreLastFolderIfNeeded() }
    }

    private var alertBinding: Binding<Bool> {
        Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )
    }

    // MARK: - 工具栏（macOS 27 系统自带玻璃胶囊样式）

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                model.chooseFolder()
            } label: {
                Label("选择文件夹", systemImage: "folder")
            }
            .help("选择要整理的文件夹（⌘O）")
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                ForEach(SortMode.allCases) { mode in
                    Button {
                        model.sortMode = mode
                    } label: {
                        if mode == model.sortMode {
                            Label(mode.title, systemImage: "checkmark")
                        } else {
                            Text(mode.title)
                        }
                    }
                }
            } label: {
                Label(model.sortMode.title, systemImage: "arrow.up.arrow.down")
            }
            .help("排序方式")

            Toggle(isOn: $model.mediaOnly) {
                Label("只看媒体", systemImage: "photo.on.rectangle")
            }
            .toggleStyle(.button)
            .help("只显示图片和视频（切换后自动重新扫描）")

            Toggle(isOn: $model.recursive) {
                Label("包含子文件夹", systemImage: "arrow.turn.down.right")
            }
            .toggleStyle(.button)
            .help("递归扫描子文件夹（切换后自动重新扫描）")

            Button {
                model.isTrashSheetPresented = true
            } label: {
                Label("待删除", systemImage: "trash")
            }
            .badge(model.markedCount)
            .disabled(model.markedCount == 0)
            .help("打开待删除列表（⇧⌘D）")
        }
    }
}

// MARK: - 空状态

private struct WelcomeView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.14, green: 0.15, blue: 0.20),
                    Color(red: 0.06, green: 0.06, blue: 0.09)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            // 两团柔光，让玻璃卡片有可折射的层次。
            Circle()
                .fill(Color.blue.opacity(0.30))
                .frame(width: 520, height: 520)
                .blur(radius: 120)
                .offset(x: -260, y: -180)
            Circle()
                .fill(Color.pink.opacity(0.22))
                .frame(width: 460, height: 460)
                .blur(radius: 120)
                .offset(x: 300, y: 220)

            VStack(spacing: 18) {
                Image(systemName: "photo.stack")
                    .font(.system(size: 46, weight: .light))
                    .foregroundStyle(.white)
                    .frame(width: 96, height: 96)
                    .glassPill(tint: .white.opacity(0.06), interactive: false)

                VStack(spacing: 8) {
                    Text("选择一个文件夹开始整理")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("左右方向键切换文件，↑ 标记删除，↓ 撤销标记。\n标记只记录，不动文件；最后统一确认才移入废纸篓。")
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.62))
                        .lineSpacing(3)
                }

                Button {
                    model.chooseFolder()
                } label: {
                    Label("选择文件夹…", systemImage: "folder.badge.plus")
                        .font(.system(size: 14, weight: .medium))
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .padding(.top, 6)
            }
            .padding(.horizontal, 56)
            .padding(.vertical, 44)
            .glassPanel(cornerRadius: 32)
        }
    }
}

// MARK: - 主浏览区

/// 大图全出血铺底，底部玻璃 Dock 悬浮在图上。
private struct BrowserView: View {
    @EnvironmentObject private var model: AppModel
    @State private var previewImage: NSImage?

    var body: some View {
        VStack(spacing: 0) {
            PreviewPane(image: $previewImage)

            HStack(spacing: 0) {
                Spacer(minLength: 0)
                Filmstrip()
                    .frame(maxWidth: GlassTheme.dockMaxWidth)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            // Dock 永远距窗口底边 24pt，并且参与布局，不会被大图覆盖。
            .padding(.bottom, 24)
        }
        .background {
            // 只作为背景铺满，不参与布局，避免把安全区撑到标题栏。
            AmbientBackground(
                image: previewImage,
                tint: currentMarked ? .red : nil
            )
        }
    }

    private var currentMarked: Bool {
        guard let item = model.currentItem else { return false }
        return model.isMarked(item)
    }
}
