import Foundation
import SwiftData

enum WorkoutScheduleError: LocalizedError {
    case planUnavailable
    case emptyPlan
    case alreadyCompleted
    case completedNotEditable
    case invalidState
    case anotherSessionActive
    case activeSession
    case dayHasWorkouts
    case eventHasSession
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .planUnavailable:
            "La scheda collegata non è più disponibile. Scegli una scheda per questo allenamento."
        case .emptyPlan:
            "La scheda non contiene esercizi. Aggiungine almeno uno prima di iniziare."
        case .alreadyCompleted:
            "Questo allenamento è già stato completato e registrato."
        case .completedNotEditable:
            "Un allenamento completato non può essere modificato. Puoi consultarne i dettagli."
        case .invalidState:
            "Questa operazione non è disponibile per lo stato attuale dell'allenamento."
        case .anotherSessionActive:
            "C'è già un altro allenamento in corso. Terminalo o annullalo prima di iniziarne uno nuovo."
        case .activeSession:
            "C'è un allenamento in corso collegato a questo evento. Terminalo o annullalo prima di modificarlo."
        case .dayHasWorkouts:
            "Nel giorno selezionato sono presenti allenamenti. Spostali o eliminali prima di segnare un giorno di riposo."
        case .eventHasSession:
            "L'evento ha una sessione registrata e non può essere eliminato."
        case .saveFailed(let message):
            "Impossibile salvare le modifiche: \(message)"
        }
    }
}

@MainActor
enum WorkoutScheduler {
    // MARK: Lettura

    static func events(on date: Date, context: ModelContext) throws -> [CalendarEvent] {
        let all = try context.fetch(FetchDescriptor<CalendarEvent>())
        return all.filter { AppCalendar.isSameDay($0.date, date) }
    }

    static func sortedEvents(_ events: [CalendarEvent]) -> [CalendarEvent] {
        func minuteOfDay(_ time: Date?) -> Int? {
            guard let time else { return nil }
            let calendar = AppCalendar.calendar
            return calendar.component(.hour, from: time) * 60 + calendar.component(.minute, from: time)
        }

        return events.sorted { lhs, rhs in
            let lhsDay = AppCalendar.startOfDay(lhs.date)
            let rhsDay = AppCalendar.startOfDay(rhs.date)
            if lhsDay != rhsDay {
                return lhsDay < rhsDay
            }
            let lhsMinute = minuteOfDay(lhs.time)
            let rhsMinute = minuteOfDay(rhs.time)
            switch (lhsMinute, rhsMinute) {
            case let (l?, r?):
                if l != r { return l < r }
            case (nil, _?):
                return false
            case (_?, nil):
                return true
            case (nil, nil):
                break
            }
            return lhs.createdAt < rhs.createdAt
        }
    }

    static func findEvent(id: UUID, context: ModelContext) throws -> CalendarEvent? {
        try context.fetch(FetchDescriptor<CalendarEvent>()).first { $0.id == id }
    }

    static func findSession(id: UUID, context: ModelContext) throws -> WorkoutSession? {
        try context.fetch(FetchDescriptor<WorkoutSession>()).first { $0.id == id }
    }

    static func activeSession(for event: CalendarEvent, context: ModelContext) throws -> WorkoutSession? {
        guard let sessionID = event.sessionID else { return nil }
        return try findSession(id: sessionID, context: context).flatMap { $0.completedAt == nil ? $0 : nil }
    }

    static func completedSession(for event: CalendarEvent, context: ModelContext) throws -> WorkoutSession? {
        guard let sessionID = event.sessionID else { return nil }
        return try findSession(id: sessionID, context: context).flatMap { $0.completedAt != nil ? $0 : nil }
    }

    // MARK: Programmazione

