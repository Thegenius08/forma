import Foundation
import SwiftData

// MARK: - Enums

enum MuscleGroup: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case petto = "Petto"
    case schiena = "Schiena"
    case spalle = "Spalle"
    case bicipiti = "Bicipiti"
    case tricipiti = "Tricipiti"
    case gambe = "Gambe"
    case glutei = "Glutei"
    case core = "Core"
    case cardio = "Cardio"
    case corpoLibero = "Corpo libero"
    case altro = "Altro"

    var id: String { rawValue }
}

enum CalendarEventKind: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case scheduled
    case completed
    case skipped
    case rest

    var id: String { rawValue }

    var title: String {
        switch self {
        case .scheduled: "Programmato"
        case .completed: "Completato"
        case .skipped: "Saltato"
        case .rest: "Riposo"
        }
    }

    var symbolName: String {
        switch self {
        case .scheduled: "calendar.badge.clock"
        case .completed: "checkmark.circle.fill"
        case .skipped: "forward.end.circle.fill"
        case .rest: "moon.zzz.fill"
        }
    }
}

// MARK: - Schede di allenamento

@Model
final class WorkoutPlan {
    var id: UUID = UUID()
    var name: String = ""
    var planDescription: String = ""
    var notes: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.plan)
    var exercises: [WorkoutExercise] = []

    init(
        id: UUID = UUID(),
        name: String,
        planDescription: String = "",
        notes: String = "",
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.planDescription = planDescription
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var sortedExercises: [WorkoutExercise] {
        exercises.sorted {
            if $0.orderIndex == $1.orderIndex {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.orderIndex < $1.orderIndex
        }
    }

    var totalTargetSets: Int {
        exercises.reduce(0) { $0 + max(0, $1.targetSets) }
    }

    var muscleGroups: [MuscleGroup] {
        var seen = Set<MuscleGroup>()
        var result: [MuscleGroup] = []
        for exercise in sortedExercises where !seen.contains(exercise.muscleGroup) {
            seen.insert(exercise.muscleGroup)
            result.append(exercise.muscleGroup)
        }
        return result
    }

    /// Copia i dati della bozza nella scheda, ricreando gli esercizi.
    func apply(_ draft: WorkoutPlanDraft, context: ModelContext) {
        name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        planDescription = draft.planDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)

        let oldExercises = exercises
        exercises.removeAll()
        for old in oldExercises {
            context.delete(old)
        }

        for (index, draftExercise) in draft.exercises.enumerated() {
            let exercise = WorkoutExercise(
                id: draftExercise.id,
                name: draftExercise.name.trimmingCharacters(in: .whitespacesAndNewlines),
                exerciseDescription: draftExercise.exerciseDescription.trimmingCharacters(in: .whitespacesAndNewlines),
                muscleGroup: draftExercise.muscleGroup,
                targetSets: max(1, draftExercise.targetSets),
                targetReps: max(1, draftExercise.targetReps),
                targetWeight: max(0, draftExercise.targetWeight),
                restSeconds: max(0, draftExercise.restSeconds),
                notes: draftExercise.notes.trimmingCharacters(in: .whitespacesAndNewlines),
                orderIndex: index
            )
            exercises.append(exercise)
        }
        updatedAt = Date()
    }

    /// Crea una copia completa della scheda e dei suoi esercizi.
    func duplicate(in context: ModelContext) -> WorkoutPlan {
        let copy = WorkoutPlan(
            name: name.isEmpty ? "Scheda senza nome (copia)" : "\(name) (copia)",
            planDescription: planDescription,
            notes: notes
        )
        context.insert(copy)
        for (index, source) in sortedExercises.enumerated() {
            copy.exercises.append(
                WorkoutExercise(
                    name: source.name,
                    exerciseDescription: source.exerciseDescription,
                    muscleGroup: source.muscleGroup,
                    targetSets: source.targetSets,
                    targetReps: source.targetReps,
                    targetWeight: source.targetWeight,
                    restSeconds: source.restSeconds,
                    notes: source.notes,
                    orderIndex: index
                )
            )
        }
        copy.updatedAt = Date()
        return copy
    }
}

@Model
final class WorkoutExercise {
    var id: UUID = UUID()
    var name: String = ""
    var exerciseDescription: String = ""
    var muscleGroupRaw: String = MuscleGroup.altro.rawValue
    var targetSets: Int = 3
    var targetReps: Int = 10
    var targetWeight: Double = 0
    var restSeconds: Int = 60
    var notes: String = ""
    var orderIndex: Int = 0
    var plan: WorkoutPlan? = nil

