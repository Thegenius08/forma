import Foundation
import SwiftData

// MARK: - Opzioni di esportazione

enum ExportFormat: String, CaseIterable, Identifiable, Hashable, Sendable {
    case pdf
    case csv
    case json

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pdf: "PDF"
        case .csv: "CSV"
        case .json: "JSON"
        }
    }

    var symbolName: String {
        switch self {
        case .pdf: "doc.richtext.fill"
        case .csv: "tablecells.fill"
        case .json: "curlybraces.square.fill"
        }
    }

    var subtitle: String {
        switch self {
        case .pdf: "Report impaginato con riepiloghi, tabelle e grafici"
        case .csv: "Tabelle leggibili con Excel, Numbers e altri fogli di calcolo"
        case .json: "Copia completa dei dati, reimportabile nell'app"
        }
    }
}

enum ExportContent: String, CaseIterable, Identifiable, Hashable, Sendable {
    case complete
    case workoutPlans
    case workoutHistory
    case healthWorkouts
    case nutritionPlans
    case nutritionHistory
    case statistics

    var id: String { rawValue }

    var title: String {
        switch self {
        case .complete: "Report completo"
        case .workoutPlans: "Schede di allenamento"
        case .workoutHistory: "Storico allenamenti"
        case .healthWorkouts: "Dati Apple Watch"
        case .nutritionPlans: "Piani alimentari"
        case .nutritionHistory: "Storico alimentazione"
        case .statistics: "Statistiche"
        }
    }

    var symbolName: String {
        switch self {
        case .complete: "doc.on.doc.fill"
        case .workoutPlans: "dumbbell.fill"
        case .workoutHistory: "clock.arrow.circlepath"
        case .healthWorkouts: "applewatch"
        case .nutritionPlans: "fork.knife"
        case .nutritionHistory: "carrot"
        case .statistics: "chart.xyaxis.line"
        }
    }

    var summary: String {
        switch self {
        case .complete: "Tutte le sezioni: schede, storico, Apple Watch, alimentazione e statistiche."
        case .workoutPlans: "Schede con esercizi, serie, ripetizioni, carichi, recuperi e note."
        case .workoutHistory: "Sessioni completate con serie eseguite, carichi, volume, durata e note."
        case .healthWorkouts: "Allenamenti importati da Apple Salute con origine e dati registrati."
        case .nutritionPlans: "Piani alimentari con pasti, alimenti e valori nutrizionali inseriti."
        case .nutritionHistory: "Pasti realmente consumati e giornate registrate."
        case .statistics: "Statistiche complessive di allenamento, esercizi e alimentazione."
        }
    }
}

// MARK: - Backup JSON

struct BackupFile: Codable, Sendable {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let app: String
    let exportedAt: Date
    let settings: SettingsDTO?
    let workoutPlans: [WorkoutPlanDTO]
    let workoutSessions: [WorkoutSessionDTO]
    let calendarEvents: [CalendarEventDTO]
    let nutritionPlans: [NutritionPlanDTO]
    let nutritionDays: [NutritionDayDTO]
    let healthWorkouts: [HealthWorkoutDTO]
}

struct SettingsDTO: Codable, Sendable {
    let dailyCalorieGoal: Double
    let dailyProteinGoal: Double
    let dailyCarbGoal: Double
    let dailyFatGoal: Double
    let updatedAt: Date

    init(_ model: UserSettings) {
        dailyCalorieGoal = model.dailyCalorieGoal
        dailyProteinGoal = model.dailyProteinGoal
        dailyCarbGoal = model.dailyCarbGoal
        dailyFatGoal = model.dailyFatGoal
        updatedAt = model.updatedAt
    }

    func makeModel() -> UserSettings {
        let model = UserSettings(
            dailyCalorieGoal: max(0, dailyCalorieGoal),
            dailyProteinGoal: max(0, dailyProteinGoal),
            dailyCarbGoal: max(0, dailyCarbGoal),
            dailyFatGoal: max(0, dailyFatGoal)
        )
        model.updatedAt = updatedAt
        return model
    }
}

struct WorkoutPlanDTO: Codable, Sendable {
    let id: UUID
    let name: String
    let planDescription: String
    let notes: String
    let createdAt: Date
    let updatedAt: Date
    let exercises: [WorkoutExerciseDTO]

    init(_ model: WorkoutPlan) {
        id = model.id
        name = model.name
        planDescription = model.planDescription
        notes = model.notes
        createdAt = model.createdAt
        updatedAt = model.updatedAt
        exercises = model.sortedExercises.map(WorkoutExerciseDTO.init)
    }

