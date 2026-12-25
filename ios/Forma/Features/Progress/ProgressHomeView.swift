import Foundation
import SwiftUI

struct ProgressHomeView: View {
    @Environment(AppRouter.self) private var router
    @State private var filter = DateRangeFilter()

    var body: some View {
        @Bindable var router = router

        NavigationStack {
            VStack(spacing: 0) {
                Picker("Sezione progressi", selection: $router.progressSection) {
                    ForEach(ProgressSection.allCases) { section in
                        Text(section.title).tag(section)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 10)
                .background(Theme.background)

                switch router.progressSection {
                case .training:
                    TrainingAnalyticsView(filter: $filter)
                case .nutrition:
                    NutritionAnalyticsView(filter: $filter)
                case .health:
                    HealthAnalyticsView(filter: $filter)
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Progressi")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
