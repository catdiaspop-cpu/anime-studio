import SwiftUI

@main
struct AnimeStudioApp: App {
    var body: some Scene {
        WindowGroup {
            StudioRootView()
                .preferredColorScheme(.dark)
        }
    }
}
