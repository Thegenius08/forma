import Foundation
import SwiftData

enum DataManagementError: LocalizedError {
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .saveFailed(let message):
            "Impossibile completare l'operazione: \(message)"
        }
    }
}

@MainActor
enum AppDataManager {
    static var exportDirectory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("FormaExport", isDirectory: true)
    }

    static func deleteImportedHealthData(context: ModelContext) throws {
        do {
            let workouts = try context.fetch(FetchDescriptor<HealthWorkout>())
            for workout in workouts {
                context.delete(workout)
            }
            try context.save()
        } catch {
            context.rollback()
            throw DataManagementError.saveFailed(error.localizedDescription)
        }
    }

    static func deleteAllData(context: ModelContext) throws {
        do {
            for plan in try context.fetch(FetchDescriptor<WorkoutPlan>()) {
                context.delete(plan)
            }
            for event in try context.fetch(FetchDescriptor<CalendarEvent>()) {
                context.delete(event)
            }
            for session in try context.fetch(FetchDescriptor<WorkoutSession>()) {
                context.delete(session)
            }
            for plan in try context.fetch(FetchDescriptor<NutritionPlan>()) {
                context.delete(plan)
            }
            for day in try context.fetch(FetchDescriptor<NutritionDay>()) {
                context.delete(day)
            }
            for workout in try context.fetch(FetchDescriptor<HealthWorkout>()) {
                context.delete(workout)
            }
            for settings in try context.fetch(FetchDescriptor<UserSettings>()) {
                context.delete(settings)
            }
            try context.save()
        } catch {
            context.rollback()
            throw DataManagementError.saveFailed(error.localizedDescription)
        }

        DefaultsKey.resetDashboardPreferences()
        DefaultsKey.resetHealthSyncState()
        resetExportDirectory()
        UserSettingsStore.ensure(in: context)
    }

    static func resetExportDirectory() {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: exportDirectory.path) {
            try? fileManager.removeItem(at: exportDirectory)
        }
    }

    /// Da chiamare dopo l'importazione di un backup JSON: la prossima sincronizzazione
    /// rileggerà gli allenamenti da Apple Salute e aggiornerà quelli già presenti.
    static func resetHealthAnchorForImport() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: DefaultsKey.healthAnchor)
        defaults.removeObject(forKey: DefaultsKey.healthLastSync)
    }
}
