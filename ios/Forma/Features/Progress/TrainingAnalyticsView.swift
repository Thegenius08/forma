import Foundation
import SwiftUI
import SwiftData
import Charts

struct TrainingAnalyticsView: View {
    @Binding var filter: DateRangeFilter

    @Query(sort: \WorkoutSession.startDate, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \CalendarEvent.date) private var events: [CalendarEvent]
    @Query(sort: \HealthWorkout.startDate, order: .reverse) private var healthWorkouts: [HealthWorkout]

    @State private var selectedBucketID: String?

    var body: some View {
        let interval = filter.resolvedInterval
        let summary = TrainingAnalytics.compute(sessions: sessions, events: events, healthWorkouts: healthWorkouts, interval: interval)
        let histories = ExerciseAnalytics.histories(from: sessions.filter { $0.completedAt != nil })
        let tracked = histories.filter { !$0.points(within: interval).isEmpty }
        let records = histories.filter { $0.records.hasAnyRecord }

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                PeriodFilterView(filter: $filter)

                summaryGrid(summary)
                frequencyCard(summary)
                recordsSection(records, interval: interval)
                exerciseSection(tracked, interval: interval)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .background(Theme.background.ignoresSafeArea())
        .onChange(of: filter) { _, _ in
            selectedBucketID = nil
        }
    }

    // MARK: Riepilogo

    private func summaryGrid(_ summary: TrainingAnalyticsSummary) -> some View {
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        let durationSubtitle: String = summary.hasHealthData
            ? "+ Apple Watch: \(Formatters.duration(seconds: summary.healthDuration))"
            : "Solo allenamenti registrati nell'app"
        let adherenceSubtitle: String = summary.totalEvents > 0
            ? "\(summary.completedEvents) su \(summary.totalEvents) eventi"
            : "Nessun evento nel periodo"
        let setsSubtitle: String = summary.completedSets > 0
            ? "\(Formatters.integer(summary.totalReps)) ripetizioni totali"
            : "Nessuna serie completata"
        var averageParts: [String] = []
        if let weekly = summary.averagePerWeek {
            averageParts.append("Media \(Formatters.decimal(weekly, maxDigits: 1)) a settimana")
        }
        if let monthly = summary.averagePerMonth {
            averageParts.append("\(Formatters.decimal(monthly, maxDigits: 1)) al mese")
        }
        let frequencySubtitle: String = averageParts.isEmpty
            ? "Seleziona almeno una settimana per le medie"
            : averageParts.joined(separator: " · ")

        return LazyVGrid(columns: columns, spacing: 10) {
            StatTile(
                title: "Allenamenti in app",
                value: "\(summary.sessions.count)",
                subtitle: frequencySubtitle,
                symbol: "iphone",
                tint: Theme.brand
            )
            StatTile(
                title: "Apple Watch",
                value: "\(summary.healthCount)",
                subtitle: "Allenamenti importati da Apple Salute",
                symbol: "applewatch",
                tint: Theme.health
            )
            StatTile(
                title: "Durata in app",
                value: Formatters.duration(seconds: summary.totalDuration),
                subtitle: durationSubtitle,
                symbol: "clock.fill",
                tint: Theme.scheduled
            )
            StatTile(
                title: "Volume sollevato",
                value: summary.hasVolumeData ? Formatters.kg(summary.totalVolume) : "Non disponibile",
                subtitle: summary.hasVolumeData ? "Solo serie completate con carico" : "Nessun carico registrato nel periodo",
                symbol: "scalemass.fill",
                tint: Theme.energy
            )
            StatTile(
                title: "Aderenza al piano",
                value: summary.adherenceFraction.map { Formatters.percent($0) } ?? "—",
                subtitle: adherenceSubtitle,
                symbol: "checkmark.seal.fill",
                tint: Theme.progress
            )
            StatTile(
                title: "Serie completate",
                value: "\(summary.completedSets)",
                subtitle: setsSubtitle,
                symbol: "repeat",
                tint: Theme.brand
            )
        }
    }

    // MARK: Grafico frequenza

    private func frequencyCard(_ summary: TrainingAnalyticsSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Frequenza allenamenti",
                subtitle: "Allenamenti per \(summary.granularity.singular) nel periodo selezionato. Le serie sono distinte per origine."
            )

