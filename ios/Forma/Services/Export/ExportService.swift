import Foundation
import SwiftData

enum ExportError: LocalizedError {
    case fileSystem(String)
    case encoding(String)
    case invalidBackup(String)
    case unsupportedSchema(Int)
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .fileSystem(let message):
            "Impossibile creare i file di esportazione: \(message)"
        case .encoding(let message):
            "Impossibile generare il backup: \(message)"
        case .invalidBackup(let message):
            "Backup JSON non valido: \(message)"
        case .unsupportedSchema(let version):
            "Il backup usa lo schema versione \(version), non supportato da questa versione dell'app (versione supportata: \(BackupFile.currentSchemaVersion))."
        case .saveFailed(let message):
            "Impossibile salvare i dati importati: \(message)"
        }
    }
}

struct BackupImportResult: Sendable {
    let workoutPlans: Int
    let workoutSessions: Int
    let calendarEvents: Int
    let nutritionPlans: Int
    let nutritionDays: Int
    let healthWorkouts: Int
}

struct ExportSnapshot {
    let generatedAt: Date
    let settings: UserSettings?
    let workoutPlans: [WorkoutPlan]
    let workoutSessions: [WorkoutSession]
    let calendarEvents: [CalendarEvent]
    let nutritionPlans: [NutritionPlan]
    let nutritionDays: [NutritionDay]
    let healthWorkouts: [HealthWorkout]

    var completedSessions: [WorkoutSession] {
        workoutSessions
            .filter { $0.completedAt != nil }
            .sorted { $0.startDate > $1.startDate }
    }

    var periods: DateInterval {
        let today = AppCalendar.startOfDay(generatedAt)
        let tomorrow = AppCalendar.addingDays(1, to: today)
        var dates: [Date] = []
        dates.append(contentsOf: completedSessions.map(\.startDate))
        dates.append(contentsOf: calendarEvents.map(\.date))
        dates.append(contentsOf: nutritionDays.map(\.date))
        dates.append(contentsOf: healthWorkouts.map(\.startDate))
        let pastDates = dates.map { AppCalendar.startOfDay($0) }.filter { $0 <= today }
        let earliest = pastDates.min() ?? today
        return DateInterval(start: min(earliest, today), end: tomorrow)
    }
}

@MainActor
enum ExportService {
    static func makeSnapshot(context: ModelContext, now: Date = Date()) throws -> ExportSnapshot {
        let plans = try context.fetch(FetchDescriptor<WorkoutPlan>()).sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>()).sorted {
            $0.startDate > $1.startDate
        }
        let events = try context.fetch(FetchDescriptor<CalendarEvent>()).sorted {
            if $0.date != $1.date { return $0.date < $1.date }
            return ($0.time ?? .distantPast) < ($1.time ?? .distantPast)
        }
        let nutritionPlans = try context.fetch(FetchDescriptor<NutritionPlan>()).sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        let nutritionDays = try context.fetch(FetchDescriptor<NutritionDay>()).sorted {
            $0.date < $1.date
        }
        let healthWorkouts = try context.fetch(FetchDescriptor<HealthWorkout>()).sorted {
            $0.startDate > $1.startDate
        }
        let settings = try context.fetch(FetchDescriptor<UserSettings>()).first