    func makeModel() -> WorkoutPlan {
        let model = WorkoutPlan(
            id: id,
            name: name,
            planDescription: planDescription,
            notes: notes,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
        model.exercises = exercises.map { $0.makeModel() }
        return model
    }
}

struct WorkoutExerciseDTO: Codable, Sendable {
    let id: UUID
    let name: String
    let exerciseDescription: String
    let muscleGroupRaw: String
    let targetSets: Int
    let targetReps: Int
    let targetWeight: Double
    let restSeconds: Int
    let notes: String
    let orderIndex: Int

    init(_ model: WorkoutExercise) {
        id = model.id
        name = model.name
        exerciseDescription = model.exerciseDescription
        muscleGroupRaw = model.muscleGroupRaw
        targetSets = model.targetSets
        targetReps = model.targetReps
        targetWeight = model.targetWeight
        restSeconds = model.restSeconds
        notes = model.notes
        orderIndex = model.orderIndex
    }

    func makeModel() -> WorkoutExercise {
        let model = WorkoutExercise(
            id: id,
            name: name,
            exerciseDescription: exerciseDescription,
            muscleGroup: MuscleGroup(rawValue: muscleGroupRaw) ?? .altro,
            targetSets: targetSets,
            targetReps: targetReps,
            targetWeight: targetWeight,
            restSeconds: restSeconds,
            notes: notes,
            orderIndex: orderIndex
        )
        return model
    }
}

struct WorkoutSessionDTO: Codable, Sendable {
    let id: UUID
    let planID: UUID?
    let planNameSnapshot: String
    let eventID: UUID?
    let startDate: Date
    let completedAt: Date?
    let notes: String
    let exercises: [PerformedExerciseDTO]

    init(_ model: WorkoutSession) {
        id = model.id
        planID = model.planID
        planNameSnapshot = model.planNameSnapshot
        eventID = model.eventID
        startDate = model.startDate
        completedAt = model.completedAt
        notes = model.notes
        exercises = model.sortedExercises.map(PerformedExerciseDTO.init)
    }

    func makeModel() -> WorkoutSession {
        let model = WorkoutSession(
            id: id,
            planID: planID,
            planNameSnapshot: planNameSnapshot,
            eventID: eventID,
            startDate: startDate,
            completedAt: completedAt,
            notes: notes
        )
        model.exercises = exercises.map { $0.makeModel() }
        return model
    }
}

struct PerformedExerciseDTO: Codable, Sendable {
    let id: UUID
    let name: String
    let muscleGroupRaw: String
    let exerciseDescription: String
    let notes: String
    let restSeconds: Int
    let targetSets: Int
    let targetReps: Int
    let targetWeight: Double
    let orderIndex: Int
    let isCompleted: Bool
    let sets: [PerformedSetDTO]

    init(_ model: PerformedExercise) {
        id = model.id
        name = model.name
        muscleGroupRaw = model.muscleGroupRaw
        exerciseDescription = model.exerciseDescription
        notes = model.notes
        restSeconds = model.restSeconds
        targetSets = model.targetSets
        targetReps = model.targetReps
        targetWeight = model.targetWeight
        orderIndex = model.orderIndex
        isCompleted = model.isCompleted
        sets = model.sortedSets.map(PerformedSetDTO.init)
    }

    func makeModel() -> PerformedExercise {
        let model = PerformedExercise(
            id: id,
            name: name,
            muscleGroup: MuscleGroup(rawValue: muscleGroupRaw) ?? .altro,
            exerciseDescription: exerciseDescription,
            notes: notes,
            restSeconds: restSeconds,
            targetSets: targetSets,
            targetReps: targetReps,
            targetWeight: targetWeight,
            orderIndex: orderIndex,
            isCompleted: isCompleted
        )
        model.sets = sets.map { $0.makeModel() }
        return model
    }
}

struct PerformedSetDTO: Codable, Sendable {
    let id: UUID
    let setNumber: Int
    let reps: Int
    let weight: Double
    let isCompleted: Bool

    init(_ model: PerformedSet) {
        id = model.id
        setNumber = model.setNumber
        reps = model.reps
        weight = model.weight
        isCompleted = model.isCompleted
    }

    func makeModel() -> PerformedSet {
        PerformedSet(id: id, setNumber: setNumber, reps: reps, weight: weight, isCompleted: isCompleted)
    }
}

struct CalendarEventDTO: Codable, Sendable {
    let id: UUID
    let date: Date
    let time: Date?
    let kindRaw: String
    let planID: UUID?
    let planNameSnapshot: String
    let sessionID: UUID?
    let notes: String
    let createdAt: Date
    let updatedAt: Date

