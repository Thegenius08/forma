import Foundation
import SwiftUI
import SwiftData

struct NutritionPlanListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \NutritionPlan.updatedAt, order: .reverse) private var plans: [NutritionPlan]

    @State private var showNewPlan = false
    @State private var planToDelete: NutritionPlan?
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            if plans.isEmpty {
                ScrollView {
                    EmptyStateView(
                        symbol: "fork.knife",
                        title: "Nessun piano alimentare",
                        message: "Crea i tuoi piani personalizzati con pasti e alimenti. I valori nutrizionali sono quelli che inserisci manualmente: Forma non utilizza banche dati esterne e non inventa valori.",
                        actionTitle: "Nuovo piano",
                        action: { showNewPlan = true }
                    )
                    .cardStyle(padding: 8)
                    .padding(16)
                }
            } else {
                List {
                    Section {
                        ForEach(plans) { plan in
                            NavigationLink {
                                NutritionPlanDetailView(plan: plan)
                            } label: {
                                NutritionPlanCard(plan: plan)
                            }
                            .buttonStyle(.plain)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    planToDelete = plan
                                } label: {
                                    Label("Elimina", systemImage: "trash")
                                }
                                Button {
                                    duplicate(plan)
                                } label: {
                                    Label("Duplica", systemImage: "plus.square.on.square")
                                }
                                .tint(Theme.progress)
                            }
                        }
                    } header: {
                        Text("\(plans.count) \(plans.count == 1 ? "piano" : "piani")")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(nil)
                    } footer: {
                        Text("I piani sono promemoria personali e non costituiscono prescrizioni mediche o nutrizionali.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Theme.background)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showNewPlan = true
                } label: {
                    Label("Nuovo piano", systemImage: "plus")
                }
                .accessibilityLabel("Nuovo piano")
            }
        }
        .sheet(isPresented: $showNewPlan) {
            NavigationStack {
                NutritionPlanEditorView(plan: nil)
            }
        }
        .confirmationDialog(
            "Eliminare il piano alimentare?",
            isPresented: deleteDialogBinding,
            titleVisibility: .visible,
            presenting: planToDelete
        ) { plan in
            Button("Elimina \"\(plan.name)\"", role: .destructive) {
                delete(plan)
            }
            Button("Annulla", role: .cancel) {}
        } message: { plan in
            Text("Il piano \"\(plan.name)\" verrà eliminato. Le giornate già programmate mantengono i pasti previsti e i pasti consumati restano nello storico.")
        }
        .alert("Operazione non riuscita", isPresented: errorAlertBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var deleteDialogBinding: Binding<Bool> {
        Binding(
            get: { planToDelete != nil },
            set: { isPresented in
                if !isPresented { planToDelete = nil }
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

    private func duplicate(_ plan: NutritionPlan) {
        _ = plan.duplicate(in: modelContext)
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            errorMessage = "Impossibile duplicare il piano: \(error.localizedDescription)"
        }
    }

    private func delete(_ plan: NutritionPlan) {
        modelContext.delete(plan)
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            errorMessage = "Impossibile eliminare il piano: \(error.localizedDescription)"
        }
    }
}

struct NutritionPlanCard: View {
    let plan: NutritionPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                IconTile(symbol: "fork.knife", tint: Theme.nutrition, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(plan.name)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    if !plan.planDescription.isEmpty {
                        Text(plan.planDescription)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }

            if plan.meals.isEmpty {
                Label("Nessun pasto inserito", systemImage: "exclamationmark.circle")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            } else {
                MacroSummaryStrip(totals: plan.dailyTotals)
                HStack(spacing: 12) {
                    Label("\(plan.meals.count) \(plan.meals.count == 1 ? "pasto" : "pasti")", systemImage: "fork.knife")
                    Label("\(plan.foodCount) \(plan.foodCount == 1 ? "alimento" : "alimenti")", systemImage: "carrot")
                    Spacer(minLength: 4)
                    Text(Formatters.dateShort(plan.updatedAt))
                        .foregroundStyle(.tertiary)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            }
        }
        .cardStyle(padding: 14, cornerRadius: 22)
    }
}