        return ExportSnapshot(
            generatedAt: now,
            settings: settings,
            workoutPlans: plans,
            workoutSessions: sessions,
            calendarEvents: events,
            nutritionPlans: nutritionPlans,
            nutritionDays: nutritionDays,
            healthWorkouts: healthWorkouts
        )
    }

    static func fileStamp(for date: Date) -> String {
        let components = AppCalendar.calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(
            format: "%04d-%02d-%02d_%02d%02d%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0,
            components.hour ?? 0,
            components.minute ?? 0,
            components.second ?? 0
        )
    }

    static func export(content: ExportContent, format: ExportFormat, context: ModelContext) throws -> [URL] {
        let snapshot = try makeSnapshot(context: context)
        let directory = try prepareExportDirectory()
        let stamp = fileStamp(for: snapshot.generatedAt)

        switch format {
        case .json:
            return [try exportJSON(snapshot: snapshot, directory: directory, stamp: stamp)]
        case .csv:
            return try CSVExporter.export(snapshot: snapshot, content: content, directory: directory, stamp: stamp)
        case .pdf:
            return [try PDFReportRenderer.export(snapshot: snapshot, content: content, directory: directory, stamp: stamp)]
        }
    }

    static func prepareExportDirectory() throws -> URL {
        let directory = AppDataManager.exportDirectory
        let fileManager = FileManager.default
        do {
            if fileManager.fileExists(atPath: directory.path) {
                try fileManager.removeItem(at: directory)
            }
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            return directory
        } catch {
            throw ExportError.fileSystem(error.localizedDescription)
        }
    }

    // MARK: JSON

    static func makeBackup(from snapshot: ExportSnapshot) -> BackupFile {
        BackupFile(
            schemaVersion: BackupFile.currentSchemaVersion,
            app: "Forma",
            exportedAt: snapshot.generatedAt,
            settings: snapshot.settings.map(SettingsDTO.init),
            workoutPlans: snapshot.workoutPlans.map(WorkoutPlanDTO.init),
            workoutSessions: snapshot.workoutSessions.sorted { $0.startDate < $1.startDate }.map(WorkoutSessionDTO.init),
            calendarEvents: snapshot.calendarEvents.map(CalendarEventDTO.init),
            nutritionPlans: snapshot.nutritionPlans.map(NutritionPlanDTO.init),
            nutritionDays: snapshot.nutritionDays.map(NutritionDayDTO.init),
            healthWorkouts: snapshot.healthWorkouts.map(HealthWorkoutDTO.init)
        )
    }

    static func exportJSON(snapshot: ExportSnapshot, directory: URL, stamp: String) throws -> URL {
        let backup = makeBackup(from: snapshot)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        let data: Data
        do {
            data = try encoder.encode(backup)
        } catch {
            throw ExportError.encoding(error.localizedDescription)
        }
        let url = directory.appendingPathComponent("Forma_Backup_\(stamp).json")
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw ExportError.fileSystem(error.localizedDescription)
        }
        return url
    }

    /// Importa un backup completo sostituendo tutti i dati presenti nell'app.
    static func importBackup(data: Data, context: ModelContext) throws -> BackupImportResult {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup: BackupFile
        do {
            backup = try decoder.decode(BackupFile.self, from: data)
        } catch {
            throw ExportError.invalidBackup("il file non è un backup JSON valido di Forma. Dettaglio: \(error.localizedDescription)")
        }

        guard backup.schemaVersion == BackupFile.currentSchemaVersion else {
            throw ExportError.unsupportedSchema(backup.schemaVersion)
        }
        func requireUnique<T: Hashable>(_ values: [T], _ label: String) throws {
            guard Set(values).count == values.count else {
                throw ExportError.invalidBackup("contiene \(label) duplicati.")
            }
        }
        try requireUnique(backup.workoutPlans.map(\.id), "identificativi scheda")
        try requireUnique(backup.workoutPlans.flatMap { $0.exercises.map(\.id) }, "identificativi esercizio")
        try requireUnique(backup.workoutSessions.map(\.id), "identificativi sessione")
        try requireUnique(backup.workoutSessions.flatMap { $0.exercises.map(\.id) }, "identificativi esercizio svolto")
        try requireUnique(backup.workoutSessions.flatMap { $0.exercises.flatMap { $0.sets.map(\.id) } }, "identificativi serie")
        try requireUnique(backup.calendarEvents.map(\.id), "identificativi evento")
        try requireUnique(backup.nutritionPlans.map(\.id), "identificativi piano alimentare")
        try requireUnique(backup.nutritionPlans.flatMap { $0.meals.map(\.id) }, "identificativi pasto modello")
        try requireUnique(backup.nutritionDays.map(\.dayKey), "giornate alimentari")
        try requireUnique(backup.nutritionDays.flatMap { $0.plannedMeals.map(\.id) }, "identificativi pasto previsto")
        try requireUnique(backup.nutritionDays.flatMap { $0.consumedMeals.map(\.id) }, "identificativi pasto consumato")
        try requireUnique(backup.healthWorkouts.map(\.healthKitUUID), "allenamenti Apple Salute")
        guard backup.healthWorkouts.allSatisfy({ !$0.healthKitUUID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw ExportError.invalidBackup("contiene un allenamento Apple Salute senza identificativo HealthKit.")
        }
        guard backup.workoutSessions.filter({ $0.completedAt == nil }).count <= 1 else {
            throw ExportError.invalidBackup("contiene più sessioni di allenamento attive.")
        }

        // Delete and insert in the same SwiftData transaction: one save only.
        // If anything fails, rollback restores the previous archive instead
        // of leaving an empty database after a committed deletion.
        do {
            for plan in try context.fetch(FetchDescriptor<WorkoutPlan>()) { context.delete(plan) }
            for event in try context.fetch(FetchDescriptor<CalendarEvent>()) { context.delete(event) }
            for session in try context.fetch(FetchDescriptor<WorkoutSession>()) { context.delete(session) }
            for plan in try context.fetch(FetchDescriptor<NutritionPlan>()) { context.delete(plan) }
            for day in try context.fetch(FetchDescriptor<NutritionDay>()) { context.delete(day) }
            for workout in try context.fetch(FetchDescriptor<HealthWorkout>()) { context.delete(workout) }
            for settings in try context.fetch(FetchDescriptor<UserSettings>()) { context.delete(settings) }

            for dto in backup.workoutPlans {
                context.insert(dto.makeModel())
            }
            for dto in backup.workoutSessions {
                context.insert(dto.makeModel())
            }
            for dto in backup.calendarEvents {
                context.insert(dto.makeModel())
            }
            for dto in backup.nutritionPlans {
                context.insert(dto.makeModel())
            }
            for dto in backup.nutritionDays {
                context.insert(dto.makeModel())
            }
            for dto in backup.healthWorkouts {
                context.insert(dto.makeModel())
            }
            if let settingsDTO = backup.settings {
                context.insert(settingsDTO.makeModel())
            } else {
                context.insert(UserSettings())
            }
            try context.save()
        } catch {
            context.rollback()
            throw ExportError.saveFailed(error.localizedDescription)
        }

        AppDataManager.resetHealthAnchorForImport()

        return BackupImportResult(
            workoutPlans: backup.workoutPlans.count,
            workoutSessions: backup.workoutSessions.count,
            calendarEvents: backup.calendarEvents.count,
            nutritionPlans: backup.nutritionPlans.count,
            nutritionDays: backup.nutritionDays.count,
            healthWorkouts: backup.healthWorkouts.count
        )
    }
}
