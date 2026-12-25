import UIKit
import Foundation

@MainActor
enum PDFReportRenderer {
    static func export(snapshot: ExportSnapshot, content: ExportContent, directory: URL, stamp: String) throws -> URL {
        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: "Forma – \(content.title)",
            kCGPDFContextAuthor as String: "Forma",
            kCGPDFContextCreator as String: "Forma"
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)
        let data = renderer.pdfData { rendererContext in
            let canvas = PDFCanvas(
                context: rendererContext,
                pageRect: pageRect,
                documentTitle: "Report Forma · \(content.title)",
                generatedAt: snapshot.generatedAt
            )
            buildReport(canvas: canvas, snapshot: snapshot, content: content)
            canvas.finish()
        }

        let url = directory.appendingPathComponent("Forma_\(fileComponent(for: content))_\(stamp).pdf")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            throw ExportError.fileSystem(error.localizedDescription)
        }
    }

    private static func fileComponent(for content: ExportContent) -> String {
        switch content {
        case .complete: "Report_completo"
        case .workoutPlans: "Schede_allenamento"
        case .workoutHistory: "Storico_allenamenti"
        case .healthWorkouts: "Apple_Watch"
        case .nutritionPlans: "Piani_alimentari"
        case .nutritionHistory: "Storico_alimentazione"
        case .statistics: "Statistiche"
        }
    }

    private static func buildReport(canvas: PDFCanvas, snapshot: ExportSnapshot, content: ExportContent) {
        canvas.addCover(
            title: content.title,
            subtitle: content.summary,
            meta: reportMeta(snapshot: snapshot, content: content)
        )

        if content == .complete {
            canvas.addIndex([
                ("Schede di allenamento", "Esercizi, serie, ripetizioni, carichi e recuperi."),
                ("Storico allenamenti", "Sessioni completate e dettaglio delle serie eseguite."),
                ("Dati Apple Watch", "Allenamenti importati da Apple Salute con origine e parametri registrati."),
                ("Piani alimentari", "Pasti, alimenti e valori nutrizionali inseriti manualmente."),
                ("Storico alimentazione", "Giornate registrate, pasti consumati e alimenti."),
                ("Statistiche", "Riepiloghi, grafici, record personali e medie alimentari.")
            ])
        }

        let separateSections = content == .complete

        if content == .complete || content == .workoutPlans {
            if separateSections { canvas.startNewPage() }
            renderWorkoutPlans(canvas: canvas, snapshot: snapshot)
        }
        if content == .complete || content == .workoutHistory {
            if separateSections { canvas.startNewPage() }
            renderWorkoutHistory(canvas: canvas, snapshot: snapshot)
        }
        if content == .complete || content == .healthWorkouts {
            if separateSections { canvas.startNewPage() }
            renderHealthWorkouts(canvas: canvas, snapshot: snapshot)
        }
        if content == .complete || content == .nutritionPlans {
            if separateSections { canvas.startNewPage() }
            renderNutritionPlans(canvas: canvas, snapshot: snapshot)
        }
        if content == .complete || content == .nutritionHistory {
            if separateSections { canvas.startNewPage() }
            renderNutritionHistory(canvas: canvas, snapshot: snapshot)
        }
        if content == .complete || content == .statistics {
            if separateSections { canvas.startNewPage() }
            renderStatistics(canvas: canvas, snapshot: snapshot)
        }

        canvas.addFinalNote("Documento generato localmente da Forma. I dati provengono esclusivamente dall'archivio dell'app e, per la sezione Apple Watch, da Apple Salute. Forma non fornisce prescrizioni mediche o nutrizionali.")
    }

    private static func reportMeta(snapshot: ExportSnapshot, content: ExportContent) -> String {
        let generated = "Generato il \(Formatters.dateTime(snapshot.generatedAt))"
        if content == .statistics {
            return "\(generated) · Periodo statistiche: \(Formatters.rangeLabel(snapshot.periods))"
        }
        return generated
    }

    // MARK: Schede di allenamento

    private static func renderWorkoutPlans(canvas: PDFCanvas, snapshot: ExportSnapshot) {
        canvas.sectionTitle(
            "Schede di allenamento",
            subtitle: "\(snapshot.workoutPlans.count) \(snapshot.workoutPlans.count == 1 ? "scheda" : "schede") · esercizi, serie, ripetizioni, carichi e recuperi"
        )

        guard !snapshot.workoutPlans.isEmpty else {
            canvas.paragraph("Nessuna scheda di allenamento salvata.", color: PDFPalette.secondary)
            return
        }

        for plan in snapshot.workoutPlans {
            canvas.ensureSpace(70)
            canvas.subheading(plan.name)
            canvas.paragraph(
                "\(plan.exercises.count) \(plan.exercises.count == 1 ? "esercizio" : "esercizi") · \(plan.totalTargetSets) serie totali · ultima modifica \(Formatters.dateShort(plan.updatedAt))",
                color: PDFPalette.secondary,
                size: 8.5,
                spacingAfter: 3
            )
            if !plan.planDescription.isEmpty {
                canvas.paragraph("Descrizione: \(plan.planDescription)", color: PDFPalette.ink, size: 9, spacingAfter: 2)
            }
            if !plan.notes.isEmpty {
                canvas.paragraph("Note: \(plan.notes)", color: PDFPalette.secondary, size: 8.5, spacingAfter: 4)
            }

            let exercises = plan.sortedExercises
            if exercises.isEmpty {
                canvas.paragraph("Nessun esercizio inserito in questa scheda.", color: PDFPalette.secondary, size: 8.5)
            } else {
                let rows: [[String]] = exercises.map { exercise in
                    var noteParts: [String] = []
                    if !exercise.exerciseDescription.isEmpty { noteParts.append(exercise.exerciseDescription) }
                    if !exercise.notes.isEmpty { noteParts.append(exercise.notes) }
                    return [
                        exercise.name,
                        exercise.muscleGroup.rawValue,
                        "\(exercise.targetSets) × \(exercise.targetReps)",
                        exercise.targetWeight > 0 ? "\(PDF.number(exercise.targetWeight, digits: 2)) kg" : "Corpo libero",
                        "\(exercise.restSeconds) s",
                        noteParts.joined(separator: " · ")
                    ]
                }
                canvas.addTable(
                    headers: ["Esercizio", "Gruppo", "Serie × rip.", "Peso", "Recupero", "Descrizione e note"],
                    rows: rows,
                    widths: [0.23, 0.13, 0.11, 0.12, 0.10, 0.31],
                    aligns: [.left, .left, .center, .center, .center, .left],
                    headerColor: PDFPalette.brandDark
                )
            }
            canvas.spacer(8)
        }
    }

    // MARK: Storico allenamenti

    private static func renderWorkoutHistory(canvas: PDFCanvas, snapshot: ExportSnapshot) {
        let sessions = snapshot.completedSessions
        canvas.sectionTitle(
            "Storico allenamenti",
            subtitle: "Sessioni completate registrate nell'app · solo serie contrassegnate come completate"
        )

        guard !sessions.isEmpty else {
            canvas.paragraph("Nessuna sessione di allenamento completata nello storico.", color: PDFPalette.secondary)
            return
        }

        let totalDuration = sessions.reduce(0) { $0 + $1.durationSeconds }
        let totalVolume = sessions.reduce(0) { $0 + $1.totalVolume }
        let totalSets = sessions.reduce(0) { $0 + $1.completedSetCount }

        canvas.statCards([
            ("Sessioni completate", "\(sessions.count)", PDFPalette.brand),
            ("Durata totale", Formatters.duration(seconds: totalDuration), PDFPalette.schedule),
            ("Volume sollevato", totalVolume > 0 ? Formatters.kg(totalVolume) : "Non disponibile", PDFPalette.energy),
            ("Serie completate", "\(totalSets)", PDFPalette.progress)
        ])

        let sessionRows: [[String]] = sessions.map { session in
            [
                Formatters.dateTime(session.startDate),
                session.planNameSnapshot.isEmpty ? "Allenamento" : session.planNameSnapshot,
                Formatters.duration(seconds: session.durationSeconds),
                "\(session.sortedExercises.count)",
                "\(session.completedSetCount)/\(session.totalSetCount)",
                session.totalVolume > 0 ? Formatters.kg(session.totalVolume) : "—",
                session.notes
            ]
        }
        canvas.addTable(
            headers: ["Data", "Scheda", "Durata", "Esercizi", "Serie", "Volume", "Note"],
            rows: sessionRows,
            widths: [0.17, 0.24, 0.10, 0.08, 0.09, 0.11, 0.21],
            aligns: [.left, .left, .center, .center, .center, .center, .left],
            headerColor: PDFPalette.brandDark
        )

        canvas.subheading("Dettaglio delle sessioni")
        for session in sessions {
            canvas.ensureSpace(60)
            canvas.subheading("\(Formatters.dateTime(session.startDate)) · \(session.planNameSnapshot.isEmpty ? "Allenamento" : session.planNameSnapshot)", color: PDFPalette.brandDark, size: 10)
            canvas.paragraph(
                "Durata \(Formatters.duration(seconds: session.durationSeconds)) · Serie \(session.completedSetCount) su \(session.totalSetCount) · Volume \(Formatters.kg(session.totalVolume))",
                color: PDFPalette.secondary,
                size: 8.5,
                spacingAfter: 3
            )
            if !session.notes.isEmpty {
                canvas.paragraph("Note: \(session.notes)", color: PDFPalette.ink, size: 8.5, spacingAfter: 3)
            }

            var rows: [[String]] = []
            for exercise in session.sortedExercises {
                if exercise.sets.isEmpty {
                    rows.append([exercise.name, "—", "—", "—", "—", exercise.isCompleted ? "Sì" : "No"])
                } else {
                    for set in exercise.sortedSets {
                        rows.append([
                            exercise.name,
                            "\(set.setNumber)",
                            "\(max(0, set.reps))",
                            "\(PDF.number(max(0, set.weight), digits: 2)) kg",
                            set.isCompleted ? "\(PDF.number(set.volume, digits: 2)) kg" : "—",
                            set.isCompleted ? "Sì" : "No"
                        ])
                    }
                }
            }
            if rows.isEmpty {
                canvas.paragraph("Nessun esercizio registrato in questa sessione.", color: PDFPalette.secondary, size: 8.5)
            } else {
                canvas.addTable(
                    headers: ["Esercizio", "Serie", "Rip.", "Peso", "Volume", "Completata"],
                    rows: rows,
                    widths: [0.36, 0.08, 0.09, 0.15, 0.17, 0.15],
                    aligns: [.left, .center, .center, .center, .center, .center],
                    headerColor: PDFPalette.brandDark,
                    fontSize: 8
                )
            }
            canvas.spacer(6)
        }
    }

    // MARK: Apple Watch

    private static func renderHealthWorkouts(canvas: PDFCanvas, snapshot: ExportSnapshot) {
        let workouts = snapshot.healthWorkouts
        canvas.sectionTitle(
            "Dati Apple Watch e Apple Salute",
            subtitle: "Allenamenti importati tramite HealthKit · i dati mancanti non vengono stimati"
        )

        guard !workouts.isEmpty else {
            canvas.paragraph("Nessun allenamento importato da Apple Salute.", color: PDFPalette.secondary)
            return
        }

        let totalDuration = workouts.reduce(0) { $0 + $1.durationSeconds }
        let energyValues = workouts.compactMap(\.activeEnergyKcal)
        let distanceValues = workouts.compactMap(\.distanceMeters)
        let heartRateWorkouts = workouts.filter { $0.averageHeartRate != nil }
        let weightedHR = heartRateWorkouts.reduce(0.0) { $0 + ($1.averageHeartRate ?? 0) * max(1, $1.durationSeconds) }
        let weightSum = heartRateWorkouts.reduce(0.0) { $0 + max(1, $1.durationSeconds) }
        let averageHR = weightSum > 0 ? weightedHR / weightSum : nil

        canvas.statCards([
            ("Allenamenti importati", "\(workouts.count)", PDFPalette.health),
            ("Durata totale", Formatters.duration(seconds: totalDuration), PDFPalette.schedule),
            ("Calorie attive", energyValues.isEmpty ? "Non disponibile" : Formatters.kcal(energyValues.reduce(0, +)), PDFPalette.energy),
            ("Distanza", distanceValues.isEmpty ? "Non disponibile" : Formatters.distance(meters: distanceValues.reduce(0, +)), PDFPalette.brand),
            ("FC media", averageHR.map { Formatters.heartRate($0) } ?? "Non disponibile", PDFPalette.health),
            ("Con frequenza cardiaca", "\(heartRateWorkouts.count) su \(workouts.count)", PDFPalette.progress)
        ])

        let sortedAscending = workouts.sorted { $0.startDate < $1.startDate }
        let summaryRows: [[String]] = workouts.map { workout in
            [
                Formatters.dateTime(workout.startDate),
                workout.activityName,
                Formatters.duration(seconds: workout.durationSeconds),
                workout.activeEnergyKcal.map { PDF.number($0, digits: 0) } ?? "—",
                workout.distanceMeters.map { Formatters.distance(meters: $0) } ?? "—",
                workout.averageHeartRate.map { PDF.number($0, digits: 0) } ?? "—",
                workout.maxHeartRate.map { PDF.number($0, digits: 0) } ?? "—",
                workout.sourceName.isEmpty ? "—" : workout.sourceName
            ]
        }
        canvas.addTable(
            headers: ["Data", "Attività", "Durata", "kcal attive", "Distanza", "FC media", "FC max", "Fonte"],
            rows: summaryRows,
            widths: [0.16, 0.19, 0.10, 0.10, 0.11, 0.10, 0.10, 0.14],
            aligns: [.left, .left, .center, .center, .center, .center, .center, .left],
            headerColor: PDFPalette.health
        )
        canvas.paragraph("Il simbolo — indica un dato non registrato o non disponibile in Apple Salute. FC in battiti al minuto.", color: PDFPalette.secondary, size: 8)

        // Grafici
        let energyPoints = sortedAscending.filter { $0.activeEnergyKcal != nil }
        if !energyPoints.isEmpty {
            canvas.addBarChart(
                title: "Calorie attive per allenamento",
                labels: energyPoints.map { Formatters.chartWeek($0.startDate) },
                series: [("Calorie attive", energyPoints.map { $0.activeEnergyKcal ?? 0 }, PDFPalette.energy)],
                unit: "kcal",
                note: "Solo allenamenti con calorie attive registrate (\(energyPoints.count) su \(workouts.count))."
            )
        }
        let heartRatePoints = sortedAscending.filter { $0.averageHeartRate != nil }
        if !heartRatePoints.isEmpty {
            canvas.addLineChart(
                title: "Frequenza cardiaca media per allenamento",
                labels: heartRatePoints.map { Formatters.chartWeek($0.startDate) },
                values: heartRatePoints.map { $0.averageHeartRate ?? 0 },
                unit: "bpm",
                color: PDFPalette.health,
                note: "Solo allenamenti con frequenza cardiaca media disponibile (\(heartRatePoints.count) su \(workouts.count))."
            )
        }

        // Origine
        canvas.subheading("Origine dei dati")
        let originRows: [[String]] = workouts.map { workout in
            [
                Formatters.dateTime(workout.startDate),
                workout.activityName,
                workout.sourceName.isEmpty ? "—" : workout.sourceName,
                workout.sourceBundleID.isEmpty ? "—" : workout.sourceBundleID,
                workout.deviceName ?? "—",
                "\(workout.heartRateSamples.count)"
            ]
        }
        canvas.addTable(
            headers: ["Data", "Attività", "Fonte", "Bundle identifier", "Dispositivo", "Campioni FC"],
            rows: originRows,
            widths: [0.17, 0.19, 0.19, 0.20, 0.15, 0.10],
            aligns: [.left, .left, .left, .left, .left, .center],
            headerColor: PDFPalette.health,
            fontSize: 7.5
        )
    }

    // MARK: Piani alimentari

    private static func renderNutritionPlans(canvas: PDFCanvas, snapshot: ExportSnapshot) {
        canvas.sectionTitle(
            "Piani alimentari",
            subtitle: "Piani personalizzati con pasti, alimenti e valori nutrizionali inseriti manualmente"
        )

        guard !snapshot.nutritionPlans.isEmpty else {
            canvas.paragraph("Nessun piano alimentare salvato.", color: PDFPalette.secondary)
            return
        }

        for plan in snapshot.nutritionPlans {
            canvas.ensureSpace(70)
            canvas.subheading(plan.name)
            let totals = plan.dailyTotals
            canvas.paragraph(
                "\(plan.meals.count) \(plan.meals.count == 1 ? "pasto" : "pasti") · \(plan.foodCount) alimenti · totale giornata \(Formatters.kcal(totals.calories)) · P \(Formatters.grams(totals.protein)) · C \(Formatters.grams(totals.carbs)) · G \(Formatters.grams(totals.fat))",
                color: PDFPalette.secondary,
                size: 8.5,
                spacingAfter: 3
            )
            if !plan.planDescription.isEmpty {
                canvas.paragraph("Descrizione: \(plan.planDescription)", color: PDFPalette.ink, size: 9, spacingAfter: 2)
            }
            if !plan.notes.isEmpty {
                canvas.paragraph("Note: \(plan.notes)", color: PDFPalette.secondary, size: 8.5, spacingAfter: 4)
            }

            if plan.meals.isEmpty {
                canvas.paragraph("Nessun pasto inserito in questo piano.", color: PDFPalette.secondary, size: 8.5)
            } else {
                for meal in plan.sortedMeals {
                    canvas.ensureSpace(48)
                    canvas.subheading("\(meal.name) · \(Formatters.kcal(meal.totals.calories))", color: PDFPalette.nutrition, size: 9.5)
                    if !meal.notes.isEmpty {
                        canvas.paragraph("Note: \(meal.notes)", color: PDFPalette.secondary, size: 8.5, spacingAfter: 2)
                    }
                    let items = meal.sortedItems
                    if items.isEmpty {
                        canvas.paragraph("Nessun alimento inserito in questo pasto.", color: PDFPalette.secondary, size: 8.5)
                    } else {
                        let rows: [[String]] = items.map { item in
                            [
                                item.name,
                                "\(PDF.number(item.quantity, digits: 2)) \(item.unit)",
                                PDF.number(item.calories, digits: 1),
                                PDF.number(item.protein, digits: 1),
                                PDF.number(item.carbs, digits: 1),
                                PDF.number(item.fat, digits: 1),
                                item.notes
                            ]
                        }
                        canvas.addTable(
                            headers: ["Alimento", "Quantità", "kcal", "Proteine g", "Carb. g", "Grassi g", "Note"],
                            rows: rows,
                            widths: [0.27, 0.14, 0.09, 0.10, 0.09, 0.09, 0.22],
                            aligns: [.left, .center, .center, .center, .center, .center, .left],
                            headerColor: PDFPalette.nutrition,
                            fontSize: 8
                        )
                    }
                }
            }
            canvas.spacer(8)
        }

        canvas.paragraph(
            "I valori nutrizionali sono quelli inseriti dall'utente e non provengono da banche dati esterne. I piani sono promemoria personali e non costituiscono prescrizioni mediche o nutrizionali.",
            color: PDFPalette.secondary,
            size: 8
        )
    }

    // MARK: Storico alimentazione

    private static func renderNutritionHistory(canvas: PDFCanvas, snapshot: ExportSnapshot) {
        let summary = NutritionAnalytics.compute(days: snapshot.nutritionDays, interval: snapshot.periods)
        canvas.sectionTitle(
            "Storico alimentazione",
            subtitle: "Pasti realmente consumati e giornate registrate · periodo \(Formatters.rangeLabel(snapshot.periods))"
        )

        guard snapshot.nutritionDays.contains(where: { !$0.consumedMeals.isEmpty }) else {
            canvas.paragraph("Nessun pasto consumato registrato nello storico alimentare.", color: PDFPalette.secondary)
            return
        }

        let average = summary.dailyAverage
        canvas.statCards([
            ("Giorni registrati", "\(summary.recordedDayCount)", PDFPalette.nutrition),
            ("Media giornaliera", Formatters.kcal(average.calories), PDFPalette.energy),
            ("Aderenza pasti previsti", summary.adherenceFraction.map { Formatters.percent($0) } ?? "—", PDFPalette.brand),
            ("Pasti fuori piano", "\(summary.unplannedMeals)", PDFPalette.progress)
        ])

        if !summary.daily.isEmpty {
            let dayRows: [[String]] = summary.daily.map { day in
                [
                    Formatters.dateLong(day.date),
                    PDF.number(day.totals.calories, digits: 0),
                    PDF.number(day.totals.protein, digits: 1),
                    PDF.number(day.totals.carbs, digits: 1),
                    PDF.number(day.totals.fat, digits: 1),
                    "\(day.recordedMealCount)",
                    "\(day.plannedConsumedCount) / \(day.plannedMealCount)"
                ]
            }
            canvas.addTable(
                headers: ["Data", "kcal", "Proteine g", "Carboidrati g", "Grassi g", "Pasti registrati", "Previsti consumati"],
                rows: dayRows,
                widths: [0.27, 0.10, 0.12, 0.14, 0.11, 0.12, 0.14],
                aligns: [.left, .center, .center, .center, .center, .center, .center],
                headerColor: PDFPalette.nutrition,
                fontSize: 8
            )
            canvas.paragraph("La media giornaliera è calcolata solo sui giorni con almeno un alimento consumato registrato.", color: PDFPalette.secondary, size: 8)
        }

        canvas.subheading("Dettaglio alimenti consumati")
        var rows: [[String]] = []
        for day in snapshot.nutritionDays {
            let plannedIDs = Set(day.plannedMeals.map(\.id))
            for meal in day.sortedConsumedMeals {
                let linked = meal.plannedMealID.map { plannedIDs.contains($0) } ?? false
                if meal.items.isEmpty {
                    rows.append([
                        Formatters.isoDate(day.date),
                        meal.name,
                        linked ? "Da piano" : "Extra",
                        "—",
                        "—",
                        "—",
                        "—",
                        "—",
                        "—"
                    ])
                } else {
                    for item in meal.sortedItems {
                        rows.append([
                            Formatters.isoDate(day.date),
                            meal.name,
                            linked ? "Da piano" : "Extra",
                            item.name,
                            "\(PDF.number(item.quantity, digits: 2)) \(item.unit)",
                            PDF.number(item.calories, digits: 1),
                            PDF.number(item.protein, digits: 1),
                            PDF.number(item.carbs, digits: 1),
                            PDF.number(item.fat, digits: 1)
                        ])
                    }
                }
            }
        }
        if rows.isEmpty {
            canvas.paragraph("Nessun alimento consumato registrato.", color: PDFPalette.secondary, size: 8.5)
        } else {
            canvas.addTable(
                headers: ["Data", "Pasto", "Origine", "Alimento", "Quantità", "kcal", "P g", "C g", "G g"],
                rows: rows,
                widths: [0.12, 0.13, 0.09, 0.23, 0.14, 0.08, 0.07, 0.07, 0.07],
                aligns: [.left, .left, .center, .left, .center, .center, .center, .center, .center],
                headerColor: PDFPalette.nutrition,
                fontSize: 7.5
            )
        }
    }

    // MARK: Statistiche

    private static func renderStatistics(canvas: PDFCanvas, snapshot: ExportSnapshot) {
        let interval = snapshot.periods
        let training = TrainingAnalytics.compute(
            sessions: snapshot.workoutSessions,
            events: snapshot.calendarEvents,
            healthWorkouts: snapshot.healthWorkouts,
            interval: interval
        )
        let nutrition = NutritionAnalytics.compute(days: snapshot.nutritionDays, interval: interval)
        let histories = ExerciseAnalytics.histories(from: snapshot.workoutSessions)

        canvas.sectionTitle(
            "Statistiche complessive",
            subtitle: "Periodo: \(Formatters.rangeLabel(interval)) · calcolate esclusivamente sui dati salvati"
        )

        // Allenamento
        canvas.subheading("Allenamento")
        canvas.statCards([
            ("Allenamenti in app", "\(training.sessions.count)", PDFPalette.brand),
            ("Allenamenti Apple Watch", "\(training.healthCount)", PDFPalette.health),
            ("Durata in app", Formatters.duration(seconds: training.totalDuration), PDFPalette.schedule),
            ("Volume sollevato", training.hasVolumeData ? Formatters.kg(training.totalVolume) : "Non disponibile", PDFPalette.energy),
            ("Aderenza al piano", training.adherenceFraction.map { Formatters.percent($0) } ?? "—", PDFPalette.progress),
            ("Serie completate", "\(training.completedSets)", PDFPalette.brand)
        ])
        var averageParts: [String] = []
        if let weekly = training.averagePerWeek {
            averageParts.append("\(PDF.number(weekly, digits: 1)) a settimana")
        }
        if let monthly = training.averagePerMonth {
            averageParts.append("\(PDF.number(monthly, digits: 1)) al mese")
        }
        let averageText = averageParts.isEmpty
            ? "Media allenamenti in app non calcolata: il periodo è inferiore a una settimana."
            : "Media allenamenti in app: \(averageParts.joined(separator: " · "))."
        canvas.paragraph(
            "\(averageText) Eventi completati \(training.completedEvents) su \(training.totalEvents) nel periodo (programmati non completati: \(training.pendingEvents), saltati: \(training.skippedEvents)).",
            color: PDFPalette.secondary,
            size: 8.5
        )

        if training.sessions.isEmpty && training.healthCount == 0 {
            canvas.paragraph("Nessun allenamento registrato o importato nel periodo.", color: PDFPalette.secondary, size: 8.5)
        } else {
            var series: [(name: String, values: [Double], color: UIColor)] = [
                ("In app", training.buckets.map { Double($0.appCount) }, PDFPalette.brand)
            ]
            if training.hasHealthData {
                series.append(("Apple Watch", training.buckets.map { Double($0.healthCount) }, PDFPalette.health))
            }
            canvas.addBarChart(
                title: "Frequenza allenamenti per \(training.granularity.singular)",
                labels: training.buckets.map(\.label),
                series: series,
                unit: "allenamenti",
                note: "Origini distinte: allenamenti registrati nell'app e allenamenti importati da Apple Salute."
            )

            let bucketRows: [[String]] = training.buckets.map { bucket in
                [
                    bucket.label,
                    Formatters.isoDate(bucket.start),
                    Formatters.isoDate(bucket.end.addingTimeInterval(-1)),
                    "\(bucket.appCount)",
                    PDF.number(bucket.appDuration / 60, digits: 1),
                    bucket.volume > 0 ? PDF.number(bucket.volume, digits: 1) : "—",
                    "\(bucket.healthCount)",
                    PDF.number(bucket.healthDuration / 60, digits: 1)
                ]
            }
            canvas.addTable(
                headers: ["Periodo", "Inizio", "Fine", "App", "Minuti app", "Volume kg", "Watch", "Minuti Watch"],
                rows: bucketRows,
                widths: [0.13, 0.12, 0.12, 0.08, 0.14, 0.15, 0.10, 0.16],
                aligns: [.left, .center, .center, .center, .center, .center, .center, .center],
                headerColor: PDFPalette.brandDark,
                fontSize: 7.5
            )
        }

        // Esercizi
        canvas.subheading("Esercizi e record personali")
        let historiesWithRecords = histories.filter { $0.records.hasAnyRecord }
        if historiesWithRecords.isEmpty {
            canvas.paragraph("Nessuna serie completata con valori registrati: non sono disponibili record o progressioni per esercizio.", color: PDFPalette.secondary, size: 8.5)
        } else {
            let recordRows: [[String]] = historiesWithRecords.map { history in
                let weight = history.records.maxWeight.map { "\(PDF.number($0, digits: 2)) kg" } ?? "—"
                let reps = history.records.maxWeightReps.map { "\($0)" } ?? "—"
                let volume = history.records.maxVolume.map { "\(PDF.number($0, digits: 2)) kg" } ?? "—"
                let date = history.records.maxWeightDate.map { Formatters.dateShort($0) } ?? history.records.maxVolumeDate.map { Formatters.dateShort($0) } ?? "—"
                return [history.name, weight, reps, volume, date]
            }
            canvas.addTable(
                headers: ["Esercizio", "Carico massimo", "Rip. al carico max", "Volume massimo", "Data record"],
                rows: recordRows,
                widths: [0.30, 0.17, 0.15, 0.20, 0.18],
                aligns: [.left, .center, .center, .center, .center],
                headerColor: PDFPalette.brandDark,
                fontSize: 8
            )

            let chartHistories = histories
                .filter { history in history.points.contains { $0.maxWeight > 0 } }
                .sorted { $0.sessionCount > $1.sessionCount }
                .prefix(3)
            for history in chartHistories {
                let points = history.points.filter { $0.maxWeight > 0 }
                canvas.addLineChart(
                    title: "Carico massimo – \(history.name)",
                    labels: points.map { Formatters.chartWeek($0.date) },
                    values: points.map(\.maxWeight),
                    unit: "kg",
                    color: PDFPalette.progress,
                    note: "Solo sessioni con carico maggiore di zero per l'esercizio (\(points.count))."
                )
            }
        }

        // Alimentazione
        canvas.subheading("Alimentazione")
        let avg = nutrition.dailyAverage
        canvas.statCards([
            ("Giorni registrati", "\(nutrition.recordedDayCount)", PDFPalette.nutrition),
            ("Media calorie", nutrition.recordedDayCount > 0 ? Formatters.kcal(avg.calories) : "Non disponibile", PDFPalette.energy),
            ("Media proteine", nutrition.recordedDayCount > 0 ? Formatters.grams(avg.protein) : "Non disponibile", PDFPalette.brand),
            ("Media carboidrati", nutrition.recordedDayCount > 0 ? Formatters.grams(avg.carbs) : "Non disponibile", PDFPalette.schedule),
            ("Media grassi", nutrition.recordedDayCount > 0 ? Formatters.grams(avg.fat) : "Non disponibile", PDFPalette.nutrition),
            ("Aderenza pasti previsti", nutrition.adherenceFraction.map { Formatters.percent($0) } ?? "—", PDFPalette.progress)
        ])

        if nutrition.recordedDayCount == 0 {
            canvas.paragraph("Nessun giorno con alimenti consumati registrato nel periodo.", color: PDFPalette.secondary, size: 8.5)
        } else {
            let goal = snapshot.settings?.dailyCalorieGoal ?? 0
            if nutrition.daily.count <= 31 {
                canvas.addBarChart(
                    title: "Calorie consumate per giorno",
                    labels: nutrition.daily.map { Formatters.chartWeek($0.date) },
                    series: [("Calorie", nutrition.daily.map { $0.totals.calories }, PDFPalette.nutrition)],
                    goal: goal > 0 ? goal : nil,
                    unit: "kcal",
                    note: goal > 0 ? "Linea tratteggiata: obiettivo giornaliero impostato (\(Formatters.kcal(goal)))." : "Nessun obiettivo giornaliero impostato."
                )
            } else {
                let usesMonths = nutrition.monthlyAverages.count > 1
                let source = usesMonths ? nutrition.monthlyAverages : nutrition.weeklyAverages
                let graphLabels: [String] = source.enumerated().map { index, bucket in
                    usesMonths ? Formatters.chartMonth(bucket.start) : "Sett. \(index + 1)"
                }
                let chartTitle = usesMonths
                    ? "Media giornaliera calorie per mese"
                    : "Media giornaliera calorie per settimana"
                let periodNote = usesMonths ? "per mese" : "per settimana"
                canvas.addBarChart(
                    title: chartTitle,
                    labels: graphLabels,
                    series: [("Media calorie", source.map { $0.average.calories }, PDFPalette.nutrition)],
                    goal: goal > 0 ? goal : nil,
                    unit: "kcal",
                    note: "Media calcolata sui giorni registrati di ciascun periodo (\(periodNote)). Linea tratteggiata: obiettivo giornaliero, se impostato."
                )
            }

            let averageRows: [NutritionBucketAverage]
            let averageLabels: [String]
            if nutrition.monthlyAverages.count >= 2 {
                averageRows = nutrition.monthlyAverages
                averageLabels = nutrition.monthlyAverages.map(\.label)
            } else {
                averageRows = nutrition.weeklyAverages
                averageLabels = nutrition.weeklyAverages.map { "Settimana del \(Formatters.chartWeek($0.start))" }
            }
            if !averageRows.isEmpty {
                let rows: [[String]] = zip(averageLabels, averageRows).map { label, bucket in
                    [
                        label,
                        "\(bucket.dayCount)",
                        PDF.number(bucket.average.calories, digits: 0),
                        PDF.number(bucket.average.protein, digits: 1),
                        PDF.number(bucket.average.carbs, digits: 1),
                        PDF.number(bucket.average.fat, digits: 1)
                    ]
                }
                canvas.addTable(
                    headers: ["Periodo", "Giorni registrati", "Media kcal", "Media proteine g", "Media carboidrati g", "Media grassi g"],
                    rows: rows,
                    widths: [0.28, 0.14, 0.14, 0.15, 0.15, 0.14],
                    aligns: [.left, .center, .center, .center, .center, .center],
                    headerColor: PDFPalette.nutrition,
                    fontSize: 8
                )
            }
        }

        canvas.paragraph(
            "Le statistiche descrivono i dati registrati. Eventuali sovrapposizioni temporali tra alimentazione e allenamento non vengono interpretate come rapporti di causa-effetto.",
            color: PDFPalette.secondary,
            size: 8
        )
    }
}

