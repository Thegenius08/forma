import Foundation
import SwiftData

enum NutritionScheduleError: LocalizedError {
    case dayUnavailable
    case invalidState
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .dayUnavailable:
            "La giornata alimentare non è più disponibile."
        case .invalidState:
            "Questa operazione non è disponibile."
        case .saveFailed(let message):
            "Impossibile salvare le modifiche: \(message)"
        }
    }
}

@MainActor
enum NutritionScheduler {
    // MARK: Lettura

    static func fetchDays(context: ModelContext) throws -> [NutritionDay] {
        try context.fetch(FetchDescriptor<NutritionDay>())
    }

    static func findDay(date: Date, context: ModelContext) throws -> NutritionDay? {
        let key = AppCalendar.dayKey(date)
        return try fetchDays(context: context).first { $0.dayKey == key }
    }

    static func findDay(dayKey: String, context: ModelContext) throws -> NutritionDay? {
        try fetchDays(context: context).first { $0.dayKey == dayKey }
    }

    /// Recupera o crea (senza salvare) la giornata per la data indicata.
    static func ensureDay(date: Date, context: ModelContext) throws -> NutritionDay {
        let normalized = AppCalendar.startOfDay(date)
        let key = AppCalendar.dayKey(normalized)
        if let existing = try findDay(dayKey: key, context: context) {
            return existing
        }
        let day = NutritionDay(dayKey: key, date: normalized)
        context.insert(day)
        return day
    }

    // MARK: Assegnazione piani

    @discardableResult
    static func assign(plan: NutritionPlan, to date: Date, context: ModelContext) throws -> NutritionDay {
        let targetDay = AppCalendar.startOfDay(date)
        let day = try ensureDay(date: targetDay, context: context)
        day.date = targetDay
        day.planID = plan.id
        day.planNameSnapshot = plan.name

        let oldMeals = day.plannedMeals
        let oldNameByID = Dictionary(uniqueKeysWithValues: oldMeals.map { ($0.id, $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) })
        let linkedConsumed = day.consumedMeals.compactMap { consumed -> (ConsumedMeal, String)? in
            guard let plannedID = consumed.plannedMealID, let oldName = oldNameByID[plannedID] else { return nil }
            return (consumed, oldName)
        }
        for consumed in day.consumedMeals { consumed.plannedMealID = nil }
        day.plannedMeals.removeAll()
        for old in oldMeals {
            context.delete(old)
        }

        for (mealIndex, sourceMeal) in plan.sortedMeals.enumerated() {
            let plannedMeal = PlannedMeal(
                name: sourceMeal.name,
                notes: sourceMeal.notes,
                orderIndex: mealIndex
            )
            day.plannedMeals.append(plannedMeal)
            for (foodIndex, sourceFood) in sourceMeal.sortedItems.enumerated() {
                plannedMeal.items.append(
                    PlannedFood(
                        name: sourceFood.name,
                        quantity: sourceFood.quantity,
                        unit: sourceFood.unit,
                        calories: sourceFood.calories,
                        protein: sourceFood.protein,
                        carbs: sourceFood.carbs,
                        fat: sourceFood.fat,
                        notes: sourceFood.notes,
                        orderIndex: foodIndex
                    )
                )
            }
        }
        var usedNewIDs = Set<UUID>()
        for (consumed, oldName) in linkedConsumed {
            if let target = day.plannedMeals.first(where: {
                $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == oldName && !usedNewIDs.contains($0.id)
            }) {
                consumed.plannedMealID = target.id
                usedNewIDs.insert(target.id)
            }
        }
        day.updatedAt = Date()
        try save(context)
        return day
    }

    static func removePlan(from day: NutritionDay, context: ModelContext) throws {
        for consumed in day.consumedMeals { consumed.plannedMealID = nil }
        let oldMeals = day.plannedMeals
        day.plannedMeals.removeAll()
        for old in oldMeals {
            context.delete(old)
        }
        day.planID = nil
        day.planNameSnapshot = ""
        day.updatedAt = Date()
        try save(context)
    }

    // MARK: Pasti previsti

    @discardableResult
    static func addPlannedMeal(draft: MealDraft, to day: NutritionDay, context: ModelContext) throws -> PlannedMeal {
        let meal = PlannedMeal(
            name: draft.name.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: draft.notes.trimmingCharacters(in: .whitespacesAndNewlines),
            orderIndex: nextOrderIndex(day.plannedMeals.map(\.orderIndex))
        )
        day.plannedMeals.append(meal)
        meal.apply(draft, context: context)
        day.updatedAt = Date()
        try save(context)
        return meal
    }

