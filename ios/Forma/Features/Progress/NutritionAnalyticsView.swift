import Foundation
import SwiftUI
import SwiftData
import Charts

private enum NutritionAverageMode: String, CaseIterable, Identifiable, Hashable {
    case weekly
    case monthly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weekly: "Settimanale"
        case .monthly: "Mensile"
        }
    }
}

struct NutritionAnalyticsView: View {
    @Binding var filter: DateRangeFilter

    @Query(sort: \NutritionDay.date) private var days: [NutritionDay]
    @Query private var settingsList: [UserSettings]

    @State private var metric: MacroKind = .calories
    @State private var averageMode: NutritionAverageMode = .weekly
    @State private var selectedDayID: String?

    var body: some View {
        let interval = filter.resolvedInterval
        let summary = NutritionAnalytics.compute(days: days, interval: interval)
        let settings = settingsList.first

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                PeriodFilterView(filter: $filter)
                summaryGrid(summary)
                goalsCard(summary, settings: settings)
                dailyChartCard(summary, settings: settings)
                averagesCard(summary, settings: settings)
                regularityCard(summary)
                dailyListCard(summary)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .background(Theme.background.ignoresSafeArea())
        .onChange(of: filter) { _, _ in
            selectedDayID = nil
        }
        .onChange(of: metric) { _, _ in
            selectedDayID = nil
        }
    }

    // MARK: Riepilogo

    private func summaryGrid(_ summary: NutritionAnalyticsSummary) -> some View {
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        let avg = summary.dailyAverage
        let adherenceSubtitle: String = summary.plannedMeals > 0
            ? "\(summary.plannedConsumed) su \(summary.plannedMeals) pasti previsti"
            : "Nessun pasto previsto nel periodo"

        return LazyVGrid(columns: columns, spacing: 10) {
            StatTile(
                title: "Giorni registrati",
                value: "\(summary.recordedDayCount)",
                subtitle: "Giorni con almeno un alimento consumato",
                symbol: "calendar.badge.checkmark",
                tint: Theme.nutrition
            )
            StatTile(
                title: "Media giornaliera",
                value: Formatters.kcal(avg.calories),
                subtitle: "P \(Formatters.grams(avg.protein)) · C \(Formatters.grams(avg.carbs)) · G \(Formatters.grams(avg.fat))",
                symbol: "chart.bar.fill",
                tint: Theme.energy
            )
            StatTile(
                title: "Aderenza pasti previsti",
                value: summary.adherenceFraction.map { Formatters.percent($0) } ?? "—",
                subtitle: adherenceSubtitle,
                symbol: "checkmark.seal.fill",
                tint: Theme.completed
            )
            StatTile(
                title: "Pasti fuori piano",
                value: "\(summary.unplannedMeals)",
                subtitle: "Pasti consumati non collegati a un pasto previsto",
                symbol: "plus.circle.fill",
                tint: Theme.progress
            )
        }
    }

    // MARK: Obiettivi

    private func goalsCard(_ summary: NutritionAnalyticsSummary, settings: UserSettings?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Obiettivi e media giornaliera",
                subtitle: "Confronto tra la media dei giorni registrati e gli obiettivi giornalieri impostati."
            )