// MARK: - Palette

@MainActor
private enum PDFPalette {
    static let ink = UIColor(red: 0.09, green: 0.11, blue: 0.14, alpha: 1)
    static let secondary = UIColor(red: 0.40, green: 0.44, blue: 0.50, alpha: 1)
    static let brand = UIColor(red: 0.05, green: 0.58, blue: 0.42, alpha: 1)
    static let brandDark = UIColor(red: 0.03, green: 0.33, blue: 0.27, alpha: 1)
    static let nutrition = UIColor(red: 0.88, green: 0.36, blue: 0.20, alpha: 1)
    static let health = UIColor(red: 0.84, green: 0.18, blue: 0.30, alpha: 1)
    static let energy = UIColor(red: 0.88, green: 0.53, blue: 0.08, alpha: 1)
    static let schedule = UIColor(red: 0.15, green: 0.42, blue: 0.84, alpha: 1)
    static let progress = UIColor(red: 0.34, green: 0.36, blue: 0.86, alpha: 1)
    static let lightBackground = UIColor(red: 0.955, green: 0.965, blue: 0.975, alpha: 1)
    static let border = UIColor(red: 0.86, green: 0.88, blue: 0.90, alpha: 1)
}

// MARK: - Helper numerici

@MainActor
private enum PDF {
    private static let formatter0 = makeFormatter(digits: 0)
    private static let formatter1 = makeFormatter(digits: 1)
    private static let formatter2 = makeFormatter(digits: 2)

