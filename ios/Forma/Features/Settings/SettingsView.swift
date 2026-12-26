import Foundation
import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(HealthKitManager.self) private var healthManager
    @Query private var healthWorkouts: [HealthWorkout]

    var body: some View {
        NavigationStack {
            List {
                Section("Apple Salute") {
                    NavigationLink {
                        HealthSettingsView()
                    } label: {
                        settingsLabel(
                            title: "Apple Salute e Apple Watch",
                            subtitle: healthSubtitle,
                            symbol: "heart.fill",
                            tint: Theme.health
                        )
                    }
                }

                Section("Obiettivi e Home") {
                    NavigationLink {
                        GoalsSettingsView()
                    } label: {
                        settingsLabel(
                            title: "Obiettivi giornalieri",
                            subtitle: "Calorie, proteine, carboidrati e grassi",
                            symbol: "target",
                            tint: Theme.nutrition
                        )
                    }
                    NavigationLink {
                        DashboardSettingsView()
                    } label: {
                        settingsLabel(
                            title: "Personalizza Home",
                            subtitle: "Scegli quali schede mostrare",
                            symbol: "slider.horizontal.3",
                            tint: Theme.progress
                        )
                    }
                }

                Section {
                    NavigationLink {
                        ExportView()
                    } label: {
                        settingsLabel(
                            title: "Esporta e backup",
                            subtitle: "PDF, CSV, JSON e importazione",
                            symbol: "square.and.arrow.up",
                            tint: Theme.brand
                        )
                    }
                    NavigationLink {
                        DataManagementView()
                    } label: {
                        settingsLabel(
                            title: "Gestione dati",
                            subtitle: "Elimina dati importati o tutti i dati",
                            symbol: "externaldrive.fill",
                            tint: .red
                        )
                    }
                } header: {
                    Text("Dati e privacy")
                } footer: {
                    Text("I dati di allenamento e alimentazione restano su questo dispositivo. Nessun account, nessun server esterno, nessuna API a pagamento.")
                }

                Section("Informazioni") {
                    NavigationLink {
                        AboutView()
                    } label: {
                        settingsLabel(
                            title: "Informazioni e note",
                            subtitle: "Privacy, limiti e versione",
                            symbol: "info.circle.fill",
                            tint: Theme.scheduled
                        )
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.ambientBackground)
            .navigationTitle("Impostazioni")
        }
    }

    private var healthSubtitle: String {
        if !healthManager.isAvailable {
            return "Non disponibile su questo dispositivo"
        }
        if healthManager.hasRequestedAuthorization && !healthManager.needsAuthorizationRequest {
            if healthWorkouts.isEmpty {
                return "Accesso richiesto · nessun dato importato"
            }
            return "Accesso richiesto · \(healthWorkouts.count) \(healthWorkouts.count == 1 ? "allenamento importato" : "allenamenti importati")"
        }
        return "Non collegato"
    }

    private func settingsLabel(title: String, subtitle: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, tint: tint, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}

struct AboutView: View {
    private var versionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "Versione \(version) (\(build))"
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        IconTile(symbol: "figure.strengthtraining.traditional", tint: Theme.brand, size: 52)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Forma")
                                .font(.system(.title, design: .rounded, weight: .bold))
                            Text(versionText)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text("Allenamento, alimentazione e progressi in un'unica app privata, progettata per iPhone e per lavorare insieme ad Apple Salute e Apple Watch.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .cardStyle()

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Privacy e dati")
                    aboutRow(symbol: "lock.shield.fill", tint: Theme.brand, title: "Solo sul dispositivo", text: "Schede, sessioni, calendario, piani alimentari, giornate e dati importati sono salvati localmente con SwiftData. Non esistono account, server o servizi cloud.")
                    Divider().overlay(Theme.separator)
                    aboutRow(symbol: "heart.fill", tint: Theme.health, title: "Apple Salute in sola lettura", text: "Forma legge gli allenamenti da Apple Salute tramite HealthKit solo dopo la tua autorizzazione. Non scrive dati in Apple Salute. Non utilizza l'app Fitness direttamente.")
                    Divider().overlay(Theme.separator)
                    aboutRow(symbol: "square.and.arrow.up", tint: Theme.scheduled, title: "Esportazione sotto il tuo controllo", text: "PDF, CSV e backup JSON vengono creati sul dispositivo e condivisi solo tramite il menu nativo di iOS.")
                }
                .cardStyle()

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Cosa non fa Forma")
                    aboutRow(symbol: "cross.case.fill", tint: Theme.skipped, title: "Nessuna prescrizione medica o nutrizionale", text: "I piani alimentari e gli obiettivi sono promemoria personali. Forma non fornisce diagnosi, terapie o consigli medici e non sostituisce un professionista qualificato.")
                    Divider().overlay(Theme.separator)
                    aboutRow(symbol: "carrot.fill", tint: Theme.nutrition, title: "Nessun database nutrizionale esterno", text: "Calorie e macronutrienti manuali restano quelli inseriti dall'utente. Il riconoscimento da foto propone una stima locale da verificare e correggere prima di salvarla; Forma non completa automaticamente altri valori mancanti.")
                    Divider().overlay(Theme.separator)
                    aboutRow(symbol: "applewatch", tint: Theme.health, title: "Nessuna stima dei dati Apple Watch", text: "Gli allenamenti importati mostrano solo i parametri effettivamente disponibili in Apple Salute. Se un dato non è registrato viene indicato come non disponibile o non registrato.")
                    Divider().overlay(Theme.separator)
                    aboutRow(symbol: "chart.xyaxis.line", tint: Theme.progress, title: "Nessuna relazione causa-effetto", text: "Le statistiche descrivono i dati salvati. Forma non presenta correlazioni tra alimentazione e prestazioni come rapporti di causa-effetto.")
                }
                .cardStyle()

                Text("Forma non è un dispositivo medico. In caso di dubbi su salute, alimentazione o allenamento rivolgiti a un professionista qualificato.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(Theme.ambientBackground)
        .navigationTitle("Informazioni")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func aboutRow(symbol: String, tint: Color, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(symbol: symbol, tint: tint, size: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
