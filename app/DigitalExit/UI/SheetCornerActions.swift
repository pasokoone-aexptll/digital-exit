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
        content.glassEffect(.regular.tint(tint).interactive(),
            in: ConcentricRectangle(corners: .concentric(minimum: 24), isUniform: true))
    }
}

struct SheetPinLogo: View {
    var body: some View {
        Color.clear.glassEffect(.regular, in: .rect)
            .mask { Image("pin-logo").resizable().scaledToFit() }
    }
}

struct EntryReadingSymbol: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Image(systemName: "iphone.gen3.radiowaves.left.and.right")
            .font(.system(size: 46, weight: .light))
            .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
            .foregroundStyle(.blue)
            .accessibilityHidden(true)
    }
}

/// R7 の地図 toast ホストへ渡すまでの、sheet 外の表示。
struct PinMapToast: View {
    let copy: Copy
    let dismiss: () -> Void
    var body: some View {
        HStack(spacing: 6) {
            CopyText(copy).font(ComponentStyle.rounded(12.71))
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: dismiss) { Image(systemName: "xmark") }
                .buttonStyle(.plain).accessibilityLabel(Copy("txt.common.close").text)
        }.foregroundStyle(.white.opacity(0.78)).padding(.horizontal, 10).padding(.vertical, 3)
            .frame(maxWidth: 363).glassEffect(.regular, in: .capsule)
            .accessibilityIdentifier("cmp.toast")
    }
}