    private static func makeFormatter(digits: Int) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = AppCalendar.italianLocale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        return formatter
    }

    static func number(_ value: Double, digits: Int = 1) -> String {
        guard value.isFinite else { return "—" }
        let formatter: NumberFormatter
        switch digits {
        case ...0: formatter = formatter0
        case 1: formatter = formatter1
        default: formatter = formatter2
        }
        return formatter.string(from: NSNumber(value: value)) ?? "—"
    }

    static func axisLabel(_ value: Double) -> String {
        if abs(value) >= 1000 {
            let thousands = value / 1000
            return "\(number(thousands, digits: abs(thousands) >= 10 ? 0 : 1))k"
        }
        return number(value, digits: value == value.rounded() ? 0 : 1)
    }
}

// MARK: - Canvas PDF

@MainActor
private final class PDFCanvas {
    private let context: UIGraphicsPDFRendererContext
    private let pageRect: CGRect
    private let documentTitle: String
    private let generatedAt: Date

    private let margin: CGFloat = 40
    private let headerHeight: CGFloat = 62
    private let footerSpace: CGFloat = 46
    private var y: CGFloat = 0
    private var pageNumber = 0

    private var contentWidth: CGFloat { pageRect.width - margin * 2 }
    private var bottomLimit: CGFloat { pageRect.height - footerSpace }

