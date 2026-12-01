import SwiftUI

@main
struct DigitalExitApp: App {
    init() {
        HTTPTransport.disableCaches()
        try? TemporaryPhotos.application.cleanup()
    }

    var body: some Scene {
        WindowGroup {
            TempRootView()
        }
    }
}
