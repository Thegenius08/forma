import Foundation
import SwiftUI
import UIKit
import Vision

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
    @State private var cameraPresented = false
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
                    cameraPresented = true
                } label: {
                    Label("Riconosci alimento dalla fotocamera", systemImage: "camera.viewfinder")
                        .font(.headline)
                        .foregroundStyle(Theme.nutrition)
                }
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
        .sheet(isPresented: $cameraPresented) {
            FoodCameraView { image in
                cameraPresented = false
                Task {
                    do {
                        let draft = try await FoodRecognitionService.recognize(image: image)
                        foodRequest = FoodEditorRequest(index: nil, draft: draft)
                    } catch {
                        cameraError = error.localizedDescription
                    }
                }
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

private struct FoodCameraView: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onImage: onImage) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        picker.allowsEditing = false
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let onImage: (UIImage) -> Void
        init(onImage: @escaping (UIImage) -> Void) { self.onImage = onImage }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { onImage(image) }
        }
    }
}

private enum FoodRecognitionService {
    struct Candidate { let name: String; let calories: Double; let protein: Double; let carbs: Double; let fat: Double }

    /// Sendable mirror of `VNClassificationObservation` so values can safely cross the continuation.
    private struct Classification: Sendable {
        let identifier: String
        let confidence: Float
    }

    static func recognize(image: UIImage) async throws -> FoodDraft {
        guard let cgImage = image.cgImage else { throw RecognitionError.invalidImage }
        let observations = try await classify(cgImage: cgImage)
        let labels = observations
            .filter { $0.confidence >= 0.08 }
            .map { $0.identifier.lowercased() }
        guard let candidate = labels.compactMap(match).first else { throw RecognitionError.notRecognized }
        var draft = FoodDraft()
        draft.name = candidate.name
        draft.quantity = 100
        draft.unit = "g"
        draft.calories = candidate.calories
        draft.protein = candidate.protein
        draft.carbs = candidate.carbs
        draft.fat = candidate.fat
        draft.notes = "Riconosciuto dalla fotocamera: verifica quantità e valori."
        return draft
    }

    /// Runs `VNClassifyImageRequest` on a background queue and bridges it to async/await.
    /// The continuation type is spelled out explicitly, and it is resumed exactly once
    /// from a single `do/catch` because `perform(_:)` is synchronous and fills in `results`.
    private static func classify(cgImage: CGImage) async throws -> [Classification] {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[Classification], Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNClassifyImageRequest()
                do {
                    try VNImageRequestHandler(cgImage: cgImage, orientation: .up).perform([request])
                    // `VNClassifyImageRequest.results` is already `[VNClassificationObservation]?`;
                    // no downcast is needed.
                    let results = (request.results ?? []).map {
                        Classification(identifier: $0.identifier, confidence: $0.confidence)
                    }
                    continuation.resume(returning: results)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func match(_ label: String) -> Candidate? {
        let catalog: [(Candidate, [String])] = [
            (Candidate(name: "Mela", calories: 52, protein: 0.3, carbs: 14, fat: 0.2), ["apple", "granny smith"]),
            (Candidate(name: "Banana", calories: 89, protein: 1.1, carbs: 23, fat: 0.3), ["banana"]),
            (Candidate(name: "Pizza", calories: 266, protein: 11, carbs: 33, fat: 10), ["pizza"]),
            (Candidate(name: "Hamburger", calories: 295, protein: 17, carbs: 24, fat: 14), ["hamburger", "cheeseburger"]),
            (Candidate(name: "Insalata", calories: 20, protein: 1.4, carbs: 3.5, fat: 0.2), ["salad", "lettuce"]),
            (Candidate(name: "Uovo", calories: 143, protein: 12.6, carbs: 1.1, fat: 9.5), ["egg"]),
            (Candidate(name: "Pane", calories: 265, protein: 9, carbs: 49, fat: 3.2), ["bread", "bagel", "baguette"]),
            (Candidate(name: "Pasta", calories: 157, protein: 5.8, carbs: 31, fat: 0.9), ["pasta", "spaghetti"])
        ]
        return catalog.first { _, keys in keys.contains { label.contains($0) } }.map(\.0)
    }

    private enum RecognitionError: LocalizedError {
        case invalidImage, notRecognized
        var errorDescription: String? {
            switch self { case .invalidImage: "Immagine non valida."; case .notRecognized: "Non ho riconosciuto un alimento. Prova con una foto più ravvicinata e luminosa." }
        }
    }
}
