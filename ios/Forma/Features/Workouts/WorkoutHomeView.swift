import Foundation
import SwiftUI

struct WorkoutHomeView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router

        NavigationStack {
            VStack(spacing: 0) {
                Picker("Sezione allenamento", selection: $router.workoutSection) {
                    ForEach(WorkoutSection.allCases) { section in
                        Text(section.title).tag(section)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 10)
                .background(Theme.background)

                switch router.workoutSection {
                case .plans:
                    PlanListView()
                case .calendar:
                    WorkoutCalendarView()
                case .history:
                    WorkoutHistoryView()
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Allenamento")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