    init(
        id: UUID = UUID(),
        name: String,
        exerciseDescription: String = "",
        muscleGroup: MuscleGroup = .altro,
        targetSets: Int = 3,
        targetReps: Int = 10,
        targetWeight: Double = 0,
        restSeconds: Int = 60,
        notes: String = "",
        orderIndex: Int = 0
    ) {
        self.id = id
        self.name = name
        self.exerciseDescription = exerciseDescription
        self.muscleGroupRaw = muscleGroup.rawValue
        self.targetSets = targetSets
        self.targetReps = targetReps
        self.targetWeight = targetWeight
        self.restSeconds = restSeconds
        self.notes = notes
        self.orderIndex = orderIndex
    }

    var muscleGroup: MuscleGroup {
        get { MuscleGroup(rawValue: muscleGroupRaw) ?? .altro }
        set { muscleGroupRaw = newValue.rawValue }
    }
}

// MARK: - Calendario allenamenti

@Model
final class CalendarEvent {
    var id: UUID = UUID()
    /// Giorno di calendario normalizzato all'inizio della giornata.
    var date: Date = Date()
    /// Orario facoltativo (la data è quella del giorno; qui è salvata solo l'ora).
    var time: Date? = nil
    var kindRaw: String = CalendarEventKind.scheduled.rawValue
    var planID: UUID? = nil
    var planNameSnapshot: String = ""
    var sessionID: UUID? = nil
    var notes: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(
        id: UUID = UUID(),
        date: Date,
        time: Date? = nil,
        kind: CalendarEventKind = .scheduled,
        planID: UUID? = nil,
        planNameSnapshot: String = "",
        sessionID: UUID? = nil,
        notes: String = "",
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.date = AppCalendar.startOfDay(date)
        self.time = time
        self.kindRaw = kind.rawValue
        self.planID = planID
        self.planNameSnapshot = planNameSnapshot
        self.sessionID = sessionID
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var kind: CalendarEventKind {
        get { CalendarEventKind(rawValue: kindRaw) ?? .scheduled }
        set { kindRaw = newValue.rawValue }
    }
}

// MARK: - Sessioni e serie eseguite

@Model
final class WorkoutSession {
    var id: UUID = UUID()
    var planID: UUID? = nil
    var planNameSnapshot: String = ""
    var eventID: UUID?
    var startDate: Date = Date()
    var completedAt: Date? = nil
    var notes: String = ""

    @Relationship(deleteRule: .cascade, inverse: \PerformedExercise.session)
    var exercises: [PerformedExercise] = []

    init(
        id: UUID = UUID(),
        planID: UUID? = nil,
        planNameSnapshot: String = "",
        eventID: UUID? = nil,
        startDate: Date = Date(),
        completedAt: Date? = nil,
        notes: String = ""
    ) {
        self.id = id
        self.planID = planID
        self.planNameSnapshot = planNameSnapshot
        self.eventID = eventID
        self.startDate = startDate
        self.completedAt = completedAt
        self.notes = notes
    }

    var sortedExercises: [PerformedExercise] {
        exercises.sorted {
            if $0.orderIndex == $1.orderIndex {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.orderIndex < $1.orderIndex
        }
    }

    var isActive: Bool { completedAt == nil }

    var durationSeconds: TimeInterval {
        guard let completedAt else { return 0 }
        return max(0, completedAt.timeIntervalSince(startDate))
    }

    var totalVolume: Double {
        exercises.reduce(0) { $0 + $1.volume }
    }

    var completedSetCount: Int {
        exercises.reduce(0) { $0 + $1.completedSets.count }
    }

    var totalSetCount: Int {
        exercises.reduce(0) { $0 + $1.sets.count }
    }

    var totalReps: Int {
        exercises.reduce(0) { $0 + $1.totalReps }
    }
}

@Model
final class PerformedExercise {
    var id: UUID = UUID()
    var name: String = ""
    var muscleGroupRaw: String = MuscleGroup.altro.rawValue
    var exerciseDescription: String = ""
    var notes: String = ""
    var restSeconds: Int = 60
    var targetSets: Int = 3
    var targetReps: Int = 10
    var targetWeight: Double = 0
    var orderIndex: Int = 0
    var isCompleted: Bool = false
    var session: WorkoutSession? = nil

    @Relationship(deleteRule: .cascade, inverse: \PerformedSet.exercise)
    var sets: [PerformedSet] = []

