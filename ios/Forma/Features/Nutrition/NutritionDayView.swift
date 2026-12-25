import Foundation
import SwiftUI
import SwiftData

private enum NutritionDaySheet: Identifiable {
    case assignPlan
    case addPlanned
    case editPlanned(PlannedMeal)
    case addConsumed
    case editConsumed(ConsumedMeal)

    var id: String {
        switch self {
        case .assignPlan: "assign"
        case .addPlanned: "addPlanned"
        case .editPlanned(let meal): "editPlanned-\(meal.id.uuidString)"
        case .addConsumed: "addConsumed"
        case .editConsumed(let meal): "editConsumed-\(meal.id.uuidString)"
        }
    }
}

private enum NutritionDayConfirmation: Identifiable {
    case undoConsumed(PlannedMeal)
    case deletePlanned(PlannedMeal)
    case deleteConsumed(ConsumedMeal)
    case removePlan

    var id: String {
        switch self {
        case .undoConsumed(let meal): "undo-\(meal.id.uuidString)"
        case .deletePlanned(let meal): "deletePlanned-\(meal.id.uuidString)"
        case .deleteConsumed(let meal): "deleteConsumed-\(meal.id.uuidString)"
        case .removePlan: "removePlan"
        }
    }
}

struct NutritionDayView: View {
    @Environment(\.modelContext) private var modelContext

    let date: Date
    @Query private var days: [NutritionDay]
    @Query private var settingsList: [UserSettings]

    @State private var sheet: NutritionDaySheet?
    @State private var confirmation: NutritionDayConfirmation?
    @State private var errorMessage: String?

