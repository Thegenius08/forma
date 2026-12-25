import Foundation
import SwiftUI

struct DashboardSettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @AppStorage(DefaultsKey.showNutrition) private var showNutrition = true
    @AppStorage(DefaultsKey.showHealth) private var showHealth = true
    @AppStorage(DefaultsKey.showUpcoming) private var showUpcoming = true
    @AppStorage(DefaultsKey.showProgress) private var showProgress = true

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $showNutrition) {
                    settingsLabel(title: "Alimentazione", subtitle: "Pasti previsti, calorie e macro di oggi", symbol: "fork.knife", tint: Theme.nutrition)
                }
                Toggle(isOn: $showHealth) {
                    settingsLabel(title: "Apple Watch e Apple Salute", subtitle: "Ultimo allenamento importato e sincronizzazione", symbol: "heart.fill", tint: Theme.health)
                }
                Toggle(isOn: $showUpcoming) {
                    settingsLabel(title: "Prossimi allenamenti", subtitle: "Eventi programmati nel calendario", symbol: "calendar", tint: Theme.scheduled)
                }
                Toggle(isOn: $showProgress) {
                    settingsLabel(title: "Progressi settimanali", subtitle: "Riepilogo della settimana in corso", symbol: "chart.bar.fill", tint: Theme.progress)
                }
            } header: {
                Text("Schede della Home")
            } footer: {
                Text("L'allenamento di oggi e l'allenamento in corso restano sempre visibili. Le modifiche vengono applicate subito alla Home.")
            }

            Section {
                Button {
                    showNutrition = true
                    showHealth = true
                    showUpcoming = true
                    showProgress = true
                } label: {
                    Label("Ripristina tutte le schede", systemImage: "arrow.counterclockwise")
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.ambientBackground)
        .navigationTitle("Personalizza Home")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Fine") {
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
    }

    private func settingsLabel(title: String, subtitle: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, tint: tint, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
