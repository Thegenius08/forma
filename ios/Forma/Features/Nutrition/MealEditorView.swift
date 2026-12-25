import Foundation
import SwiftUI

struct MealEditorRequest: Identifiable {
    let id = UUID()
    let index: Int?
    let draft: MealDraft
}

struct FoodEditorRequest: Identifiable {
    let id = UUID()
    let index: Int?
    let draft: FoodDraft
}

struct MealEditorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var draft: MealDraft
    @State private var foodRequest: FoodEditorRequest?
    @State private var errorMessage: String?
    let navigationTitle: String
    let onSave: (MealDraft) throws -> Void

    init(initial: MealDraft, navigationTitle: String = "Pasto", onSave: @escaping (MealDraft) throws -> Void) {
        _draft = State(initialValue: initial)
        self.navigationTitle = navigationTitle
        self.onSave = onSave
    }

    var body: some View {
        Form {
            Section("Pasto") {
                TextField("Nome del pasto", text: $draft.name)
                    .textInputAutocapitalization(.sentences)
                TextField("Note del pasto (facoltative)", text: $draft.notes, axis: .vertical)
                    .lineLimit(2...4)
            }

            Section {
                if draft.items.isEmpty {
                    Text("Nessun alimento inserito. Aggiungi gli alimenti con quantità e valori nutrizionali.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(draft.items.enumerated()), id: \.element.id) { index, item in
                        Button {
                            foodRequest = FoodEditorRequest(index: index, draft: item)
                        } label: {
                            FoodDraftRow(item: item)
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete(perform: deleteItems)
                    .onMove(perform: moveItems)
                }
            } header: {
                HStack {
                    Text("Alimenti")
                    Spacer()
                    Text("\(draft.items.count) · \(Formatters.kcal(draft.totals.calories))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            } footer: {
                if !draft.items.isEmpty {
                    Text("Tocca un alimento per modificarlo. Usa Modifica o trascina le maniglie per riordinare; scorri a sinistra per eliminare.")
                }
            }

            Section {
                Button {
                    foodRequest = FoodEditorRequest(index: nil, draft: FoodDraft())
                } label: {
                    Label("Aggiungi alimento", systemImage: "plus.circle.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.nutrition)
                }
            } footer: {
                if !draft.items.isEmpty {
                    Text("Totale pasto: \(Formatters.kcal(draft.totals.calories)) · Proteine \(Formatters.grams(draft.totals.protein)) · Carboidrati \(Formatters.grams(draft.totals.carbs)) · Grassi \(Formatters.grams(draft.totals.fat))")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Annulla") {
                    dismiss()
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if draft.items.count > 1 {
                    EditButton()
                }
                Button("Salva") {
                    save()
                }
                .fontWeight(.semibold)
            }
        }
        .sheet(item: $foodRequest) { request in
            NavigationStack {
                FoodEditorView(initial: request.draft) { saved in
                    if let index = request.index, draft.items.indices.contains(index) {
                        draft.items[index] = saved
                    } else {
                        draft.items.append(saved)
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

    private func deleteItems(at offsets: IndexSet) {
        draft.items.remove(atOffsets: offsets)
    }

    private func moveItems(from source: IndexSet, to destination: Int) {
        draft.items.move(fromOffsets: source, toOffset: destination)
    }

    private func save() {
        var cleaned = draft
        cleaned.name = cleaned.name.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.notes = cleaned.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if let message = cleaned.validationMessage {
            errorMessage = message
            return
        }
        do {
            try onSave(cleaned)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct FoodDraftRow: View {
    let item: FoodDraft

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name.isEmpty ? "Alimento senza nome" : item.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text("\(Formatters.quantity(item.quantity, unit: item.unit)) · P \(Formatters.grams(item.protein)) · C \(Formatters.grams(item.carbs)) · G \(Formatters.grams(item.fat))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 4) {
                Text(Formatters.kcal(item.calories))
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

struct FoodEditorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var draft: FoodDraft
    @State private var errorMessage: String?
    let onSave: (FoodDraft) -> Void

    init(initial: FoodDraft, onSave: @escaping (FoodDraft) -> Void) {
        _draft = State(initialValue: initial)
        self.onSave = onSave
    }

    var body: some View {
        Form {
            Section {
                TextField("Nome alimento", text: $draft.name)
                    .textInputAutocapitalization(.sentences)
                HStack(spacing: 8) {
                    Text("Quantità")
                    Spacer(minLength: 4)
                    TextField("0", value: $draft.quantity, format: .number.precision(.fractionLength(0...2)))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .frame(maxWidth: 90)
                        .accessibilityLabel("Quantità")
                    TextField("g", text: $draft.unit)
                        .multilineTextAlignment(.center)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .frame(width: 66)
                        .padding(.vertical, 6)
                        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .accessibilityLabel("Unità di misura")
                }
            } header: {
                Text("Alimento")
            } footer: {
                Text("Puoi usare g, ml, pz, porzione, cucchiaio o un'altra unità.")
            }

            Section {
                nutrientRow(title: "Calorie", value: $draft.calories, unit: "kcal")
                nutrientRow(title: "Proteine", value: $draft.protein, unit: "g")
                nutrientRow(title: "Carboidrati", value: $draft.carbs, unit: "g")
                nutrientRow(title: "Grassi", value: $draft.fat, unit: "g")
            } header: {
                Text("Valori nutrizionali")
            } footer: {
                Text("Inserisci i valori riferiti alla quantità indicata, come riportati sull'etichetta o dalla tua fonte. Forma non stima né completa automaticamente i valori mancanti.")
            }

            Section("Note (facoltative)") {
                TextField("Note sull'alimento", text: $draft.notes, axis: .vertical)
                    .lineLimit(2...4)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Alimento")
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

    private func nutrientRow(title: String, value: Binding<Double>, unit: String) -> some View {
        HStack(spacing: 6) {
            Text(title)
            Spacer(minLength: 4)
            TextField("0", value: value, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(maxWidth: 100)
                .accessibilityLabel("\(title) in \(unit)")
            Text(unit)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .leading)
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
        cleaned.unit = cleaned.unit.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.notes = cleaned.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if let message = cleaned.validationMessage {
            errorMessage = message
            return
        }
        onSave(cleaned)
        dismiss()
    }
}
