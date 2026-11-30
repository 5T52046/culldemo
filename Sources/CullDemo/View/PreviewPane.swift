import AppKit
import SwiftUI

/// 中间大图预览。预取左右各两张，避免快速翻页时白屏。
/// 背景用当前照片重度模糊铺底，大图做成悬浮玻璃相框。
struct PreviewPane: View {
    @EnvironmentObject private var model: AppModel
    @Binding var image: NSImage?

    @State private var isLoading = false

    var body: some View {
        ZStack {
            if let item = model.currentItem {
                content(for: item)
                    .padding(.horizontal, 32)
                    .padding(.top, 28)
                    .padding(.bottom, 28)
                    .transition(.opacity)
            } else if model.isScanning {
                ProgressView("正在扫描…")
                    .controlSize(.large)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 18)
                    .glassPanel(cornerRadius: 20)
            } else {
                emptyState
                    .padding(.bottom, 28)
            }
        }
        .overlay(alignment: .topLeading) {
            if let item = model.currentItem, model.isMarked(item) {
                Label("已标记删除", systemImage: "trash.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .glassPill(tint: .red.opacity(0.55), interactive: false)
                    .padding(16)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.7), value: isCurrentMarked)
        .task(id: model.currentItem?.url) {
            await loadCurrent()
            prefetchNeighbors()
        }
    }

    private var isCurrentMarked: Bool {
        guard let item = model.currentItem else { return false }
        return model.isMarked(item)
    }

    private func prefetchNeighbors() {
        let items = model.displayItems
        guard items.count > 1 else { return }
        for offset in [-2, -1, 1, 2] {
            let index = (model.currentIndex + offset + items.count) % items.count
            let url = items[index].url
            guard ThumbnailStore.shared.cached(url, maxPixel: 2560) == nil else { continue }
            ThumbnailStore.shared.thumbnail(for: url, maxPixel: 2560) { _ in }
        }
    }

    @ViewBuilder
    private func content(for item: FileItem) -> some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: GlassTheme.cardRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: GlassTheme.cardRadius, style: .continuous)
                            .strokeBorder(.white.opacity(0.22), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.40), radius: 34, x: 0, y: 16)
            } else if isLoading {
                ProgressView()
                    .controlSize(.large)
                    .frame(width: 220, height: 160)
                    .glassPanel(cornerRadius: 20)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: item.kind == .video ? "video.slash" : "photo.badge.exclamationmark")
                        .font(.system(size: 44, weight: .light))
                    Text("无法显示这个文件")
                        .font(.callout)
                }
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 260, height: 180)
                .glassPanel(cornerRadius: 20)
            }

            if model.isMarked(item) {
                Image(systemName: "trash.fill")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 96, height: 96)
                    .glassPill(tint: .red.opacity(0.55), interactive: false)
                    .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: model.isMarked(item))
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: model.filter == .marked ? "trash.slash" : "photo.on.rectangle.angled")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.white.opacity(0.75))
            Text(model.filter == .marked ? "还没有标记任何文件" : "这个文件夹里没有可显示的媒体文件")
                .font(.title3.weight(.medium))
                .foregroundStyle(.white)
            Text(model.filter == .marked ? "按 ↑ 标记要删除的文件" : "试试关闭「只看媒体」或换个文件夹")
                .font(.callout)
                .foregroundStyle(.white.opacity(0.55))
        }
        .padding(.horizontal, 44)
        .padding(.vertical, 32)
        .glassPanel(cornerRadius: 26)
    }

    private func loadCurrent() async {
        guard let item = model.currentItem else {
            image = nil
            isLoading = false
            return
        }
        if let hit = ThumbnailStore.shared.cached(item.url, maxPixel: 2560) {
            image = hit
            isLoading = false
            return
        }
        // 切到一张还没缓存的图时，先清掉上一张，
        // 否则会短暂显示错图（看起来像「这张就是刚才那张」）。
        image = nil
        isLoading = true
        let loaded = await ThumbnailStore.shared.image(for: item.url, maxPixel: 2560)
        guard !Task.isCancelled, model.currentItem?.url == item.url else { return }
        image = loaded
        isLoading = false
    }
}
