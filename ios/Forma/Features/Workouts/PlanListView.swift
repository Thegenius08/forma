import Foundation
import SwiftUI
import SwiftData

struct PlanListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutPlan.updatedAt, order: .reverse) private var plans: [WorkoutPlan]

    @State private var showNewPlan = false
    @State private var planToDelete: WorkoutPlan?
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            if plans.isEmpty {
                ScrollView {
                    EmptyStateView(
                        symbol: "dumbbell.fill",
                        title: "Nessuna scheda di allenamento",
                        message: "Crea la tua prima scheda: aggiungi esercizi, serie, ripetizioni, carichi e tempi di recupero. Potrai programmarla nel calendario e registrare i valori realmente eseguiti.",
                        actionTitle: "Nuova scheda",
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
                                PlanDetailView(plan: plan)
                            } label: {
                                PlanCard(plan: plan)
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
                        Text("\(plans.count) \(plans.count == 1 ? "scheda" : "schede")")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(nil)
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
                    Label("Nuova scheda", systemImage: "plus")
                }
                .accessibilityLabel("Nuova scheda")
            }
        }
        .sheet(isPresented: $showNewPlan) {
            NavigationStack {
                PlanEditorView(plan: nil)
            }
        }
        .confirmationDialog(
            "Eliminare la scheda?",
            isPresented: deleteDialogBinding,
            titleVisibility: .visible,
            presenting: planToDelete
        ) { plan in
            Button("Elimina \"\(plan.name)\"", role: .destructive) {
                delete(plan)
            }
            Button("Annulla", role: .cancel) {}
        } message: { plan in
            Text("La scheda \"\(plan.name)\" e i suoi esercizi verranno eliminati. Gli allenamenti già programmati o registrati restano nel calendario e nello storico con il nome della scheda.")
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

    private func duplicate(_ plan: WorkoutPlan) {
        _ = plan.duplicate(in: modelContext)
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            errorMessage = "Impossibile duplicare la scheda: \(error.localizedDescription)"
        }
    }

    private func delete(_ plan: WorkoutPlan) {
        modelContext.delete(plan)
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            errorMessage = "Impossibile eliminare la scheda: \(error.localizedDescription)"
        }
    }
}

struct PlanCard: View {
    let plan: WorkoutPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                IconTile(symbol: "dumbbell.fill", tint: Theme.brand, size: 44)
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

            if plan.exercises.isEmpty {
                Label("Nessun esercizio inserito", systemImage: "exclamationmark.circle")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(plan.muscleGroups) { group in
                            TagChip(text: group.rawValue, color: Theme.color(for: group), symbol: Theme.symbol(for: group))
                        }
                    }
                }
            }

            HStack(spacing: 12) {
                Label("\(plan.exercises.count) \(plan.exercises.count == 1 ? "esercizio" : "esercizi")", systemImage: "list.bullet")
                Label("\(plan.totalTargetSets) serie", systemImage: "repeat")
                Spacer(minLength: 4)
                Text(Formatters.dateShort(plan.updatedAt))
                    .foregroundStyle(.tertiary)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
        }
        .cardStyle(padding: 14, cornerRadius: 22)
    }
}