    @discardableResult
    static func schedule(
        plan: WorkoutPlan,
        on date: Date,
        time: Date? = nil,
        notes: String = "",
        context: ModelContext
    ) throws -> CalendarEvent {
        let day = AppCalendar.startOfDay(date)
        let allEvents = try context.fetch(FetchDescriptor<CalendarEvent>())
        for item in allEvents where AppCalendar.isSameDay(item.date, day) && item.kind == .rest {
            context.delete(item)
        }
        let event = CalendarEvent(
            date: day,
            time: time,
            kind: .scheduled,
            planID: plan.id,
            planNameSnapshot: plan.name,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        context.insert(event)
        do {
            try context.save()
        } catch {
            context.rollback()
            throw WorkoutScheduleError.saveFailed(error.localizedDescription)
        }
        return event
    }

    @discardableResult
    static func saveEvent(
        _ event: CalendarEvent?,
        date: Date,
        time: Date?,
        plan: WorkoutPlan,
        notes: String,
        context: ModelContext
    ) throws -> CalendarEvent {
        let day = AppCalendar.startOfDay(date)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        if let event {
            guard event.kind != .rest else { throw WorkoutScheduleError.invalidState }
            guard event.kind != .completed else { throw WorkoutScheduleError.completedNotEditable }
            if try activeSession(for: event, context: context) != nil {
                throw WorkoutScheduleError.activeSession
            }
        }

        let allEvents = try context.fetch(FetchDescriptor<CalendarEvent>())
        for item in allEvents where item.kind == .rest && AppCalendar.isSameDay(item.date, day) && item.id != event?.id {
            context.delete(item)
        }

        do {
            if let event {
                event.date = day
                event.time = time
                event.planID = plan.id
                event.planNameSnapshot = plan.name
                event.notes = trimmedNotes
                event.kind = .scheduled
                event.updatedAt = Date()
                try context.save()
                return event
            } else {
                let newEvent = CalendarEvent(
                    date: day,
                    time: time,
                    kind: .scheduled,
                    planID: plan.id,
                    planNameSnapshot: plan.name,
                    notes: trimmedNotes
                )
                context.insert(newEvent)
                try context.save()
                return newEvent
            }
        } catch {
            context.rollback()
            throw WorkoutScheduleError.saveFailed(error.localizedDescription)
        }
    }

    // MARK: Sessioni

    /// Avvia una sessione copiando la scheda; la scheda originale non viene modificata.
    static func startSession(for event: CalendarEvent, context: ModelContext) throws -> UUID {
        guard event.kind != .rest, event.kind != .skipped else {
            throw WorkoutScheduleError.invalidState
        }

        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        if let sessionID = event.sessionID, let existing = sessions.first(where: { $0.id == sessionID }) {
            if existing.completedAt == nil {
                return existing.id
            }
            throw WorkoutScheduleError.alreadyCompleted
        }
        if sessions.contains(where: { $0.completedAt == nil && $0.eventID != event.id }) {
            throw WorkoutScheduleError.anotherSessionActive
        }

        let plans = try context.fetch(FetchDescriptor<WorkoutPlan>())
        guard let planID = event.planID, let plan = plans.first(where: { $0.id == planID }) else {
            throw WorkoutScheduleError.planUnavailable
        }
        guard !plan.exercises.isEmpty else {
            throw WorkoutScheduleError.emptyPlan
        }

        let now = Date()
        let session = WorkoutSession(
            planID: plan.id,
            planNameSnapshot: plan.name,
            eventID: event.id,
            startDate: now
        )
        context.insert(session)

        for (index, source) in plan.sortedExercises.enumerated() {
            let performed = PerformedExercise(
                name: source.name,
                muscleGroup: source.muscleGroup,
                exerciseDescription: source.exerciseDescription,
                notes: source.notes,
                restSeconds: source.restSeconds,
                targetSets: source.targetSets,
                targetReps: source.targetReps,
                targetWeight: source.targetWeight,
                orderIndex: index
            )
            session.exercises.append(performed)
            for setIndex in 0..<max(1, source.targetSets) {
                performed.sets.append(PerformedSet(setNumber: setIndex + 1, reps: 0, weight: 0, isCompleted: false))
            }
        }

        event.sessionID = session.id
        event.planNameSnapshot = plan.name
        event.updatedAt = now

        do {
            try context.save()
        } catch {
            context.rollback()
            throw WorkoutScheduleError.saveFailed(error.localizedDescription)
        }
        return session.id
    }

    static func finishSession(_ session: WorkoutSession, context: ModelContext) throws {
        guard session.completedAt == nil else { return }
        let now = Date()
        session.completedAt = now
        session.notes = session.notes.trimmingCharacters(in: .whitespacesAndNewlines)

        let events = try context.fetch(FetchDescriptor<CalendarEvent>())
        if let eventID = session.eventID, let event = events.first(where: { $0.id == eventID }) {
            event.kind = .completed
            event.sessionID = session.id
            if !session.planNameSnapshot.isEmpty {
                event.planNameSnapshot = session.planNameSnapshot
            }
            event.updatedAt = now
        }

        do {
            try context.save()
        } catch {
            context.rollback()
            throw WorkoutScheduleError.saveFailed(error.localizedDescription)
        }
    }

    static func cancelActiveSession(_ session: WorkoutSession, context: ModelContext) throws {
        guard session.completedAt == nil else { throw WorkoutScheduleError.invalidState }

        let events = try context.fetch(FetchDescriptor<CalendarEvent>())
        if let eventID = session.eventID, let event = events.first(where: { $0.id == eventID }), event.sessionID == session.id {
            event.sessionID = nil
            event.updatedAt = Date()
        }
        context.delete(session)

        do {
            try context.save()
        } catch {
            context.rollback()
            throw WorkoutScheduleError.saveFailed(error.localizedDescription)
        }
    }

    // MARK: Stati dell'evento

    static func markCompleted(_ event: CalendarEvent, context: ModelContext) throws {
        guard event.kind == .scheduled else { throw WorkoutScheduleError.invalidState }
        if try activeSession(for: event, context: context) != nil {
            throw WorkoutScheduleError.activeSession
        }
        event.kind = .completed
        event.sessionID = nil
        event.updatedAt = Date()
        try save(context)
    }

    static func markSkipped(_ event: CalendarEvent, context: ModelContext) throws {
        guard event.kind == .scheduled else { throw WorkoutScheduleError.invalidState }
        if try activeSession(for: event, context: context) != nil {
            throw WorkoutScheduleError.activeSession
        }
        event.kind = .skipped
        event.updatedAt = Date()
        try save(context)
    }

    static func restore(_ event: CalendarEvent, context: ModelContext) throws {
        guard event.kind == .skipped else { throw WorkoutScheduleError.invalidState }
        event.kind = .scheduled
        event.updatedAt = Date()
        try save(context)
    }

    static func reopenCompletedWithoutSession(_ event: CalendarEvent, context: ModelContext) throws {
        guard event.kind == .completed else { throw WorkoutScheduleError.invalidState }
        if try completedSession(for: event, context: context) != nil || (try activeSession(for: event, context: context)) != nil {
            throw WorkoutScheduleError.eventHasSession
        }
        event.kind = .scheduled
        event.sessionID = nil
        event.updatedAt = Date()
        try save(context)
    }

    // MARK: Giorni di riposo

    @discardableResult
    static func markRest(on date: Date, notes: String = "", context: ModelContext) throws -> CalendarEvent {
        let dayEvents = try events(on: date, context: context)
        if dayEvents.contains(where: { $0.kind != .rest }) {
            throw WorkoutScheduleError.dayHasWorkouts
        }
        if let existing = dayEvents.first(where: { $0.kind == .rest }) {
            return existing
        }
        let rest = CalendarEvent(
            date: date,
            kind: .rest,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        context.insert(rest)
        try save(context)
        return rest
    }

    static func removeRest(on date: Date, context: ModelContext) throws {
        let restEvents = try events(on: date, context: context).filter { $0.kind == .rest }
        for event in restEvents {
            context.delete(event)
        }
        try save(context)
    }

    static func deleteEvent(_ event: CalendarEvent, context: ModelContext) throws {
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        if sessions.contains(where: { $0.eventID == event.id || $0.id == event.sessionID }) {
            throw WorkoutScheduleError.eventHasSession
        }
        context.delete(event)
        try save(context)
    }

    private static func save(_ context: ModelContext) throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw WorkoutScheduleError.saveFailed(error.localizedDescription)
        }
    }
}
