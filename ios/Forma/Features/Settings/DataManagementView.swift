import Foundation
import SwiftUI
import SwiftData

private enum DataPendingAction: String, Identifiable {
    case deleteHealth
    case deleteAll

    var id: String { rawValue }
}

private enum DataResultAlert: Identifiable {
    case success(String)
    case error(String)

    var id: String {
        switch self {
        case .success(let message): "success-\(message)"
        case .error(let message): "error-\(message)"
        }
    }
}

struct DataManagementView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(HealthKitManager.self) private var healthManager

    @Query private var healthWorkouts: [HealthWorkout]
    @Query private var workoutPlans: [WorkoutPlan]
    @Query private var workoutSessions: [WorkoutSession]
    @Query private var nutritionPlans: [NutritionPlan]
    @Query private var nutritionDays: [NutritionDay]

    @State private var pendingAction: DataPendingAction?
    @State private var resultAlert: DataResultAlert?

    var body: some View {
        Form {
            Section {
                LabeledContent("Allenamenti Apple Salute importati", value: "\(healthWorkouts.count)")
                Button(role: .destructive) {
                    pendingAction = .deleteHealth
                } label: {
                    Label("Rimuovi dati Apple Salute importati", systemImage: "heart.slash")
                        .font(.subheadline.weight(.semibold))
                }
            } header: {
                Text("Copia locale dei dati Apple Salute")
            } footer: {
                Text("Vengono eliminati solo gli allenamenti importati e i relativi campioni di frequenza cardiaca salvati nell'app. I dati originali in Apple Salute non vengono toccati. La sincronizzazione successiva importerà solo gli eventuali nuovi allenamenti, senza duplicare quelli già sincronizzati.")
            }

            Section {
                LabeledContent("Schede di allenamento", value: "\(workoutPlans.count)")
                LabeledContent("Sessioni di allenamento", value: "\(workoutSessions.count)")
                LabeledContent("Piani alimentari", value: "\(nutritionPlans.count)")
                LabeledContent("Giornate alimentari", value: "\(nutritionDays.count)")

                Button(role: .destructive) {
                    pendingAction = .deleteAll
                } label: {
                    Label("Elimina tutti i dati", systemImage: "trash")
                        .font(.subheadline.weight(.semibold))
                }
            } header: {
                Text("Tutti i dati dell'app")
            } footer: {
                Text("Elimina schede, eventi del calendario, sessioni e serie, piani e giornate alimentari, dati Apple Salute importati, obiettivi e preferenze della Home. Non elimina i dati presenti in Apple Salute. L'operazione non è reversibile: se vuoi conservarne una copia, esporta prima un backup JSON.")
            }

            Section("Privacy") {
                Label("I dati restano su questo dispositivo.", systemImage: "lock.shield.fill")
                    .font(.subheadline.weight(.semibold))
                Text("Forma non utilizza account, server esterni o API a pagamento e non raccoglie dati personali. Le uniche letture esterne sono quelle che autorizzi tramite Apple Salute (HealthKit). I file esportati vengono creati temporaneamente sul dispositivo e condivisi solo tramite il menu di iOS.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.ambientBackground)
        .navigationTitle("Gestione dati")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            confirmationTitle,
            isPresented: pendingBinding,
            titleVisibility: .visible,
            presenting: pendingAction
        ) { action in
            switch action {
            case .deleteHealth:
                Button("Rimuovi dati importati", role: .destructive) {
                    perform(.deleteHealth)
                }
                Button("Annulla", role: .cancel) {}
            case .deleteAll:
                Button("Elimina tutti i dati", role: .destructive) {
                    perform(.deleteAll)
                }
                Button("Annulla", role: .cancel) {}
            }
        } message: { action in
            switch action {
            case .deleteHealth:
                Text("Gli allenamenti importati da Apple Salute e i loro campioni di frequenza cardiaca verranno rimossi dall'app. Apple Salute non viene modificato.")
            case .deleteAll:
                Text("Tutti i dati dell'app verranno eliminati definitivamente. I dati in Apple Salute non verranno modificati. Questa operazione non è reversibile.")
            }
        }
        .alert(item: $resultAlert) { item in
            switch item {
            case .success(let message):
                return Alert(title: Text("Operazione completata"), message: Text(message), dismissButton: .default(Text("OK")))
            case .error(let message):
                return Alert(title: Text("Operazione non riuscita"), message: Text(message), dismissButton: .default(Text("OK")))
            }
        }
    }

    private var confirmationTitle: String {
        switch pendingAction {
        case .deleteHealth: "Rimuovere i dati Apple Salute importati?"
        case .deleteAll: "Eliminare tutti i dati dell'app?"
        case .none: ""
        }
    }

    private var pendingBinding: Binding<Bool> {
        Binding(
            get: { pendingAction != nil },
            set: { isPresented in
                if !isPresented { pendingAction = nil }
            }
        )
    }

    private func perform(_ action: DataPendingAction) {
        do {
            switch action {
            case .deleteHealth:
                try AppDataManager.deleteImportedHealthData(context: modelContext)
                resultAlert = .success("Gli allenamenti importati da Apple Salute sono stati rimossi dall'app.")
            case .deleteAll:
                try AppDataManager.deleteAllData(context: modelContext)
                healthManager.resetLocalState()
                resultAlert = .success("Tutti i dati dell'app sono stati eliminati. I dati in Apple Salute non sono stati modificati.")
            }
        } catch {
            resultAlert = .error(error.localizedDescription)
        }
    }
}
