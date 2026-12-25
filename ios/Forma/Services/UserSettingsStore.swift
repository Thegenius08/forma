import Foundation
import SwiftData

@MainActor
enum UserSettingsStore {
    static func fetch(in context: ModelContext) -> UserSettings? {
        let descriptor = FetchDescriptor<UserSettings>()
        return try? context.fetch(descriptor).first
    }

    @discardableResult
    static func ensure(in context: ModelContext) -> UserSettings {
        if let existing = fetch(in: context) {
            return existing
        }
        let settings = UserSettings()
        context.insert(settings)
        try? context.save()
        return settings
    }

    static func save(
        calories: Double,
        protein: Double,
        carbs: Double,
        fat: Double,
        in context: ModelContext
    ) throws -> UserSettings {
        let settings = ensure(in: context)
        settings.dailyCalorieGoal = max(0, calories.isFinite ? calories : 0)
        settings.dailyProteinGoal = max(0, protein.isFinite ? protein : 0)
        settings.dailyCarbGoal = max(0, carbs.isFinite ? carbs : 0)
        settings.dailyFatGoal = max(0, fat.isFinite ? fat : 0)
        settings.updatedAt = Date()
        try context.save()
        return settings
    }
}
