import Foundation
import SwiftUI
import SwiftData

struct NutritionPlanEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let plan: NutritionPlan?

    @State private var draft: NutritionPlanDraft
    @State private var mealRequest: MealEditorRequest?
    @State private var errorMessage: String?

    private let presetMealNames = ["Colazione", "Spuntino", "Pranzo", "Merenda", "Cena"]

    init(plan: NutritionPlan?) {
        self.plan = plan
        if let plan {
            _draft = State(initialValue: NutritionPlanDraft(plan))
        } else {
            _draft = State(initialValue: NutritionPlanDraft())
        }
    }

    var body: some View {
        Form {
            Section("Dettagli") {
                TextField("Nome piano", text: $draft.name)
                    .textInputAutocapitalization(.sentences)
                TextField("Descrizione (facoltativa)", text: $draft.planDescription, axis: .vertical)
                    .lineLimit(2...5)
                TextField("Note personali (facoltative)", text: $draft.notes, axis: .vertical)
                    .lineLimit(2...6)
            }

            Section {
                if draft.meals.isEmpty {
                    Text("Nessun pasto inserito. Aggiungi colazione, spuntino, pranzo, merenda, cena o un pasto personalizzato.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(draft.meals.enumerated()), id: \.element.id) { index, meal in
                        Button {
                            mealRequest = MealEditorRequest(index: index, draft: meal)
                        } label: {
                            MealDraftRow(meal: meal)
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete(perform: deleteMeals)
                    .onMove(perform: moveMeals)
                }
            } header: {
                HStack {
                    Text("Pasti della giornata")
                    Spacer()
                    Text("\(draft.meals.count) · \(Formatters.kcal(draft.dailyTotals.calories))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            } footer: {
                if draft.meals.count > 0 {
                    Text("Tocca un pasto per modificarlo. Usa Modifica o trascina le maniglie per riordinare; scorri a sinistra per eliminare.")
                }
            }

            Section {
                Menu {
                    ForEach(presetMealNames, id: \.self) { name in
                        Button {
                            mealRequest = MealEditorRequest(index: nil, draft: MealDraft(name: name))
                        } label: {
                            Label(name, systemImage: presetSymbol(for: name))
                        }
                    }
                    Divider()
                    Button {
                        mealRequest = MealEditorRequest(index: nil, draft: MealDraft())
                    } label: {
                        Label("Altro pasto", systemImage: "plus")
                    }
                } label: {
                    Label("Aggiungi pasto", systemImage: "plus.circle.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.nutrition)
                }
            } footer: {
                if !draft.meals.isEmpty {
                    Text("Totale giornata: \(Formatters.kcal(draft.dailyTotals.calories)) · Proteine \(Formatters.grams(draft.dailyTotals.protein)) · Carboidrati \(Formatters.grams(draft.dailyTotals.carbs)) · Grassi \(Formatters.grams(draft.dailyTotals.fat))")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.ambientBackground)
        .navigationTitle(plan == nil ? "Nuovo piano" : "Modifica piano")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Annulla") {
                    dismiss()
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if draft.meals.count > 1 {
                    EditButton()
                }
                Button("Salva") {
                    save()
                }
                .fontWeight(.semibold)
            }
        }
        .sheet(item: $mealRequest) { request in
            NavigationStack {
                MealEditorView(initial: request.draft) { saved in
                    if let index = request.index, draft.meals.indices.contains(index) {
                        draft.meals[index] = saved
                    } else {
                        draft.meals.append(saved)
                    }
                }
            }
        }
        .alert("Controlla i dati", isPresented: errorAlertBinding) {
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

    private func presetSymbol(for name: String) -> String {
        switch name {
        case "Colazione": "sunrise.fill"
        case "Spuntino": "carrot"
        case "Pranzo": "sun.max.fill"
        case "Merenda": "cup.and.saucer.fill"
        case "Cena": "moon.stars.fill"
        default: "fork.knife"
        }
    }

    private func deleteMeals(at offsets: IndexSet) {
        draft.meals.remove(atOffsets: offsets)
    }

    private func moveMeals(from source: IndexSet, to destination: Int) {
        draft.meals.move(fromOffsets: source, toOffset: destination)
    }

    private func save() {
        if let message = draft.validationMessage {
            errorMessage = message
            return
        }
        do {
            let target: NutritionPlan
            if let plan {
                target = plan
            } else {
                target = NutritionPlan(name: draft.name)
                modelContext.insert(target)
            }
            target.apply(draft, context: modelContext)
            try modelContext.save()
            dismiss()
        } catch {
            modelContext.rollback()
            errorMessage = "Impossibile salvare il piano: \(error.localizedDescription)"
        }
    }
}

struct MealDraftRow: View {
    let meal: MealDraft

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            IconTile(symbol: "fork.knife", tint: Theme.nutrition, size: 34)

            VStack(alignment: .leading, spacing: 4) {
                Text(meal.name.isEmpty ? "Pasto senza nome" : meal.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text("\(meal.items.count) \(meal.items.count == 1 ? "alimento" : "alimenti") · P \(Formatters.grams(meal.totals.protein)) · C \(Formatters.grams(meal.totals.carbs)) · G \(Formatters.grams(meal.totals.fat))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 4) {
                Text(Formatters.kcal(meal.totals.calories))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.nutrition)
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
