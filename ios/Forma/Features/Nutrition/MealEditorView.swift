import Foundation
import SwiftUI
import UIKit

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
    @State private var imagePickerSource: FoodImagePickerSource?
    @State private var recognitionResult: FoodRecognitionResult?
    @State private var recognitionImage: UIImage?
    @State private var isRecognizing = false
    @State private var cameraError: String?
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
                    imagePickerSource = .camera
                } label: {
                    Label("Riconosci alimento dalla fotocamera", systemImage: "camera.viewfinder")
                        .font(.headline)
                        .foregroundStyle(Theme.nutrition)
                }
                .disabled(isRecognizing)
                Button {
                    imagePickerSource = .photoLibrary
                } label: {
                    Label("Riconosci alimento da una foto", systemImage: "photo.on.rectangle.angled")
                        .font(.headline)
                        .foregroundStyle(Theme.nutrition)
                }
                .disabled(isRecognizing)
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
        .background(Theme.ambientBackground)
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
        .sheet(item: $imagePickerSource) { source in
            FoodImagePickerView(source: source, onCancel: { imagePickerSource = nil }) { image in
                imagePickerSource = nil
                recognize(image)
            }
        }
        .sheet(item: $recognitionResult) { result in
            NavigationStack {
                FoodRecognitionResultView(result: result, image: recognitionImage) { draft in
                    draftItemsAppend(draft)
                } onEdit: { draft in
                    foodRequest = FoodEditorRequest(index: nil, draft: draft)
                }
            }
            .presentationDetents([.large])
        }
        .overlay {
            if isRecognizing {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text("Analizzo la foto sul dispositivo…")
                        .font(.subheadline.weight(.semibold))
                    Text("Confronto più ritagli con 125 alimenti. Nessuna foto viene inviata online.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(22)
                .frame(maxWidth: 320)
                .liquidGlassSurface(cornerRadius: 28, tint: Theme.nutrition)
                .shadow(color: Color.black.opacity(0.16), radius: 24, x: 0, y: 10)
                .accessibilityElement(children: .combine)
            }
        }
        .alert("Controlla i dati", isPresented: errorAlertBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .alert("Riconoscimento non riuscito", isPresented: Binding(get: { cameraError != nil }, set: { if !$0 { cameraError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(cameraError ?? "") }
    }

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { isPresented in
                if !isPresented { errorMessage = nil }
            }
        )
    }

    private func draftItemsAppend(_ food: FoodDraft) {
        draft.items.append(food)
    }

    private func recognize(_ image: UIImage) {
        recognitionImage = image
        isRecognizing = true
        Task {
            defer { isRecognizing = false }
            do {
                recognitionResult = try await FoodRecognitionService.recognize(image: image)
            } catch {
                cameraError = error.localizedDescription
            }
        }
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
        .background(Theme.ambientBackground)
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

enum FoodImagePickerSource: Identifiable {
    case camera
    case photoLibrary

    var id: String {
        switch self {
        case .camera: "camera"
        case .photoLibrary: "photoLibrary"
        }
    }

    /// `UIImagePickerController.isSourceTypeAvailable(_:)` is main-actor isolated,
    /// so this lookup has to run on the main actor. It is only read from
    /// `FoodImagePickerView.makeUIViewController(context:)`, which is already
    /// main-actor isolated.
    @MainActor
    var uiSource: UIImagePickerController.SourceType {
        switch self {
        case .camera:
            UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        case .photoLibrary:
            .photoLibrary
        }
    }
}

private struct FoodImagePickerView: UIViewControllerRepresentable {
    let source: FoodImagePickerSource
    let onCancel: () -> Void
    let onImage: (UIImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onImage: onImage, onCancel: onCancel) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = source.uiSource
        picker.delegate = context.coordinator
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let onImage: (UIImage) -> Void
        let onCancel: () -> Void

        init(onImage: @escaping (UIImage) -> Void, onCancel: @escaping () -> Void) {
            self.onImage = onImage
            self.onCancel = onCancel
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                onImage(image)
            } else {
                onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }
    }
}

private struct FoodRecognitionResultView: View {
    @Environment(\.dismiss) private var dismiss

    let result: FoodRecognitionResult
    let image: UIImage?
    let onConfirm: (FoodDraft) -> Void
    let onEdit: (FoodDraft) -> Void

    @State private var selectedID: String
    @State private var grams: Double

    init(
        result: FoodRecognitionResult,
        image: UIImage?,
        onConfirm: @escaping (FoodDraft) -> Void,
        onEdit: @escaping (FoodDraft) -> Void
    ) {
        self.result = result
        self.image = image
        self.onConfirm = onConfirm
        self.onEdit = onEdit
        let first = result.candidates.first
        _selectedID = State(initialValue: first?.id ?? "")
        _grams = State(initialValue: first?.defaultPortionGrams ?? 100)
    }

    private var selected: FoodRecognitionCandidate? {
        result.candidates.first { $0.id == selectedID } ?? result.candidates.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .overlay(alignment: .bottomLeading) {
                            Label("Analisi locale · \(result.analyzedCrops) ritagli", systemImage: "lock.shield.fill")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .liquidGlassCapsule(tint: Theme.brand)
                                .padding(12)
                        }
                        .accessibilityLabel("Foto dell'alimento analizzata")
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Che alimento è?")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                    Text("Scegli il risultato corretto: la foto da sola non misura peso, olio o ricetta.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 10) {
                    ForEach(result.candidates) { candidate in
                        candidateRow(candidate)
                    }
                }

                if let selected {
                    portionEditor(selected)
                    estimateCard(selected)
                }

                InfoBanner(
                    text: "Valori indicativi per 100 g dall’archivio FormaWeb da 97 alimenti, più 28 alimenti comuni iOS. L'intervallo calorie tiene conto dell'incertezza di riconoscimento e porzione.",
                    symbol: "info.circle.fill",
                    tint: Theme.nutrition
                )
            }
            .padding(16)
            .padding(.bottom, 12)
        }
        .background(Theme.ambientBackground)
        .navigationTitle("Riconoscimento alimento")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Annulla") { dismiss() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let selected {
                VStack(spacing: 10) {
                    Button {
                        onConfirm(selected.makeDraft(grams: grams))
                        dismiss()
                    } label: {
                        Label("Aggiungi al pasto", systemImage: "plus.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .liquidGlassButton(prominent: true)
                    .tint(Theme.nutrition)
                    .controlSize(.large)

                    Button("Modifica valori manualmente") {
                        onEdit(selected.makeDraft(grams: grams))
                        dismiss()
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .liquidGlassSurface(cornerRadius: 28, tint: Theme.nutrition)
                .padding(.horizontal, 10)
                .padding(.bottom, 6)
            }
        }
    }

    private func candidateRow(_ candidate: FoodRecognitionCandidate) -> some View {
        let isSelected = candidate.id == selected?.id
        return Button {
            withAnimation(.snappy(duration: 0.22)) {
                selectedID = candidate.id
                grams = candidate.defaultPortionGrams
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isSelected ? Theme.nutrition : Color.secondary)
                VStack(alignment: .leading, spacing: 3) {
                    Text(candidate.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    Text("\(candidate.category) · porzione tipica \(Formatters.grams(candidate.defaultPortionGrams))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(candidate.reliabilityLabel)
                        .font(.headline)
                        .foregroundStyle(isSelected ? Theme.nutrition : Color.secondary)
                    Text("indice di affidabilità")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .liquidGlassSurface(
                cornerRadius: 22,
                tint: isSelected ? Theme.nutrition : nil,
                interactive: true,
                fallback: isSelected ? Theme.nutrition.opacity(0.12) : Theme.card
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(isSelected ? Theme.nutrition.opacity(0.55) : Theme.separator, lineWidth: isSelected ? 1.4 : 0.8)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(candidate.name), indice di affidabilità \(candidate.reliabilityLabel)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func portionEditor(_ candidate: FoodRecognitionCandidate) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Quantità stimata")
                        .font(.headline)
                    Text("Porzione tipica: \(Formatters.grams(candidate.defaultPortionGrams))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(Formatters.grams(grams))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.nutrition)
            }

            HStack(spacing: 8) {
                portionButton("Piccola", factor: 0.65, candidate: candidate)
                portionButton("Tipica", factor: 1.0, candidate: candidate)
                portionButton("Grande", factor: 1.45, candidate: candidate)
            }

            Slider(
                value: $grams,
                in: max(10, candidate.defaultPortionGrams * 0.25)...max(50, candidate.defaultPortionGrams * 2.5),
                step: 5
            )
            .tint(Theme.nutrition)
            .accessibilityLabel("Quantità in grammi")
            .accessibilityValue(Formatters.grams(grams))

            Stepper("Regola di 5 g", value: $grams, in: 5...2000, step: 5)
                .font(.subheadline.weight(.semibold))
        }
        .cardStyle(padding: 16, cornerRadius: 24)
    }

    private func portionButton(_ title: String, factor: Double, candidate: FoodRecognitionCandidate) -> some View {
        let value = (candidate.defaultPortionGrams * factor / 5).rounded() * 5
        let isSelected = abs(grams - value) < 2.5
        return Button(title) {
            withAnimation(.snappy(duration: 0.2)) { grams = value }
        }
        .font(.subheadline.weight(.bold))
        .foregroundStyle(isSelected ? Theme.nutritionDeep : Color.primary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .liquidGlassCapsule(tint: isSelected ? Theme.nutrition : .secondary, interactive: true)
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func estimateCard(_ candidate: FoodRecognitionCandidate) -> some View {
        let estimate = candidate.estimate(grams: grams)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Stima nutrizionale")
                        .font(.headline)
                    Text("Intervallo prudente: \(Formatters.kcal(estimate.calorieRange.lowerBound))–\(Formatters.kcal(estimate.calorieRange.upperBound))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(Formatters.kcal(estimate.calories))
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.nutrition)
            }
            MacroSummaryStrip(totals: MacroTotals(
                calories: estimate.calories,
                protein: estimate.protein,
                carbs: estimate.carbs,
                fat: estimate.fat
            ))
        }
        .cardStyle(padding: 16, cornerRadius: 24)
    }
}