    init(_ model: CalendarEvent) {
        id = model.id
        date = model.date
        time = model.time
        kindRaw = model.kindRaw
        planID = model.planID
        planNameSnapshot = model.planNameSnapshot
        sessionID = model.sessionID
        notes = model.notes
        createdAt = model.createdAt
        updatedAt = model.updatedAt
    }

    func makeModel() -> CalendarEvent {
        CalendarEvent(
            id: id,
            date: date,
            time: time,
            kind: CalendarEventKind(rawValue: kindRaw) ?? .scheduled,
            planID: planID,
            planNameSnapshot: planNameSnapshot,
            sessionID: sessionID,
            notes: notes,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

struct NutritionPlanDTO: Codable, Sendable {
    let id: UUID
    let name: String
    let planDescription: String
    let notes: String
    let createdAt: Date
    let updatedAt: Date
    let meals: [MealTemplateDTO]

    init(_ model: NutritionPlan) {
        id = model.id
        name = model.name
        planDescription = model.planDescription
        notes = model.notes
        createdAt = model.createdAt
        updatedAt = model.updatedAt
        meals = model.sortedMeals.map(MealTemplateDTO.init)
    }

    func makeModel() -> NutritionPlan {
        let model = NutritionPlan(
            id: id,
            name: name,
            planDescription: planDescription,
            notes: notes,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
        model.meals = meals.map { $0.makeModel() }
        return model
    }
}

struct MealTemplateDTO: Codable, Sendable {
    let id: UUID
    let name: String
    let notes: String
    let orderIndex: Int
    let items: [FoodItemDTO]

    init(_ model: MealTemplate) {
        id = model.id
        name = model.name
        notes = model.notes
        orderIndex = model.orderIndex
        items = model.sortedItems.map(FoodItemDTO.init)
    }

    func makeModel() -> MealTemplate {
        let model = MealTemplate(id: id, name: name, notes: notes, orderIndex: orderIndex)
        model.items = items.map { $0.makeModel() }
        return model
    }
}

struct FoodItemDTO: Codable, Sendable {
    let id: UUID
    let name: String
    let quantity: Double
    let unit: String
    let calories: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    let notes: String
    let orderIndex: Int

    init(_ model: FoodItem) {
        id = model.id
        name = model.name
        quantity = model.quantity
        unit = model.unit
        calories = model.calories
        protein = model.protein
        carbs = model.carbs
        fat = model.fat
        notes = model.notes
        orderIndex = model.orderIndex
    }

    func makeModel() -> FoodItem {
        FoodItem(
            id: id,
            name: name,
            quantity: quantity,
            unit: unit,
            calories: calories,
            protein: protein,
            carbs: carbs,
            fat: fat,
            notes: notes,
            orderIndex: orderIndex
        )
    }
}

struct NutritionDayDTO: Codable, Sendable {
    let dayKey: String
    let date: Date
    let planID: UUID?
    let planNameSnapshot: String
    let createdAt: Date
    let updatedAt: Date
    let plannedMeals: [PlannedMealDTO]
    let consumedMeals: [ConsumedMealDTO]

    init(_ model: NutritionDay) {
        dayKey = model.dayKey
        date = model.date
        planID = model.planID
        planNameSnapshot = model.planNameSnapshot
        createdAt = model.createdAt
        updatedAt = model.updatedAt
        plannedMeals = model.sortedPlannedMeals.map(PlannedMealDTO.init)
        consumedMeals = model.sortedConsumedMeals.map(ConsumedMealDTO.init)
    }

    func makeModel() -> NutritionDay {
        let model = NutritionDay(
            dayKey: dayKey,
            date: date,
            planID: planID,
            planNameSnapshot: planNameSnapshot
        )
        model.createdAt = createdAt
        model.updatedAt = updatedAt
        model.plannedMeals = plannedMeals.map { $0.makeModel() }
        model.consumedMeals = consumedMeals.map { $0.makeModel() }
        return model
    }
}

struct PlannedMealDTO: Codable, Sendable {
    let id: UUID
    let name: String
    let notes: String
    let orderIndex: Int
    let items: [PlannedFoodDTO]

    init(_ model: PlannedMeal) {
        id = model.id
        name = model.name
        notes = model.notes
        orderIndex = model.orderIndex
        items = model.sortedItems.map(PlannedFoodDTO.init)
    }

    func makeModel() -> PlannedMeal {
        let model = PlannedMeal(id: id, name: name, notes: notes, orderIndex: orderIndex)
        model.items = items.map { $0.makeModel() }
        return model
    }
}

struct PlannedFoodDTO: Codable, Sendable {
    let id: UUID
    let name: String
    let quantity: Double
    let unit: String
    let calories: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    let notes: String
    let orderIndex: Int

    init(_ model: PlannedFood) {
        id = model.id
        name = model.name
        quantity = model.quantity
        unit = model.unit
        calories = model.calories
        protein = model.protein
        carbs = model.carbs
        fat = model.fat
        notes = model.notes
        orderIndex = model.orderIndex
    }

    func makeModel() -> PlannedFood {
        PlannedFood(
            id: id,
            name: name,
            quantity: quantity,
            unit: unit,
            calories: calories,
            protein: protein,
            carbs: carbs,
            fat: fat,
            notes: notes,
            orderIndex: orderIndex
        )
    }
}

struct ConsumedMealDTO: Codable, Sendable {
    let id: UUID
    let name: String
    let notes: String
    let orderIndex: Int
    let plannedMealID: UUID?
    let consumedAt: Date
    let items: [ConsumedFoodDTO]

    init(_ model: ConsumedMeal) {
        id = model.id
        name = model.name
        notes = model.notes
        orderIndex = model.orderIndex
        plannedMealID = model.plannedMealID
        consumedAt = model.consumedAt
        items = model.sortedItems.map(ConsumedFoodDTO.init)
    }

    func makeModel() -> ConsumedMeal {
        let model = ConsumedMeal(
            id: id,
            name: name,
            notes: notes,
            orderIndex: orderIndex,
            plannedMealID: plannedMealID,
            consumedAt: consumedAt
        )
        model.items = items.map { $0.makeModel() }
        return model
    }
}

struct ConsumedFoodDTO: Codable, Sendable {
    let id: UUID
    let name: String
    let quantity: Double
    let unit: String
    let calories: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    let notes: String
    let orderIndex: Int

    init(_ model: ConsumedFood) {
        id = model.id
        name = model.name
        quantity = model.quantity
        unit = model.unit
        calories = model.calories
        protein = model.protein
        carbs = model.carbs
        fat = model.fat
        notes = model.notes
        orderIndex = model.orderIndex
    }

    func makeModel() -> ConsumedFood {
        ConsumedFood(
            id: id,
            name: name,
            quantity: quantity,
            unit: unit,
            calories: calories,
            protein: protein,
            carbs: carbs,
            fat: fat,
            notes: notes,
            orderIndex: orderIndex
        )
    }
}

struct HealthWorkoutDTO: Codable, Sendable {
    let healthKitUUID: String
    let activityTypeRaw: Int
    let activityName: String
    let symbolName: String
    let startDate: Date
    let endDate: Date
    let durationSeconds: Double
    let activeEnergyKcal: Double?
    let distanceMeters: Double?
    let distanceTypeName: String?
    let averageHeartRate: Double?
    let maxHeartRate: Double?
    let sourceName: String
    let sourceBundleID: String
    let deviceName: String?
    let importedAt: Date
    let heartRateSamples: [HeartRateSampleDTO]

    init(_ model: HealthWorkout) {
        healthKitUUID = model.healthKitUUID
        activityTypeRaw = model.activityTypeRaw
        activityName = model.activityName
        symbolName = model.symbolName
        startDate = model.startDate
        endDate = model.endDate
        durationSeconds = model.durationSeconds
        activeEnergyKcal = model.activeEnergyKcal
        distanceMeters = model.distanceMeters
        distanceTypeName = model.distanceTypeName
        averageHeartRate = model.averageHeartRate
        maxHeartRate = model.maxHeartRate
        sourceName = model.sourceName
        sourceBundleID = model.sourceBundleID
        deviceName = model.deviceName
        importedAt = model.importedAt
        heartRateSamples = model.sortedHeartRateSamples.map(HeartRateSampleDTO.init)
    }

    func makeModel() -> HealthWorkout {
        let model = HealthWorkout(
            healthKitUUID: healthKitUUID,
            activityTypeRaw: activityTypeRaw,
            activityName: activityName,
            symbolName: symbolName,
            startDate: startDate,
            endDate: endDate,
            durationSeconds: durationSeconds,
            activeEnergyKcal: activeEnergyKcal,
            distanceMeters: distanceMeters,
            distanceTypeName: distanceTypeName,
            averageHeartRate: averageHeartRate,
            maxHeartRate: maxHeartRate,
            sourceName: sourceName,
            sourceBundleID: sourceBundleID,
            deviceName: deviceName,
            importedAt: importedAt
        )
        model.heartRateSamples = heartRateSamples.map { $0.makeModel() }
        return model
    }
}

struct HeartRateSampleDTO: Codable, Sendable {
    let id: UUID
    let timestamp: Date
    let bpm: Double

    init(_ model: HeartRateSample) {
        id = model.id
        timestamp = model.timestamp
        bpm = model.bpm
    }

    func makeModel() -> HeartRateSample {
        HeartRateSample(id: id, timestamp: timestamp, bpm: bpm)
    }
}
