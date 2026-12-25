import Foundation
import SwiftUI
import SwiftData

struct GoalsSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var settingsList: [UserSettings]

    @State private var calories: Double = 0
    @State private var protein: Double = 0
    @State private var carbs: Double = 0
    @State private var fat: Double = 0
    @State private var didLoad = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                goalRow(title: "Calorie", value: $calories, unit: "kcal")
                goalRow(title: "Proteine", value: $protein, unit: "g")
                goalRow(title: "Carboidrati", value: $carbs, unit: "g")
                goalRow(title: "Grassi", value: $fat, unit: "g")
            } header: {
                Text("Obiettivi giornalieri")
            } footer: {
                Text("Gli obiettivi sono facoltativi e servono solo per confrontare i valori registrati. Imposta 0 per lasciare un obiettivo non impostato. Non sono prescrizioni mediche o nutrizionali: eventuali obiettivi personali vanno definiti con un professionista qualificato.")
            }

            Section {
                Button {
                    save()
                } label: {
                    Label("Salva obiettivi", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.brand)
                .controlSize(.large)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                Button(role: .destructive) {
                    calories = 0
                    protein = 0
                    carbs = 0
                    fat = 0
                } label: {
                    Label("Azzera tutti gli obiettivi", systemImage: "arrow.counterclockwise")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .controlSize(.large)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                Text("Per rimuovere gli obiettivi in modo permanente, azzera i valori e tocca Salva obiettivi.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.ambientBackground)
        .navigationTitle("Obiettivi giornalieri")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !didLoad else { return }
            if let settings = settingsList.first {
                calories = settings.dailyCalorieGoal
                protein = settings.dailyProteinGoal
                carbs = settings.dailyCarbGoal
                fat = settings.dailyFatGoal
            }
            didLoad = true
        }
        .alert("Operazione non riuscita", isPresented: errorAlertBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func goalRow(title: String, value: Binding<Double>, unit: String) -> some View {
        HStack(spacing: 6) {
            Text(title)
            Spacer(minLength: 4)
            TextField("0", value: value, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(maxWidth: 110)
                .accessibilityLabel("\(title) in \(unit)")
            Text(unit)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .leading)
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
            _ = try UserSettingsStore.save(
                calories: max(0, calories.isFinite ? calories : 0),
                protein: max(0, protein.isFinite ? protein : 0),
                carbs: max(0, carbs.isFinite ? carbs : 0),
                fat: max(0, fat.isFinite ? fat : 0),
                in: modelContext
            )
            dismiss()
        } catch {
            errorMessage = "Impossibile salvare gli obiettivi: \(error.localizedDescription)"
        }
    }
}