    init(context: UIGraphicsPDFRendererContext, pageRect: CGRect, documentTitle: String, generatedAt: Date) {
        self.context = context
        self.pageRect = pageRect
        self.documentTitle = documentTitle
        self.generatedAt = generatedAt
        context.beginPage()
        pageNumber = 1
        y = headerHeight
        drawHeader()
    }

    // MARK: Pagine

    func startNewPage() {
        drawFooter()
        context.beginPage()
        pageNumber += 1
        y = headerHeight
        drawHeader()
    }

    func finish() {
        drawFooter()
    }

    func ensureSpace(_ height: CGFloat) {
        if y + height > bottomLimit {
            startNewPage()
        }
    }

    func spacer(_ height: CGFloat) {
        y += height
    }

    private func drawHeader() {
        let brandFont = UIFont.systemFont(ofSize: 9, weight: .heavy)
        _ = drawText("FORMA", font: brandFont, color: PDFPalette.brandDark, x: margin, y: 24, width: 120, kern: 1.6)
        _ = drawText(documentTitle, font: UIFont.systemFont(ofSize: 8, weight: .medium), color: PDFPalette.secondary, x: pageRect.width / 2 - 100, y: 25, width: pageRect.width / 2 + 100 - margin, alignment: .right)
        let line = UIBezierPath()
        line.move(to: CGPoint(x: margin, y: 46))
        line.addLine(to: CGPoint(x: pageRect.width - margin, y: 46))
        line.lineWidth = 0.6
        PDFPalette.border.setStroke()
        line.stroke()
    }

