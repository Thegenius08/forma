import Foundation
import SwiftUI

struct NutritionHomeView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router

        NavigationStack {
            VStack(spacing: 0) {
                Picker("Sezione alimentazione", selection: $router.nutritionSection) {
                    ForEach(NutritionSection.allCases) { section in
                        Text(section.title).tag(section)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 10)
                .background(Theme.ambientBackground)

                switch router.nutritionSection {
                case .plans:
                    NutritionPlanListView()
                case .calendar:
                    NutritionCalendarView()
                }
            }
            .background(Theme.ambientBackground)
            .navigationTitle("Alimentazione")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
