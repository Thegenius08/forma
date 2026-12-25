import Foundation
import SwiftUI
import SwiftData
import Charts

private enum HeartRateMetric: String, CaseIterable, Identifiable, Hashable {
    case average
    case maximum

    var id: String { rawValue }

    var title: String {
        switch self {
        case .average: "Media"
        case .maximum: "Massima"
        }
    }

    var chartTitle: String {
        switch self {
        case .average: "Frequenza cardiaca media"
        case .maximum: "Frequenza cardiaca massima"
        }
    }

    func value(for workout: HealthWorkout) -> Double? {
        switch self {
        case .average: workout.averageHeartRate
        case .maximum: workout.maxHeartRate
        }
    }
}

struct HealthAnalyticsView: View {
    @Binding var filter: DateRangeFilter

    @Environment(AppRouter.self) private var router
    @Query(sort: \HealthWorkout.startDate, order: .reverse) private var workouts: [HealthWorkout]

    @State private var selectedBucketID: String?
    @State private var heartRateMetric: HeartRateMetric = .average
    @State private var selectedWorkoutID: String?

    var body: some View {
        let interval = filter.resolvedInterval
        let summary = HealthAnalytics.compute(workouts: workouts, interval: interval)

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                PeriodFilterView(filter: $filter)

                if workouts.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        EmptyStateView(
                            symbol: "heart.text.square.fill",
                            title: "Nessun dato da Apple Salute",
                            message: "Collega Apple Salute e sincronizza per importare gli allenamenti registrati con Apple Watch. I dati vengono letti solo dal dispositivo."
                        )
                        Button {
                            router.selectedTab = .settings
                        } label: {
                            Label("Apri Impostazioni", systemImage: "gearshape.fill")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.health)
                        .controlSize(.large)
                    }
                    .cardStyle()
                } else {
                    summaryGrid(summary)
                    frequencyCard(summary)
                    heartRateCard(summary)
                    activitiesCard(summary)
                    workoutsCard(summary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .background(Theme.background.ignoresSafeArea())
        .onChange(of: filter) { _, _ in
            selectedBucketID = nil
            selectedWorkoutID = nil
        }
        .onChange(of: heartRateMetric) { _, _ in
            selectedWorkoutID = nil
        }
    }

    // MARK: Riepilogo

    private func summaryGrid(_ summary: HealthAnalyticsSummary) -> some View {
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        let maxHeartRate = summary.workouts.compactMap(\.maxHeartRate).max()
        let energySubtitle: String = summary.activeEnergyCount > 0
            ? "Somma su \(summary.activeEnergyCount) \(summary.activeEnergyCount == 1 ? "allenamento" : "allenamenti") con dato"
            : "Nessun dato disponibile nel periodo"
        let distanceSubtitle: String = summary.distanceCount > 0
            ? "Somma su \(summary.distanceCount) \(summary.distanceCount == 1 ? "allenamento" : "allenamenti") con distanza"
            : "Nessun dato disponibile nel periodo"
        let averageHRSubtitle: String = summary.heartRateCount > 0
            ? "Media pesata sulla durata su \(summary.heartRateCount) \(summary.heartRateCount == 1 ? "allenamento" : "allenamenti")"
            : "Nessun dato disponibile nel periodo"

        return LazyVGrid(columns: columns, spacing: 10) {
            StatTile(
                title: "Allenamenti Apple Watch",
                value: "\(summary.totalCount)",
                subtitle: "Importati da Apple Salute nel periodo",
                symbol: "applewatch",
                tint: Theme.health
            )
            StatTile(
                title: "Durata totale",
                value: Formatters.duration(seconds: summary.totalDuration),
                subtitle: "Somma delle durate registrate",
                symbol: "clock.fill",
                tint: Theme.scheduled
            )
            StatTile(
                title: "Calorie attive",
                value: summary.activeEnergyCount > 0 ? Formatters.kcal(summary.totalActiveEnergy) : "Non disponibile",
                subtitle: energySubtitle,
                symbol: "flame.fill",
                tint: Theme.energy
            )
            StatTile(
                title: "Distanza",
                value: summary.distanceCount > 0 ? Formatters.distance(meters: summary.totalDistanceMeters) : "Non disponibile",
                subtitle: distanceSubtitle,
                symbol: "location.fill",
                tint: Theme.brand
            )
            StatTile(
                title: "Frequenza cardiaca media",
                value: summary.averageHeartRate.map { Formatters.heartRate($0) } ?? "Non disponibile",
                subtitle: averageHRSubtitle,
                symbol: "heart.fill",
                tint: Theme.health
            )
            StatTile(
                title: "Frequenza cardiaca massima",
                value: maxHeartRate.map { Formatters.heartRate($0) } ?? "Non disponibile",
                subtitle: maxHeartRate == nil ? "Nessun dato disponibile nel periodo" : "Valore più alto tra gli allenamenti con dato",
                symbol: "waveform.path.ecg",
                tint: Theme.health
            )
        }
    }

    // MARK: Frequenza

    private func frequencyCard(_ summary: HealthAnalyticsSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Frequenza Apple Watch",
                subtitle: "Allenamenti importati per periodo. Tocca una barra per il dettaglio."
            )

            if summary.totalCount == 0 {
                Text("Nessun allenamento Apple Watch nel periodo selezionato.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Chart {
                    ForEach(summary.buckets) { bucket in
                        BarMark(
                            x: .value("Periodo", bucket.id),
                            y: .value("Allenamenti", bucket.count)
                        )
                        .foregroundStyle(Theme.health)
                        .cornerRadius(5)
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 6)) { value in
                        AxisGridLine().foregroundStyle(Theme.separator)
                        AxisTick().foregroundStyle(Theme.separator)
                        AxisValueLabel {
                            if let id = value.as(String.self), let bucket = summary.buckets.first(where: { $0.id == id }) {
                                Text(bucket.label)
                                    .font(.caption2)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine().foregroundStyle(Theme.separator)
                        AxisValueLabel()
                    }
                }
                .chartXSelection(value: $selectedBucketID)
                .frame(height: 200)

                if let selectedBucketID, let bucket = summary.buckets.first(where: { $0.id == selectedBucketID }) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(detailPeriodLabel(bucket))
                            .font(.subheadline.weight(.bold))
                        Text("\(bucket.count) \(bucket.count == 1 ? "allenamento" : "allenamenti") · durata \(Formatters.duration(seconds: bucket.duration))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Text("Tocca una barra del grafico per visualizzare il dettaglio del periodo.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .cardStyle()
    }

    private func detailPeriodLabel(_ bucket: HealthBucketStat) -> String {
        let start = AppCalendar.startOfDay(bucket.start)
        let last = AppCalendar.startOfDay(max(bucket.start, bucket.end.addingTimeInterval(-1)))
        if AppCalendar.isSameDay(start, last) {
            return Formatters.dateLong(start)
        }
        return "\(Formatters.dateShort(start)) – \(Formatters.dateShort(last))"
    }

    // MARK: Frequenza cardiaca

    private func heartRateCard(_ summary: HealthAnalyticsSummary) -> some View {
        let points = summary.workouts
            .filter { heartRateMetric.value(for: $0) != nil }
            .sorted { $0.startDate < $1.startDate }
        let selected = points.first { $0.healthKitUUID == selectedWorkoutID }

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Andamento frequenza cardiaca",
                subtitle: "Valori registrati da Apple Watch e letti da Apple Salute. I dati mancanti non vengono stimati."
            )

            Picker("Valore frequenza cardiaca", selection: $heartRateMetric) {
                ForEach(HeartRateMetric.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)

            if points.isEmpty {
                Text("Nessun dato di frequenza cardiaca disponibile per gli allenamenti del periodo selezionato.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Chart {
                    ForEach(points, id: \.healthKitUUID) { workout in
                        if let value = heartRateMetric.value(for: workout) {
                            LineMark(
                                x: .value("Allenamento", workout.healthKitUUID),
                                y: .value(heartRateMetric.chartTitle, value)
                            )
                            .foregroundStyle(Theme.health)
                            .interpolationMethod(.catmullRom)
                            .lineStyle(StrokeStyle(lineWidth: 2.5))

                            PointMark(
                                x: .value("Allenamento", workout.healthKitUUID),
                                y: .value(heartRateMetric.chartTitle, value)
                            )
                            .foregroundStyle(Theme.health)
                            .symbolSize(55)
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) { value in
                        AxisGridLine().foregroundStyle(Theme.separator)
                        AxisTick().foregroundStyle(Theme.separator)
                        AxisValueLabel {
                            if let id = value.as(String.self), let workout = points.first(where: { $0.healthKitUUID == id }) {
                                Text(Formatters.chartWeek(workout.startDate))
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
                                Text(Formatters.decimal(number, maxDigits: 0))
                                    .font(.caption2)
                            }
                        }
                    }
                }
                .chartXSelection(value: $selectedWorkoutID)
                .frame(height: 220)

                if let selected {
                    heartRateDetail(selected)
                } else {
                    Text("Tocca un punto del grafico per visualizzare il dettaglio dell'allenamento.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .cardStyle()
    }

    private func heartRateDetail(_ workout: HealthWorkout) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(workout.activityName)
                    .font(.subheadline.weight(.bold))
                Spacer(minLength: 4)
                Text(heartRateMetric.value(for: workout).map { Formatters.heartRate($0) } ?? "—")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.health)
                    .monospacedDigit()
            }
            Text(Formatters.dateTime(workout.startDate))
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text("FC media: \(workout.averageHeartRate.map { Formatters.heartRate($0) } ?? "non registrata") · FC massima: \(workout.maxHeartRate.map { Formatters.heartRate($0) } ?? "non registrata") · Campioni: \(workout.heartRateSamples.count)")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            NavigationLink {
                HealthWorkoutDetailView(workout: workout)
            } label: {
                Label("Apri dettaglio allenamento", systemImage: "arrow.up.right.square")
                    .font(.footnote.weight(.bold))
            }
            .buttonStyle(.bordered)
            .tint(Theme.health)
            .controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: Attività

    private func activitiesCard(_ summary: HealthAnalyticsSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Attività",
                subtitle: "Ripartizione degli allenamenti importati nel periodo."
            )

            if summary.activityBreakdown.isEmpty {
                Text("Nessuna attività nel periodo selezionato.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(summary.activityBreakdown) { item in
                        HStack(spacing: 10) {
                            Image(systemName: item.symbolName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .background(Theme.healthGradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.subheadline.weight(.semibold))
                                Text("\(item.count) \(item.count == 1 ? "allenamento" : "allenamenti") · \(Formatters.duration(seconds: item.duration))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            if item.energyCount > 0 {
                                Text(Formatters.kcal(item.energyKcal))
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(Theme.energy)
                            }
                        }
                        .padding(10)
                        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .cardStyle()
    }

    // MARK: Elenco allenamenti

    private func workoutsCard(_ summary: HealthAnalyticsSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Allenamenti Apple Watch",
                subtitle: "Tocca un allenamento per consultare tutti i dati importati e la frequenza cardiaca."
            )

            if summary.workouts.isEmpty {
                Text("Nessun allenamento Apple Watch nel periodo selezionato.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(summary.workouts) { workout in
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

struct HealthWorkoutRow: View {
    let workout: HealthWorkout

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: workout.symbolName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(Theme.healthGradient, in: RoundedRectangle(cornerRadius: 11, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(workout.activityName)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text(Formatters.dateTime(workout.startDate))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(rowSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !workout.sourceName.isEmpty {
                    Text("Origine: \(workout.sourceName)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.tertiary)
                .padding(.top, 6)
        }
        .padding(11)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var rowSummary: String {
        var parts: [String] = [Formatters.duration(seconds: workout.durationSeconds)]
        if let energy = workout.activeEnergyKcal {
            parts.append(Formatters.kcal(energy))
        }
        if let distance = workout.distanceMeters {
            parts.append(Formatters.distance(meters: distance))
        }
        if let heartRate = workout.averageHeartRate {
            parts.append("FC media \(Formatters.heartRate(heartRate))")
        }
        return parts.joined(separator: " · ")
    }
}
