import SwiftUI

@main
struct DigitalExitApp: App {
    @UIApplicationDelegateAdaptor(PushDelegate.self) private var pushDelegate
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
