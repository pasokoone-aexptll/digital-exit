import SwiftUI

struct TabContainer: View {
    @Binding var selection: MemberTab
    let hasNotifications: Bool
    var session: AppSession? = nil
    var body: some View {
        Group {
            if selection == .map, let session {
                LiveMapScreen(session: session, selection: $selection, hasNotifications: hasNotifications).ignoresSafeArea(.container)
            } else {
                VStack(spacing: 0) {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                    TabBar(selected: selection, hasNotifications: hasNotifications) { selection = $0 }
                }.background(Color.white).ignoresSafeArea(edges: .bottom)
            }
        }.preferredColorScheme(selection == .map ? .dark : .light)
    }
}
