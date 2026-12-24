import SwiftUI

@main
struct MoliReaderApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(store)
                .tint(MoliTheme.crimson)
        }
    }
}
