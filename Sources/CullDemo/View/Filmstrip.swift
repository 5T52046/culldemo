import AppKit
import SwiftUI

/// 底部胶片 Dock：悬浮在模糊大图之上的液态玻璃面板。
/// 头部是当前文件信息与筛选，中部是横向胶片，脚部是快捷键提示。
struct Filmstrip: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 10) {
            header
            rail
            footer
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: GlassTheme.dockMaxWidth)
        .glassPanel(cornerRadius: GlassTheme.dockRadius)
        .shadow(color: .black.opacity(0.35), radius: 30, x: 0, y: 14)
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: model.hint)
    }

    // MARK: - 头部：当前文件 / 筛选 / 进度

    private var header: some View {
        HStack(spacing: 12) {
            if let item = model.currentItem {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.displayName)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("\(item.parentPathText) · \(item.sizeText) · \(item.modifiedText)")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                .frame(minWidth: 0, maxWidth: 520, alignment: .leading)
                .layoutPriority(-1)
            } else {
                Label(countText, systemImage: "square.grid.2x2")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            if model.isScanning {
                HStack(spacing: 5) {
                    ProgressView()
                        .controlSize(.mini)
                    Text("扫描中 \(model.scannedCount)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }

            Spacer(minLength: 12)

            if model.markedCount > 0 {
                Button {
                    model.isTrashSheetPresented = true
                } label: {
                    Label("\(model.markedCount) 个待删除 · \(model.markedSizeText)", systemImage: "trash")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.red)
                .glassPill(tint: .red.opacity(0.16))
                .help("打开待删除列表（⇧⌘D）")
            }

            Picker("筛选", selection: $model.filter) {
                ForEach(BrowseFilter.allCases) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 132)
            .fixedSize(horizontal: true, vertical: false)

            Text(model.progressText)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 54, alignment: .trailing)
                .fixedSize(horizontal: true, vertical: false)
        }
        .frame(height: 30)
    }

    private var countText: String {
        if model.filter == .marked {
            return "\(model.displayItems.count) 个已标记"
        }
        return "\(model.displayItems.count) 个文件"
    }

    // MARK: - 横向胶片

    @ViewBuilder
    private var rail: some View {
        if model.displayItems.isEmpty {
            emptyState
        } else {
            let currentURL = model.currentItem?.url
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 8) {
                        ForEach(model.displayItems) { item in
                            FilmstripCell(
                                item: item,
                                isCurrent: item.url == currentURL,
                                isMarked: model.isMarked(item)
                            )
                            .id(item.url)
                            .onTapGesture { model.select(url: item.url) }
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                }
                .onChange(of: model.currentIndex) { _, _ in
                    scrollToCurrent(proxy)
                }
                .onChange(of: model.displayItems) { _, _ in
                    scrollToCurrent(proxy)
                }
            }
            .frame(height: 92)
        }
    }

    private var emptyState: some View {
        HStack(spacing: 8) {
            Image(systemName: "photo.on.rectangle.angled")
                .foregroundStyle(.tertiary)
            Text(model.filter == .marked
                 ? "还没有标记任何文件，按 ↑ 标记要删除的文件"
                 : "没有可显示的文件，试试关闭「只看媒体」")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 84)
    }

    private func scrollToCurrent(_ proxy: ScrollViewProxy) {
        // 少量文件时全部可见，不需要居中，否则 scrollTo(anchor: .center)
        // 会把内容反向卷出左边界，造成首格被裁切。
        guard model.displayItems.count > 8 else { return }
        guard let url = model.currentItem?.url else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            proxy.scrollTo(url, anchor: .center)
        }
    }

    // MARK: - 脚部：快捷键 / 操作反馈

    private var footer: some View {
        HStack(spacing: 14) {
            ViewThatFits(in: .horizontal) {
                shortcutHints
                compactHintKeys
                EmptyView()
            }
            Spacer(minLength: 8)
            if let hint = model.hint {
                HintBadge(hint: hint)
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
                    .id(hint.id)
            }
        }
        .frame(height: 22)
    }

    /// 窄窗口下只保留按键，避免整个 Dock 被内容撑宽。
    private var compactHintKeys: some View {
        HStack(spacing: 8) {
            Text("←→").monospaced()
            Text("↑").monospaced()
            Text("↓").monospaced()
            Text("空格").monospaced()
            Text("⌘Z").monospaced()
        }
        .font(.system(size: 10))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private var shortcutHints: some View {
        HStack(spacing: 12) {
            hint("← →", "切换")
            hint("↑", "标记")
            hint("↓", "撤销")
            hint("空格", "预览")
            hint("⌘Z", "回退")
        }
        .font(.system(size: 10))
        .foregroundStyle(.secondary)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 3) {
            Text(key)
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .glassPill(tint: .white.opacity(0.08), interactive: false)
            Text(label)
        }
    }
}