    init(
        id: UUID = UUID(),
        name: String,
        muscleGroup: MuscleGroup = .altro,
        exerciseDescription: String = "",
        notes: String = "",
        restSeconds: Int = 60,
        targetSets: Int = 3,
        targetReps: Int = 10,
        targetWeight: Double = 0,
        orderIndex: Int = 0,
        isCompleted: Bool = false
    ) {
        self.id = id
        self.name = name
        self.muscleGroupRaw = muscleGroup.rawValue
        self.exerciseDescription = exerciseDescription
        self.notes = notes
        self.restSeconds = restSeconds
        self.targetSets = targetSets
        self.targetReps = targetReps
        self.targetWeight = targetWeight
        self.orderIndex = orderIndex
        self.isCompleted = isCompleted
    }

    var muscleGroup: MuscleGroup {
        get { MuscleGroup(rawValue: muscleGroupRaw) ?? .altro }
        set { muscleGroupRaw = newValue.rawValue }
    }

    var sortedSets: [PerformedSet] {
        sets.sorted {
            if $0.setNumber == $1.setNumber {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.setNumber < $1.setNumber
        }
    }

    var completedSets: [PerformedSet] {
        sortedSets.filter(\.isCompleted)
    }

    var volume: Double {
        completedSets.reduce(0) { $0 + $1.volume }
    }

    var totalReps: Int {
        completedSets.reduce(0) { $0 + max(0, $1.reps) }
    }

    var maxCompletedWeight: Double {
        completedSets.map(\.weight).max() ?? 0
    }

    var hasCompletedSets: Bool {
        !completedSets.isEmpty
    }
}

@Model
final class PerformedSet {
    var id: UUID = UUID()
    var setNumber: Int = 1
    var reps: Int = 0
    var weight: Double = 0
    var isCompleted: Bool = false
    var exercise: PerformedExercise? = nil

    init(
        id: UUID = UUID(),
        setNumber: Int,
        reps: Int = 0,
        weight: Double = 0,
        isCompleted: Bool = false
    ) {
        self.id = id
        self.setNumber = setNumber
        self.reps = reps
        self.weight = weight
        self.isCompleted = isCompleted
    }

    var volume: Double {
        guard isCompleted else { return 0 }
        return Double(max(0, reps)) * max(0, weight)
    }
}

// MARK: - Bozze modificabili

struct ExerciseDraft: Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var name: String = ""
    var muscleGroup: MuscleGroup = .altro
    var exerciseDescription: String = ""
    var targetSets: Int = 3
    var targetReps: Int = 10
    var targetWeight: Double = 0
    var restSeconds: Int = 60
    var notes: String = ""

    init() {}

    init(_ exercise: WorkoutExercise) {
        id = exercise.id
        name = exercise.name
        muscleGroup = exercise.muscleGroup
        exerciseDescription = exercise.exerciseDescription
        targetSets = exercise.targetSets
        targetReps = exercise.targetReps
        targetWeight = exercise.targetWeight
        restSeconds = exercise.restSeconds
        notes = exercise.notes
    }

    var validationMessage: String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Inserisci il nome dell'esercizio."
        }
        if targetSets < 1 || targetSets > 20 {
            return "Il numero di serie deve essere compreso tra 1 e 20."
        }
        if targetReps < 1 || targetReps > 200 {
            return "Il numero di ripetizioni deve essere compreso tra 1 e 200."
        }
        if targetWeight < 0 || !targetWeight.isFinite {
            return "Il peso non può essere negativo."
        }
        if restSeconds < 0 || restSeconds > 3600 {
            return "Il recupero deve essere compreso tra 0 e 3600 secondi."
        }
        return nil
    }
}

struct WorkoutPlanDraft: Equatable, Sendable {
    var name: String = ""
    var planDescription: String = ""
    var notes: String = ""
    var exercises: [ExerciseDraft] = []

    init() {}

    init(_ plan: WorkoutPlan) {
        name = plan.name
        planDescription = plan.planDescription
        notes = plan.notes
        exercises = plan.sortedExercises.map { ExerciseDraft($0) }
    }

    var validationMessage: String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Inserisci un nome per la scheda."
        }
        for (index, exercise) in exercises.enumerated() {
            if let message = exercise.validationMessage {
                return "Esercizio \(index + 1): \(message)"
            }
        }
        return nil
    }

    var totalSets: Int {
        exercises.reduce(0) { $0 + max(0, $1.targetSets) }
    }
}
