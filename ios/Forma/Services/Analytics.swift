import Foundation
import SwiftData

// MARK: - Filtro periodo

enum AnalyticsPeriod: String, CaseIterable, Identifiable, Hashable, Sendable {
    case day
    case week
    case month
    case year
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .day: "Giorno"
        case .week: "Settimana"
        case .month: "Mese"
        case .year: "Anno"
        case .custom: "Personalizzato"
        }
    }
}

struct DateRangeFilter: Equatable, Sendable {
    var period: AnalyticsPeriod = .month
    var anchor: Date = Date()
    var customStart: Date = AppCalendar.startOfDay(AppCalendar.addingDays(-29, to: Date()))
    var customEnd: Date = AppCalendar.startOfDay(Date())

    var resolvedInterval: DateInterval {
        switch period {
        case .day:
            return AppCalendar.dayInterval(containing: anchor)
        case .week:
            return AppCalendar.weekInterval(containing: anchor)
        case .month:
            return AppCalendar.monthInterval(containing: anchor)
        case .year:
            return AppCalendar.yearInterval(containing: anchor)
        case .custom:
            let first = AppCalendar.startOfDay(Swift.min(customStart, customEnd))
            let last = AppCalendar.startOfDay(Swift.max(customStart, customEnd))
            return DateInterval(start: first, end: AppCalendar.addingDays(1, to: last))
        }
    }
}

enum AnalyticsDate {
    static func isIn(_ date: Date, _ interval: DateInterval) -> Bool {
        date >= interval.start && date < interval.end
    }
}

// MARK: - Bucket temporali

enum BucketGranularity: String, Sendable {
    case day
    case week
    case month

    var singular: String {
        switch self {
        case .day: "giorno"
        case .week: "settimana"
        case .month: "mese"
        }
    }

    var plural: String {
        switch self {
        case .day: "giorni"
        case .week: "settimane"
        case .month: "mesi"
        }
    }
}

/// Interfaccia comune a tutti i bucket temporali usati nelle analisi.
protocol TimeBucketRepresentable {
    var id: String { get }
    var start: Date { get }
    var end: Date { get }
}

struct TimeBucket: Identifiable, Hashable, Sendable, TimeBucketRepresentable {
    let id: String
    let start: Date
    let end: Date
    let label: String
}

@MainActor
enum AnalyticsBucketBuilder {
    static func granularity(for interval: DateInterval) -> BucketGranularity {
        let days = Swift.max(1, Int((interval.duration / 86_400).rounded()))
        if days <= 14 { return .day }
        if days <= 120 { return .week }
        return .month
    }

    static func buckets(for interval: DateInterval, granularity: BucketGranularity? = nil) -> [TimeBucket] {
        let selected = granularity ?? self.granularity(for: interval)
        var result: [TimeBucket] = []

        switch selected {
        case .day:
            var current = AppCalendar.startOfDay(interval.start)
            while current < interval.end {
                let next = AppCalendar.addingDays(1, to: current)
                let start = Swift.max(current, interval.start)
                let end = Swift.min(next, interval.end)
                if end > start {
                    result.append(
                        TimeBucket(
                            id: "d-\(AppCalendar.dayKey(current))",
                            start: start,
                            end: end,
                            label: Formatters.chartWeek(current)
                        )
                    )
                }
                current = next
            }
        case .week:
            var weekStart = AppCalendar.weekInterval(containing: interval.start).start
            while weekStart < interval.end {
                let next = AppCalendar.addingWeeks(1, to: weekStart)
                let start = Swift.max(weekStart, interval.start)
                let end = Swift.min(next, interval.end)
                if end > start {
                    result.append(
                        TimeBucket(
                            id: "w-\(AppCalendar.dayKey(weekStart))",
                            start: start,
                            end: end,
                            label: Formatters.chartWeek(weekStart)
                        )
                    )
                }
                weekStart = next
            }
        case .month:
            var monthStart = AppCalendar.startOfMonth(interval.start)
            while monthStart < interval.end {
                let next = AppCalendar.addingMonths(1, to: monthStart)
                let start = Swift.max(monthStart, interval.start)
                let end = Swift.min(next, interval.end)
                if end > start {
                    result.append(
                        TimeBucket(
                            id: "m-\(AppCalendar.dayKey(monthStart))",
                            start: start,
                            end: end,
                            label: Formatters.chartMonth(monthStart)
                        )
                    )
                }
                monthStart = next
            }
        }
        return result
    }

