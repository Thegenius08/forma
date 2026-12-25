import Foundation
import SwiftData

// MARK: - Valori nutrizionali

protocol MacroNutrientProviding {
    var calories: Double { get }
    var protein: Double { get }
    var carbs: Double { get }
    var fat: Double { get }
}

struct MacroTotals: Equatable, Hashable, Sendable {
    var calories: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0

    static let zero = MacroTotals()

    static func + (lhs: MacroTotals, rhs: MacroTotals) -> MacroTotals {
        MacroTotals(
            calories: lhs.calories + rhs.calories,
            protein: lhs.protein + rhs.protein,
            carbs: lhs.carbs + rhs.carbs,
            fat: lhs.fat + rhs.fat
        )
    }

    static func += (lhs: inout MacroTotals, rhs: MacroTotals) {
        lhs = lhs + rhs
    }

    func divided(by divisor: Double) -> MacroTotals {
        guard divisor > 0 else { return .zero }
        return MacroTotals(
            calories: calories / divisor,
            protein: protein / divisor,
            carbs: carbs / divisor,
            fat: fat / divisor
        )
    }
}

/// Restituisce `value` se positivo, altrimenti zero. Evita `max(...)` per non
/// incorrere in problemi di inferenza del parametro generico `T`.
@inline(__always)
private func nonNegative(_ value: Double) -> Double {
    value > 0 ? value : 0
}

extension Collection where Element: MacroNutrientProviding {
    var macroTotals: MacroTotals {
        reduce(.zero) { partial, item in
            partial + MacroTotals(
                calories: nonNegative(item.calories),
                protein: nonNegative(item.protein),
                carbs: nonNegative(item.carbs),
                fat: nonNegative(item.fat)
            )
        }
    }
}

// MARK: - Piani alimentari