            if let settings, settings.hasAnyGoal {
                MacroProgressList(totals: summary.dailyAverage, settings: settings, showsCalories: true)
                Text("Medie calcolate su \(summary.recordedDayCount) \(summary.recordedDayCount == 1 ? "giorno registrato" : "giorni registrati") nel periodo. Gli obiettivi non impostati non vengono mostrati.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    NavigationLink {
                        GoalsSettingsView()
                    } label: {
                        Label("Modifica obiettivi", systemImage: "target")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Theme.nutrition)
                    }
                }
            } else {
                Text("Nessun obiettivo giornaliero impostato. Gli obiettivi sono facoltativi e servono solo per confrontare i valori registrati.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                NavigationLink {
                    GoalsSettingsView()
                } label: {
                    Label("Imposta obiettivi", systemImage: "target")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(Theme.nutrition)
                .controlSize(.large)
            }
        }
        .cardStyle()
    }

    // MARK: Grafico giornaliero

    private func dailyChartCard(_ summary: NutritionAnalyticsSummary, settings: UserSettings?) -> some View {
        let goal = metric.goal(in: settings)
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Andamento giornaliero",
                subtitle: "Valori realmente consumati giorno per giorno. Tocca una barra per il dettaglio."
            )

            Picker("Valore mostrato", selection: $metric) {
                ForEach(MacroKind.allCases) { kind in
                    Text(kind.shortTitle).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Valore mostrato nel grafico")

            if summary.daily.isEmpty {
                EmptyStateView(
                    symbol: "chart.bar.xaxis",
                    title: "Nessun dato alimentare",
                    message: "Registra i pasti consumati dal calendario alimentazione per visualizzare grafici e medie."
                )
            } else {
                Chart {
                    ForEach(summary.daily) { day in
                        BarMark(
                            x: .value("Giorno", day.id),
                            y: .value(metric.title, metric.value(in: day.totals))
                        )
                        .foregroundStyle(Theme.macroColor(metric))
                        .cornerRadius(4)
                    }
                    if goal > 0 {
                        RuleMark(y: .value("Obiettivo", goal))
                            .foregroundStyle(Theme.brand)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            .annotation(position: .top, alignment: .leading) {
                                Text("Obiettivo \(metric.formattedCompact(goal))")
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
                            if let id = value.as(String.self), let day = summary.daily.first(where: { $0.id == id }) {
                                Text(Formatters.chartWeek(day.date))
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
                .chartXSelection(value: $selectedDayID)
                .frame(height: 230)

                if let selectedDayID, let day = summary.daily.first(where: { $0.id == selectedDayID }) {
                    selectedDayDetail(day, goal: goal)
                } else {
                    Text("Tocca una barra del grafico per visualizzare il dettaglio del giorno.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .cardStyle()
    }

    private func selectedDayDetail(_ day: DailyNutritionSummary, goal: Double) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Formatters.dateLong(day.date))
                    .font(.subheadline.weight(.bold))
                Spacer(minLength: 4)
                Text(metric.formattedCompact(metric.value(in: day.totals)))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.macroColor(metric))
                    .monospacedDigit()
            }
            if goal > 0 {
                Text("Obiettivo: \(metric.formattedCompact(goal)) · \(Formatters.percent(metric.value(in: day.totals) / goal))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text("Calorie \(Formatters.kcal(day.totals.calories)) · P \(Formatters.grams(day.totals.protein)) · C \(Formatters.grams(day.totals.carbs)) · G \(Formatters.grams(day.totals.fat))")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Pasti registrati: \(day.recordedMealCount) · Pasti previsti consumati: \(day.plannedConsumedCount) su \(day.plannedMealCount)")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            NavigationLink {
                NutritionDayView(date: day.date)
            } label: {
                Label("Apri giornata", systemImage: "arrow.up.right.square")
                    .font(.footnote.weight(.bold))
            }
            .buttonStyle(.bordered)
            .tint(Theme.nutrition)
            .controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: Medie settimanali e mensili

    private func averagesCard(_ summary: NutritionAnalyticsSummary, settings: UserSettings?) -> some View {
        let averages = averageMode == .weekly ? summary.weeklyAverages : summary.monthlyAverages
        let calorieGoal = MacroKind.calories.goal(in: settings)

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Medie settimanali e mensili",
                subtitle: "Media giornaliera dei valori registrati, raggruppata per settimana o per mese."
            )

            Picker("Raggruppamento", selection: $averageMode) {
                ForEach(NutritionAverageMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if averages.isEmpty {
                Text("Nessun giorno registrato nel periodo selezionato.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Chart {
                    ForEach(averages) { bucket in
                        BarMark(
                            x: .value("Periodo", bucket.id),
                            y: .value("Media calorie", bucket.average.calories)
                        )
                        .foregroundStyle(Theme.nutrition)
                        .cornerRadius(5)
                    }
                    if calorieGoal > 0 {
                        RuleMark(y: .value("Obiettivo", calorieGoal))
                            .foregroundStyle(Theme.brand)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) { value in
                        AxisGridLine().foregroundStyle(Theme.separator)
                        AxisTick().foregroundStyle(Theme.separator)
                        AxisValueLabel {
                            if let id = value.as(String.self), let bucket = averages.first(where: { $0.id == id }) {
                                Text(averageShortLabel(bucket))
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
                .frame(height: 190)

                Text("Media delle calorie giornaliere per \(averageMode == .weekly ? "settimana" : "mese"). Le barre includono solo i giorni con almeno un alimento consumato registrato.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 8) {
                    ForEach(averages) { bucket in
                        averageRow(bucket)
                    }
                }
            }
        }
        .cardStyle()
    }

    private func averageShortLabel(_ bucket: NutritionBucketAverage) -> String {
        if averageMode == .weekly {
            return Formatters.chartWeek(bucket.start)
        }
        return Formatters.chartMonth(bucket.start)
    }

    private func averageRow(_ bucket: NutritionBucketAverage) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(bucket.label)
                    .font(.subheadline.weight(.bold))
                Text("Media su \(bucket.dayCount) \(bucket.dayCount == 1 ? "giorno registrato" : "giorni registrati")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("P \(Formatters.grams(bucket.average.protein)) · C \(Formatters.grams(bucket.average.carbs)) · G \(Formatters.grams(bucket.average.fat))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Text(Formatters.kcal(bucket.average.calories))
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(Theme.nutrition)
                .monospacedDigit()
        }
        .padding(11)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: Regolarità

    private func regularityCard(_ summary: NutritionAnalyticsSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Regolarità dei pasti",
                subtitle: "Quanti pasti previsti sono stati segnati come consumati e quanti pasti sono stati registrati fuori piano."
            )

            if let fraction = summary.adherenceFraction {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text("Pasti previsti consumati")
                            .font(.footnote.weight(.semibold))
                        Spacer(minLength: 4)
                        Text("\(summary.plannedConsumed) su \(summary.plannedMeals) · \(Formatters.percent(fraction))")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(Theme.completed)
                    }
                    ProgressView(value: min(max(fraction, 0), 1))
                        .tint(Theme.completed)
                }
            } else {
                Text("Nessun pasto previsto nel periodo selezionato: l'aderenza non è calcolabile.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(Theme.progress)
                Text("Pasti consumati fuori piano: \(summary.unplannedMeals)")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Text("I dati descrivono la regolarità rispetto al piano alimentare. Non indicano relazioni di causa-effetto tra alimentazione e prestazioni sportive.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .cardStyle()
    }

    // MARK: Elenco giornate

    private func dailyListCard(_ summary: NutritionAnalyticsSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Giornate registrate",
                subtitle: "Tocca una giornata per consultare e modificare i pasti."
            )

            if summary.daily.isEmpty {
                Text("Nessuna giornata con alimenti consumati registrati nel periodo.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(summary.daily.reversed())) { day in
                        NavigationLink {
                            NutritionDayView(date: day.date)
                        } label: {
                            dailyRow(day)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .cardStyle()
    }

    private func dailyRow(_ day: DailyNutritionSummary) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "calendar")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.nutrition)
                .frame(width: 32, height: 32)
                .background(Theme.nutrition.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(Formatters.dateLong(day.date))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                Text("\(day.recordedMealCount) \(day.recordedMealCount == 1 ? "pasto registrato" : "pasti registrati") · previsti consumati \(day.plannedConsumedCount) su \(day.plannedMealCount)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("P \(Formatters.grams(day.totals.protein)) · C \(Formatters.grams(day.totals.carbs)) · G \(Formatters.grams(day.totals.fat))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 4) {
                Text(Formatters.kcal(day.totals.calories))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.nutrition)
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(11)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