    /// Restituisce l'identificatore del bucket che contiene `date`.
    /// Generico per funzionare con `TimeBucket`, `TrainingBucketStat` e `HealthBucketStat`.
    static func bucketID<B: TimeBucketRepresentable>(for date: Date, in buckets: [B]) -> String? {
        if let match = buckets.first(where: { date >= $0.start && date < $0.end }) {
            return match.id
        }
        return buckets.last?.id
    }
}

// MARK: - Analisi allenamento

struct TrainingBucketStat: Identifiable, Hashable, Sendable, TimeBucketRepresentable {
    let id: String
    let label: String
    let start: Date
    let end: Date
    var appCount: Int = 0
    var healthCount: Int = 0
    var appDuration: TimeInterval = 0
    var healthDuration: TimeInterval = 0
    var volume: Double = 0
}

struct TrainingAnalyticsSummary {
    let interval: DateInterval
    let granularity: BucketGranularity
    let buckets: [TrainingBucketStat]
    let sessions: [WorkoutSession]
    let events: [CalendarEvent]
    let healthWorkouts: [HealthWorkout]
    let totalDuration: TimeInterval
    let totalVolume: Double
    let hasVolumeData: Bool
    let completedSets: Int
    let totalReps: Int
    let completedEvents: Int
    let pendingEvents: Int
    let skippedEvents: Int
    let totalEvents: Int
    let dueEvents: Int
    let dueCompletedEvents: Int
    let healthCount: Int
    let healthDuration: TimeInterval

    var adherenceFraction: Double? {
        guard dueEvents > 0 else { return nil }
        return Double(dueCompletedEvents) / Double(dueEvents)
    }

    private var intervalDays: Double {
        Swift.max(1, interval.duration / 86_400)
    }

    /// Media settimanale calcolata solo se il periodo copre almeno una settimana.
    var averagePerWeek: Double? {
        guard intervalDays >= 7 else { return nil }
        return Double(sessions.count) / (intervalDays / 7)
    }

    /// Media mensile calcolata solo se il periodo copre almeno 28 giorni.
    var averagePerMonth: Double? {
        guard intervalDays >= 28 else { return nil }
        return Double(sessions.count) / (intervalDays / 30.4375)
    }

    var hasHealthData: Bool { !healthWorkouts.isEmpty }
}

@MainActor
enum TrainingAnalytics {
    static func compute(
        sessions: [WorkoutSession],
        events: [CalendarEvent],
        healthWorkouts: [HealthWorkout],
        interval: DateInterval,
        now: Date = Date()
    ) -> TrainingAnalyticsSummary {
        let completed = sessions
            .filter { $0.completedAt != nil && AnalyticsDate.isIn($0.startDate, interval) }
            .sorted { $0.startDate < $1.startDate }
        let periodEvents = events.filter { $0.kind != .rest && AnalyticsDate.isIn($0.date, interval) }
        let periodHealth = healthWorkouts
            .filter { AnalyticsDate.isIn($0.startDate, interval) }
            .sorted { $0.startDate > $1.startDate }

        let granularity = AnalyticsBucketBuilder.granularity(for: interval)
        var buckets = AnalyticsBucketBuilder.buckets(for: interval, granularity: granularity).map {
            TrainingBucketStat(id: $0.id, label: $0.label, start: $0.start, end: $0.end)
        }
        var indexByID: [String: Int] = [:]
        for (index, bucket) in buckets.enumerated() {
            indexByID[bucket.id] = index
        }

        for session in completed {
            guard let bucketID = AnalyticsBucketBuilder.bucketID(for: session.startDate, in: buckets),
                  let index = indexByID[bucketID] else { continue }
            buckets[index].appCount += 1
            buckets[index].appDuration += session.durationSeconds
            buckets[index].volume += session.totalVolume
        }
        for workout in periodHealth {
            guard let bucketID = AnalyticsBucketBuilder.bucketID(for: workout.startDate, in: buckets),
                  let index = indexByID[bucketID] else { continue }
            buckets[index].healthCount += 1
            buckets[index].healthDuration += workout.durationSeconds
        }

        let totalDuration = completed.reduce(0) { $0 + $1.durationSeconds }
        let totalVolume = completed.reduce(0) { $0 + $1.totalVolume }
        let completedEvents = periodEvents.filter { $0.kind == .completed }.count
        let pendingEvents = periodEvents.filter { $0.kind == .scheduled }.count
        let skippedEvents = periodEvents.filter { $0.kind == .skipped }.count
        let today = AppCalendar.startOfDay(now)
        let dueEvents = periodEvents.filter { !($0.kind == .scheduled && AppCalendar.startOfDay($0.date) > today) }
        let dueCompletedEvents = dueEvents.filter { $0.kind == .completed }.count

        return TrainingAnalyticsSummary(
            interval: interval,
            granularity: granularity,
            buckets: buckets,
            sessions: completed,
            events: periodEvents,
            healthWorkouts: periodHealth,
            totalDuration: totalDuration,
            totalVolume: totalVolume,
            hasVolumeData: totalVolume > 0,
            completedSets: completed.reduce(0) { $0 + $1.completedSetCount },
            totalReps: completed.reduce(0) { $0 + $1.totalReps },
            completedEvents: completedEvents,
            pendingEvents: pendingEvents,
            skippedEvents: skippedEvents,
            totalEvents: periodEvents.count,
            dueEvents: dueEvents.count,
            dueCompletedEvents: dueCompletedEvents,
            healthCount: periodHealth.count,
            healthDuration: periodHealth.reduce(0) { $0 + $1.durationSeconds }
        )
    }
}

