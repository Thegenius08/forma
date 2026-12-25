import Foundation
import SwiftUI

@main
@MainActor
struct FormaApp: App {
    @State private var appContainer = AppContainer()
    @State private var router = AppRouter()
    @State private var healthManager = HealthKitManager()

    init() {
        DefaultsKey.registerDefaults()
    }

    var body: some Scene {
        WindowGroup {
            RootView(storeError: appContainer.errorMessage)
                .environment(router)
                .environment(healthManager)
                .modelContainer(appContainer.container)
                .environment(\.locale, AppCalendar.italianLocale)
        }
    }
}
