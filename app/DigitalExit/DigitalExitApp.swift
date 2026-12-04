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
#if DEBUG
            if let sample = OperatorSamples.requested { OperatorSamples(sample: sample) }
            else if let sample = SafetySamples.requested { SafetySamples(sample: sample) }
            else if let sample = SettingsSamples.requested { SettingsSamples(sample: sample) }
            else if let sample = InboxSamples.requested { InboxSamples(sample: sample) }
            else if let sample = PinSamples.requested { PinSamples(sample: sample) }
            else if let sample = ChatSamples.requested { ChatSamples(sample: sample) }
            else if let sample = MapSamples.requested { MapSamples(sample: sample) }
            else if let sample = OnboardingSamples.requested { OnboardingSamples(sample: sample) }
            else if let sample = AuthSamples.requested { AuthSamples(sample: sample) }
            else if let sample = ComponentSamples.requested { ComponentSamples(sample: sample) }
            else { AppRootView() }
#else
            AppRootView()
#endif
        }
    }
}
