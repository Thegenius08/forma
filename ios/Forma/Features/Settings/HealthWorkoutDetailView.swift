import Foundation
import SwiftUI
import Charts

struct HealthWorkoutDetailView: View {
    let workout: HealthWorkout

    @State private var selectedHeartRateDate: Date?

    private var samples: [HeartRateSample] {
        workout.sortedHeartRateSamples
    }

    private var selectedSample: HeartRateSample? {
        guard let selectedHeartRateDate, !samples.isEmpty else { return nil }
        return samples.min { lhs, rhs in
            abs(lhs.timestamp.timeIntervalSince(selectedHeartRateDate)) < abs(rhs.timestamp.timeIntervalSince(selectedHeartRateDate))
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                headerCard
                summaryGrid
                heartRateCard
                originCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Allenamento Apple Watch")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Intestazione

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: workout.symbolName)
                    .font(.title2.weight(.semibold))
                    .frame(width: 48, height: 48)
                    .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(workout.activityName)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(Formatters.dateLong(workout.startDate))
                        .font(.subheadline.weight(.semibold))
                        .opacity(0.92)
                    Text("\(Formatters.time(workout.startDate)) – \(Formatters.time(workout.endDate))")
                        .font(.footnote)
                        .opacity(0.84)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                Image(systemName: "applewatch")
                Text(workout.sourceName.isEmpty ? "Origine non disponibile" : "Origine: \(workout.sourceName)")
                    .lineLimit(2)
            }
            .font(.footnote.weight(.semibold))
            .opacity(0.92)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.healthGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 8)
    }

    // MARK: Riepilogo

    private var summaryGrid: some View {
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: columns, spacing: 10) {
            StatTile(
                title: "Durata",
                value: Formatters.durationPrecise(seconds: workout.durationSeconds),
                subtitle: "Durata registrata da Apple Watch",
                symbol: "clock.fill",
                tint: Theme.scheduled
            )
            StatTile(
                title: "Calorie attive",
                value: workout.activeEnergyKcal.map { Formatters.kcal($0) } ?? "Non registrato",
                subtitle: workout.activeEnergyKcal == nil ? "Dato assente in Apple Salute" : "Valore registrato da Apple Watch",
                symbol: "flame.fill",
                tint: Theme.energy
            )
            StatTile(
                title: "Distanza",
                value: workout.distanceMeters.map { Formatters.distance(meters: $0) } ?? "Non registrato",
                subtitle: workout.distanceMeters == nil ? "Dato assente in Apple Salute" : (workout.distanceTypeName ?? "Distanza registrata"),
                symbol: "location.fill",
                tint: Theme.brand
            )
            StatTile(
                title: "Frequenza cardiaca media",
                value: workout.averageHeartRate.map { Formatters.heartRate($0) } ?? "Non registrata",
                subtitle: workout.averageHeartRate == nil ? "Nessun campione disponibile" : "Calcolata dai campioni importati",
                symbol: "heart.fill",
                tint: Theme.health
            )
            StatTile(
                title: "Frequenza cardiaca massima",
                value: workout.maxHeartRate.map { Formatters.heartRate($0) } ?? "Non registrata",
                subtitle: workout.maxHeartRate == nil ? "Nessun campione disponibile" : "Valore massimo tra i campioni",
                symbol: "waveform.path.ecg",
                tint: Theme.health
            )
            StatTile(
                title: "Campioni frequenza cardiaca",
                value: "\(samples.count)",
                subtitle: samples.isEmpty ? "Nessun campione registrato" : "Durante l'attività",
                symbol: "waveform",
                tint: Theme.progress
            )
        }
    }

    // MARK: Frequenza cardiaca

    private var heartRateCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Frequenza cardiaca durante l'attività",
                subtitle: samples.isEmpty
                    ? "Nessun campione di frequenza cardiaca registrato per questo allenamento."
                    : "\(samples.count) campioni registrati tra inizio e fine allenamento. Tocca il grafico per leggere un valore."
            )

            if samples.isEmpty {
                InfoBanner(
                    text: "Apple Salute non ha fornito campioni di frequenza cardiaca per questo allenamento. Il dato non viene stimato.",
                    symbol: "heart.slash.fill",
                    tint: Theme.health
                )
            } else {
                Chart {
                    ForEach(samples) { sample in
                        LineMark(
                            x: .value("Ora", sample.timestamp),
                            y: .value("Battiti al minuto", sample.bpm)
                        )
                        .foregroundStyle(Theme.health)
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2))

                        if samples.count <= 80 {
                            PointMark(
                                x: .value("Ora", sample.timestamp),
                                y: .value("Battiti al minuto", sample.bpm)
                            )
                            .foregroundStyle(Theme.health)
                            .symbolSize(14)
                        }
                    }

                    if let average = workout.averageHeartRate {
                        RuleMark(y: .value("Media", average))
                            .foregroundStyle(Theme.brand)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            .annotation(position: .top, alignment: .leading) {
                                Text("Media \(Formatters.heartRate(average))")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Theme.brand)
                            }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) { value in
                        AxisGridLine().foregroundStyle(Theme.separator)
                        AxisTick().foregroundStyle(Theme.separator)
                        AxisValueLabel {
                            if let date = value.as(Date.self) {
                                Text(Formatters.time(date))
                                    .font(.caption2)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine().foregroundStyle(Theme.separator)
                        AxisValueLabel {
                            if let bpm = value.as(Double.self) {
                                Text(Formatters.decimal(bpm, maxDigits: 0))
                                    .font(.caption2)
                            }
                        }
                    }
                }
                .chartXSelection(value: $selectedHeartRateDate)
                .frame(height: 240)

                if let selectedSample {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Label(Formatters.time(selectedSample.timestamp), systemImage: "clock")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Text(Formatters.heartRate(selectedSample.bpm))
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(Theme.health)
                            .monospacedDigit()
                    }
                    .padding(12)
                    .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityElement(children: .combine)
                } else {
                    Text("Tocca il grafico per leggere il valore di un campione.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .cardStyle()
    }

    // MARK: Origine

    private var originCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Origine e dati importati",
                subtitle: "Informazioni fornite da Apple Salute per questo allenamento."
            )

            HealthDetailRow(label: "Fonte", value: workout.sourceName.isEmpty ? "Non disponibile" : workout.sourceName, symbol: "square.stack.3d.up.fill")
            HealthDetailRow(label: "Bundle identifier della fonte", value: workout.sourceBundleID.isEmpty ? "Non disponibile" : workout.sourceBundleID, symbol: "app.badge")
            HealthDetailRow(label: "Dispositivo", value: workout.deviceName ?? "Non disponibile", symbol: "applewatch")
            HealthDetailRow(label: "Identificativo HealthKit", value: workout.healthKitUUID, symbol: "number", monospaced: true)
            HealthDetailRow(label: "Importato il", value: Formatters.dateTime(workout.importedAt), symbol: "arrow.down.circle.fill")

            InfoBanner(
                text: "Dati letti da Apple Salute e salvati solo su questo dispositivo. Forma non scrive dati in Apple Salute. I valori non disponibili non vengono stimati né completati automaticamente.",
                symbol: "lock.shield.fill",
                tint: Theme.health
            )
        }
        .cardStyle()
    }
}

private struct HealthDetailRow: View {
    let label: String
    let value: String
    let symbol: String
    var monospaced: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.health)
                .frame(width: 24, height: 24)
                .background(Theme.health.opacity(0.10), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(monospaced ? .system(.caption, design: .monospaced) : .subheadline.weight(.semibold))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
