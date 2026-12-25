import Foundation
import SwiftUI
import SwiftData
import Charts

struct ExerciseProgressView: View {
    let exerciseKey: String
    let interval: DateInterval

    @Query(sort: \WorkoutSession.startDate, order: .reverse) private var sessions: [WorkoutSession]
    @State private var metric: ExerciseMetric = .maxWeight
    @State private var selectedPointID: String?

    private var history: ExerciseHistory? {
        let completed = sessions.filter { $0.completedAt != nil }
        return ExerciseAnalytics.histories(from: completed).first { $0.key == exerciseKey }
    }

    var body: some View {
        Group {
            if let history {
                content(history)
            } else {
                ContentUnavailableView(
                    "Esercizio non trovato",
                    systemImage: "figure.strengthtraining.traditional",
                    description: Text("Non ci sono serie completate per questo esercizio.")
                )
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Andamento esercizio")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(_ history: ExerciseHistory) -> some View {
        let points = history.points(within: interval)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                headerCard(history, points: points)
                recordsCard(history)
                chartCard(history, points: points)
                sessionsCard(history, points: points)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
    }

    // MARK: Intestazione

    private func headerCard(_ history: ExerciseHistory, points: [ExerciseSessionPoint]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.title2.weight(.semibold))
                    .frame(width: 48, height: 48)
                    .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(history.name)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Periodo: \(Formatters.rangeLabel(interval))")
                        .font(.subheadline)
                        .opacity(0.9)
                }
            }
            Text("\(points.count) \(points.count == 1 ? "sessione" : "sessioni") nel periodo · \(history.sessionCount) \(history.sessionCount == 1 ? "sessione" : "sessioni") in totale")
                .font(.footnote.weight(.semibold))
                .opacity(0.9)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.progressGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 8)
    }

    // MARK: Record

    private func recordsCard(_ history: ExerciseHistory) -> some View {
        let records = history.records
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Record personali",
                subtitle: "Calcolati su tutto lo storico, solo serie completate."
            )
            HStack(alignment: .top, spacing: 8) {
                recordTile(
                    title: "Carico massimo",
                    value: records.maxWeight.map { Formatters.kg($0) } ?? "—",
                    detail: records.maxWeightDate.map { date in
                        "\(records.maxWeightReps.map { "× \($0) rip." } ?? "") · \(Formatters.dateShort(date))"
                    } ?? "Nessun carico registrato",
                    tint: Theme.energy
                )
                recordTile(
                    title: "Ripetizioni massime",
                    value: records.maxReps.map { "\($0)" } ?? "—",
                    detail: records.maxRepsDate.map { date in
                        "\(records.maxRepsWeight.map { $0 > 0 ? Formatters.kg($0) : "corpo libero" } ?? "") · \(Formatters.dateShort(date))"
                    } ?? "Nessuna serie completata",
                    tint: Theme.scheduled
                )
                recordTile(
                    title: "Volume massimo",
                    value: records.maxVolume.map { Formatters.kg($0) } ?? "—",
                    detail: records.maxVolumeDate.map { Formatters.dateShort($0) } ?? "Nessun carico registrato",
                    tint: Theme.progress
                )
            }
        }
        .cardStyle()
    }

    private func recordTile(title: String, value: String, detail: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Text(value)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(value), \(detail)")
    }

    // MARK: Grafico

    private func chartCard(_ history: ExerciseHistory, points: [ExerciseSessionPoint]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Progressione",
                subtitle: "Andamento per sessione nel periodo selezionato."
            )

            Picker("Metrica", selection: $metric) {
                ForEach(ExerciseMetric.allCases) { item in
                    Text(item.shortTitle).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: metric) { _, _ in
                selectedPointID = nil
            }

            let selectedPoint = points.first { $0.id.uuidString == selectedPointID }
            let hasMetricData = points.contains { metric.value(for: $0) > 0 }

            if points.isEmpty {
                Text("Nessuna sessione con questo esercizio nel periodo selezionato. Torna ai Progressi e cambia il filtro periodo per vedere lo storico.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !hasMetricData {
                InfoBanner(
                    text: messageForMissingMetric(),
                    symbol: "info.circle.fill",
                    tint: Theme.progress
                )
            } else {
                Chart {
                    ForEach(points) { point in
                        LineMark(
                            x: .value("Sessione", point.id.uuidString),
                            y: .value(metric.title, metric.value(for: point))
                        )
                        .foregroundStyle(Theme.progress)
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))

                        PointMark(
                            x: .value("Sessione", point.id.uuidString),
                            y: .value(metric.title, metric.value(for: point))
                        )
                        .foregroundStyle(Theme.progress)
                        .symbolSize(60)
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) { value in
                        AxisGridLine().foregroundStyle(Theme.separator)
                        AxisTick().foregroundStyle(Theme.separator)
                        AxisValueLabel {
                            if let id = value.as(String.self), let point = points.first(where: { $0.id.uuidString == id }) {
                                Text(Formatters.dateCompact(point.date))
                                    .font(.caption2)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine().foregroundStyle(Theme.separator)
                        AxisValueLabel {
                            if let number = value.as(Double.self) {
                                Text(metric == .reps ? Formatters.decimal(number, maxDigits: 0) : Formatters.decimal(number, maxDigits: 0))
                                    .font(.caption2)
                            }
                        }
                    }
                }
                .chartXSelection(value: $selectedPointID)
                .frame(height: 230)

                if let selectedPoint {
                    pointDetail(selectedPoint)
                } else {
                    Text("Tocca un punto del grafico per visualizzare i valori della sessione.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .cardStyle()
    }

    private func messageForMissingMetric() -> String {
        switch metric {
        case .maxWeight: "Nessun carico è stato registrato per questo esercizio nel periodo: nelle serie completate il peso è 0 kg (corpo libero). Seleziona Ripetizioni per vedere l'andamento."
        case .volume: "Il volume è 0 perché nessuna serie completata nel periodo ha un carico maggiore di zero. Seleziona Ripetizioni per vedere l'andamento."
        case .reps: "Nessuna ripetizione è stata registrata nelle serie completate del periodo."
        }
    }

    private func pointDetail(_ point: ExerciseSessionPoint) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(Formatters.dateLong(point.date))
                    .font(.subheadline.weight(.bold))
                Spacer(minLength: 4)
                Text(metric.formatted(metric.value(for: point)))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.progress)
                    .monospacedDigit()
            }
            if !point.planName.isEmpty {
                Text("Scheda: \(point.planName)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text("Serie completate: \(point.sets) · Ripetizioni: \(point.totalReps) · Carico massimo: \(Formatters.kg(point.maxWeight)) · Volume: \(Formatters.kg(point.volume))")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: Sessioni e serie

    private func sessionsCard(_ history: ExerciseHistory, points: [ExerciseSessionPoint]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Sessioni nel periodo",
                subtitle: "Apri una sessione per vedere il dettaglio delle singole serie."
            )

            if points.isEmpty {
                Text("Nessuna sessione da mostrare per il periodo selezionato.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(points.reversed().enumerated()), id: \.element.id) { index, point in
                        let sets = history.sets.filter { $0.sessionID == point.sessionID }
                        if index > 0 {
                            Divider().overlay(Theme.separator).padding(.vertical, 8)
                        }
                        DisclosureRow(
                            title: Formatters.dateLong(point.date),
                            subtitle: pointSubtitle(point)
                        ) {
                            VStack(spacing: 6) {
                                if sets.isEmpty {
                                    Text("Nessuna serie completata registrata.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                } else {
                                    ForEach(sets) { set in
                                        HStack(spacing: 8) {
                                            Text("Serie \(set.setNumber)")
                                                .frame(width: 58, alignment: .leading)
                                            Text("\(set.reps) rip.")
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                            Text(Formatters.kg(set.weight))
                                                .frame(maxWidth: .infinity, alignment: .trailing)
                                            Text(Formatters.kg(set.volume))
                                                .frame(maxWidth: .infinity, alignment: .trailing)
                                                .foregroundStyle(Theme.progress)
                                        }
                                        .font(.caption.monospacedDigit())
                                        .padding(.vertical, 7)
                                        .padding(.horizontal, 9)
                                        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    }
                                    HStack(spacing: 8) {
                                        Text("Serie").frame(width: 58, alignment: .leading)
                                        Text("Rip.").frame(maxWidth: .infinity, alignment: .leading)
                                        Text("Peso").frame(maxWidth: .infinity, alignment: .trailing)
                                        Text("Volume").frame(maxWidth: .infinity, alignment: .trailing)
                                    }
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 9)
                                }
                            }
                        }
                    }
                }
            }
        }
        .cardStyle()
    }

    private func pointSubtitle(_ point: ExerciseSessionPoint) -> String {
        var parts: [String] = []
        if !point.planName.isEmpty { parts.append(point.planName) }
        parts.append("Carico max \(Formatters.kg(point.maxWeight))")
        parts.append("Volume \(Formatters.kg(point.volume))")
        parts.append("\(point.totalReps) rip.")
        return parts.joined(separator: " · ")
    }
}