    private func drawFooter() {
        let line = UIBezierPath()
        line.move(to: CGPoint(x: margin, y: pageRect.height - 36))
        line.addLine(to: CGPoint(x: pageRect.width - margin, y: pageRect.height - 36))
        line.lineWidth = 0.6
        PDFPalette.border.setStroke()
        line.stroke()

        let footerFont = UIFont.systemFont(ofSize: 7.5, weight: .regular)
        _ = drawText("Forma · Documento generato il \(Formatters.dateTime(generatedAt))", font: footerFont, color: PDFPalette.secondary, x: margin, y: pageRect.height - 28, width: contentWidth - 70)
        _ = drawText("Pagina \(pageNumber)", font: footerFont, color: PDFPalette.secondary, x: pageRect.width - margin - 60, y: pageRect.height - 28, width: 60, alignment: .right)
    }

    // MARK: Copertina e indicazioni

    func addCover(title: String, subtitle: String, meta: String) {
        ensureSpace(195)
        let rect = CGRect(x: margin, y: y, width: contentWidth, height: 168)
        fillGradient(in: rect, cornerRadius: 18, colors: [PDFPalette.brandDark, PDFPalette.brand])

        let innerX = rect.minX + 22
        let innerWidth = rect.width - 44
        _ = drawText("FORMA", font: UIFont.systemFont(ofSize: 10, weight: .heavy), color: UIColor.white.withAlphaComponent(0.85), x: innerX, y: rect.minY + 22, width: innerWidth, kern: 2.0)
        var textY = rect.minY + 44
        textY += drawText(title, font: UIFont.systemFont(ofSize: 27, weight: .bold), color: .white, x: innerX, y: textY, width: innerWidth)
        textY += 8
        textY += drawText(subtitle, font: UIFont.systemFont(ofSize: 10.5, weight: .medium), color: UIColor.white.withAlphaComponent(0.92), x: innerX, y: textY, width: innerWidth, lineSpacing: 2)
        _ = drawText(meta, font: UIFont.systemFont(ofSize: 8.5, weight: .regular), color: UIColor.white.withAlphaComponent(0.82), x: innerX, y: rect.maxY - 28, width: innerWidth)
        y = rect.maxY + 18
    }

