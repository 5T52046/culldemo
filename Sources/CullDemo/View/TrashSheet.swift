import AppKit
import SwiftUI

/// 待删除列表。默认操作是「移入废纸篓」，永久删除是显式的危险操作。
struct TrashSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var selection = Set<URL>()
    @State private var isConfirmingPermanentDelete = false

    private var items: [FileItem] { model.markedItems }
    private var selectedItems: [FileItem] { items.filter { selection.contains($0.url) } }
    private var targets: [FileItem] { selectedItems.isEmpty ? items : selectedItems }

    private var totalSizeText: String {
        ByteCountFormatter.string(
            fromByteCount: items.reduce(Int64(0)) { $0 + $1.size },
            countStyle: .file
        )
    }

    private var selectedSizeText: String {
        ByteCountFormatter.string(
            fromByteCount: selectedItems.reduce(Int64(0)) { $0 + $1.size },
            countStyle: .file
        )
    }

    private var actionTitle: String {
        selectedItems.isEmpty ? "全部移入废纸篓" : "移入废纸篓（\(selectedItems.count) 个）"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if items.isEmpty {
                emptyState
            } else {
                list
            }
            Divider()
            footer
        }
        .frame(width: 680, height: 500)
        .confirmationDialog(
            "永久删除\(selectedItems.isEmpty ? "全部 \(items.count)" : " \(selectedItems.count)")个文件？",
            isPresented: $isConfirmingPermanentDelete,
            titleVisibility: .visible
        ) {
            Button("永久删除", role: .destructive) {
                let snapshot = targets
                Task {
                    await model.trash(snapshot, permanent: true)
                    selection.removeAll()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("这些文件不会进入废纸篓，无法恢复。共 \(selectedItems.isEmpty ? totalSizeText : selectedSizeText)。")
        }
        .onDeleteCommand {
            // 列表里的 ⌫ 只处理「明确选中」的那些。
            // 未选中时 targets 会等于全部，直接响应 ⌫ 同样是误触即全删。
            guard !selectedItems.isEmpty else { return }
            let snapshot = selectedItems
            Task {
                await model.trash(snapshot, permanent: false)
                selection.removeAll()
            }
        }
    }

    // MARK: - 头部

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "trash.circle.fill")
                .font(.system(size: 32))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.red)

            VStack(alignment: .leading, spacing: 2) {
                Text("待删除")
                    .font(.title3.weight(.semibold))
                Text("\(items.count) 个文件 · \(totalSizeText)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Spacer()

            Button("全选") { selection = Set(items.map(\.url)) }
                .disabled(items.isEmpty || selection.count == items.count)
            Button("取消全选") { selection.removeAll() }
                .disabled(selection.isEmpty)
        }
        .padding(16)
    }

    // MARK: - 空状态

    private var emptyState: some View {
        ContentUnavailableView {
            Label("待删除列表是空的", systemImage: "trash.slash")
        } description: {
            Text("在浏览界面按 ↑ 标记要删除的文件。")
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: - 列表

    private var list: some View {
        List(selection: $selection) {
            ForEach(items) { item in
                HStack(spacing: 10) {
                    SheetThumbnail(item: item)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.displayName)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(item.url.deletingLastPathComponent().path)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }

                    Spacer(minLength: 8)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(item.sizeText)
                        if let mark = model.marks[item.url] {
                            Text(mark.markedAt.formatted(date: .omitted, time: .shortened))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                }
                .padding(.vertical, 2)
                .tag(item.url)
                .contextMenu {
                    Button("撤销标记（保留文件）") {
                        model.unmark(item)
                        selection.remove(item.url)
                    }
                    Button("在访达中显示") { model.revealInFinder(item) }
                }
            }
        }
        .listStyle(.inset)
        .alternatingRowBackgrounds()
    }

    // MARK: - 底部

    private var footer: some View {
        HStack(spacing: 10) {
            if model.isProcessing {
                ProgressView()
                    .controlSize(.small)
                Text("正在处理…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if selection.isEmpty {
                Text("默认操作全部 \(items.count) 个文件；选中后可只处理选中项。")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else {
                Text("已选中 \(selectedItems.count) 个 · \(selectedSizeText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("关闭") { dismiss() }
                .keyboardShortcut(.cancelAction)

            Button("撤销标记") {
                for item in selectedItems { model.unmark(item) }
                selection.removeAll()
            }
            .disabled(selectedItems.isEmpty || model.isProcessing)

            Button(actionTitle) {
                let snapshot = targets
                Task {
                    await model.trash(snapshot, permanent: false)
                    selection.removeAll()
                }
            }
            // 刻意不挂 .defaultAction：面板一打开就是「未选中 = 全部」，
            // 回车误触等于一键删光整批，风险太高。危险动作一律手动点。
            .disabled(targets.isEmpty || model.isProcessing)
            .help("移入废纸篓，之后仍可从废纸篓恢复")

            Button("永久删除…") {
                isConfirmingPermanentDelete = true
            }
            .tint(.red)
            .disabled(targets.isEmpty || model.isProcessing)
            .help("直接删除文件，无法恢复")
        }
        .padding(14)
    }
}

private struct SheetThumbnail: View {
    let item: FileItem
    @State private var image: NSImage?

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(.quaternary)
            .overlay {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                } else {
                    Image(systemName: item.kind == .video ? "video" : "photo")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(width: 32, height: 32)
            .clipped()
            .task(id: item.url) {
                image = await ThumbnailStore.shared.image(for: item.url, maxPixel: 128)
            }
    }
}