import Foundation

enum MacroKind: String, CaseIterable, Identifiable, Hashable, Sendable {
    case calories
    case protein
    case carbs
    case fat

    var id: String { rawValue }

    var title: String {
        switch self {
        case .calories: "Calorie"
        case .protein: "Proteine"
        case .carbs: "Carboidrati"
        case .fat: "Grassi"
        }
    }

    var shortTitle: String {
        switch self {
        case .calories: "kcal"
        case .protein: "P"
        case .carbs: "C"
        case .fat: "G"
        }
    }

    var unit: String {
        switch self {
        case .calories: "kcal"
        default: "g"
        }
    }

    var symbolName: String {
        switch self {
        case .calories: "flame.fill"
        case .protein: "bolt.fill"
        case .carbs: "leaf.fill"
        case .fat: "drop.fill"
        }
    }

    func value(in totals: MacroTotals) -> Double {
        switch self {
        case .calories: totals.calories
        case .protein: totals.protein
        case .carbs: totals.carbs
        case .fat: totals.fat
        }
    }

    func goal(in settings: UserSettings?) -> Double {
        guard let settings else { return 0 }
        switch self {
        case .calories: return settings.dailyCalorieGoal
        case .protein: return settings.dailyProteinGoal
        case .carbs: return settings.dailyCarbGoal
        case .fat: return settings.dailyFatGoal
        }
    }

    @MainActor
    func formatted(_ value: Double) -> String {
        switch self {
        case .calories: Formatters.kcal(value)
        default: Formatters.grams(value)
        }
    }

    @MainActor
    func formattedCompact(_ value: Double) -> String {
        "\(Formatters.decimal(value, maxDigits: value == value.rounded() ? 0 : 1)) \(unit)"
    }
}