    func addIndex(_ entries: [(title: String, subtitle: String)]) {
        ensureSpace(CGFloat(entries.count) * 30 + 34)
        drawIndexTitle("Indice del report")
        for (index, entry) in entries.enumerated() {
            ensureSpace(30)
            let numberText = String(format: "%02d", index + 1)
            _ = drawText(numberText, font: UIFont.monospacedDigitSystemFont(ofSize: 9, weight: .bold), color: PDFPalette.brand, x: margin, y: y + 2, width: 24)
            let titleHeight = drawText(entry.title, font: UIFont.systemFont(ofSize: 9.5, weight: .semibold), color: PDFPalette.ink, x: margin + 26, y: y, width: contentWidth - 26)
            let subtitleHeight = drawText(entry.subtitle, font: UIFont.systemFont(ofSize: 8, weight: .regular), color: PDFPalette.secondary, x: margin + 26, y: y + titleHeight + 1, width: contentWidth - 26)
            y += titleHeight + subtitleHeight + 10
        }
        y += 6
    }

    private func drawIndexTitle(_ text: String) {
        _ = drawText(text, font: UIFont.systemFont(ofSize: 11, weight: .bold), color: PDFPalette.ink, x: margin, y: y, width: contentWidth)
        y += 22
    }

    func addFinalNote(_ text: String) {
        ensureSpace(52)
        let top = y + 8
        let line = UIBezierPath()
        line.move(to: CGPoint(x: margin, y: top))
        line.addLine(to: CGPoint(x: pageRect.width - margin, y: top))
        line.lineWidth = 0.6
        PDFPalette.border.setStroke()
        line.stroke()
        y = top + 8
        _ = drawText(text, font: UIFont.systemFont(ofSize: 7.5, weight: .regular), color: PDFPalette.secondary, x: margin, y: y, width: contentWidth, lineSpacing: 1.5)
    }

    // MARK: Titoli e paragrafi

    func sectionTitle(_ title: String, subtitle: String? = nil) {
        ensureSpace(54)
        let bar = UIBezierPath(roundedRect: CGRect(x: margin, y: y + 2, width: 4, height: 20), cornerRadius: 2)
        PDFPalette.brand.setFill()
        bar.fill()
        _ = drawText(title, font: UIFont.systemFont(ofSize: 17, weight: .bold), color: PDFPalette.ink, x: margin + 12, y: y, width: contentWidth - 12)
        y += 25
        if let subtitle, !subtitle.isEmpty {
            let height = drawText(subtitle, font: UIFont.systemFont(ofSize: 9, weight: .regular), color: PDFPalette.secondary, x: margin + 12, y: y, width: contentWidth - 12, lineSpacing: 1.5)
            y += height + 4
        }
        y += 8
    }

    func subheading(_ text: String, color: UIColor = PDFPalette.ink, size: CGFloat = 11.5) {
        ensureSpace(26)
        let height = drawText(text, font: UIFont.systemFont(ofSize: size, weight: .bold), color: color, x: margin, y: y + 4, width: contentWidth)
        y += height + 10
    }

