import Foundation
import SwiftUI
import SwiftData

struct RootView: View {
    let storeError: String?

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @Environment(AppRouter.self) private var router
    @Environment(HealthKitManager.self) private var healthManager
    @State private var showStoreError = false

    var body: some View {
        @Bindable var router = router

        TabView(selection: $router.selectedTab) {
            DashboardView()
                .tabItem { Label("Oggi", systemImage: "house.fill") }
                .tag(AppTab.today)

            WorkoutHomeView()
                .tabItem { Label("Allenamento", systemImage: "dumbbell.fill") }
                .tag(AppTab.training)

            NutritionHomeView()
                .tabItem { Label("Alimentazione", systemImage: "fork.knife") }
                .tag(AppTab.nutrition)

            ProgressHomeView()
                .tabItem { Label("Progressi", systemImage: "chart.xyaxis.line") }
                .tag(AppTab.progress)

            SettingsView()
                .tabItem { Label("Impostazioni", systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .tint(Theme.brand)
        .modifier(LiquidGlassTabBarModifier())
        .task {
            await performInitialSetup()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            Task { await handleBecameActive() }
        }
        .alert("Archivio dati non disponibile", isPresented: $showStoreError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(storeError ?? "")
        }
    }

    @MainActor
    private func performInitialSetup() async {
        UserSettingsStore.ensure(in: modelContext)
        if storeError != nil {
            showStoreError = true
        }
        await healthManager.refreshAuthorizationStatus()
        if healthManager.hasRequestedAuthorization {
            await healthManager.sync(context: modelContext)
        }
    }

    @MainActor
    private func handleBecameActive() async {
        await healthManager.refreshAuthorizationStatus()
        if healthManager.hasRequestedAuthorization {
            await healthManager.sync(context: modelContext)
        }
    }
}


/// Su iOS 26 la TabView nativa adotta già Liquid Glass; qui abilitiamo solo
/// il comportamento di minimizzazione durante lo scorrimento.
private struct LiquidGlassTabBarModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content
        }
    }
}
