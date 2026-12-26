import Foundation
import XCTest
import SwiftData
@testable import Forma

final class FormaCoreTests: XCTestCase {

    // MARK: Filtri data

    func testDateRangeFiltersStartOnMondayAndNormalizeCustomRange() throws {
        let wednesday = try XCTUnwrap(AppCalendar.date(fromDayKey: "2026-06-10"))
        var filter = DateRangeFilter()
        filter.anchor = wednesday

        filter.period = .week
        let week = filter.resolvedInterval
        XCTAssertEqual(AppCalendar.dayKey(week.start), "2026-06-08")
        XCTAssertEqual(AppCalendar.dayKey(week.end), "2026-06-15")

        filter.period = .month
        let month = filter.resolvedInterval
        XCTAssertEqual(AppCalendar.dayKey(month.start), "2026-06-01")
        XCTAssertEqual(AppCalendar.dayKey(month.end), "2026-07-01")

        filter.period = .custom
        filter.customStart = try XCTUnwrap(AppCalendar.date(fromDayKey: "2026-06-20"))
        filter.customEnd = try XCTUnwrap(AppCalendar.date(fromDayKey: "2026-06-05"))
        let custom = filter.resolvedInterval
        XCTAssertEqual(AppCalendar.dayKey(custom.start), "2026-06-05")
        XCTAssertEqual(AppCalendar.dayKey(custom.end), "2026-06-21")
    }

    @MainActor
    func testBucketBuilderCoversShortPeriodWithDays() async throws {
        let filter = DateRangeFilter(period: .week, anchor: try XCTUnwrap(AppCalendar.date(fromDayKey: "2026-06-10")))
        let buckets = AnalyticsBucketBuilder.buckets(for: filter.resolvedInterval)
        XCTAssertEqual(buckets.count, 7)
        XCTAssertEqual(buckets.first?.id, "d-2026-06-08")
        XCTAssertEqual(buckets.last?.id, "d-2026-06-14")
    }

    // MARK: Bozze alimentari

    func testFoodAndMealDraftTotalsAndValidation() {
        XCTAssertNotNil(FoodDraft().validationMessage)

        var food = FoodDraft()
        food.name = "Pasta"
        food.quantity = 100
        food.unit = "g"
        food.calories = 350
        food.protein = 12
        food.carbs = 70
        food.fat = 1.5
        XCTAssertNil(food.validationMessage)

        var meal = MealDraft(name: "Pranzo", items: [food])
        XCTAssertNil(meal.validationMessage)
        XCTAssertEqual(meal.totals.calories, 350)
        XCTAssertEqual(meal.totals.protein, 12)
        XCTAssertEqual(meal.totals.carbs, 70)
        XCTAssertEqual(meal.totals.fat, 1.5)

        food.quantity = 0
        meal.items = [food]
        XCTAssertNotNil(meal.validationMessage)

        let doubled = MacroTotals(calories: 100, protein: 10, carbs: 20, fat: 5) + MacroTotals(calories: 200, protein: 20, carbs: 30, fat: 10)
        let average = doubled.divided(by: 2)
        XCTAssertEqual(doubled.calories, 300)
        XCTAssertEqual(average.calories, 150)
        XCTAssertEqual(average.protein, 15)
    }

    // MARK: Analisi allenamento

    @MainActor
    func testExerciseAnalyticsUsesOnlyCompletedSets() async throws {
        let day1 = try XCTUnwrap(AppCalendar.date(fromDayKey: "2026-06-01")).addingTimeInterval(18 * 3600)
        let day2 = try XCTUnwrap(AppCalendar.date(fromDayKey: "2026-06-03")).addingTimeInterval(18 * 3600)

        let session1 = WorkoutSession(planNameSnapshot: "Upper A", startDate: day1, completedAt: day1.addingTimeInterval(3600))
        let exercise1 = PerformedExercise(name: "Panca piana", muscleGroup: .petto)
        exercise1.sets = [
            PerformedSet(setNumber: 1, reps: 8, weight: 60, isCompleted: true),
            PerformedSet(setNumber: 2, reps: 8, weight: 60, isCompleted: true),
            PerformedSet(setNumber: 3, reps: 10, weight: 100, isCompleted: false)
        ]
        session1.exercises = [exercise1]

        let session2 = WorkoutSession(planNameSnapshot: "Upper B", startDate: day2, completedAt: day2.addingTimeInterval(3000))
        let exercise2 = PerformedExercise(name: "panca piana", muscleGroup: .petto)
        exercise2.sets = [PerformedSet(setNumber: 1, reps: 5, weight: 65, isCompleted: true)]
        session2.exercises = [exercise2]

        let histories = ExerciseAnalytics.histories(from: [session1, session2])
        let history = try XCTUnwrap(histories.first)
        XCTAssertEqual(histories.count, 1)
        XCTAssertEqual(history.sessionCount, 2)
        XCTAssertEqual(history.points.map(\.maxWeight), [60, 65])
        XCTAssertEqual(history.records.maxWeight, 65)
        XCTAssertEqual(history.records.maxWeightReps, 5)
        XCTAssertEqual(history.records.maxVolume, 960)
        XCTAssertEqual(history.records.maxReps, 8)
    }