@Model
final class NutritionPlan {
    var id: UUID = UUID()
    var name: String = ""
    var planDescription: String = ""
    var notes: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \MealTemplate.plan)
    var meals: [MealTemplate] = []

    init(
        id: UUID = UUID(),
        name: String,
        planDescription: String = "",
        notes: String = "",
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.planDescription = planDescription
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var sortedMeals: [MealTemplate] {
        meals.sorted {
            if $0.orderIndex == $1.orderIndex {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.orderIndex < $1.orderIndex
        }
    }

    var dailyTotals: MacroTotals {
        sortedMeals.reduce(.zero) { $0 + $1.items.macroTotals }
    }

    var foodCount: Int {
        meals.reduce(0) { $0 + $1.items.count }
    }

    func apply(_ draft: NutritionPlanDraft, context: ModelContext) {
        name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        planDescription = draft.planDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)

        let oldMeals = meals
        meals.removeAll()
        for old in oldMeals {
            context.delete(old)
        }

        for (index, mealDraft) in draft.meals.enumerated() {
            let meal = MealTemplate(
                id: mealDraft.id,
                name: mealDraft.name.trimmingCharacters(in: .whitespacesAndNewlines),
                notes: mealDraft.notes.trimmingCharacters(in: .whitespacesAndNewlines),
                orderIndex: index
            )
            meals.append(meal)
            for (foodIndex, foodDraft) in mealDraft.items.enumerated() {
                meal.items.append(foodDraft.makeFoodItem(orderIndex: foodIndex))
            }
        }
        updatedAt = Date()
    }

    func duplicate(in context: ModelContext) -> NutritionPlan {
        let copy = NutritionPlan(
            name: name.isEmpty ? "Piano senza nome (copia)" : "\(name) (copia)",
            planDescription: planDescription,
            notes: notes
        )
        context.insert(copy)
        for (mealIndex, sourceMeal) in sortedMeals.enumerated() {
            let meal = MealTemplate(
                name: sourceMeal.name,
                notes: sourceMeal.notes,
                orderIndex: mealIndex
            )
            copy.meals.append(meal)
            for (foodIndex, sourceFood) in sourceMeal.sortedItems.enumerated() {
                meal.items.append(
                    FoodItem(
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
        copy.updatedAt = Date()
        return copy
    }
}

@Model
final class MealTemplate {
    var id: UUID = UUID()
    var name: String = ""
    var notes: String = ""
    var orderIndex: Int = 0
    var plan: NutritionPlan? = nil

    @Relationship(deleteRule: .cascade, inverse: \FoodItem.meal)
    var items: [FoodItem] = []

    init(
        id: UUID = UUID(),
        name: String,
        notes: String = "",
        orderIndex: Int = 0
    ) {
        self.id = id
        self.name = name
        self.notes = notes
        self.orderIndex = orderIndex
    }

    var sortedItems: [FoodItem] {
        items.sorted {
            if $0.orderIndex == $1.orderIndex {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.orderIndex < $1.orderIndex
        }
    }

    var totals: MacroTotals { items.macroTotals }
}

@Model
final class FoodItem {
    var id: UUID = UUID()
    var name: String = ""
    var quantity: Double = 0
    var unit: String = "g"
    var calories: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var notes: String = ""
    var orderIndex: Int = 0
    var meal: MealTemplate? = nil

    init(
        id: UUID = UUID(),
        name: String,
        quantity: Double,
        unit: String,
        calories: Double,
        protein: Double,
        carbs: Double,
        fat: Double,
        notes: String = "",
        orderIndex: Int = 0
    ) {
        self.id = id
        self.name = name
        self.quantity = quantity
        self.unit = unit
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.notes = notes
        self.orderIndex = orderIndex
    }
}

extension FoodItem: MacroNutrientProviding {}

// MARK: - Giornata alimentare: previsto e consumato separati

@Model
final class NutritionDay {
    @Attribute(.unique) var dayKey: String = ""
    var date: Date = Date()
    var planID: UUID? = nil
    var planNameSnapshot: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \PlannedMeal.day)
    var plannedMeals: [PlannedMeal] = []

    @Relationship(deleteRule: .cascade, inverse: \ConsumedMeal.day)
    var consumedMeals: [ConsumedMeal] = []

    init(
        dayKey: String,
        date: Date,
        planID: UUID? = nil,
        planNameSnapshot: String = ""
    ) {
        self.dayKey = dayKey
        self.date = AppCalendar.startOfDay(date)
        self.planID = planID
        self.planNameSnapshot = planNameSnapshot
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var sortedPlannedMeals: [PlannedMeal] {
        plannedMeals.sorted {
            if $0.orderIndex == $1.orderIndex {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.orderIndex < $1.orderIndex
        }
    }

    var sortedConsumedMeals: [ConsumedMeal] {
        consumedMeals.sorted {
            if $0.orderIndex == $1.orderIndex {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.orderIndex < $1.orderIndex
        }
    }

    /// Pasti realmente registrati con almeno un alimento.
    var recordedConsumedMeals: [ConsumedMeal] {
        sortedConsumedMeals.filter { !$0.items.isEmpty }
    }

    var plannedTotals: MacroTotals {
        plannedMeals.reduce(.zero) { $0 + $1.items.macroTotals }
    }

    var consumedTotals: MacroTotals {
        consumedMeals.reduce(.zero) { $0 + $1.items.macroTotals }
    }

    var hasConsumedFood: Bool {
        !recordedConsumedMeals.isEmpty
    }

    func consumedMeal(for planned: PlannedMeal) -> ConsumedMeal? {
        consumedMeals.first { $0.plannedMealID == planned.id }
    }

    func isConsumed(_ planned: PlannedMeal) -> Bool {
        consumedMeal(for: planned) != nil
    }
}

@Model
final class PlannedMeal {
    var id: UUID = UUID()
    var name: String = ""
    var notes: String = ""
    var orderIndex: Int = 0
    var day: NutritionDay? = nil

    @Relationship(deleteRule: .cascade, inverse: \PlannedFood.meal)
    var items: [PlannedFood] = []

    init(
        id: UUID = UUID(),
        name: String,
        notes: String = "",
        orderIndex: Int = 0
    ) {
        self.id = id
        self.name = name
        self.notes = notes
        self.orderIndex = orderIndex
    }

    var sortedItems: [PlannedFood] {
        items.sorted {
            if $0.orderIndex == $1.orderIndex {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.orderIndex < $1.orderIndex
        }
    }

    var totals: MacroTotals { items.macroTotals }

    func apply(_ draft: MealDraft, context: ModelContext) {
        name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        removeAllItems(in: context)
        for (index, foodDraft) in draft.items.enumerated() {
            items.append(foodDraft.makePlannedFood(orderIndex: index))
        }
    }

    func removeAllItems(in context: ModelContext) {
        let oldItems = items
        items.removeAll()
        for old in oldItems {
            context.delete(old)
        }
    }
}

@Model
final class PlannedFood {
    var id: UUID = UUID()
    var name: String = ""
    var quantity: Double = 0
    var unit: String = "g"
    var calories: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var notes: String = ""
    var orderIndex: Int = 0
    var meal: PlannedMeal? = nil

    init(
        id: UUID = UUID(),
        name: String,
        quantity: Double,
        unit: String,
        calories: Double,
        protein: Double,
        carbs: Double,
        fat: Double,
        notes: String = "",
        orderIndex: Int = 0
    ) {
        self.id = id
        self.name = name
        self.quantity = quantity
        self.unit = unit
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.notes = notes
        self.orderIndex = orderIndex
    }
}

extension PlannedFood: MacroNutrientProviding {}

@Model
final class ConsumedMeal {
    var id: UUID = UUID()
    var name: String = ""
    var notes: String = ""
    var orderIndex: Int = 0
    var plannedMealID: UUID? = nil
    var consumedAt: Date = Date()
    var day: NutritionDay? = nil

    @Relationship(deleteRule: .cascade, inverse: \ConsumedFood.meal)
    var items: [ConsumedFood] = []

    init(
        id: UUID = UUID(),
        name: String,
        notes: String = "",
        orderIndex: Int = 0,
        plannedMealID: UUID? = nil,
        consumedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.notes = notes
        self.orderIndex = orderIndex
        self.plannedMealID = plannedMealID
        self.consumedAt = consumedAt
    }

    var sortedItems: [ConsumedFood] {
        items.sorted {
            if $0.orderIndex == $1.orderIndex {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.orderIndex < $1.orderIndex
        }
    }

    var totals: MacroTotals { items.macroTotals }

    func apply(_ draft: MealDraft, context: ModelContext) {
        name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        removeAllItems(in: context)
        for (index, foodDraft) in draft.items.enumerated() {
            items.append(foodDraft.makeConsumedFood(orderIndex: index))
        }
    }

    func removeAllItems(in context: ModelContext) {
        let oldItems = items
        items.removeAll()
        for old in oldItems {
            context.delete(old)
        }
    }
}

@Model
final class ConsumedFood {
    var id: UUID = UUID()
    var name: String = ""
    var quantity: Double = 0
    var unit: String = "g"
    var calories: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var notes: String = ""
    var orderIndex: Int = 0
    var meal: ConsumedMeal? = nil

    init(
        id: UUID = UUID(),
        name: String,
        quantity: Double,
        unit: String,
        calories: Double,
        protein: Double,
        carbs: Double,
        fat: Double,
        notes: String = "",
        orderIndex: Int = 0
    ) {
        self.id = id
        self.name = name
        self.quantity = quantity
        self.unit = unit
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.notes = notes
        self.orderIndex = orderIndex
    }
}

extension ConsumedFood: MacroNutrientProviding {}

// MARK: - Bozze modificabili

struct FoodDraft: Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var name: String = ""
    var quantity: Double = 0
    var unit: String = "g"
    var calories: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var notes: String = ""

    init() {}

    init(food: FoodItem) {
        id = food.id
        name = food.name
        quantity = food.quantity
        unit = food.unit
        calories = food.calories
        protein = food.protein
        carbs = food.carbs
        fat = food.fat
        notes = food.notes
    }

    init(planned: PlannedFood) {
        id = planned.id
        name = planned.name
        quantity = planned.quantity
        unit = planned.unit
        calories = planned.calories
        protein = planned.protein
        carbs = planned.carbs
        fat = planned.fat
        notes = planned.notes
    }

    init(consumed: ConsumedFood) {
        id = consumed.id
        name = consumed.name
        quantity = consumed.quantity
        unit = consumed.unit
        calories = consumed.calories
        protein = consumed.protein
        carbs = consumed.carbs
        fat = consumed.fat
        notes = consumed.notes
    }

    var validationMessage: String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Inserisci il nome dell'alimento."
        }
        if !quantity.isFinite || quantity <= 0 {
            return "La quantità deve essere maggiore di zero."
        }
        if unit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Inserisci un'unità di misura (ad esempio g, ml o pz)."
        }
        let values = [calories, protein, carbs, fat]
        if values.contains(where: { !$0.isFinite || $0 < 0 }) {
            return "I valori nutrizionali devono essere numeri non negativi."
        }
        return nil
    }

    var totals: MacroTotals {
        MacroTotals(calories: calories, protein: protein, carbs: carbs, fat: fat)
    }

    func makeFoodItem(orderIndex: Int) -> FoodItem {
        FoodItem(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            quantity: quantity,
            unit: unit.trimmingCharacters(in: .whitespacesAndNewlines),
            calories: nonNegative(calories),
            protein: nonNegative(protein),
            carbs: nonNegative(carbs),
            fat: nonNegative(fat),
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            orderIndex: orderIndex
        )
    }

    func makePlannedFood(orderIndex: Int) -> PlannedFood {
        PlannedFood(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            quantity: quantity,
            unit: unit.trimmingCharacters(in: .whitespacesAndNewlines),
            calories: nonNegative(calories),
            protein: nonNegative(protein),
            carbs: nonNegative(carbs),
            fat: nonNegative(fat),
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            orderIndex: orderIndex
        )
    }

    func makeConsumedFood(orderIndex: Int) -> ConsumedFood {
        ConsumedFood(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            quantity: quantity,
            unit: unit.trimmingCharacters(in: .whitespacesAndNewlines),
            calories: nonNegative(calories),
            protein: nonNegative(protein),
            carbs: nonNegative(carbs),
            fat: nonNegative(fat),
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            orderIndex: orderIndex
        )
    }
}

extension FoodDraft: MacroNutrientProviding {}

struct MealDraft: Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var name: String = ""
    var notes: String = ""
    var items: [FoodDraft] = []

    init(id: UUID = UUID(), name: String = "", notes: String = "", items: [FoodDraft] = []) {
        self.id = id
        self.name = name
        self.notes = notes
        self.items = items
    }

    init(meal: MealTemplate) {
        id = meal.id
        name = meal.name
        notes = meal.notes
        items = meal.sortedItems.map { FoodDraft(food: $0) }
    }

    init(planned: PlannedMeal) {
        id = planned.id
        name = planned.name
        notes = planned.notes
        items = planned.sortedItems.map { FoodDraft(planned: $0) }
    }

    init(consumed: ConsumedMeal) {
        id = consumed.id
        name = consumed.name
        notes = consumed.notes
        items = consumed.sortedItems.map { FoodDraft(consumed: $0) }
    }

    var totals: MacroTotals { items.macroTotals }

    var validationMessage: String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Inserisci un nome per il pasto."
        }
        for (index, item) in items.enumerated() {
            if let message = item.validationMessage {
                return "Alimento \(index + 1): \(message)"
            }
        }
        return nil
    }
}

struct NutritionPlanDraft: Equatable, Sendable {
    var name: String = ""
    var planDescription: String = ""
    var notes: String = ""
    var meals: [MealDraft] = []

    init() {}

    init(_ plan: NutritionPlan) {
        name = plan.name
        planDescription = plan.planDescription
        notes = plan.notes
        meals = plan.sortedMeals.map { MealDraft(meal: $0) }
    }

    var validationMessage: String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Inserisci un nome per il piano alimentare."
        }
        for (index, meal) in meals.enumerated() {
            if let message = meal.validationMessage {
                return "Pasto \(index + 1): \(message)"
            }
        }
        return nil
    }

    var dailyTotals: MacroTotals {
        meals.reduce(.zero) { $0 + $1.totals }
    }
}

