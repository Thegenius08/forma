import Foundation
import SwiftUI
import SwiftData

struct NutritionPlanDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let plan: NutritionPlan

    @State private var showEditor = false
    @State private var showAssign = false
    @State private var showDeleteConfirm = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                headerCard

                if !plan.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeader(title: "Note personali")
                        Text(plan.notes)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .cardStyle()
                }

                totalsCard
                mealsSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Piano alimentare")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showEditor = true
                    } label: {
                        Label("Modifica piano", systemImage: "pencil")
                    }
                    Button {
                        duplicate()
                    } label: {
                        Label("Duplica piano", systemImage: "plus.square.on.square")
                    }
                    Divider()
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("Elimina piano", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body.weight(.semibold))
                }
                .accessibilityLabel("Azioni piano alimentare")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            assignBar
        }
        .sheet(isPresented: $showEditor) {
            NavigationStack {
                NutritionPlanEditorView(plan: plan)
            }
        }
        .sheet(isPresented: $showAssign) {
            NavigationStack {
                AssignPlanSheet(plan: plan)
            }
        }
        .confirmationDialog("Eliminare il piano alimentare?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Elimina \"\(plan.name)\"", role: .destructive) {
                deletePlan()
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Le giornate già programmate mantengono i pasti previsti e i pasti consumati restano nello storico.")
        }
        .alert("Operazione non riuscita", isPresented: errorAlertBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "fork.knife")
                    .font(.title2.weight(.semibold))
                    .frame(width: 48, height: 48)
                    .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.name)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    if !plan.planDescription.isEmpty {
                        Text(plan.planDescription)
                            .font(.subheadline)
                            .opacity(0.9)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            HStack(spacing: 0) {
                headerStat(value: "\(plan.meals.count)", label: "Pasti")
                Rectangle().fill(Color.white.opacity(0.25)).frame(width: 1, height: 30)
                headerStat(value: "\(plan.foodCount)", label: "Alimenti")
                Rectangle().fill(Color.white.opacity(0.25)).frame(width: 1, height: 30)
                headerStat(value: Formatters.kcal(plan.dailyTotals.calories), label: "Calorie del piano")
            }
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.nutritionGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 8)
    }

    private func headerStat(value: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(label)
                .font(.caption2)
                .opacity(0.82)
        }
        .frame(maxWidth: .infinity)
    }

    private var totalsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(
                title: "Totali giornalieri del piano",
                subtitle: "Somma dei valori nutrizionali inseriti per tutti i pasti."
            )
            MacroSummaryStrip(totals: plan.dailyTotals)
            InfoBanner(
                text: "I valori sono calcolati esclusivamente sui dati inseriti manualmente. Questo piano è un promemoria personale e non costituisce una prescrizione medica o nutrizionale.",
                symbol: "info.circle.fill",
                tint: Theme.nutrition
            )
        }
        .cardStyle()
    }

    @ViewBuilder
    private var mealsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Pasti",
                subtitle: plan.meals.isEmpty ? "Il piano non contiene ancora pasti." : "Organizzati nell'ordine della giornata."
            )

            if plan.meals.isEmpty {
                EmptyStateView(
                    symbol: "fork.knife",
                    title: "Nessun pasto",
                    message: "Aggiungi colazione, spuntino, pranzo, merenda, cena o qualsiasi altro pasto tu voglia.",
                    actionTitle: "Aggiungi pasti",
                    action: { showEditor = true }
                )
                .cardStyle(padding: 8)
            } else {
                ForEach(plan.sortedMeals) { meal in
                    TemplateMealCard(meal: meal)
                }
            }
        }
    }

    private var assignBar: some View {
        VStack(spacing: 6) {
            Button {
                showAssign = true
            } label: {
                Label("Assegna a un giorno", systemImage: "calendar.badge.plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.nutrition)
            .controlSize(.large)
            .disabled(plan.meals.isEmpty)

            if plan.meals.isEmpty {
                Text("Aggiungi almeno un pasto per assegnare il piano a un giorno.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.bar)
    }

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { isPresented in
                if !isPresented { errorMessage = nil }
            }
        )
    }

    private func duplicate() {
        _ = plan.duplicate(in: modelContext)
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            errorMessage = "Impossibile duplicare il piano: \(error.localizedDescription)"
        }
    }

    private func deletePlan() {
        modelContext.delete(plan)
        do {
            try modelContext.save()
            dismiss()
        } catch {
            modelContext.rollback()
            errorMessage = "Impossibile eliminare il piano: \(error.localizedDescription)"
        }
    }
}

struct TemplateMealCard: View {
    let meal: MealTemplate

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(meal.name)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                Spacer(minLength: 4)
                Text(Formatters.kcal(meal.totals.calories))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.nutrition)
                    .monospacedDigit()
            }

            if !meal.notes.isEmpty {
                Text(meal.notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if meal.items.isEmpty {
                Text("Nessun alimento inserito in questo pasto.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(meal.sortedItems) { food in
                        TemplateFoodRow(food: food)
                    }
                }
            }
        }
        .cardStyle(padding: 14, cornerRadius: 20)
    }
}

struct TemplateFoodRow: View {
    let food: FoodItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(food.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Spacer(minLength: 4)
                Text(Formatters.kcal(food.calories))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
            }
            HStack(spacing: 6) {
                Text(Formatters.quantity(food.quantity, unit: food.unit))
                Text("·")
                Text("P \(Formatters.grams(food.protein))")
                Text("·")
                Text("C \(Formatters.grams(food.carbs))")
                Text("·")
                Text("G \(Formatters.grams(food.fat))")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            if !food.notes.isEmpty {
                Text(food.notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct AssignPlanSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var days: [NutritionDay]

    let plan: NutritionPlan

    @State private var date = AppCalendar.startOfDay(Date())
    @State private var errorMessage: String?

    private var existingDay: NutritionDay? {
        let key = AppCalendar.dayKey(date)
        return days.first { $0.dayKey == key }
    }

    private var willOverwrite: Bool {
        guard let existingDay else { return false }
        return !existingDay.plannedMeals.isEmpty || existingDay.planID != nil
    }

    var body: some View {
        Form {
            Section("Piano") {
                LabeledContent("Piano", value: plan.name)
                LabeledContent("Pasti", value: "\(plan.meals.count)")
                LabeledContent("Calorie giornaliere", value: Formatters.kcal(plan.dailyTotals.calories))
            }

            Section {
                DatePicker("Assegna a", selection: $date, displayedComponents: .date)
                if willOverwrite {
                    Label(
                        "Questo giorno ha già un piano o pasti previsti: verranno sostituiti. I pasti già consumati restano invariati.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.footnote)
                    .foregroundStyle(.orange)
                }
            } header: {
                Text("Giorno")
            } footer: {
                Text("Il piano viene copiato nella giornata: potrai modificare i pasti previsti senza cambiare il piano originale.")
            }

            Section {
                Button {
                    save()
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
                .disabled(plan.meals.isEmpty)
            } footer: {
                Text("Dopo l'assegnazione potrai segnare i pasti come consumati, modificare le quantità effettive e aggiungere alimenti realmente mangiati.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Assegna a un giorno")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Annulla") {
                    dismiss()
                }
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

    private func save() {
        do {
            _ = try NutritionScheduler.assign(plan: plan, to: date, context: modelContext)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