            if summary.sessions.isEmpty && summary.healthCount == 0 {
                EmptyStateView(
                    symbol: "chart.bar.xaxis",
                    title: "Nessun allenamento nel periodo",
                    message: "Completa un allenamento in app o sincronizza Apple Salute per vedere il grafico."
                )
            } else {
                Chart {
                    ForEach(summary.buckets) { bucket in
                        BarMark(
                            x: .value("Periodo", bucket.id),
                            y: .value("Allenamenti", bucket.appCount)
                        )
                        .foregroundStyle(by: .value("Origine", "In app"))
                        .position(by: .value("Origine", "In app"))
                        .cornerRadius(4)

                        if summary.hasHealthData {
                            BarMark(
                                x: .value("Periodo", bucket.id),
                                y: .value("Allenamenti", bucket.healthCount)
                            )
                            .foregroundStyle(by: .value("Origine", "Apple Watch"))
                            .position(by: .value("Origine", "Apple Watch"))
                            .cornerRadius(4)
                        }
                    }
                }
                .chartForegroundStyleScale(["In app": Theme.brand, "Apple Watch": Theme.health])
                .chartLegend(summary.hasHealthData ? .visible : .hidden)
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
                .frame(height: 220)

                if let selectedBucketID, let bucket = summary.buckets.first(where: { $0.id == selectedBucketID }) {
                    bucketDetail(bucket, hasHealth: summary.hasHealthData)
                } else {
                    Text("Tocca una barra del grafico per visualizzare il dettaglio del periodo.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .cardStyle()
    }

    private func bucketDetail(_ bucket: TrainingBucketStat, hasHealth: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(detailPeriodLabel(bucket))
                .font(.subheadline.weight(.bold))
            Text("In app: \(bucket.appCount) allenamenti · \(Formatters.duration(seconds: bucket.appDuration))\(bucket.volume > 0 ? " · volume \(Formatters.kg(bucket.volume))" : "")")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if hasHealth {
                Text("Apple Watch: \(bucket.healthCount) allenamenti · \(Formatters.duration(seconds: bucket.healthDuration))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func detailPeriodLabel(_ bucket: TrainingBucketStat) -> String {
        let start = AppCalendar.startOfDay(bucket.start)
        let last = AppCalendar.startOfDay(max(bucket.start, bucket.end.addingTimeInterval(-1)))
        if AppCalendar.isSameDay(start, last) {
            return Formatters.dateLong(start)
        }
        return "\(Formatters.dateShort(start)) – \(Formatters.dateShort(last))"
    }

    // MARK: Record personali

    private func recordsSection(_ records: [ExerciseHistory], interval: DateInterval) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Record personali",
                subtitle: "Migliori prestazioni su tutto lo storico, calcolate solo sulle serie contrassegnate come completate."
            )

            if records.isEmpty {
                Text("Completa almeno una serie con ripetizioni per registrare i tuoi primi record personali.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 8) {
                    ForEach(records) { history in
                        NavigationLink {
                            ExerciseProgressView(exerciseKey: history.key, interval: interval)
                        } label: {
                            PersonalRecordRow(history: history)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .cardStyle()
    }

    // MARK: Andamento esercizi

    private func exerciseSection(_ tracked: [ExerciseHistory], interval: DateInterval) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Andamento per esercizio",
                subtitle: "Apri un esercizio per grafici di carico, volume e ripetizioni, record e dettaglio delle serie."
            )

            if tracked.isEmpty {
                Text("Nessun esercizio con serie completate nel periodo selezionato.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(tracked) { history in
                        NavigationLink {
                            ExerciseProgressView(exerciseKey: history.key, interval: interval)
                        } label: {
                            ExerciseTrendRow(history: history, points: history.points(within: interval))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .cardStyle()
    }
}

struct PersonalRecordRow: View {
    let history: ExerciseHistory

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(history.name)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Spacer(minLength: 4)
                Text("\(history.sessionCount) \(history.sessionCount == 1 ? "sessione" : "sessioni")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.tertiary)
            }

            HStack(alignment: .top, spacing: 8) {
                recordColumn(
                    title: "Carico massimo",
                    value: history.records.maxWeight.map { "\(Formatters.kg($0))" } ?? "—",
                    detail: history.records.maxWeightReps.map { "× \($0) rip." } ?? "solo corpo libero",
                    tint: Theme.energy
                )
                recordColumn(
                    title: "Ripetizioni max",
                    value: history.records.maxReps.map { "\($0)" } ?? "—",
                    detail: history.records.maxRepsWeight.map { $0 > 0 ? Formatters.kg($0) : "corpo libero" } ?? "nessuna serie",
                    tint: Theme.scheduled
                )
                recordColumn(
                    title: "Volume massimo",
                    value: history.records.maxVolume.map { Formatters.kg($0) } ?? "—",
                    detail: history.records.maxVolumeDate.map { Formatters.dateCompact($0) } ?? "nessun carico",
                    tint: Theme.progress
                )
            }
        }
        .padding(12)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func recordColumn(title: String, value: String, detail: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(value)
                .font(.system(.footnote, design: .rounded, weight: .bold))
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ExerciseTrendRow: View {
    let history: ExerciseHistory
    let points: [ExerciseSessionPoint]

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "chart.xyaxis.line")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.progress)
                .frame(width: 32, height: 32)
                .background(Theme.progress.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(history.name)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text("\(points.count) \(points.count == 1 ? "sessione" : "sessioni") nel periodo")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let latest = points.last {
                    Text(latestSummary(latest))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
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

    private func latestSummary(_ point: ExerciseSessionPoint) -> String {
        var parts: [String] = []
        parts.append(point.maxWeight > 0 ? "Carico max \(Formatters.kg(point.maxWeight))" : "Corpo libero")
        if point.volume > 0 {
            parts.append("Volume \(Formatters.kg(point.volume))")
        }
        parts.append("\(point.totalReps) rip.")
        return parts.joined(separator: " · ")
    }
}
