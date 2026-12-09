//
//  PaperTraderApp.swift
//  PaperTrader
//

import SwiftUI

@main
struct PaperTraderApp: App {
    /// Created once for the app's lifetime. `@State` makes SwiftUI keep this instance
    /// even if the `App` value itself is re-created.
    @State private var container = AppContainer.live()

    var body: some Scene {
        WindowGroup {
            RootView(container: container)
        }
    }
}
