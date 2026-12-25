import Foundation
import SwiftUI
import SwiftData

struct HealthSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(HealthKitManager.self) private var healthManager
    @Query(sort: \HealthWorkout.startDate, order: .reverse) private var workouts: [HealthWorkout]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                heroCard
                connectionCard
                dataTypesCard
                importedWorkoutsSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Apple Salute")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Intestazione

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "heart.fill")
                    .font(.title2.weight(.semibold))
                    .frame(width: 48, height: 48)
                    .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Apple Salute e Apple Watch")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(statusText)
                        .font(.subheadline)
                        .opacity(0.9)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 0) {
                headerStat(value: "\(workouts.count)", label: workouts.count == 1 ? "Allenamento importato" : "Allenamenti importati")
                Rectangle().fill(Color.white.opacity(0.25)).frame(width: 1, height: 32)
                headerStat(value: lastSyncText, label: "Ultima sincronizzazione")
            }
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.healthGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 8)
    }

    private var statusText: String {
        if !healthManager.isAvailable {
            return "Apple Salute non è disponibile su questo dispositivo."
        }
        if healthManager.hasRequestedAuthorization && !healthManager.needsAuthorizationRequest {
            return "Accesso in lettura richiesto. Sincronizza per importare gli allenamenti."
        }
        return "Non collegato. Collega Apple Salute per importare gli allenamenti registrati con Apple Watch."
    }

    private var lastSyncText: String {
        guard let date = healthManager.lastSyncDate else { return "Mai" }
        return Formatters.dateTime(date)
    }

    private func headerStat(value: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(label)
                .font(.caption2)
                .opacity(0.82)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Collegamento e sincronizzazione

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Sincronizzazione",
                subtitle: "Forma legge gli allenamenti dal database Salute di Apple tramite le API HealthKit. Non si collega all'app Fitness."
            )

            if !healthManager.isAvailable {
                InfoBanner(
                    text: "HealthKit non è disponibile su questo dispositivo. Su iPhone con Apple Salute attivo puoi collegare e sincronizzare i dati.",
                    symbol: "exclamationmark.triangle.fill",
                    tint: Theme.skipped
                )
            } else {
                if healthManager.isSyncing {
                    HStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.small)
                        Text(healthManager.syncPhase ?? "Sincronizzazione in corso…")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                if healthManager.hasRequestedAuthorization && !healthManager.needsAuthorizationRequest {
                    Button {
                        Task { await healthManager.sync(context: modelContext) }
                    } label: {
                        Label("Sincronizza ora", systemImage: "arrow.clockwise")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.health)
                    .controlSize(.large)
                    .disabled(healthManager.isSyncing)

                    Button {
                        Task { await healthManager.reloadHistory(context: modelContext) }
                    } label: {
                        Label("Ricarica storico da Apple Salute", systemImage: "arrow.triangle.2.circlepath")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(Theme.health)
                    .controlSize(.large)
                    .disabled(healthManager.isSyncing)

                    Text("\"Ricarica storico\" rilegge tutti gli allenamenti accessibili in Apple Salute e aggiorna quelli già presenti senza duplicarli. Usalo se hai modificato i permessi di lettura o se mancano allenamenti dopo la prima sincronizzazione.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Button {
                        Task { await healthManager.connectAndSync(context: modelContext) }
                    } label: {
                        Label("Collega Apple Salute", systemImage: "heart.text.square.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.health)
                    .controlSize(.large)
                    .disabled(healthManager.isSyncing)
                }

                if let error = healthManager.lastError {
                    ErrorBanner(message: error)
                }

                InfoBanner(
                    text: "Apple non comunica all'app se la lettura dei dati è stata consentita o negata. Se dopo la sincronizzazione non compaiono allenamenti, verifica in Impostazioni > Salute > Accesso dati e dispositivi > Forma che la lettura di Allenamenti, Frequenza cardiaca, Calorie attive e Distanza sia attiva. Puoi anche riavviare la sincronizzazione da questa schermata.",
                    symbol: "lock.shield.fill",
                    tint: Theme.health
                )

                if healthManager.needsAuthorizationRequest && healthManager.hasRequestedAuthorization {
                    Text("Alcuni tipi di dati non sono ancora stati richiesti. Tocca \"Collega Apple Salute\" per completare la richiesta.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text("La sincronizzazione è incrementale: usa l'identificativo univoco HealthKit per evitare duplicati, aggiorna gli allenamenti già presenti e rimuove quelli eliminati da Apple Salute. Viene eseguita all'apertura dell'app, al ritorno in primo piano e manualmente da questa schermata.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .cardStyle()
    }

    // MARK: Dati richiesti

    private var dataTypesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Dati richiesti in lettura",
                subtitle: "Forma richiede esclusivamente l'accesso in lettura e non scrive dati in Apple Salute."
            )

            dataTypeRow(
                symbol: "figure.run",
                title: "Allenamenti",
                description: "Tipo di attività, data, ora di inizio e fine, durata, fonte e dispositivo di origine."
            )
            Divider().overlay(Theme.separator)
            dataTypeRow(
                symbol: "flame.fill",
                title: "Calorie attive",
                description: "Dispendio energetico attivo registrato per ciascun allenamento, quando disponibile."
            )
            Divider().overlay(Theme.separator)
            dataTypeRow(
                symbol: "heart.fill",
                title: "Frequenza cardiaca",
                description: "Campioni rilevati durante l'allenamento, usati per calcolare media e massima. Se non sono presenti, i valori restano non registrati."
            )
            Divider().overlay(Theme.separator)
            dataTypeRow(
                symbol: "location.fill",
                title: "Distanza",
                description: "Distanza registrata per le attività supportate da HealthKit sulla versione di iOS in uso (cammino e corsa, ciclismo, nuoto, sedia a rotelle, sport sulla neve; canottaggio, pagaia, sci di fondo e pattinaggio da iOS 18), quando disponibile."
            )
        }
        .cardStyle()
    }

    private func dataTypeRow(symbol: String, title: String, description: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(symbol: symbol, tint: Theme.health, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                Text(description)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Allenamenti importati

    private var importedWorkoutsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Allenamenti importati",
                subtitle: workouts.isEmpty
                    ? "Nessun allenamento importato da Apple Salute."
                    : "\(workouts.count) \(workouts.count == 1 ? "allenamento importato" : "allenamenti importati"). Tocca per aprire il dettaglio."
            )

            if workouts.isEmpty {
                Text("Dopo la prima sincronizzazione troverai qui gli allenamenti registrati con Apple Watch o altre app collegate ad Apple Salute.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 8) {
                    ForEach(workouts) { workout in
                        NavigationLink {
                            HealthWorkoutDetailView(workout: workout)
                        } label: {
                            HealthWorkoutRow(workout: workout)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .cardStyle()
    }
}
