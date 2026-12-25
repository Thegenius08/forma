import Foundation
import Observation

enum AppTab: Hashable, Sendable {
    case today
    case training
    case nutrition
    case progress
    case settings
}

enum WorkoutSection: String, CaseIterable, Identifiable, Hashable, Sendable {
    case plans
    case calendar
    case history

    var id: String { rawValue }

    var title: String {
        switch self {
        case .plans: "Schede"
        case .calendar: "Calendario"
        case .history: "Storico"
        }
    }
}

enum NutritionSection: String, CaseIterable, Identifiable, Hashable, Sendable {
    case plans
    case calendar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .plans: "Piani"
        case .calendar: "Calendario"
        }
    }
}

enum ProgressSection: String, CaseIterable, Identifiable, Hashable, Sendable {
    case training
    case nutrition
    case health

    var id: String { rawValue }

    var title: String {
        switch self {
        case .training: "Allenamento"
        case .nutrition: "Alimentazione"
        case .health: "Apple Watch"
        }
    }
}

@MainActor
@Observable
final class AppRouter {
    var selectedTab: AppTab = .today
    var workoutSection: WorkoutSection = .plans
    var nutritionSection: NutritionSection = .plans
    var progressSection: ProgressSection = .training
}