// MARK: - Obiettivi e preferenze

@Model
final class UserSettings {
    @Attribute(.unique) var key: String = "singleton"
    var dailyCalorieGoal: Double = 0
    var dailyProteinGoal: Double = 0
    var dailyCarbGoal: Double = 0
    var dailyFatGoal: Double = 0
    var updatedAt: Date = Date()

    init(
        dailyCalorieGoal: Double = 0,
        dailyProteinGoal: Double = 0,
        dailyCarbGoal: Double = 0,
        dailyFatGoal: Double = 0
    ) {
        self.key = "singleton"
        self.dailyCalorieGoal = dailyCalorieGoal
        self.dailyProteinGoal = dailyProteinGoal
        self.dailyCarbGoal = dailyCarbGoal
        self.dailyFatGoal = dailyFatGoal
        self.updatedAt = Date()
    }

    var hasAnyGoal: Bool {
        dailyCalorieGoal > 0 || dailyProteinGoal > 0 || dailyCarbGoal > 0 || dailyFatGoal > 0
    }

    func calorieGoal(for totals: MacroTotals) -> Double { dailyCalorieGoal }
    func proteinGoal(for totals: MacroTotals) -> Double { dailyProteinGoal }
    func carbGoal(for totals: MacroTotals) -> Double { dailyCarbGoal }
    func fatGoal(for totals: MacroTotals) -> Double { dailyFatGoal }
}