// MARK: - Analisi Apple Salute

struct HealthBucketStat: Identifiable, Hashable, Sendable, TimeBucketRepresentable {
    let id: String
    let label: String
    let start: Date
    let end: Date
    var count: Int = 0
    var duration: TimeInterval = 0
}

struct HealthActivityBreakdown: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let symbolName: String
    let count: Int
    let duration: TimeInterval
    let energyKcal: Double
    let energyCount: Int
}

struct HealthAnalyticsSummary {
    let interval: DateInterval
    let workouts: [HealthWorkout]
    let buckets: [HealthBucketStat]
    let totalCount: Int
    let totalDuration: TimeInterval
    let totalActiveEnergy: Double
    let activeEnergyCount: Int
    let totalDistanceMeters: Double
    let distanceCount: Int
    let averageHeartRate: Double?
    let heartRateCount: Int
    let activityBreakdown: [HealthActivityBreakdown]
}

@MainActor
enum HealthAnalytics {
    static func compute(workouts: [HealthWorkout], interval: DateInterval) -> HealthAnalyticsSummary {
        let period = workouts
            .filter { AnalyticsDate.isIn($0.startDate, interval) }
            .sorted { $0.startDate > $1.startDate }

        let granularity = AnalyticsBucketBuilder.granularity(for: interval)
        var buckets = AnalyticsBucketBuilder.buckets(for: interval, granularity: granularity).map {
            HealthBucketStat(id: $0.id, label: $0.label, start: $0.start, end: $0.end)
        }
        var indexByID: [String: Int] = [:]
        for (index, bucket) in buckets.enumerated() {
            indexByID[bucket.id] = index
        }
        for workout in period {
            guard let bucketID = AnalyticsBucketBuilder.bucketID(for: workout.startDate, in: buckets),
                  let index = indexByID[bucketID] else { continue }
            buckets[index].count += 1
            buckets[index].duration += workout.durationSeconds
        }

        let energyItems = period.compactMap(\.activeEnergyKcal)
        let distanceItems = period.compactMap(\.distanceMeters)

        let heartRateWorkouts = period.filter { $0.averageHeartRate != nil }
        var weightedSum = 0.0
        var weightTotal = 0.0
        for workout in heartRateWorkouts {
            guard let average = workout.averageHeartRate else { continue }
            let weight = Swift.max(1, workout.durationSeconds)
            weightedSum += average * weight
            weightTotal += weight
        }

        struct ActivityAccumulator {
            let name: String
            let symbol: String
            var count: Int
            var duration: TimeInterval
            var energy: Double
            var energyCount: Int
        }
        var activityMap: [String: ActivityAccumulator] = [:]
        for workout in period {
            var item = activityMap[workout.activityName] ?? ActivityAccumulator(
                name: workout.activityName,
                symbol: workout.symbolName,
                count: 0,
                duration: 0,
                energy: 0,
                energyCount: 0
            )
            item.count += 1
            item.duration += workout.durationSeconds
            if let energy = workout.activeEnergyKcal {
                item.energy += energy
                item.energyCount += 1
            }
            activityMap[workout.activityName] = item
        }
        let breakdown = activityMap.values
            .map {
                HealthActivityBreakdown(
                    id: $0.name,
                    name: $0.name,
                    symbolName: $0.symbol,
                    count: $0.count,
                    duration: $0.duration,
                    energyKcal: $0.energy,
                    energyCount: $0.energyCount
                )
            }
            .sorted { $0.count == $1.count ? $0.name < $1.name : $0.count > $1.count }

        return HealthAnalyticsSummary(
            interval: interval,
            workouts: period,
            buckets: buckets,
            totalCount: period.count,
            totalDuration: period.reduce(0) { $0 + $1.durationSeconds },
            totalActiveEnergy: energyItems.reduce(0, +),
            activeEnergyCount: energyItems.count,
            totalDistanceMeters: distanceItems.reduce(0, +),
            distanceCount: distanceItems.count,
            averageHeartRate: weightTotal > 0 ? weightedSum / weightTotal : nil,
            heartRateCount: heartRateWorkouts.count,
            activityBreakdown: breakdown
        )
    }
}

