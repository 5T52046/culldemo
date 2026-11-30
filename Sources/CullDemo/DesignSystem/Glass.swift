import AppKit
import SwiftUI

/// macOS 27 Liquid Glass 设计 token 与通用组件。
enum GlassTheme {
    static let dockRadius: CGFloat = 28
    static let cardRadius: CGFloat = 16
    static let dockMaxWidth: CGFloat = 1280

    /// 玻璃边缘的一圈高光，模拟光在厚度边缘的折射。
    static let hairline = LinearGradient(
        stops: [
            .init(color: .white.opacity(0.55), location: 0.00),
            .init(color: .white.opacity(0.12), location: 0.35),
            .init(color: .white.opacity(0.04), location: 0.65),
            .init(color: .white.opacity(0.28), location: 1.00)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

extension View {
    /// 液态玻璃面板：原生 Glass 材质 + 边缘高光。
    func glassPanel(
        cornerRadius: CGFloat = GlassTheme.dockRadius,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint) }
        if interactive { glass = glass.interactive() }
        return glassEffect(glass, in: shape)
            .overlay {
                shape
                    .strokeBorder(GlassTheme.hairline, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }

    /// 液态玻璃胶囊（提示条、徽标、工具按钮）。
    func glassPill(tint: Color? = nil, interactive: Bool = true) -> some View {
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint) }
        if interactive { glass = glass.interactive() }
        return glassEffect(glass, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(GlassTheme.hairline, lineWidth: 0.8)
                    .allowsHitTesting(false)
            }
    }
}

/// 大图背后的环境层：当前照片重度模糊铺底，玻璃才有可折射的内容。
struct AmbientBackground: View {
    let image: NSImage?
    var tint: Color? = nil

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.13, blue: 0.17),
                    Color(red: 0.05, green: 0.05, blue: 0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .blur(radius: 70)
                    .saturation(1.25)
                    .opacity(0.62)
                    .overlay(Color.black.opacity(0.18))
            }

            if let tint {
                tint.opacity(0.10)
            }

            LinearGradient(
                colors: [.black.opacity(0.05), .black.opacity(0.45)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .clipped()
        .ignoresSafeArea()
    }
}