    init(date: Date) {
        let normalized = AppCalendar.startOfDay(date)
        self.date = normalized
        let key = AppCalendar.dayKey(normalized)
        _days = Query(filter: #Predicate<NutritionDay> { $0.dayKey == key })
    }

    private var day: NutritionDay? { days.first }
    private var settings: UserSettings? { settingsList.first }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                summaryCard
                plannedSection
                consumedSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Giornata alimentare")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        sheet = .assignPlan
                    } label: {
                        Label(day?.planID == nil ? "Assegna piano" : "Cambia piano", systemImage: "calendar.badge.plus")
                    }
                    if day?.planID != nil || !(day?.plannedMeals.isEmpty ?? true) {
                        Divider()
                        Button(role: .destructive) {
                            confirmation = .removePlan
                        } label: {
                            Label("Rimuovi piano e pasti previsti", systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body.weight(.semibold))
                }
                .accessibilityLabel("Azioni giornata")
            }
        }
        .sheet(item: $sheet) { destination in
            switch destination {
            case .assignPlan:
                NavigationStack {
                    AssignPlanPickerSheet(date: date, existingDay: day)
                }
            case .addPlanned:
                NavigationStack {
                    PlannedMealSheet(day: day, date: date, meal: nil)
                }
            case .editPlanned(let meal):
                NavigationStack {
                    PlannedMealSheet(day: day, date: date, meal: meal)
                }
            case .addConsumed:
                NavigationStack {
                    ConsumedMealSheet(day: day, date: date, meal: nil)
                }
            case .editConsumed(let meal):
                NavigationStack {
                    ConsumedMealSheet(day: day, date: date, meal: meal)
                }
            }
        }
        .confirmationDialog(
            confirmationTitle,
            isPresented: confirmationBinding,
            titleVisibility: .visible,
            presenting: confirmation
        ) { action in
            switch action {
            case .undoConsumed(let meal):
                Button("Segna come non consumato", role: .destructive) {
                    undoConsumed(meal)
                }
                Button("Annulla", role: .cancel) {}
            case .deletePlanned(let meal):
                Button("Elimina pasto previsto", role: .destructive) {
                    deletePlanned(meal)
                }
                Button("Annulla", role: .cancel) {}
            case .deleteConsumed(let meal):
                Button("Elimina pasto consumato", role: .destructive) {
                    deleteConsumed(meal)
                }
                Button("Annulla", role: .cancel) {}
            case .removePlan:
                Button("Rimuovi piano e pasti previsti", role: .destructive) {
                    removePlan()
                }
                Button("Annulla", role: .cancel) {}
            }
        } message: { action in
            Text(confirmationMessage(for: action))
        }
        .alert("Operazione non riuscita", isPresented: errorAlertBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Riepilogo

    private var summaryCard: some View {
        let consumedTotals = day?.consumedTotals ?? .zero
        let plannedTotals = day?.plannedTotals ?? .zero
        let planName = planNameText

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(Formatters.weekdayDate(date))
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(AppCalendar.calendar.component(.year, from: date))\(AppCalendar.isSameDay(date, Date()) ? " · Oggi" : "")")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                IconTile(symbol: "fork.knife", tint: Theme.nutrition, size: 44)
            }

            HStack(spacing: 10) {
                Image(systemName: "text.book.closed.fill")
                    .foregroundStyle(Theme.nutrition)
                    .frame(width: 30, height: 30)
                    .background(Theme.nutrition.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Piano alimentare")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(planName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                }
                Spacer(minLength: 4)
                Button(day?.planID == nil ? "Assegna" : "Cambia") {
                    sheet = .assignPlan
                }
                .font(.footnote.weight(.bold))
                .buttonStyle(.bordered)
                .tint(Theme.nutrition)
                .controlSize(.small)
            }
            .padding(10)
            .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Previsto")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(Formatters.kcal(plannedTotals.calories))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                }
                Spacer(minLength: 4)
                Image(systemName: "arrow.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Consumato")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(Formatters.kcal(consumedTotals.calories))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(Theme.nutrition)
                        .monospacedDigit()
                }
            }
            .padding(12)
            .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            if let settings, settings.hasAnyGoal {
                Divider().overlay(Theme.separator)
                MacroProgressList(totals: consumedTotals, settings: settings, showsCalories: true)
            } else {
                HStack(spacing: 8) {
                    Text("Obiettivi giornalieri non impostati.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    NavigationLink("Imposta obiettivi") {
                        GoalsSettingsView()
                    }
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.nutrition)
                }
            }
        }
        .cardStyle()
    }

    private var planNameText: String {
        guard let day else { return "Nessun piano assegnato" }
        if !day.planNameSnapshot.isEmpty {
            return day.planNameSnapshot
        }
        if !day.plannedMeals.isEmpty {
            return "Pasti previsti manualmente"
        }
        return "Nessun piano assegnato"
    }

    // MARK: Pasti previsti

    private var plannedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                SectionHeader(
                    title: "Pasti previsti",
                    subtitle: "Copia del piano per questo giorno. Puoi modificarli senza cambiare il piano originale."
                )
                Button {
                    sheet = .addPlanned
                } label: {
                    Label("Aggiungi", systemImage: "plus")
                        .font(.footnote.weight(.bold))
                }
                .buttonStyle(.bordered)
                .tint(Theme.nutrition)
                .controlSize(.small)
            }

            if let day, !day.plannedMeals.isEmpty {
                ForEach(day.sortedPlannedMeals) { meal in
                    PlannedMealCard(
                        meal: meal,
                        isConsumed: day.isConsumed(meal),
                        onConsume: { consume(meal) },
                        onUndo: { confirmation = .undoConsumed(meal) },
                        onEdit: { sheet = .editPlanned(meal) },
                        onDelete: { confirmation = .deletePlanned(meal) }
                    )
                }
            } else {
                Text("Nessun pasto previsto per questo giorno. Assegna un piano o aggiungi un pasto manualmente.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardStyle(padding: 14, cornerRadius: 20)
            }
        }
    }

    // MARK: Pasti consumati

    private var consumedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                SectionHeader(
                    title: "Pasti consumati",
                    subtitle: "Ciò che hai realmente mangiato, separato dai pasti previsti."
                )
                Button {
                    sheet = .addConsumed
                } label: {
                    Label("Aggiungi", systemImage: "plus")
                        .font(.footnote.weight(.bold))
                }
                .buttonStyle(.bordered)
                .tint(Theme.completed)
                .controlSize(.small)
            }

            if let day, !day.consumedMeals.isEmpty {
                ForEach(day.sortedConsumedMeals) { meal in
                    ConsumedMealCard(
                        meal: meal,
                        isFromPlan: day.plannedMeals.contains { $0.id == meal.plannedMealID },
                        onEdit: { sheet = .editConsumed(meal) },
                        onDelete: { confirmation = .deleteConsumed(meal) }
                    )
                }
            } else {
                Text("Nessun pasto consumato registrato. Segna un pasto previsto come consumato oppure aggiungi ciò che hai mangiato realmente.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardStyle(padding: 14, cornerRadius: 20)
            }
        }
    }

    // MARK: Conferme

    private var confirmationTitle: String {
        switch confirmation {
        case .undoConsumed: "Segnare il pasto come non consumato?"
        case .deletePlanned: "Eliminare il pasto previsto?"
        case .deleteConsumed: "Eliminare il pasto consumato?"
        case .removePlan: "Rimuovere piano e pasti previsti?"
        case .none: ""
        }
    }

    private func confirmationMessage(for action: NutritionDayConfirmation) -> String {
        switch action {
        case .undoConsumed:
            "Il pasto realmente consumato collegato verrà eliminato. Il pasto previsto resterà disponibile."
        case .deletePlanned:
            "Il pasto previsto verrà rimosso dalla giornata. Gli eventuali pasti consumati collegati restano registrati."
        case .deleteConsumed:
            "Il pasto realmente consumato e i suoi alimenti verranno eliminati dallo storico alimentare."
        case .removePlan:
            "I pasti previsti e il collegamento al piano verranno rimossi da questa giornata. I pasti già consumati restano invariati."
        }
    }

    private var confirmationBinding: Binding<Bool> {
        Binding(
            get: { confirmation != nil },
            set: { isPresented in
                if !isPresented { confirmation = nil }
            }
        )
    }

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { isPresented in
                if !isPresented { errorMessage = nil }
            }
        )
    }

    // MARK: Azioni

    private func consume(_ meal: PlannedMeal) {
        do {
            _ = try NutritionScheduler.markConsumed(meal, context: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func undoConsumed(_ meal: PlannedMeal) {
        do {
            try NutritionScheduler.undoConsumed(meal, context: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deletePlanned(_ meal: PlannedMeal) {
        do {
            try NutritionScheduler.deletePlannedMeal(meal, context: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteConsumed(_ meal: ConsumedMeal) {
        do {
            try NutritionScheduler.deleteConsumedMeal(meal, context: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func removePlan() {
        guard let day else { return }
        do {
            try NutritionScheduler.removePlan(from: day, context: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Schede pasto

struct PlannedMealCard: View {
    let meal: PlannedMeal
    let isConsumed: Bool
    let onConsume: () -> Void
    let onUndo: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(meal.name)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(meal.items.count) \(meal.items.count == 1 ? "alimento" : "alimenti") · P \(Formatters.grams(meal.totals.protein)) · C \(Formatters.grams(meal.totals.carbs)) · G \(Formatters.grams(meal.totals.fat))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 5) {
                    Text(Formatters.kcal(meal.totals.calories))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(Theme.nutrition)
                        .monospacedDigit()
                    if isConsumed {
                        TagChip(text: "Consumato", color: Theme.completed, symbol: "checkmark.circle.fill")
                    } else {
                        TagChip(text: "Previsto", color: Theme.scheduled, symbol: "calendar")
                    }
                }
            }

            if !meal.notes.isEmpty {
                Text(meal.notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if meal.items.isEmpty {
                Text("Nessun alimento previsto in questo pasto.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 6) {
                    ForEach(meal.sortedItems) { food in
                        PlannedFoodRow(food: food)
                    }
                }
            }

            Divider().overlay(Theme.separator)

            HStack(spacing: 8) {
                if isConsumed {
                    Button(action: onUndo) {
                        Label("Segna non consumato", systemImage: "arrow.uturn.backward")
                            .font(.footnote.weight(.bold))
                    }
                    .buttonStyle(.bordered)
                    .tint(Theme.skipped)
                    .controlSize(.small)
                } else {
                    Button(action: onConsume) {
                        Label("Segna consumato", systemImage: "checkmark.circle.fill")
                            .font(.footnote.weight(.bold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.completed)
                    .controlSize(.small)
                }

                Spacer(minLength: 4)

                Menu {
                    Button(action: onEdit) {
                        Label("Modifica pasto previsto", systemImage: "pencil")
                    }
                    Button(role: .destructive, action: onDelete) {
                        Label("Elimina pasto previsto", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body.weight(.semibold))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Azioni pasto previsto \(meal.name)")
            }
        }
        .cardStyle(padding: 14, cornerRadius: 20)
    }
}

struct ConsumedMealCard: View {
    let meal: ConsumedMeal
    let isFromPlan: Bool
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(meal.name)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(meal.items.count) \(meal.items.count == 1 ? "alimento" : "alimenti") · P \(Formatters.grams(meal.totals.protein)) · C \(Formatters.grams(meal.totals.carbs)) · G \(Formatters.grams(meal.totals.fat))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 5) {
                    Text(Formatters.kcal(meal.totals.calories))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(Theme.completed)
                        .monospacedDigit()
                    TagChip(
                        text: isFromPlan ? "Da piano" : "Extra",
                        color: isFromPlan ? Theme.completed : Theme.progress,
                        symbol: isFromPlan ? "checkmark.circle.fill" : "plus.circle.fill"
                    )
                }
            }

            if !meal.notes.isEmpty {
                Text(meal.notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if meal.items.isEmpty {
                Text("Nessun alimento registrato in questo pasto.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 6) {
                    ForEach(meal.sortedItems) { food in
                        ConsumedFoodRow(food: food)
                    }
                }
            }

            Divider().overlay(Theme.separator)

            HStack(spacing: 8) {
                Button(action: onEdit) {
                    Label("Modifica consumato", systemImage: "pencil")
                        .font(.footnote.weight(.bold))
                }
                .buttonStyle(.bordered)
                .tint(Theme.nutrition)
                .controlSize(.small)

                Spacer(minLength: 4)

                Menu {
                    Button(role: .destructive, action: onDelete) {
                        Label("Elimina pasto consumato", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body.weight(.semibold))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Azioni pasto consumato \(meal.name)")
            }
        }
        .cardStyle(padding: 14, cornerRadius: 20)
    }
}

struct PlannedFoodRow: View {
    let food: PlannedFood

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(food.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Spacer(minLength: 4)
                Text(Formatters.kcal(food.calories))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
            }
            Text("\(Formatters.quantity(food.quantity, unit: food.unit)) · P \(Formatters.grams(food.protein)) · C \(Formatters.grams(food.carbs)) · G \(Formatters.grams(food.fat))")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !food.notes.isEmpty {
                Text(food.notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct ConsumedFoodRow: View {
    let food: ConsumedFood

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(food.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Spacer(minLength: 4)
                Text(Formatters.kcal(food.calories))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
            }
            Text("\(Formatters.quantity(food.quantity, unit: food.unit)) · P \(Formatters.grams(food.protein)) · C \(Formatters.grams(food.carbs)) · G \(Formatters.grams(food.fat))")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !food.notes.isEmpty {
                Text(food.notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Schede di modifica

struct PlannedMealSheet: View {
    @Environment(\.modelContext) private var modelContext

    let day: NutritionDay?
    let date: Date
    let meal: PlannedMeal?

    var body: some View {
        MealEditorView(
            initial: meal.map { MealDraft(planned: $0) } ?? MealDraft(),
            navigationTitle: meal == nil ? "Nuovo pasto previsto" : "Modifica pasto previsto"
        ) { draft in
            if let meal {
                try NutritionScheduler.updatePlannedMeal(meal, draft: draft, context: modelContext)
            } else {
                let targetDay: NutritionDay
                if let day {
                    targetDay = day
                } else {
                    targetDay = try NutritionScheduler.ensureDay(date: date, context: modelContext)
                }
                _ = try NutritionScheduler.addPlannedMeal(draft: draft, to: targetDay, context: modelContext)
            }
        }
    }
}

struct ConsumedMealSheet: View {
    @Environment(\.modelContext) private var modelContext

    let day: NutritionDay?
    let date: Date
    let meal: ConsumedMeal?

    var body: some View {
        MealEditorView(
            initial: meal.map { MealDraft(consumed: $0) } ?? MealDraft(),
            navigationTitle: meal == nil ? "Nuovo pasto consumato" : "Modifica pasto consumato"
        ) { draft in
            if let meal {
                try NutritionScheduler.updateConsumedMeal(meal, draft: draft, context: modelContext)
            } else {
                let targetDay: NutritionDay
                if let day {
                    targetDay = day
                } else {
                    targetDay = try NutritionScheduler.ensureDay(date: date, context: modelContext)
                }
                _ = try NutritionScheduler.addConsumedMeal(draft: draft, to: targetDay, context: modelContext)
            }
        }
    }
}

struct AssignPlanPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \NutritionPlan.name) private var plans: [NutritionPlan]

    let date: Date
    let existingDay: NutritionDay?

    @State private var selectedPlanID: UUID?
    @State private var errorMessage: String?

    init(date: Date, existingDay: NutritionDay?) {
        let normalized = AppCalendar.startOfDay(date)
        self.date = normalized
        self.existingDay = existingDay
        _selectedPlanID = State(initialValue: existingDay?.planID)
    }

    private var selectedPlan: NutritionPlan? {
        guard let selectedPlanID else { return nil }
        return plans.first { $0.id == selectedPlanID }
    }

    private var willOverwrite: Bool {
        guard let existingDay else { return false }
        return !existingDay.plannedMeals.isEmpty || existingDay.planID != nil
    }

    var body: some View {
        Form {
            Section("Giorno") {
                LabeledContent("Data", value: Formatters.dateLong(date))
            }

            Section {
                if plans.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Nessun piano disponibile", systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.orange)
                        Text("Crea prima un piano alimentare nella sezione Piani, poi torna qui per assegnarlo a questo giorno.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Picker("Piano", selection: $selectedPlanID) {
                        if selectedPlanID == nil {
                            Text("Seleziona un piano").tag(UUID?.none)
                        }
                        ForEach(plans) { plan in
                            Text(plan.name).tag(Optional(plan.id))
                        }
                    }
                    if let selectedPlan {
                        LabeledContent("Pasti", value: "\(selectedPlan.meals.count)")
                        LabeledContent("Calorie giornaliere", value: Formatters.kcal(selectedPlan.dailyTotals.calories))
                        if selectedPlan.meals.isEmpty {
                            Text("Questo piano non contiene pasti. Aggiungine almeno uno dalla sezione Piani.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }
            } header: {
                Text("Piano alimentare")
            }

            if willOverwrite {
                Section {
                    Label(
                        "Questo giorno ha già un piano o pasti previsti: verranno sostituiti. I pasti già consumati restano invariati.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.footnote)
                    .foregroundStyle(.orange)
                }
            }

            Section {
                Button {
                    assign()
                } label: {
                    Label("Assegna piano", systemImage: "calendar.badge.plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.nutrition)
                .controlSize(.large)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .disabled(selectedPlan == nil || (selectedPlan?.meals.isEmpty ?? true))
            } footer: {
                Text("Il piano viene copiato nella giornata: potrai modificarne i pasti previsti senza modificare il piano originale. I valori nutrizionali restano quelli inseriti manualmente nei piani.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle(existingDay?.planID == nil ? "Assegna piano" : "Cambia piano")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Annulla") {
                    dismiss()
                }
            }
        }
        .onAppear {
            if selectedPlanID == nil || !plans.contains(where: { $0.id == selectedPlanID }) {
                selectedPlanID = plans.first(where: { !$0.meals.isEmpty })?.id ?? plans.first?.id
            }
        }
        .alert("Operazione non riuscita", isPresented: errorAlertBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { isPresented in
                if !isPresented { errorMessage = nil }
            }
        )
    }

    private func assign() {
        guard let selectedPlan else {
            errorMessage = plans.isEmpty
                ? "Crea prima un piano alimentare nella sezione Piani."
                : "Seleziona un piano alimentare."
            return
        }
        do {
            _ = try NutritionScheduler.assign(plan: selectedPlan, to: date, context: modelContext)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
