import Foundation
import SwiftUI

struct ExerciseEditorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var draft: ExerciseDraft
    @State private var errorMessage: String?
    let onSave: (ExerciseDraft) -> Void

    init(initial: ExerciseDraft, onSave: @escaping (ExerciseDraft) -> Void) {
        _draft = State(initialValue: initial)
        self.onSave = onSave
    }

    var body: some View {
        Form {
            Section("Esercizio") {
                TextField("Nome esercizio", text: $draft.name)
                    .textInputAutocapitalization(.sentences)
                Picker("Gruppo muscolare", selection: $draft.muscleGroup) {
                    ForEach(MuscleGroup.allCases) { group in
                        Label(group.rawValue, systemImage: Theme.symbol(for: group)).tag(group)
                    }
                }
                TextField("Descrizione (facoltativa)", text: $draft.exerciseDescription, axis: .vertical)
                    .lineLimit(2...4)
            }

            Section {
                Stepper(value: $draft.targetSets, in: 1...20) {
                    HStack {
                        Text("Serie")
                        Spacer()
                        Text("\(draft.targetSets)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                Stepper(value: $draft.targetReps, in: 1...200) {
                    HStack {
                        Text("Ripetizioni")
                        Spacer()
                        Text("\(draft.targetReps)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                LabeledContent("Peso") {
                    HStack(spacing: 4) {
                        TextField("0", value: $draft.targetWeight, format: .number.precision(.fractionLength(0...2)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .frame(maxWidth: 90)
                            .accessibilityLabel("Peso in chilogrammi")
                        Text("kg")
                            .foregroundStyle(.secondary)
                    }
                }
                Stepper(value: $draft.restSeconds, in: 0...600, step: 15) {
                    HStack {
                        Text("Recupero")
                        Spacer()
                        Text(Formatters.rest(draft.restSeconds))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Obiettivo")
            } footer: {
                Text("Il peso è facoltativo: imposta 0 kg per gli esercizi a corpo libero. Il recupero è il tempo di pausa tra una serie e la successiva.")
            }

            Section("Note personali") {
                TextField("Note sull'esecuzione (facoltative)", text: $draft.notes, axis: .vertical)
                    .lineLimit(2...6)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.ambientBackground)
        .navigationTitle("Esercizio")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Annulla") {
                    dismiss()
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Salva") {
                    save()
                }
                .fontWeight(.semibold)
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

    private func save() {
        var cleaned = draft
        cleaned.name = cleaned.name.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.exerciseDescription = cleaned.exerciseDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.notes = cleaned.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.targetWeight < 0 {
            cleaned.targetWeight = 0
        }
        if let message = cleaned.validationMessage {
            errorMessage = message
            return
        }
        onSave(cleaned)
        dismiss()
    }
}
