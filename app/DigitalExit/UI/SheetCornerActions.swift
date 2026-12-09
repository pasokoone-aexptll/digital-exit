import SwiftUI

/// 標準 sheet のコンテナ形状を参照し、右と下の距離を同じにする。
struct SheetCornerActions<Content: View>: View {
    static var inset: CGFloat { 22 }
    @ViewBuilder var content: () -> Content
    var body: some View {
        HStack { Spacer(minLength: 0); content() }
            .padding(Self.inset)
            .ignoresSafeArea(.container, edges: .bottom)
    }
}

struct SheetActionGlass: ViewModifier {
    var tint: Color = .clear
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(tint).interactive(),
                in: ConcentricRectangle(corners: .concentric(minimum: 24), isUniform: true))
        } else {
            content.glassSurface(.regular.tint(tint == .clear ? nil : tint).interactive().asButton(), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }
}

struct SheetPinLogo: View {
    var body: some View {
        Color.clear.glassSurface(.regular, in: .rect)
            .mask { Image("map-logo").resizable().scaledToFit() }
    }
}

