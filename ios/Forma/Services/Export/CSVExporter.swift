import Foundation

@MainActor
enum CSVExporter {
    private struct Table {
        var rows: [[String]] = []

        mutating func add(_ cells: [String]) {
            rows.append(cells)
        }

        mutating func blank() {
            rows.append([])
        }

        func data() -> Data {
            let text = rows
                .map { row in row.map(escape).joined(separator: ";") }
                .joined(separator: "\r\n") + "\r\n"
            var data = Data([0xEF, 0xBB, 0xBF])
            data.append(Data(text.utf8))
            return data
        }

        private func escape(_ field: String) -> String {
            let safe = CSVExporter.sanitizedCell(field)
            if safe.contains(";") || safe.contains("\"") || safe.contains("\n") || safe.contains("\r") {
                return "\"\(safe.replacingOccurrences(of: "\"", with: "\"\""))\""
            }
            return safe
        }
    }

    /// Neutralizes spreadsheet formula/DDE injection in user text while
    /// keeping legitimate negative numbers numeric.
    nonisolated static func sanitizedCell(_ field: String) -> String {
        let stripped = field.drop(while: { $0 == " " || $0 == "\t" || $0 == "\r" || $0 == "\n" })
        guard let first = stripped.first, "=+-@".contains(first) else { return field }
        if first == "-" {
            let rest = stripped.dropFirst()
            let normalized = rest.replacingOccurrences(of: ",", with: ".")
            if Double(normalized) != nil { return field }
        }
        return "'" + field
    }

    // MARK: Numeri e date per CSV

    private static let decimal0: NumberFormatter = makeFormatter(digits: 0)
    private static let decimal1: NumberFormatter = makeFormatter(digits: 1)
    private static let decimal2: NumberFormatter = makeFormatter(digits: 2)

    private static func makeFormatter(digits: Int) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = AppCalendar.italianLocale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        return formatter
    }

    private static func number(_ value: Double, digits: Int = 1) -> String {
        guard value.isFinite else { return "" }
        let formatter: NumberFormatter
        switch digits {
        case ...0: formatter = decimal0
        case 1: formatter = decimal1
        default: formatter = decimal2
        }
        return formatter.string(from: NSNumber(value: value)) ?? ""
    }

    private static func number(_ value: Double?) -> String {
        guard let value else { return "" }
        return number(value, digits: 1)
    }

    private static func number(_ value: Double?, digits: Int) -> String {
        guard let value else { return "" }
        return number(value, digits: digits)
    }

    private static func minutes(_ seconds: TimeInterval) -> String {
        number(seconds / 60, digits: 2)
    }

    private static func bool(_ value: Bool) -> String {
        value ? "Sì" : "No"
    }

    // MARK: Esportazione

    static func export(snapshot: ExportSnapshot, content: ExportContent, directory: URL, stamp: String) throws -> [URL] {
        switch content {
        case .complete:
            return try [
                write(workoutPlans(snapshot), name: "Schede_allenamento", directory: directory, stamp: stamp),
                write(workoutHistory(snapshot), name: "Storico_allenamenti", directory: directory, stamp: stamp),
                write(healthSummary(snapshot), name: "Apple_Watch_allenamenti", directory: directory, stamp: stamp),
                write(healthSamples(snapshot), name: "Apple_Watch_frequenza_cardiaca", directory: directory, stamp: stamp),
                write(nutritionPlans(snapshot), name: "Piani_alimentari", directory: directory, stamp: stamp),
                write(nutritionHistory(snapshot), name: "Storico_alimentazione", directory: directory, stamp: stamp),
                write(statisticsTraining(snapshot), name: "Statistiche_allenamento", directory: directory, stamp: stamp),
                write(statisticsExercises(snapshot), name: "Statistiche_esercizi", directory: directory, stamp: stamp),
                write(statisticsNutrition(snapshot), name: "Statistiche_alimentazione", directory: directory, stamp: stamp)
            ]
        case .workoutPlans:
            return [try write(workoutPlans(snapshot), name: "Schede_allenamento", directory: directory, stamp: stamp)]
        case .workoutHistory:
            return [try write(workoutHistory(snapshot), name: "Storico_allenamenti", directory: directory, stamp: stamp)]
        case .healthWorkouts:
            return [
                try write(healthSummary(snapshot), name: "Apple_Watch_allenamenti", directory: directory, stamp: stamp),
                try write(healthSamples(snapshot), name: "Apple_Watch_frequenza_cardiaca", directory: directory, stamp: stamp)
            ]
        case .nutritionPlans:
            return [try write(nutritionPlans(snapshot), name: "Piani_alimentari", directory: directory, stamp: stamp)]
        case .nutritionHistory:
            return [try write(nutritionHistory(snapshot), name: "Storico_alimentazione", directory: directory, stamp: stamp)]
        case .statistics:
            return [
                try write(statisticsTraining(snapshot), name: "Statistiche_allenamento", directory: directory, stamp: stamp),
                try write(statisticsExercises(snapshot), name: "Statistiche_esercizi", directory: directory, stamp: stamp),
                try write(statisticsNutrition(snapshot), name: "Statistiche_alimentazione", directory: directory, stamp: stamp)
            ]
        }
    }

    private static func write(_ table: Table, name: String, directory: URL, stamp: String) throws -> URL {
        let url = directory.appendingPathComponent("Forma_\(name)_\(stamp).csv")
        do {
            try table.data().write(to: url, options: .atomic)
            return url
        } catch {
            throw ExportError.fileSystem(error.localizedDescription)
        }
    }

    // MARK: Schede di allenamento

    private static func workoutPlans(_ snapshot: ExportSnapshot) -> Table {
        var table = Table()
        table.add(["Scheda", "Descrizione_scheda", "Note_scheda", "Esercizio", "Gruppo_muscolare", "Descrizione_esercizio", "Serie", "Ripetizioni", "Peso_kg", "Recupero_secondi", "Note_esercizio"])
        for plan in snapshot.workoutPlans {
            let exercises = plan.sortedExercises
            if exercises.isEmpty {
                table.add([plan.name, plan.planDescription, plan.notes, "", "", "", "", "", "", "", ""])
            } else {
                for exercise in exercises {
                    table.add([
                        plan.name,
                        plan.planDescription,
                        plan.notes,
                        exercise.name,
                        exercise.muscleGroup.rawValue,
                        exercise.exerciseDescription,
                        "\(exercise.targetSets)",
                        "\(exercise.targetReps)",
                        number(exercise.targetWeight, digits: 2),
                        "\(exercise.restSeconds)",
                        exercise.notes
                    ])
                }
            }
        }
        return table
    }

    // MARK: Storico allenamenti

    private static func workoutHistory(_ snapshot: ExportSnapshot) -> Table {
        var table = Table()
        table.add(["ID_sessione", "Data", "Ora_inizio", "Ora_fine", "Durata_min", "Scheda", "Esercizio", "Gruppo_muscolare", "Numero_serie", "Ripetizioni", "Peso_kg", "Volume_kg", "Serie_completata", "Note_sessione", "Note_esercizio"])
        for session in snapshot.completedSessions {
            let sessionBase = [
                session.id.uuidString,
                Formatters.isoDate(session.startDate),
                Formatters.time(session.startDate),
                session.completedAt.map { Formatters.time($0) } ?? "",
                minutes(session.durationSeconds),
                session.planNameSnapshot,
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                session.notes,
                ""
            ]
            let exercises = session.sortedExercises
            if exercises.isEmpty {
                table.add(sessionBase)
                continue
            }
            for exercise in exercises {
                let exerciseBase = [
                    session.id.uuidString,
                    Formatters.isoDate(session.startDate),
                    Formatters.time(session.startDate),
                    session.completedAt.map { Formatters.time($0) } ?? "",
                    minutes(session.durationSeconds),
                    session.planNameSnapshot,
                    exercise.name,
                    exercise.muscleGroup.rawValue,
                    "",
                    "",
                    "",
                    "",
                    "",
                    session.notes,
                    exercise.notes
                ]
                let sets = exercise.sortedSets
                if sets.isEmpty {
                    table.add(exerciseBase)
                    continue
                }
                for set in sets {
                    table.add([
                        session.id.uuidString,
                        Formatters.isoDate(session.startDate),
                        Formatters.time(session.startDate),
                        session.completedAt.map { Formatters.time($0) } ?? "",
                        minutes(session.durationSeconds),
                        session.planNameSnapshot,
                        exercise.name,
                        exercise.muscleGroup.rawValue,
                        "\(set.setNumber)",
                        "\(max(0, set.reps))",
                        number(set.weight, digits: 2),
                        set.isCompleted ? number(set.volume, digits: 2) : "",
                        bool(set.isCompleted),
                        session.notes,
                        exercise.notes
                    ])
                }
            }
        }
        return table
    }

    // MARK: Apple Watch

    private static func healthSummary(_ snapshot: ExportSnapshot) -> Table {
        var table = Table()
        table.add(["ID_HealthKit", "Tipo_attivita", "Codice_tipo", "Inizio", "Fine", "Durata_min", "Calorie_attive_kcal", "Distanza_m", "Tipo_distanza", "FC_media_bpm", "FC_massima_bpm", "Campioni_FC", "Fonte", "Bundle_fonte", "Dispositivo", "Importato_il"])
        for workout in snapshot.healthWorkouts {
            table.add([
                workout.healthKitUUID,
                workout.activityName,
                "\(workout.activityTypeRaw)",
                Formatters.csvDateTime(workout.startDate),
                Formatters.csvDateTime(workout.endDate),
                minutes(workout.durationSeconds),
                number(workout.activeEnergyKcal, digits: 1),
                number(workout.distanceMeters, digits: 1),
                workout.distanceTypeName ?? "",
                number(workout.averageHeartRate, digits: 1),
                number(workout.maxHeartRate, digits: 1),
                "\(workout.heartRateSamples.count)",
                workout.sourceName,
                workout.sourceBundleID,
                workout.deviceName ?? "",
                Formatters.csvDateTime(workout.importedAt)
            ])
        }
        return table
    }

    private static func healthSamples(_ snapshot: ExportSnapshot) -> Table {
        var table = Table()
        table.add(["ID_HealthKit", "Tipo_attivita", "Inizio_allenamento", "Timestamp_campione", "Frequenza_cardiaca_bpm"])
        for workout in snapshot.healthWorkouts {
            for sample in workout.sortedHeartRateSamples {
                table.add([
                    workout.healthKitUUID,
                    workout.activityName,
                    Formatters.csvDateTime(workout.startDate),
                    Formatters.csvDateTime(sample.timestamp),
                    number(sample.bpm, digits: 1)
                ])
            }
        }
        return table
    }

    // MARK: Piani alimentari

    private static func nutritionPlans(_ snapshot: ExportSnapshot) -> Table {
        var table = Table()
        table.add(["Piano", "Descrizione_piano", "Note_piano", "Pasto", "Note_pasto", "Alimento", "Quantita", "Unita", "Calorie_kcal", "Proteine_g", "Carboidrati_g", "Grassi_g", "Note_alimento"])
        for plan in snapshot.nutritionPlans {
            let meals = plan.sortedMeals
            if meals.isEmpty {
                table.add([plan.name, plan.planDescription, plan.notes, "", "", "", "", "", "", "", "", "", ""])
                continue
            }
            for meal in meals {
                let items = meal.sortedItems
                if items.isEmpty {
                    table.add([plan.name, plan.planDescription, plan.notes, meal.name, meal.notes, "", "", "", "", "", "", "", ""])
                    continue
                }
                for item in items {
                    table.add([
                        plan.name,
                        plan.planDescription,
                        plan.notes,
                        meal.name,
                        meal.notes,
                        item.name,
                        number(item.quantity, digits: 2),
                        item.unit,
                        number(item.calories, digits: 1),
                        number(item.protein, digits: 1),
                        number(item.carbs, digits: 1),
                        number(item.fat, digits: 1),
                        item.notes
                    ])
                }
            }
        }
        return table
    }

    // MARK: Storico alimentazione

    private static func nutritionHistory(_ snapshot: ExportSnapshot) -> Table {
        var table = Table()
        table.add(["Data", "Pasto", "Origine", "Collegato_a_pasto_previsto", "Alimento", "Quantita", "Unita", "Calorie_kcal", "Proteine_g", "Carboidrati_g", "Grassi_g", "Note_alimento", "Note_pasto"])
        for day in snapshot.nutritionDays {
            let plannedIDs = Set(day.plannedMeals.map(\.id))
            let meals = day.sortedConsumedMeals
            guard !meals.isEmpty else { continue }
            for meal in meals {
                let linked = meal.plannedMealID.map { plannedIDs.contains($0) } ?? false
                let base = [
                    Formatters.isoDate(day.date),
                    meal.name,
                    linked ? "Da piano" : "Extra",
                    bool(linked),
                    "",
                    "",
                    "",
                    "",
                    "",
                    "",
                    "",
                    "",
                    meal.notes
                ]
                let items = meal.sortedItems
                if items.isEmpty {
                    table.add(base)
                    continue
                }
                for item in items {
                    table.add([
                        Formatters.isoDate(day.date),
                        meal.name,
                        linked ? "Da piano" : "Extra",
                        bool(linked),
                        item.name,
                        number(item.quantity, digits: 2),
                        item.unit,
                        number(item.calories, digits: 1),
                        number(item.protein, digits: 1),
                        number(item.carbs, digits: 1),
                        number(item.fat, digits: 1),
                        item.notes,
                        meal.notes
                    ])
                }
            }
        }
        return table
    }

    // MARK: Statistiche

    private static func statisticsTraining(_ snapshot: ExportSnapshot) -> Table {
        let interval = snapshot.periods
        let training = TrainingAnalytics.compute(
            sessions: snapshot.workoutSessions,
            events: snapshot.calendarEvents,
            healthWorkouts: snapshot.healthWorkouts,
            interval: interval
        )
        let health = HealthAnalytics.compute(workouts: snapshot.healthWorkouts, interval: interval)

        var table = Table()
        table.add(["Periodo", "Inizio", "Fine", "Allenamenti_in_app", "Durata_in_app_min", "Volume_in_app_kg", "Allenamenti_Apple_Watch", "Durata_Apple_Watch_min"])
        for bucket in training.buckets {
            table.add([
                bucket.label,
                Formatters.isoDate(bucket.start),
                Formatters.isoDate(bucket.end),
                "\(bucket.appCount)",
                minutes(bucket.appDuration),
                bucket.volume > 0 ? number(bucket.volume, digits: 1) : "",
                "\(bucket.healthCount)",
                minutes(bucket.healthDuration)
            ])
        }
        table.add([
            "TOTALE",
            Formatters.isoDate(interval.start),
            Formatters.isoDate(interval.end.addingTimeInterval(-1)),
            "\(training.sessions.count)",
            minutes(training.totalDuration),
            training.hasVolumeData ? number(training.totalVolume, digits: 1) : "",
            "\(training.healthCount)",
            minutes(training.healthDuration)
        ])
        table.blank()

        table.add(["Riepilogo", "Valore"])
        table.add(["Periodo statistica", "\(Formatters.isoDate(interval.start)) – \(Formatters.isoDate(interval.end.addingTimeInterval(-1)))"])
        table.add(["Eventi completati", "\(training.completedEvents)"])
        table.add(["Eventi programmati (non ancora completati)", "\(training.pendingEvents)"])
        table.add(["Eventi saltati", "\(training.skippedEvents)"])
        table.add(["Eventi totali", "\(training.totalEvents)"])
        table.add(["Aderenza al piano (%)", training.adherenceFraction.map { number($0 * 100, digits: 1) } ?? ""])
        table.add(["Serie completate", "\(training.completedSets)"])
        table.add(["Ripetizioni totali", "\(training.totalReps)"])
        table.add(["Volume totale (kg)", training.hasVolumeData ? number(training.totalVolume, digits: 1) : ""])
        table.add(["Durata allenamenti in app (min)", minutes(training.totalDuration)])
        table.add(["Allenamenti Apple Watch", "\(health.totalCount)"])
        table.add(["Durata Apple Watch (min)", minutes(health.totalDuration)])
        table.add(["Calorie attive Apple Watch (kcal)", health.activeEnergyCount > 0 ? number(health.totalActiveEnergy, digits: 1) : ""])
        table.add(["Distanza Apple Watch (m)", health.distanceCount > 0 ? number(health.totalDistanceMeters, digits: 1) : ""])
        table.add(["Frequenza cardiaca media Apple Watch (bpm)", number(health.averageHeartRate, digits: 1)])
        return table
    }

    private static func statisticsExercises(_ snapshot: ExportSnapshot) -> Table {
        let histories = ExerciseAnalytics.histories(from: snapshot.workoutSessions)
        var table = Table()
        table.add(["Esercizio", "Data", "Scheda", "Serie_completate", "Ripetizioni_totali", "Carico_massimo_kg", "Volume_kg"])
        for history in histories {
            for point in history.points {
                table.add([
                    history.name,
                    Formatters.isoDate(point.date),
                    point.planName,
                    "\(point.sets)",
                    "\(point.totalReps)",
                    number(point.maxWeight, digits: 2),
                    number(point.volume, digits: 2)
                ])
            }
        }
        return table
    }

    private static func statisticsNutrition(_ snapshot: ExportSnapshot) -> Table {
        let interval = snapshot.periods
        let summary = NutritionAnalytics.compute(days: snapshot.nutritionDays, interval: interval)
        var table = Table()
        table.add(["Riepilogo", "Valore"])
        table.add(["Periodo statistica", "\(Formatters.isoDate(interval.start)) – \(Formatters.isoDate(interval.end.addingTimeInterval(-1)))"])
        table.add(["Giorni registrati", "\(summary.recordedDayCount)"])
        table.add(["Media giornaliera calorie (kcal)", number(summary.dailyAverage.calories, digits: 1)])
        table.add(["Media giornaliera proteine (g)", number(summary.dailyAverage.protein, digits: 1)])
        table.add(["Media giornaliera carboidrati (g)", number(summary.dailyAverage.carbs, digits: 1)])
        table.add(["Media giornaliera grassi (g)", number(summary.dailyAverage.fat, digits: 1)])
        table.add(["Pasti previsti", "\(summary.plannedMeals)"])
        table.add(["Pasti previsti consumati", "\(summary.plannedConsumed)"])
        table.add(["Aderenza pasti previsti (%)", summary.adherenceFraction.map { number($0 * 100, digits: 1) } ?? ""])
        table.add(["Pasti consumati fuori piano", "\(summary.unplannedMeals)"])
        table.blank()
        table.add(["Data", "Calorie_kcal", "Proteine_g", "Carboidrati_g", "Grassi_g", "Pasti_registrati", "Pasti_previsti", "Pasti_previsti_consumati", "Pasti_fuori_piano"])
        for day in summary.daily {
            table.add([
                Formatters.isoDate(day.date),
                number(day.totals.calories, digits: 1),
                number(day.totals.protein, digits: 1),
                number(day.totals.carbs, digits: 1),
                number(day.totals.fat, digits: 1),
                "\(day.recordedMealCount)",
                "\(day.plannedMealCount)",
                "\(day.plannedConsumedCount)",
                "\(day.unplannedMealCount)"
            ])
        }
        return table
    }
}