// MARK: - Analisi per esercizio e record personali

struct ExerciseSessionPoint: Identifiable, Hashable, Sendable {
    let id: UUID
    let date: Date
    let sessionID: UUID
    let planName: String
    let sets: Int
    let totalReps: Int
    let maxWeight: Double
    let volume: Double
}

struct ExerciseSetRecord: Identifiable, Hashable, Sendable {
    let id: UUID
    let date: Date
    let sessionID: UUID
    let setNumber: Int
    let reps: Int
    let weight: Double
    let volume: Double
}

struct ExercisePersonalRecords: Hashable, Sendable {
    let exerciseName: String
    let maxWeight: Double?
    let maxWeightReps: Int?
    let maxWeightDate: Date?
    let maxVolume: Double?
    let maxVolumeDate: Date?
    let maxReps: Int?
    let maxRepsWeight: Double?
    let maxRepsDate: Date?

    var hasAnyRecord: Bool {
        maxWeight != nil || maxVolume != nil || maxReps != nil
    }
}

struct ExerciseHistory: Identifiable, Hashable, Sendable {
    var id: String { key }
    let key: String
    let name: String
    let points: [ExerciseSessionPoint]
    let sets: [ExerciseSetRecord]
    let records: ExercisePersonalRecords
    let sessionCount: Int

    func points(within interval: DateInterval) -> [ExerciseSessionPoint] {
        points.filter { AnalyticsDate.isIn($0.date, interval) }
    }
}

enum ExerciseMetric: String, CaseIterable, Identifiable, Hashable, Sendable {
    case maxWeight
    case volume
    case reps

    var id: String { rawValue }

    var title: String {
        switch self {
        case .maxWeight: "Carico massimo"
        case .volume: "Volume"
        case .reps: "Ripetizioni"
        }
    }

    var shortTitle: String {
        switch self {
        case .maxWeight: "Carico"
        case .volume: "Volume"
        case .reps: "Ripetizioni"
        }
    }

    var unit: String {
        switch self {
        case .maxWeight, .volume: "kg"
        case .reps: "rip."
        }
    }

    func value(for point: ExerciseSessionPoint) -> Double {
        switch self {
        case .maxWeight: point.maxWeight
        case .volume: point.volume
        case .reps: Double(point.totalReps)
        }
    }

    @MainActor
    func formatted(_ value: Double) -> String {
        switch self {
        case .maxWeight, .volume: Formatters.kg(value)
        case .reps: "\(Formatters.integer(Int(value))) rip."
        }
    }
}