    func paragraph(_ text: String, color: UIColor = PDFPalette.ink, size: CGFloat = 9.5, spacingAfter: CGFloat = 7) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let font = UIFont.systemFont(ofSize: size, weight: .regular)
        let height = measureText(trimmed, font: font, width: contentWidth, lineSpacing: 1.8)
        ensureSpace(min(height + spacingAfter, 120))
        let drawn = drawText(trimmed, font: font, color: color, x: margin, y: y, width: contentWidth, lineSpacing: 1.8)
        y += drawn + spacingAfter
    }

    // MARK: Statistiche in schede

    func statCards(_ items: [(title: String, value: String, color: UIColor)]) {
        guard !items.isEmpty else { return }
        let columns = items.count <= 2 ? 2 : (items.count == 4 ? 2 : 3)
        let spacing: CGFloat = 8
        let cardWidth = (contentWidth - spacing * CGFloat(columns - 1)) / CGFloat(columns)
        let cardHeight: CGFloat = 54

        var index = 0
        while index < items.count {
            ensureSpace(cardHeight + spacing)
            for column in 0..<columns where index + column < items.count {
                let item = items[index + column]
                let rect = CGRect(x: margin + CGFloat(column) * (cardWidth + spacing), y: y, width: cardWidth, height: cardHeight)
                let path = UIBezierPath(roundedRect: rect, cornerRadius: 9)
                PDFPalette.lightBackground.setFill()
                path.fill()
                let bar = UIBezierPath(roundedRect: CGRect(x: rect.minX, y: rect.minY + 10, width: 3, height: cardHeight - 20), cornerRadius: 1.5)
                item.color.setFill()
                bar.fill()
                _ = drawText(item.title.uppercased(), font: UIFont.systemFont(ofSize: 6.8, weight: .semibold), color: PDFPalette.secondary, x: rect.minX + 11, y: rect.minY + 9, width: rect.width - 18, kern: 0.3)
                _ = drawText(item.value, font: UIFont.systemFont(ofSize: 12.5, weight: .bold), color: item.color, x: rect.minX + 11, y: rect.minY + 23, width: rect.width - 18)
            }
            y += cardHeight + spacing
            index += columns
        }
        y += 4
    }

    // MARK: Tabelle

    func addTable(
        headers: [String],
        rows: [[String]],
        widths: [CGFloat],
        aligns: [NSTextAlignment]? = nil,
        headerColor: UIColor = PDFPalette.brandDark,
        fontSize: CGFloat = 8
    ) {
        guard !headers.isEmpty else { return }
        guard widths.count == headers.count else { return }

        let totalWeight = widths.reduce(0, +)
        let columnWidths: [CGFloat] = widths.map { contentWidth * ($0 / max(totalWeight, 0.0001)) }
        let headerFont = UIFont.systemFont(ofSize: max(7, fontSize - 0.6), weight: .bold)
        let cellFont = UIFont.systemFont(ofSize: fontSize, weight: .regular)
        let paddingX: CGFloat = 4
        let paddingY: CGFloat = 4

        if rows.isEmpty {
            paragraph("Nessun dato disponibile.", color: PDFPalette.secondary, size: 8.5)
            return
        }

        let headerHeights = headers.enumerated().map { index, header in
            measureText(header, font: headerFont, width: columnWidths[index] - paddingX * 2, lineSpacing: 0.8)
        }
        let tableHeaderHeight = (headerHeights.max() ?? 10) + paddingY * 2

        func drawHeaderRow() {
            ensureSpace(tableHeaderHeight + 18)
            let rect = CGRect(x: margin, y: y, width: contentWidth, height: tableHeaderHeight)
            headerColor.setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: 4).fill()
            var x = margin
            for (index, header) in headers.enumerated() {
                _ = drawText(header, font: headerFont, color: .white, x: x + paddingX, y: y + paddingY, width: columnWidths[index] - paddingX * 2, alignment: aligns?[safe: index] ?? .left, lineSpacing: 0.8)
                x += columnWidths[index]
            }
            y += tableHeaderHeight
        }

        drawHeaderRow()

        for (rowIndex, row) in rows.enumerated() {
            let cells = headers.indices.map { index in
                index < row.count ? row[index] : ""
            }
            let safeCells = cells.map { cell -> String in
                let trimmed = cell.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.count > 280 {
                    return String(trimmed.prefix(280)) + "…"
                }
                return trimmed
            }
            let heights = safeCells.enumerated().map { index, cell in
                cell.isEmpty ? 0 : measureText(cell, font: cellFont, width: columnWidths[index] - paddingX * 2, lineSpacing: 1.2)
            }
            let rowHeight = max(heights.max() ?? 0, fontSize + 2) + paddingY * 2
            let maxRowHeight = max(30, bottomLimit - tableHeaderHeight - 24)
            let finalRowHeight = min(rowHeight, maxRowHeight)
            if y + finalRowHeight > bottomLimit {
                startNewPage()
                drawHeaderRow()
            }
            let rect = CGRect(x: margin, y: y, width: contentWidth, height: finalRowHeight)
            if rowIndex % 2 == 1 {
                PDFPalette.lightBackground.setFill()
                UIBezierPath(roundedRect: rect, cornerRadius: 3).fill()
            }
            var x = margin
            for (index, cell) in safeCells.enumerated() {
                if !cell.isEmpty {
                    _ = drawText(cell, font: cellFont, color: PDFPalette.ink, x: x + paddingX, y: y + paddingY, width: columnWidths[index] - paddingX * 2, alignment: aligns?[safe: index] ?? .left, lineSpacing: 1.2)
                }
                x += columnWidths[index]
            }
            let line = UIBezierPath()
            line.move(to: CGPoint(x: margin, y: y + finalRowHeight))
            line.addLine(to: CGPoint(x: pageRect.width - margin, y: y + finalRowHeight))
            line.lineWidth = 0.4
            PDFPalette.border.setStroke()
            line.stroke()
            y += finalRowHeight
        }
        y += 10
    }

    // MARK: Grafici

    func addBarChart(
        title: String,
        labels: [String],
        series: [(name: String, values: [Double], color: UIColor)],
        goal: Double? = nil,
        unit: String = "",
        note: String? = nil
    ) {
        let count = labels.count
        guard count > 0, !series.isEmpty else { return }
        let normalizedSeries = series.map { item in
            (name: item.name, values: Array(item.values.prefix(count)) + Array(repeating: 0, count: max(0, count - item.values.count)), color: item.color)
        }
        let allValues = normalizedSeries.flatMap(\.values) + (goal.map { [$0] } ?? [])
        let maxValue = allValues.max() ?? 0
        guard maxValue > 0 else { return }

        ensureSpace(215)
        _ = drawText(title, font: UIFont.systemFont(ofSize: 10, weight: .bold), color: PDFPalette.ink, x: margin, y: y + 3, width: contentWidth)
        y += 20
        drawLegend(series: normalizedSeries.map { (name: $0.name, color: $0.color) }, goal: goal, unit: unit)
        y += 13

        let chartHeight: CGFloat = 120
        let leftAxisWidth: CGFloat = 34
        let rightPadding: CGFloat = 6
        let chartX = margin + leftAxisWidth
        let chartWidth = contentWidth - leftAxisWidth - rightPadding
        let topY = y
        let bottomY = topY + chartHeight
        let axisMax = niceMaximum(maxValue)

        drawGrid(chartX: chartX, width: chartWidth, topY: topY, bottomY: bottomY, maxValue: axisMax)

        let groupWidth = chartWidth / CGFloat(count)
        let barCount = normalizedSeries.count
        let groupInnerWidth = groupWidth * 0.68
        let gap: CGFloat = barCount > 1 ? 1.5 : 0
        let barWidth = max(1.5, (groupInnerWidth - gap * CGFloat(barCount - 1)) / CGFloat(barCount))

        for (seriesIndex, item) in normalizedSeries.enumerated() {
            item.color.setFill()
            for index in 0..<count {
                let value = max(0, item.values[index])
                guard value > 0 else { continue }
                let height = CGFloat(value / axisMax) * chartHeight
                let x = chartX + groupWidth * CGFloat(index) + (groupWidth - groupInnerWidth) / 2 + CGFloat(seriesIndex) * (barWidth + gap)
                let rect = CGRect(x: x, y: bottomY - height, width: barWidth, height: height)
                UIBezierPath(roundedRect: rect, cornerRadius: min(2, barWidth / 2)).fill()
            }
        }

        if let goal, goal > 0 {
            let goalY = bottomY - CGFloat(goal / axisMax) * chartHeight
            let path = UIBezierPath()
            path.move(to: CGPoint(x: chartX, y: goalY))
            path.addLine(to: CGPoint(x: chartX + chartWidth, y: goalY))
            path.lineWidth = 1.4
            let dashPattern: [CGFloat] = [4, 3]
            path.setLineDash(dashPattern, count: dashPattern.count, phase: 0)
            PDFPalette.brand.setStroke()
            path.stroke()
        }

        drawXLabels(labels: labels, chartX: chartX, chartWidth: chartWidth, groupWidth: groupWidth, y: bottomY + 5)
        y = bottomY + 24
        drawChartNote(note)
    }

    func addLineChart(
        title: String,
        labels: [String],
        values: [Double],
        unit: String = "",
        color: UIColor = PDFPalette.progress,
        note: String? = nil
    ) {
        let count = min(labels.count, values.count)
        guard count > 0 else { return }
        let usedLabels = Array(labels.prefix(count))
        let usedValues = Array(values.prefix(count))
        let maxValue = usedValues.max() ?? 0
        guard maxValue > 0 else { return }

        ensureSpace(215)
        _ = drawText(title, font: UIFont.systemFont(ofSize: 10, weight: .bold), color: PDFPalette.ink, x: margin, y: y + 3, width: contentWidth)
        y += 20
        drawLegend(series: [(name: title, color: color)], goal: nil, unit: unit)
        y += 13

        let chartHeight: CGFloat = 120
        let leftAxisWidth: CGFloat = 34
        let rightPadding: CGFloat = 10
        let chartX = margin + leftAxisWidth
        let chartWidth = contentWidth - leftAxisWidth - rightPadding
        let topY = y
        let bottomY = topY + chartHeight
        let axisMax = niceMaximum(maxValue)

        drawGrid(chartX: chartX, width: chartWidth, topY: topY, bottomY: bottomY, maxValue: axisMax)

        let step = chartWidth / CGFloat(max(count, 1))
        let points: [CGPoint] = usedValues.enumerated().map { index, value in
            let x = count == 1 ? chartX + chartWidth / 2 : chartX + step * (CGFloat(index) + 0.5)
            let yValue = bottomY - CGFloat(max(0, value) / axisMax) * chartHeight
            return CGPoint(x: x, y: yValue)
        }

        if points.count > 1 {
            let path = UIBezierPath()
            path.move(to: points[0])
            for point in points.dropFirst() {
                path.addLine(to: point)
            }
            path.lineWidth = 1.8
            path.lineJoinStyle = .round
            path.lineCapStyle = .round
            color.setStroke()
            path.stroke()
        }
        color.setFill()
        for point in points {
            let dot = UIBezierPath(ovalIn: CGRect(x: point.x - 2.4, y: point.y - 2.4, width: 4.8, height: 4.8))
            dot.fill()
        }

        drawXLabels(labels: usedLabels, chartX: chartX, chartWidth: chartWidth, groupWidth: step, y: bottomY + 5)
        y = bottomY + 24
        drawChartNote(note)
    }

    private func drawLegend(series: [(name: String, color: UIColor)], goal: Double?, unit: String) {
        var x = margin
        let font = UIFont.systemFont(ofSize: 7.5, weight: .medium)
        for item in series {
            item.color.setFill()
            UIBezierPath(roundedRect: CGRect(x: x, y: y + 2, width: 7, height: 7), cornerRadius: 1.5).fill()
            x += 10
            let textWidth = measureText(item.name, font: font, width: 160, lineSpacing: 0, singleLine: true)
            _ = drawText(item.name, font: font, color: PDFPalette.secondary, x: x, y: y, width: textWidth + 4, lineSpacing: 0)
            x += textWidth + 12
        }
        if let goal, goal > 0 {
            let path = UIBezierPath()
            path.move(to: CGPoint(x: x, y: y + 5.5))
            path.addLine(to: CGPoint(x: x + 14, y: y + 5.5))
            path.lineWidth = 1.4
            let dashPattern: [CGFloat] = [4, 3]
            path.setLineDash(dashPattern, count: dashPattern.count, phase: 0)
            PDFPalette.brand.setStroke()
            path.stroke()
            x += 18
            let text = "Obiettivo \(PDF.number(goal, digits: goal == goal.rounded() ? 0 : 1)) \(unit)"
            _ = drawText(text, font: font, color: PDFPalette.brand, x: x, y: y, width: contentWidth - (x - margin), lineSpacing: 0)
        }
        if let goal, goal > 0 {
            // unità già inclusa nella legenda dell'obiettivo
        } else if !unit.isEmpty {
            _ = drawText("Unità: \(unit)", font: font, color: PDFPalette.secondary, x: pageRect.width - margin - 150, y: y, width: 150, alignment: .right)
        }
    }

    private func drawGrid(chartX: CGFloat, width: CGFloat, topY: CGFloat, bottomY: CGFloat, maxValue: Double) {
        let gridFont = UIFont.systemFont(ofSize: 6.8, weight: .regular)
        let steps = 4
        for step in 0...steps {
            let fraction = CGFloat(step) / CGFloat(steps)
            let lineY = bottomY - fraction * (bottomY - topY)
            let line = UIBezierPath()
            line.move(to: CGPoint(x: chartX, y: lineY))
            line.addLine(to: CGPoint(x: chartX + width, y: lineY))
            line.lineWidth = step == 0 ? 0.8 : 0.4
            PDFPalette.border.setStroke()
            line.stroke()
            let label = PDF.axisLabel(maxValue * Double(fraction))
            _ = drawText(label, font: gridFont, color: PDFPalette.secondary, x: margin, y: lineY - 4, width: chartX - margin - 5, alignment: .right, lineSpacing: 0)
        }
    }

    private func drawXLabels(labels: [String], chartX: CGFloat, chartWidth: CGFloat, groupWidth: CGFloat, y labelY: CGFloat) {
        let count = labels.count
        guard count > 0 else { return }
        let maxLabels = 8
        let step = max(1, Int(ceil(Double(count) / Double(maxLabels))))
        let font = UIFont.systemFont(ofSize: 6.8, weight: .regular)
        let labelWidth = max(groupWidth * CGFloat(step), 24)
        for index in stride(from: 0, to: count, by: step) {
            let center = chartX + groupWidth * (CGFloat(index) + 0.5)
            let x = min(max(center - labelWidth / 2, margin), pageRect.width - margin - labelWidth)
            _ = drawText(labels[index], font: font, color: PDFPalette.secondary, x: x, y: labelY, width: labelWidth, alignment: .center, lineSpacing: 0)
        }
    }

    private func drawChartNote(_ note: String?) {
        if let note, !note.isEmpty {
            let height = drawText(note, font: UIFont.systemFont(ofSize: 7.2, weight: .regular), color: PDFPalette.secondary, x: margin, y: y, width: contentWidth, lineSpacing: 1.2)
            y += height + 8
        } else {
            y += 4
        }
    }

    private func niceMaximum(_ value: Double) -> Double {
        guard value > 0 else { return 1 }
        let exponent = floor(log10(value))
        let base = pow(10, exponent)
        let fraction = value / base
        let niceFraction: Double
        if fraction <= 1 { niceFraction = 1 }
        else if fraction <= 2 { niceFraction = 2 }
        else if fraction <= 2.5 { niceFraction = 2.5 }
        else if fraction <= 5 { niceFraction = 5 }
        else { niceFraction = 10 }
        return niceFraction * base
    }

    // MARK: Primitive di disegno

    private func fillGradient(in rect: CGRect, cornerRadius: CGFloat, colors: [UIColor]) {
        guard let cgContext = UIGraphicsGetCurrentContext(), colors.count >= 2 else {
            colors.first?.setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius).fill()
            return
        }
        cgContext.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius).addClip()
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let cgColors = colors.map(\.cgColor) as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: cgColors, locations: nil) {
            cgContext.drawLinearGradient(
                gradient,
                start: CGPoint(x: rect.minX, y: rect.minY),
                end: CGPoint(x: rect.maxX, y: rect.maxY),
                options: []
            )
        }
        cgContext.restoreGState()
    }

    @discardableResult
    private func drawText(
        _ text: String,
        font: UIFont,
        color: UIColor,
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        alignment: NSTextAlignment = .left,
        lineSpacing: CGFloat = 1.5,
        kern: CGFloat = 0
    ) -> CGFloat {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.lineSpacing = lineSpacing
        style.lineBreakMode = .byWordWrapping
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style
        ]
        if kern != 0 {
            attributes[.kern] = kern
        }
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let bounding = attributed.boundingRect(
            with: CGSize(width: max(width, 1), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        let height = ceil(bounding.height)
        attributed.draw(
            with: CGRect(x: x, y: y, width: max(width, 1), height: height + 1),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return height
    }

    private func measureText(_ text: String, font: UIFont, width: CGFloat, lineSpacing: CGFloat = 1.5, singleLine: Bool = false) -> CGFloat {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        style.lineBreakMode = singleLine ? .byClipping : .byWordWrapping
        let attributed = NSAttributedString(string: text, attributes: [.font: font, .paragraphStyle: style])
        if singleLine {
            let size = attributed.size()
            return ceil(size.width)
        }
        let bounding = attributed.boundingRect(
            with: CGSize(width: max(width, 1), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return ceil(bounding.height)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
