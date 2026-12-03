import SwiftUI

struct TabContainer: View {
    @Binding var selection: MemberTab
    let hasNotifications: Bool
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                TabBar(selected: selection, hasNotifications: hasNotifications) { selection = $0 }
            }
            .background(Color.white)
            .ignoresSafeArea(edges: .bottom)
        }.preferredColorScheme(.light)
    }
}
