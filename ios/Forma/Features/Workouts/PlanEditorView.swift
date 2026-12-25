import Foundation
import SwiftUI
import SwiftData

struct ExerciseEditorRequest: Identifiable {
    let id = UUID()
    let index: Int?
    let draft: ExerciseDraft
}

struct PlanEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let plan: WorkoutPlan?
    @State private var draft: WorkoutPlanDraft
    @State private var exerciseRequest: ExerciseEditorRequest?
    @State private var errorMessage: String?

    init(plan: WorkoutPlan?) {
        self.plan = plan
        if let plan {
            _draft = State(initialValue: WorkoutPlanDraft(plan))
        } else {
            _draft = State(initialValue: WorkoutPlanDraft())
        }
    }

    var body: some View {
        Form {
            Section("Dettagli") {
                TextField("Nome scheda", text: $draft.name)
                    .textInputAutocapitalization(.sentences)
                TextField("Descrizione (facoltativa)", text: $draft.planDescription, axis: .vertical)
                    .lineLimit(2...5)
                TextField("Note personali (facoltative)", text: $draft.notes, axis: .vertical)
                    .lineLimit(2...6)
            }

            Section {
                if draft.exercises.isEmpty {
                    Text("Nessun esercizio inserito. Aggiungi il primo esercizio per iniziare a costruire la scheda.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(draft.exercises.enumerated()), id: \.element.id) { index, exercise in
                        Button {
                            exerciseRequest = ExerciseEditorRequest(index: index, draft: exercise)
                        } label: {
                            ExerciseDraftRow(exercise: exercise, number: index + 1)
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete(perform: deleteExercises)
                    .onMove(perform: moveExercises)
                }
            } header: {
                HStack {
                    Text("Esercizi")
                    Spacer()
                    Text("\(draft.exercises.count) · \(draft.totalSets) serie")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            } footer: {
                if draft.exercises.count > 0 {
                    Text("Tocca un esercizio per modificarlo. Usa Modifica o trascina le maniglie per riordinare; scorri a sinistra per eliminare.")
                }
            }

            Section {
                Button {
                    exerciseRequest = ExerciseEditorRequest(index: nil, draft: ExerciseDraft())
                } label: {
                    Label("Aggiungi esercizio", systemImage: "plus.circle.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.brand)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.ambientBackground)
        .navigationTitle(plan == nil ? "Nuova scheda" : "Modifica scheda")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Annulla") {
                    dismiss()
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if draft.exercises.count > 1 {
                    EditButton()
                }
                Button("Salva") {
                    save()
                }
                .fontWeight(.semibold)
            }
        }
        .sheet(item: $exerciseRequest) { request in
            NavigationStack {
                ExerciseEditorView(initial: request.draft) { saved in
                    if let index = request.index, draft.exercises.indices.contains(index) {
                        draft.exercises[index] = saved
                    } else {
                        draft.exercises.append(saved)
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

    private func deleteExercises(at offsets: IndexSet) {
        draft.exercises.remove(atOffsets: offsets)
    }

    private func moveExercises(from source: IndexSet, to destination: Int) {
        draft.exercises.move(fromOffsets: source, toOffset: destination)
    }

    private func save() {
        if let message = draft.validationMessage {
            errorMessage = message
            return
        }

        do {
            let target: WorkoutPlan
            if let plan {
                target = plan
            } else {
                target = WorkoutPlan(name: draft.name)
                modelContext.insert(target)
            }
            target.apply(draft, context: modelContext)
            try modelContext.save()
            dismiss()
        } catch {
            modelContext.rollback()
            errorMessage = "Impossibile salvare la scheda: \(error.localizedDescription)"
        }
    }
}

struct ExerciseDraftRow: View {
    let exercise: ExerciseDraft
    let number: Int

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.brand)
                .frame(width: 26, height: 26)
                .background(Theme.brand.opacity(0.12), in: Circle())

            VStack(alignment: .leading, spacing: 5) {
                Text(exercise.name.isEmpty ? "Esercizio senza nome" : exercise.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text("\(exercise.targetSets) × \(exercise.targetReps) · \(exercise.targetWeight > 0 ? Formatters.kg(exercise.targetWeight) : "Corpo libero") · recupero \(Formatters.rest(exercise.restSeconds))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                TagChip(
                    text: exercise.muscleGroup.rawValue,
                    color: Theme.color(for: exercise.muscleGroup),
                    symbol: Theme.symbol(for: exercise.muscleGroup)
                )
            }

            Spacer(minLength: 4)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tertiary)
                .padding(.top, 6)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
