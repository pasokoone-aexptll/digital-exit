import SwiftUI

// sheet本体へ適用する。全detentで標準の背景操作を許し、dimmingを出さない。
// PINのdetent・レイアウト・toolbarは呼び出し元が所有する。
extension View {
    func nonDimmingSheet() -> some View {
        presentationBackgroundInteraction(.enabled)
    }
}