// MARK: - 一格胶片

private struct FilmstripCell: View {
    let item: FileItem
    let isCurrent: Bool
    let isMarked: Bool

    private static let cellWidth: CGFloat = 84
    private static let cellHeight: CGFloat = 76

    var body: some View {
        VStack(spacing: 3) {
            thumbnail
            Text(item.displayName)
                .font(.system(size: 9))
                .foregroundStyle(isCurrent ? .primary : .secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: Self.cellWidth)
        }
        .padding(4)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isCurrent ? Color.accentColor.opacity(0.18) : Color.clear)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isCurrent ? Color.accentColor.opacity(0.9) : Color.clear, lineWidth: 1.5)
        }
        .scaleEffect(isCurrent ? 1.03 : 1)
        .help(item.displayName)
        .animation(.spring(response: 0.26, dampingFraction: 0.8), value: isCurrent)
    }

    private var thumbnail: some View {
        FilmstripThumb(item: item)
            .frame(width: Self.cellWidth, height: Self.cellHeight)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
            }
            .overlay {
                if isMarked {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.red.opacity(0.32))
                    Image(systemName: "trash.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .shadow(radius: 2)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if item.kind == .video {
                    Image(systemName: "play.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(.white)
                        .padding(3)
                        .background(.black.opacity(0.45), in: Circle())
                        .padding(3)
                }
            }
            .opacity(isMarked ? 0.75 : 1)
    }
}

/// 单独拆出来，让每格自己加载、自己刷新缩略图。
private struct FilmstripThumb: View {
    let item: FileItem

    @State private var image: NSImage?

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: item.kind == .video ? "video" : "photo")
                    .font(.system(size: 16))
                    .foregroundStyle(.tertiary)
            }
        }
        .task(id: item.url) {
            image = await ThumbnailStore.shared.image(for: item.url, maxPixel: 320)
        }
    }
}

// MARK: - 操作反馈条

/// 标记是这条路线上唯一的「不可见」操作，
/// 所以单独用红底玻璃胶囊强调，并顺手把 ⌘Z 告诉用户。
private struct HintBadge: View {
    let hint: ActionHint

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
            Text(hint.text)
                .font(.callout.weight(hint.tone == .marked ? .medium : .regular))
                .lineLimit(1)
                .truncationMode(.middle)
            if hint.tone == .marked {
                Text("⌘Z 撤销")
                    .font(.caption2)
                    .opacity(0.85)
            }
        }
        .foregroundStyle(hint.tone == .marked ? .white : Color(nsColor: .secondaryLabelColor))
        .padding(.horizontal, 11)
        .padding(.vertical, 4)
        .glassPill(tint: hint.tone == .marked ? .red.opacity(0.55) : .white.opacity(0.06), interactive: false)
    }

    private var symbol: String {
        switch hint.tone {
        case .marked: return "trash.fill"
        case .unmarked: return "arrow.uturn.backward"
        case .info: return "info.circle"
        }
    }
}