@MainActor
enum ExerciseAnalytics {
    static func normalizedKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: AppCalendar.italianLocale)
            .lowercased()
    }

    private struct Accumulator {
        var name: String
        var points: [ExerciseSessionPoint] = []
        var sets: [ExerciseSetRecord] = []
    }

    private struct SessionAggregate {
        var sets: Int = 0
        var reps: Int = 0
        var maxWeight: Double = 0
        var volume: Double = 0
    }

    /// Costruisce lo storico per esercizio da tutte le sessioni completate.
    /// Vengono considerate solo le serie contrassegnate come completate.
    static func histories(from sessions: [WorkoutSession]) -> [ExerciseHistory] {
        let completedSessions = sessions
            .filter { $0.completedAt != nil }
            .sorted { $0.startDate < $1.startDate }

        var map: [String: Accumulator] = [:]

        for session in completedSessions {
            var sessionAggregates: [String: SessionAggregate] = [:]
            var sessionSets: [String: [ExerciseSetRecord]] = [:]
            var sessionNames: [String: String] = [:]

            for exercise in session.sortedExercises {
                let key = normalizedKey(exercise.name)
                guard !key.isEmpty else { continue }
                let completedSets = exercise.completedSets
                guard !completedSets.isEmpty else { continue }

                let displayName = exercise.name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !displayName.isEmpty {
                    sessionNames[key] = displayName
                }

                var aggregate = sessionAggregates[key] ?? SessionAggregate()
                for set in completedSets {
                    let reps = Swift.max(0, set.reps)
                    let weight = Swift.max(0, set.weight)
                    let volume = Double(reps) * weight
                    aggregate.sets += 1
                    aggregate.reps += reps
                    aggregate.maxWeight = Swift.max(aggregate.maxWeight, weight)
                    aggregate.volume += volume
                    sessionSets[key, default: []].append(
                        ExerciseSetRecord(
                            id: set.id,
                            date: session.startDate,
                            sessionID: session.id,
                            setNumber: set.setNumber,
                            reps: reps,
                            weight: weight,
                            volume: volume
                        )
                    )
                }
                sessionAggregates[key] = aggregate
            }

            for (key, aggregate) in sessionAggregates {
                var accumulator = map[key] ?? Accumulator(name: sessionNames[key] ?? "Esercizio")
                if let name = sessionNames[key], !name.isEmpty {
                    accumulator.name = name
                }
                accumulator.points.append(
                    ExerciseSessionPoint(
                        id: session.id,
                        date: session.startDate,
                        sessionID: session.id,
                        planName: session.planNameSnapshot,
                        sets: aggregate.sets,
                        totalReps: aggregate.reps,
                        maxWeight: aggregate.maxWeight,
                        volume: aggregate.volume
                    )
                )
                accumulator.sets.append(contentsOf: sessionSets[key] ?? [])
                map[key] = accumulator
            }
        }

        return map.map { key, accumulator -> ExerciseHistory in
            let points = accumulator.points.sorted { $0.date < $1.date }
            let sets = accumulator.sets.sorted { $0.date < $1.date }

            let weightSet = sets
                .filter { $0.weight > 0 }
                .sorted {
                    if $0.weight != $1.weight { return $0.weight > $1.weight }
                    if $0.reps != $1.reps { return $0.reps > $1.reps }
                    return $0.date < $1.date
                }
                .first

            let volumePoint = points
                .filter { $0.volume > 0 }
                .sorted { $0.volume > $1.volume }
                .first

            let repsSet = sets
                .filter { $0.reps > 0 }
                .sorted {
                    if $0.reps != $1.reps { return $0.reps > $1.reps }
                    if $0.weight != $1.weight { return $0.weight > $1.weight }
                    return $0.date < $1.date
                }
                .first

            let records = ExercisePersonalRecords(
                exerciseName: accumulator.name,
                maxWeight: weightSet?.weight,
                maxWeightReps: weightSet?.reps,
                maxWeightDate: weightSet?.date,
                maxVolume: volumePoint?.volume,
                maxVolumeDate: volumePoint?.date,
                maxReps: repsSet?.reps,
                maxRepsWeight: repsSet?.weight,
                maxRepsDate: repsSet?.date
            )

            return ExerciseHistory(
                key: key,
                name: accumulator.name,
                points: points,
                sets: sets,
                records: records,
                sessionCount: points.count
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

// MARK: - Analisi alimentazione

struct DailyNutritionSummary: Identifiable, Hashable, Sendable {
    let id: String
    let date: Date
    let totals: MacroTotals
    let recordedMealCount: Int
    let plannedMealCount: Int
    let plannedConsumedCount: Int
    let unplannedMealCount: Int
    let hasPlan: Bool
}

struct NutritionBucketAverage: Identifiable, Hashable, Sendable {
    let id: String
    let label: String
    let start: Date
    let end: Date
    let dayCount: Int
    let average: MacroTotals
}

struct NutritionAnalyticsSummary {
    let interval: DateInterval
    let daily: [DailyNutritionSummary]
    let recordedDayCount: Int
    let total: MacroTotals
    let dailyAverage: MacroTotals
    let weeklyAverages: [NutritionBucketAverage]
    let monthlyAverages: [NutritionBucketAverage]
    let plannedMeals: Int
    let plannedConsumed: Int
    let unplannedMeals: Int

    var adherenceFraction: Double? {
        guard plannedMeals > 0 else { return nil }
        return Double(plannedConsumed) / Double(plannedMeals)
    }
}

@MainActor
enum NutritionAnalytics {
    static func compute(days: [NutritionDay], interval: DateInterval, now: Date = Date()) -> NutritionAnalyticsSummary {
        let periodDays = days
            .filter { AnalyticsDate.isIn($0.date, interval) }
            .sorted { $0.date < $1.date }

        var daily: [DailyNutritionSummary] = []
        var plannedMealsTotal = 0
        var plannedConsumedTotal = 0
        var unplannedTotal = 0

        for day in periodDays {
            let recorded = day.recordedConsumedMeals
            let plannedIDs = Set(day.plannedMeals.map(\.id))
            let plannedConsumed = Set(day.consumedMeals.compactMap { meal -> UUID? in
                guard let plannedID = meal.plannedMealID, plannedIDs.contains(plannedID) else { return nil }
                return plannedID
            }).count
            let unplanned = recorded.filter { meal in
                guard let plannedID = meal.plannedMealID else { return true }
                return !plannedIDs.contains(plannedID)
            }.count

            if AppCalendar.startOfDay(day.date) <= AppCalendar.startOfDay(now) || plannedConsumed > 0 {
                plannedMealsTotal += day.plannedMeals.count
                plannedConsumedTotal += plannedConsumed
            }
            unplannedTotal += unplanned

            guard !recorded.isEmpty else { continue }

            let totals = recorded.reduce(MacroTotals.zero) { $0 + $1.items.macroTotals }
            daily.append(
                DailyNutritionSummary(
                    id: day.dayKey,
                    date: day.date,
                    totals: totals,
                    recordedMealCount: recorded.count,
                    plannedMealCount: day.plannedMeals.count,
                    plannedConsumedCount: plannedConsumed,
                    unplannedMealCount: unplanned,
                    hasPlan: day.planID != nil || !day.plannedMeals.isEmpty
                )
            )
        }

        let total = daily.reduce(MacroTotals.zero) { $0 + $1.totals }
        let dailyAverage = total.divided(by: Double(daily.count))

        struct Group {
            let start: Date
            let end: Date
            let label: String
            var totals: MacroTotals = .zero
            var count: Int = 0
        }

        var weeklyMap: [String: Group] = [:]
        var monthlyMap: [String: Group] = [:]

        for day in daily {
            let weekStart = AppCalendar.weekInterval(containing: day.date).start
            let weekKey = AppCalendar.dayKey(weekStart)
            var week = weeklyMap[weekKey] ?? Group(
                start: weekStart,
                end: AppCalendar.addingWeeks(1, to: weekStart),
                label: "Settimana del \(Formatters.chartWeek(weekStart))"
            )
            week.totals += day.totals
            week.count += 1
            weeklyMap[weekKey] = week

            let monthStart = AppCalendar.startOfMonth(day.date)
            let monthKey = AppCalendar.dayKey(monthStart)
            var month = monthlyMap[monthKey] ?? Group(
                start: monthStart,
                end: AppCalendar.addingMonths(1, to: monthStart),
                label: Formatters.monthYear(monthStart)
            )
            month.totals += day.totals
            month.count += 1
            monthlyMap[monthKey] = month
        }

        let weekly = weeklyMap.map { key, group in
            NutritionBucketAverage(
                id: "w-\(key)",
                label: group.label,
                start: group.start,
                end: group.end,
                dayCount: group.count,
                average: group.totals.divided(by: Double(group.count))
            )
        }
        .sorted { $0.start < $1.start }

        let monthly = monthlyMap.map { key, group in
            NutritionBucketAverage(
                id: "m-\(key)",
                label: group.label,
                start: group.start,
                end: group.end,
                dayCount: group.count,
                average: group.totals.divided(by: Double(group.count))
            )
        }
        .sorted { $0.start < $1.start }

        return NutritionAnalyticsSummary(
            interval: interval,
            daily: daily,
            recordedDayCount: daily.count,
            total: total,
            dailyAverage: dailyAverage,
            weeklyAverages: weekly,
            monthlyAverages: monthly,
            plannedMeals: plannedMealsTotal,
            plannedConsumed: plannedConsumedTotal,
            unplannedMeals: unplannedTotal
        )
    }
}