    @MainActor
    func testTrainingAnalyticsAdherenceAndVolume() async throws {
        let day = try XCTUnwrap(AppCalendar.date(fromDayKey: "2026-06-10"))
        let eventCompleted = CalendarEvent(date: day, kind: .completed, planNameSnapshot: "Upper")
        let eventScheduled = CalendarEvent(date: AppCalendar.addingDays(1, to: day), kind: .scheduled, planNameSnapshot: "Lower")
        let eventSkipped = CalendarEvent(date: AppCalendar.addingDays(2, to: day), kind: .skipped, planNameSnapshot: "Cardio")
        let eventRest = CalendarEvent(date: AppCalendar.addingDays(3, to: day), kind: .rest)

        let session = WorkoutSession(planNameSnapshot: "Upper", startDate: day.addingTimeInterval(18 * 3600), completedAt: day.addingTimeInterval(19 * 3600))
        let exercise = PerformedExercise(name: "Squat", muscleGroup: .gambe)
        exercise.sets = [
            PerformedSet(setNumber: 1, reps: 5, weight: 100, isCompleted: true),
            PerformedSet(setNumber: 2, reps: 5, weight: 100, isCompleted: true)
        ]
        session.exercises = [exercise]

        let interval = AppCalendar.monthInterval(containing: day)
        let summary = TrainingAnalytics.compute(
            sessions: [session],
            events: [eventCompleted, eventScheduled, eventSkipped, eventRest],
            healthWorkouts: [],
            interval: interval
        )

        XCTAssertEqual(summary.sessions.count, 1)
        XCTAssertEqual(summary.totalEvents, 3)
        XCTAssertEqual(summary.completedEvents, 1)
        XCTAssertEqual(summary.pendingEvents, 1)
        XCTAssertEqual(summary.skippedEvents, 1)
        XCTAssertEqual(summary.adherenceFraction ?? 0, 1.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(summary.totalVolume, 1000)
        XCTAssertTrue(summary.hasVolumeData)
        XCTAssertEqual(summary.completedSets, 2)
        XCTAssertEqual(summary.totalReps, 10)
    }

    // MARK: Analisi alimentazione

    @MainActor
    func testNutritionAnalyticsSeparatesPlannedAndActual() async throws {
        let day1Date = try XCTUnwrap(AppCalendar.date(fromDayKey: "2026-06-10"))
        let day2Date = try XCTUnwrap(AppCalendar.date(fromDayKey: "2026-06-11"))

        let day1 = NutritionDay(dayKey: "2026-06-10", date: day1Date, planID: UUID(), planNameSnapshot: "Piano")
        let planned1 = PlannedMeal(name: "Pranzo")
        planned1.items = [PlannedFood(name: "Pasta", quantity: 100, unit: "g", calories: 350, protein: 12, carbs: 70, fat: 1.5)]
        day1.plannedMeals = [planned1]
        let consumed1 = ConsumedMeal(name: "Pranzo", plannedMealID: planned1.id)
        consumed1.items = [ConsumedFood(name: "Pasta", quantity: 120, unit: "g", calories: 420, protein: 14, carbs: 84, fat: 2)]
        day1.consumedMeals = [consumed1]

        let day2 = NutritionDay(dayKey: "2026-06-11", date: day2Date, planID: UUID(), planNameSnapshot: "Piano")
        let planned2 = PlannedMeal(name: "Cena")
        planned2.items = [PlannedFood(name: "Riso", quantity: 80, unit: "g", calories: 280, protein: 6, carbs: 60, fat: 1)]
        day2.plannedMeals = [planned2]
        let consumed2 = ConsumedMeal(name: "Cena", plannedMealID: planned2.id)
        consumed2.items = [ConsumedFood(name: "Riso", quantity: 70, unit: "g", calories: 250, protein: 5, carbs: 54, fat: 1)]
        let extra = ConsumedMeal(name: "Spuntino")
        extra.items = [ConsumedFood(name: "Mela", quantity: 1, unit: "pz", calories: 100, protein: 0.5, carbs: 24, fat: 0.3)]
        day2.consumedMeals = [consumed2, extra]

        let interval = AppCalendar.monthInterval(containing: day1Date)
        let summary = NutritionAnalytics.compute(days: [day1, day2], interval: interval)

        XCTAssertEqual(summary.recordedDayCount, 2)
        XCTAssertEqual(summary.total.calories, 770, accuracy: 0.001)
        XCTAssertEqual(summary.dailyAverage.calories, 385, accuracy: 0.001)
        XCTAssertEqual(summary.plannedMeals, 2)
        XCTAssertEqual(summary.plannedConsumed, 2)
        XCTAssertEqual(summary.unplannedMeals, 1)
        XCTAssertEqual(summary.adherenceFraction ?? 0, 1.0, accuracy: 0.0001)
        XCTAssertEqual(summary.daily.first?.plannedConsumedCount, 1)
        XCTAssertEqual(summary.daily.last?.recordedMealCount, 2)
        XCTAssertEqual(summary.weeklyAverages.count, 1)
        XCTAssertEqual(summary.weeklyAverages.first?.dayCount, 2)
        XCTAssertEqual(summary.weeklyAverages.first?.average.calories ?? 0, 385, accuracy: 0.001)
    }

    // MARK: Backup JSON

    @MainActor
    func testBackupEncodingRoundTrip() async throws {
        let day = try XCTUnwrap(AppCalendar.date(fromDayKey: "2026-06-10"))
        let plan = WorkoutPlan(name: "Upper")
        let exercise = WorkoutExercise(name: "Panca", muscleGroup: .petto, targetSets: 4, targetReps: 8, targetWeight: 60, restSeconds: 90, orderIndex: 0)
        plan.exercises = [exercise]
        let nutritionPlan = NutritionPlan(name: "Giornata tipo")
        let meal = MealTemplate(name: "Colazione", orderIndex: 0)
        meal.items = [FoodItem(name: "Yogurt", quantity: 170, unit: "g", calories: 100, protein: 10, carbs: 6, fat: 3, orderIndex: 0)]
        nutritionPlan.meals = [meal]
        let settings = UserSettings(dailyCalorieGoal: 2200, dailyProteinGoal: 140, dailyCarbGoal: 250, dailyFatGoal: 70)

        let snapshot = ExportSnapshot(
            generatedAt: day,
            settings: settings,
            workoutPlans: [plan],
            workoutSessions: [],
            calendarEvents: [CalendarEvent(date: day, kind: .scheduled, planID: plan.id, planNameSnapshot: plan.name)],
            nutritionPlans: [nutritionPlan],
            nutritionDays: [],
            healthWorkouts: []
        )

        let backup = ExportService.makeBackup(from: snapshot)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(backup)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(BackupFile.self, from: data)

        XCTAssertEqual(decoded.schemaVersion, BackupFile.currentSchemaVersion)
        XCTAssertEqual(decoded.workoutPlans.count, 1)
        XCTAssertEqual(decoded.workoutPlans.first?.exercises.first?.targetWeight, 60)
        XCTAssertEqual(decoded.nutritionPlans.first?.meals.first?.items.first?.calories, 100)
        XCTAssertEqual(decoded.calendarEvents.first?.kindRaw, CalendarEventKind.scheduled.rawValue)
        XCTAssertEqual(decoded.settings?.dailyCalorieGoal, 2200)

        let restoredPlan = try XCTUnwrap(decoded.workoutPlans.first?.makeModel())
        XCTAssertEqual(restoredPlan.exercises.count, 1)
        XCTAssertEqual(restoredPlan.sortedExercises.first?.targetReps, 8)
    }

    // MARK: Hardening 1.6.0

    func testCSVFormulaInjectionNeutralizedButNegativeNumberKept() {
        XCTAssertEqual(CSVExporter.sanitizedCell("=2+2"), "'=2+2")
        XCTAssertEqual(CSVExporter.sanitizedCell("+cmd"), "'+cmd")
        XCTAssertEqual(CSVExporter.sanitizedCell("-cmd"), "'-cmd")
        XCTAssertEqual(CSVExporter.sanitizedCell("@cmd"), "'@cmd")
        XCTAssertEqual(CSVExporter.sanitizedCell("\t=cmd"), "'\t=cmd")
        XCTAssertEqual(CSVExporter.sanitizedCell("-1,5"), "-1,5")
        XCTAssertEqual(CSVExporter.sanitizedCell("Pasta"), "Pasta")
    }

    @MainActor
    func testTrainingAdherenceIgnoresFutureScheduledEvents() async throws {
        let today = try XCTUnwrap(AppCalendar.date(fromDayKey: "2026-06-10"))
        let completed = CalendarEvent(date: today, kind: .completed, planNameSnapshot: "Upper")
        let future = CalendarEvent(date: AppCalendar.addingDays(7, to: today), kind: .scheduled, planNameSnapshot: "Lower")
        let summary = TrainingAnalytics.compute(
            sessions: [],
            events: [completed, future],
            healthWorkouts: [],
            interval: AppCalendar.monthInterval(containing: today),
            now: today
        )
        XCTAssertEqual(summary.adherenceFraction ?? 0, 1.0, accuracy: 0.0001)
        XCTAssertEqual(summary.dueEvents, 1)
    }

    @MainActor
    func testAssignPlanPreservesConsumedLinkByMealName() async throws {
        let schema = Schema([
            WorkoutPlan.self, WorkoutExercise.self, CalendarEvent.self, WorkoutSession.self,
            PerformedExercise.self, PerformedSet.self, NutritionPlan.self, MealTemplate.self,
            FoodItem.self, NutritionDay.self, PlannedMeal.self, PlannedFood.self,
            ConsumedMeal.self, ConsumedFood.self, UserSettings.self, HealthWorkout.self,
            HeartRateSample.self
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = container.mainContext
        let plan = NutritionPlan(name: "Piano")
        let meal = MealTemplate(name: "Pranzo", orderIndex: 0)
        meal.items = [FoodItem(name: "Pasta", quantity: 100, unit: "g", calories: 350, protein: 12, carbs: 70, fat: 1, orderIndex: 0)]
        plan.meals = [meal]
        context.insert(plan)
        try context.save()

        let date = try XCTUnwrap(AppCalendar.date(fromDayKey: "2026-06-10"))
        let day = try NutritionScheduler.assign(plan: plan, to: date, context: context)
        let planned = try XCTUnwrap(day.plannedMeals.first)
        _ = try NutritionScheduler.markConsumed(planned, context: context)
        let reassigned = try NutritionScheduler.assign(plan: plan, to: date, context: context)
        XCTAssertEqual(reassigned.consumedMeals.first?.plannedMealID, reassigned.plannedMeals.first?.id)
    }

    // MARK: Riconoscimento alimenti

    func testFoodRecognitionCatalogMatchesWebArchive() {
        XCTAssertEqual(FoodRecognitionService.catalogCount, 125)
        XCTAssertEqual(Set(FoodRecognitionService.catalog.map(\.id)).count, 125)
        XCTAssertTrue(FoodRecognitionService.catalog.allSatisfy {
            $0.defaultPortionGrams > 0 && $0.caloriesPer100g >= 0 && !$0.aliases.isEmpty
        })
    }

    func testFoodRecognitionUsesSpecificAliasesAndWordBoundaries() {
        let applePie = FoodRecognitionService.rank(observations: [
            .init(identifier: "apple_pie", confidence: 0.72),
            .init(identifier: "apple", confidence: 0.20)
        ])
        XCTAssertEqual(applePie.first?.id, "torta_mele")

        let pineapple = FoodRecognitionService.rank(observations: [
            .init(identifier: "pineapple", confidence: 0.66)
        ])
        XCTAssertEqual(pineapple.first?.id, "ananas")

        let eggplant = FoodRecognitionService.rank(observations: [
            .init(identifier: "eggplant", confidence: 0.61)
        ])
        XCTAssertEqual(eggplant.first?.id, "melanzana", "eggplant non deve essere scambiata per egg/uova")
    }

    func testFoodRecognitionAggregatesCropsAndRejectsGenericLabels() {
        let ranked = FoodRecognitionService.rank(observations: [
            .init(identifier: "spaghetti_carbonara", confidence: 0.34, cropWeight: 1.0),
            .init(identifier: "carbonara", confidence: 0.28, cropWeight: 0.9),
            .init(identifier: "pasta", confidence: 0.22, cropWeight: 0.78),
            .init(identifier: "food", confidence: 0.95, cropWeight: 1.0)
        ])
        XCTAssertEqual(ranked.first?.id, "spaghetti_carbonara")
        XCTAssertGreaterThan(ranked.first?.reliability ?? 0, 0.45)
        XCTAssertTrue(FoodRecognitionService.rank(observations: [
            .init(identifier: "food", confidence: 0.99),
            .init(identifier: "dish", confidence: 0.90)
        ]).isEmpty)
    }

    func testFoodRecognitionEstimateScalesPortionAndShowsUncertainty() throws {
        let pizza = try XCTUnwrap(FoodRecognitionService.catalog.first { $0.id == "pizza_margherita" })
        let estimate = pizza.estimate(grams: 320)
        XCTAssertEqual(estimate.calories, 864, accuracy: 0.001)
        XCTAssertEqual(estimate.protein, 35.2, accuracy: 0.001)
        XCTAssertLessThan(estimate.calorieRange.lowerBound, estimate.calories)
        XCTAssertGreaterThan(estimate.calorieRange.upperBound, estimate.calories)

        let draft = pizza.makeDraft(grams: 160)
        XCTAssertEqual(draft.quantity, 160)
        XCTAssertEqual(draft.calories, 432)
        XCTAssertTrue(draft.notes.contains("Stima da foto"))
    }
}
