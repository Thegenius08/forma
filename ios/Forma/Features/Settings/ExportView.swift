import Foundation
import SwiftUI
import SwiftData
import UniformTypeIdentifiers

private enum ExportAlert: Identifiable {
    case error(String)
    case imported(String)

    var id: String {
        switch self {
        case .error(let message): "error-\(message)"
        case .imported(let message): "imported-\(message)"
        }
    }
}

struct ExportView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(HealthKitManager.self) private var healthManager

    @State private var format: ExportFormat = .pdf
    @State private var content: ExportContent = .complete
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var sharePayload: SharePayload?
    @State private var alert: ExportAlert?
    @State private var showFileImporter = false
    @State private var showImportConfirm = false
    @State private var pendingImportData: Data?

    private var selectedContent: ExportContent {
        format == .json ? .complete : content
    }

    var body: some View {
        Form {
            Section {
                Picker("Formato", selection: $format) {
                    ForEach(ExportFormat.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                Label(format.subtitle, systemImage: format.symbolName)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Formato")
            }

            Section {
                if format == .json {
                    Label("Report completo (backup)", systemImage: "doc.on.doc.fill")
                        .font(.subheadline.weight(.semibold))
                    Text("Il backup JSON include sempre tutti i dati: schede, calendario, sessioni e serie, piani e giornate alimentari, dati Apple Salute importati e obiettivi. Può essere reimportato nell'app.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Contenuto", selection: $content) {
                        ForEach(ExportContent.allCases) { item in
                            Label(item.title, systemImage: item.symbolName).tag(item)
                        }
                    }
                    Text(selectedContent.summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Contenuto")
            } footer: {
                if format == .csv && selectedContent == .complete {
                    Text("Il report completo in CSV genera più file (schede, storico, Apple Watch, alimentazione e statistiche) condivisi insieme.")
                } else if format == .pdf {
                    Text("Il PDF include copertina, riepiloghi, tabelle e grafici. Il contenuto selezionato determina le sezioni incluse.")
                } else {
                    Text("Il file viene creato nella cartella temporanea dell'app e condiviso tramite il menu nativo di iOS.")
                }
            }

            Section {
                Button {
                    startExport()
                } label: {
                    HStack(spacing: 8) {
                        if isExporting {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "square.and.arrow.up")
                        }
                        Text(isExporting ? "Generazione in corso…" : exportButtonTitle)
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.brand)
                .controlSize(.large)
                .disabled(isExporting || isImporting)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                Text("Nessun dato viene inviato a server esterni: la condivisione avviene solo tramite il menu di iOS, sotto il tuo controllo.")
            }

            Section {
                Button {
                    showFileImporter = true
                } label: {
                    HStack(spacing: 8) {
                        if isImporting {
                            ProgressView()
                        } else {
                            Image(systemName: "square.and.arrow.down")
                        }
                        Text(isImporting ? "Importazione in corso…" : "Scegli file JSON…")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(Theme.progress)
                .controlSize(.large)
                .disabled(isExporting || isImporting)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } header: {
                Text("Importa backup JSON")
            } footer: {
                Text("Puoi reimportare un backup creato da Forma. L'importazione sostituisce tutti i dati attuali dell'app. Dopo l'importazione, la prossima sincronizzazione con Apple Salute rileggerà gli allenamenti per aggiornarli senza duplicati.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.ambientBackground)
        .navigationTitle("Esporta e backup")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $sharePayload) { payload in
            ShareSheet(items: payload.urls)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handleFileSelection(result)
        }
        .confirmationDialog(
            "Importare il backup?",
            isPresented: $showImportConfirm,
            titleVisibility: .visible
        ) {
            Button("Sostituisci tutti i dati", role: .destructive) {
                performImport()
            }
            Button("Annulla", role: .cancel) {
                pendingImportData = nil
            }
        } message: {
            Text("Tutti i dati attuali dell'app (schede, calendario, storico, piani alimentari, giornate, dati Apple Salute importati e obiettivi) verranno sostituiti con quelli del backup. L'operazione non è reversibile.")
        }
        .alert(item: $alert) { item in
            switch item {
            case .error(let message):
                return Alert(
                    title: Text("Operazione non riuscita"),
                    message: Text(message),
                    dismissButton: .default(Text("OK"))
                )
            case .imported(let message):
                return Alert(
                    title: Text("Backup importato"),
                    message: Text(message),
                    dismissButton: .default(Text("OK"))
                )
            }
        }
    }

    private var exportButtonTitle: String {
        switch format {
        case .json: "Esporta backup JSON"
        case .pdf: "Genera ed esporta PDF"
        case .csv: "Genera ed esporta CSV"
        }
    }

    private func startExport() {
        guard !isExporting else { return }
        isExporting = true
        let chosenFormat = format
        let chosenContent = selectedContent

        Task { @MainActor in
            await Task.yield()
            do {
                let urls = try ExportService.export(content: chosenContent, format: chosenFormat, context: modelContext)
                isExporting = false
                sharePayload = SharePayload(urls: urls)
            } catch {
                isExporting = false
                alert = .error(error.localizedDescription)
            }
        }
    }

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            alert = .error("Impossibile aprire il file selezionato: \(error.localizedDescription)")
        case .success(let urls):
            guard let url = urls.first else { return }
            let didStartAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didStartAccess {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let data = try Data(contentsOf: url)
                pendingImportData = data
                showImportConfirm = true
            } catch {
                alert = .error("Impossibile leggere il file selezionato: \(error.localizedDescription)")
            }
        }
    }

    private func performImport() {
        guard let data = pendingImportData else { return }
        isImporting = true
        Task { @MainActor in
            await Task.yield()
            do {
                let result = try ExportService.importBackup(data: data, context: modelContext)
                healthManager.resetLocalState()
                pendingImportData = nil
                isImporting = false
                let summary = "Schede: \(result.workoutPlans) · Sessioni: \(result.workoutSessions) · Eventi: \(result.calendarEvents) · Piani alimentari: \(result.nutritionPlans) · Giornate: \(result.nutritionDays) · Allenamenti Apple Watch: \(result.healthWorkouts)."
                alert = .imported(summary)
            } catch {
                pendingImportData = nil
                isImporting = false
                alert = .error(error.localizedDescription)
            }
        }
    }
}
