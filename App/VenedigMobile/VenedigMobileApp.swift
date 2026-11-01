import SwiftUI

@main
struct VenedigMobileApp: App {
    @State private var model = RemoteModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .task { model.start() }
        }
    }
}