    static func updatePlannedMeal(_ meal: PlannedMeal, draft: MealDraft, context: ModelContext) throws {
        meal.apply(draft, context: context)
        meal.day?.updatedAt = Date()
        try save(context)
    }

    static func deletePlannedMeal(_ meal: PlannedMeal, context: ModelContext) throws {
        guard let day = meal.day else {
            context.delete(meal)
            try save(context)
            return
        }
        for consumed in day.consumedMeals where consumed.plannedMealID == meal.id {
            consumed.plannedMealID = nil
        }
        day.plannedMeals.removeAll { $0.id == meal.id }
        context.delete(meal)
        reindexPlanned(day)
        day.updatedAt = Date()
        try save(context)
    }

    // MARK: Consumo dei pasti previsti

    /// Copia il pasto previsto in un pasto realmente consumato, separato dal previsto.
    @discardableResult
    static func markConsumed(_ planned: PlannedMeal, context: ModelContext) throws -> ConsumedMeal {
        guard let day = planned.day else { throw NutritionScheduleError.dayUnavailable }
        if let existing = day.consumedMeal(for: planned) {
            return existing
        }
        let consumed = ConsumedMeal(
            name: planned.name,
            notes: planned.notes,
            orderIndex: nextOrderIndex(day.consumedMeals.map(\.orderIndex)),
            plannedMealID: planned.id,
            consumedAt: Date()
        )
        day.consumedMeals.append(consumed)
        for (index, food) in planned.sortedItems.enumerated() {
            consumed.items.append(
                ConsumedFood(
                    name: food.name,
                    quantity: food.quantity,
                    unit: food.unit,
                    calories: food.calories,
                    protein: food.protein,
                    carbs: food.carbs,
                    fat: food.fat,
                    notes: food.notes,
                    orderIndex: index
                )
            )
        }
        day.updatedAt = Date()
        try save(context)
        return consumed
    }

    /// Elimina il pasto realmente consumato collegato al pasto previsto.
    static func undoConsumed(_ planned: PlannedMeal, context: ModelContext) throws {
        guard let day = planned.day else { throw NutritionScheduleError.dayUnavailable }
        let linked = day.consumedMeals.filter { $0.plannedMealID == planned.id }
        for meal in linked {
            day.consumedMeals.removeAll { $0.id == meal.id }
            context.delete(meal)
        }
        reindexConsumed(day)
        day.updatedAt = Date()
        try save(context)
    }

    // MARK: Pasti realmente consumati

    @discardableResult
    static func addConsumedMeal(
        draft: MealDraft,
        to day: NutritionDay,
        plannedMealID: UUID? = nil,
        context: ModelContext
    ) throws -> ConsumedMeal {
        let meal = ConsumedMeal(
            name: draft.name.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: draft.notes.trimmingCharacters(in: .whitespacesAndNewlines),
            orderIndex: nextOrderIndex(day.consumedMeals.map(\.orderIndex)),
            plannedMealID: plannedMealID,
            consumedAt: Date()
        )
        day.consumedMeals.append(meal)
        meal.apply(draft, context: context)
        day.updatedAt = Date()
        try save(context)
        return meal
    }

    static func updateConsumedMeal(_ meal: ConsumedMeal, draft: MealDraft, context: ModelContext) throws {
        meal.apply(draft, context: context)
        meal.day?.updatedAt = Date()
        try save(context)
    }

    static func deleteConsumedMeal(_ meal: ConsumedMeal, context: ModelContext) throws {
        guard let day = meal.day else {
            context.delete(meal)
            try save(context)
            return
        }
        day.consumedMeals.removeAll { $0.id == meal.id }
        context.delete(meal)
        reindexConsumed(day)
        day.updatedAt = Date()
        try save(context)
    }

    // MARK: Utilità

    private static func nextOrderIndex(_ existing: [Int]) -> Int {
        (existing.max() ?? -1) + 1
    }

    private static func reindexPlanned(_ day: NutritionDay) {
        for (index, meal) in day.sortedPlannedMeals.enumerated() {
            meal.orderIndex = index
        }
    }

    private static func reindexConsumed(_ day: NutritionDay) {
        for (index, meal) in day.sortedConsumedMeals.enumerated() {
            meal.orderIndex = index
        }
    }

    private static func save(_ context: ModelContext) throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw NutritionScheduleError.saveFailed(error.localizedDescription)
        }
    }
}
