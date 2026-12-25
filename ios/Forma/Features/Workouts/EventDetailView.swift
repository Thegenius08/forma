import Foundation
import SwiftUI
import SwiftData

private enum EventConfirmation: String, Identifiable {
    case complete
    case delete

    var id: String { rawValue }
}

struct EventDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WorkoutSession.startDate, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var plans: [WorkoutPlan]

    let event: CalendarEvent

    @State private var showEditor = false
    @State private var activeSessionID: UUID?
    @State private var confirmation: EventConfirmation?
    @State private var errorMessage: String?

    private var linkedPlan: WorkoutPlan? {
        guard let planID = event.planID else { return nil }
        return plans.first { $0.id == planID }
    }

    private var activeSession: WorkoutSession? {
        guard let sessionID = event.sessionID else { return nil }
        return sessions.first { $0.id == sessionID && $0.completedAt == nil }
    }

    private var completedSession: WorkoutSession? {
        guard let sessionID = event.sessionID else { return nil }
        return sessions.first { $0.id == sessionID && $0.completedAt != nil }
    }

    private var canStart: Bool {
        guard event.kind == .scheduled || event.kind == .completed else { return false }
        guard activeSession == nil, completedSession == nil else { return false }
        guard let linkedPlan, !linkedPlan.exercises.isEmpty else { return false }
        return true
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                headerCard
                detailsCard

                if let activeSession {
                    VStack(alignment: .leading, spacing: 12) {
                        InfoBanner(
                            text: "Allenamento in corso dalle \(Formatters.time(activeSession.startDate)). Serie completate: \(activeSession.completedSetCount) su \(activeSession.totalSetCount).",
                            symbol: "figure.run",
                            tint: Theme.brand
                        )
                        NavigationLink {
                            ActiveWorkoutView(sessionID: activeSession.id)
                        } label: {
                            Label("Riprendi allenamento", systemImage: "play.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.brand)
                        .controlSize(.large)
                    }
                } else {
                    actionsSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Dettaglio allenamento")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showEditor) {
            NavigationStack {
                EventEditorView(event: event, initialDate: event.date)
            }
        }
        .navigationDestination(item: $activeSessionID) { sessionID in
            ActiveWorkoutView(sessionID: sessionID)
        }
        .confirmationDialog(
            confirmationTitle,
            isPresented: confirmationBinding,
            titleVisibility: .visible,
            presenting: confirmation
        ) { action in
            switch action {
            case .complete:
                Button("Segna come completato") {
                    markCompleted()
                }
                Button("Annulla", role: .cancel) {}
            case .delete:
                Button("Elimina evento", role: .destructive) {
                    deleteEvent()
                }
                Button("Annulla", role: .cancel) {}
            }
        } message: { action in
            switch action {
            case .complete:
                Text("L'allenamento sarà segnato come completato senza serie registrate. Potrai aggiungere i dettagli in seguito con \"Registra esecuzione\".")
            case .delete:
                Text("L'evento verrà rimosso dal calendario. Questa operazione non è reversibile.")
            }
        }
        .alert("Operazione non riuscita", isPresented: errorAlertBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var confirmationTitle: String {
        switch confirmation {
        case .complete: "Segnare l'allenamento come completato?"
        case .delete: "Eliminare l'evento?"
        case .none: ""
        }
    }

    // MARK: Schede

    private var headerCard: some View {
        let tint = Theme.gradient(for: event.kind)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: event.kind.symbolName)
                    .font(.title2.weight(.semibold))
                    .frame(width: 48, height: 48)
                    .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.kind.title.uppercased())
                        .font(.caption.weight(.heavy))
                        .tracking(1.0)
                        .opacity(0.82)
                    Text(event.kind == .rest ? "Giorno di riposo" : (event.planNameSnapshot.isEmpty ? "Allenamento" : event.planNameSnapshot))
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Label(headerDateText, systemImage: "calendar")
                .font(.subheadline.weight(.semibold))
                .opacity(0.92)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 8)
    }

    private var headerDateText: String {
        let day = Formatters.dateLong(event.date)
        if let time = event.time {
            return "\(day) · ore \(Formatters.time(time))"
        }
        return day
    }

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Dettagli")

            EventDetailRow(label: "Data", value: Formatters.dateLong(event.date), symbol: "calendar")
            EventDetailRow(label: "Orario", value: event.time.map { Formatters.time($0) } ?? "Senza orario", symbol: "clock")
            EventDetailRow(label: "Stato", value: event.kind.title, symbol: event.kind.symbolName)

            if event.kind != .rest {
                if let linkedPlan {
                    EventDetailRow(label: "Scheda", value: linkedPlan.name, symbol: "dumbbell.fill")
                    EventDetailRow(label: "Esercizi", value: "\(linkedPlan.exercises.count)", symbol: "list.bullet")
                    EventDetailRow(label: "Serie previste", value: "\(linkedPlan.totalTargetSets)", symbol: "repeat")
                } else {
                    EventDetailRow(
                        label: "Scheda",
                        value: event.planNameSnapshot.isEmpty ? "Non disponibile" : "\(event.planNameSnapshot) (non più disponibile)",
                        symbol: "exclamationmark.triangle.fill"
                    )
                }
            }

            if let completedSession {
                EventDetailRow(label: "Durata", value: Formatters.duration(seconds: completedSession.durationSeconds), symbol: "timer")
                EventDetailRow(label: "Serie completate", value: "\(completedSession.completedSetCount) su \(completedSession.totalSetCount)", symbol: "checkmark.circle.fill")
                EventDetailRow(label: "Volume", value: Formatters.kg(completedSession.totalVolume), symbol: "scalemass.fill")
            }

            if !event.notes.isEmpty {
                Divider().overlay(Theme.separator)
                VStack(alignment: .leading, spacing: 5) {
                    Label("Note", systemImage: "note.text")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                    Text(event.notes)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .cardStyle()
    }

    @ViewBuilder
    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch event.kind {
            case .scheduled:
                scheduledActions
            case .skipped:
                skippedActions
            case .completed:
                completedActions
            case .rest:
                restActions
            }
        }
    }

    @ViewBuilder
    private var scheduledActions: some View {
        if linkedPlan == nil {
            InfoBanner(
                text: "La scheda collegata non è più disponibile. Modifica l'evento per scegliere una nuova scheda.",
                symbol: "exclamationmark.triangle.fill",
                tint: Theme.skipped
            )
        } else if linkedPlan?.exercises.isEmpty ?? true {
            InfoBanner(
                text: "La scheda non contiene esercizi. Aggiungine almeno uno dalla sezione Schede per poter avviare l'allenamento.",
                symbol: "exclamationmark.triangle.fill",
                tint: Theme.skipped
            )
        }

        if canStart {
            Button {
                startWorkout()
            } label: {
                Label("Avvia allenamento", systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.brand)
            .controlSize(.large)
        }

        HStack(spacing: 10) {
            Button {
                showEditor = true
            } label: {
                Label("Modifica", systemImage: "pencil")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(Theme.scheduled)
            .controlSize(.large)

            Button {
                skipWorkout()
            } label: {
                Label("Salta", systemImage: "forward.end.fill")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(Theme.skipped)
            .controlSize(.large)
        }

        Button {
            confirmation = .complete
        } label: {
            Label("Segna come completato", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(Theme.completed)
        .controlSize(.large)

        Button(role: .destructive) {
            confirmation = .delete
        } label: {
            Label("Elimina evento", systemImage: "trash")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(.red)
        .controlSize(.large)
    }

    @ViewBuilder
    private var skippedActions: some View {
        InfoBanner(
            text: "Questo allenamento è stato contrassegnato come saltato. Puoi ripristinarlo come programmato oppure segnarlo come completato.",
            symbol: "forward.end.circle.fill",
            tint: Theme.skipped
        )

        Button {
            restoreWorkout()
        } label: {
            Label("Ripristina come programmato", systemImage: "arrow.uturn.backward.circle.fill")
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.brand)
        .controlSize(.large)

        Button {
            completeFromSkipped()
        } label: {
            Label("Segna come completato", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(Theme.completed)
        .controlSize(.large)

        Button(role: .destructive) {
            confirmation = .delete
        } label: {
            Label("Elimina evento", systemImage: "trash")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(.red)
        .controlSize(.large)
    }

    @ViewBuilder
    private var completedActions: some View {
        if let completedSession {
            InfoBanner(
                text: "Allenamento completato con dettagli registrati.",
                symbol: "checkmark.seal.fill",
                tint: Theme.completed
            )
            NavigationLink {
                WorkoutSessionDetailView(sessionID: completedSession.id)
            } label: {
                Label("Apri sessione", systemImage: "doc.text.magnifyingglass")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.brand)
            .controlSize(.large)
        } else {
            InfoBanner(
                text: "Questo allenamento è stato segnato come completato senza serie registrate. Puoi registrare i dettagli in seguito.",
                symbol: "checkmark.circle.fill",
                tint: Theme.completed
            )

            if canStart {
                Button {
                    startWorkout()
                } label: {
                    Label("Registra esecuzione", systemImage: "square.and.pencil")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.brand)
                .controlSize(.large)
            } else {
                InfoBanner(
                    text: "La scheda collegata non è più disponibile o è vuota: non è possibile registrare i dettagli dell'esecuzione.",
                    symbol: "exclamationmark.triangle.fill",
                    tint: Theme.skipped
                )
            }

            Button {
                reopenWorkout()
            } label: {
                Label("Riapri come programmato", systemImage: "arrow.uturn.backward.circle")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(Theme.scheduled)
            .controlSize(.large)

            Button(role: .destructive) {
                confirmation = .delete
            } label: {
                Label("Elimina evento", systemImage: "trash")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.red)
            .controlSize(.large)
        }
    }

    private var restActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            InfoBanner(
                text: "Questo giorno è segnato come riposo. Per programmare un allenamento, rimuovi il riposo e aggiungi un evento dal calendario.",
                symbol: "moon.zzz.fill",
                tint: Theme.rest
            )
            Button {
                removeRest()
            } label: {
                Label("Rimuovi giorno di riposo", systemImage: "moon.zzz")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(Theme.rest)
            .controlSize(.large)
        }
    }

    // MARK: Binding e azioni

    private var confirmationBinding: Binding<Bool> {
        Binding(
            get: { confirmation != nil },
            set: { isPresented in
                if !isPresented { confirmation = nil }
            }
        )
    }

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { isPresented in
                if !isPresented { errorMessage = nil }
            }
        )
    }

    private func startWorkout() {
        do {
            let sessionID = try WorkoutScheduler.startSession(for: event, context: modelContext)
            activeSessionID = sessionID
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func markCompleted() {
        do {
            try WorkoutScheduler.markCompleted(event, context: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func skipWorkout() {
        do {
            try WorkoutScheduler.markSkipped(event, context: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func restoreWorkout() {
        do {
            try WorkoutScheduler.restore(event, context: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func completeFromSkipped() {
        do {
            try WorkoutScheduler.restore(event, context: modelContext)
            try WorkoutScheduler.markCompleted(event, context: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func reopenWorkout() {
        do {
            try WorkoutScheduler.reopenCompletedWithoutSession(event, context: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func removeRest() {
        do {
            try WorkoutScheduler.removeRest(on: event.date, context: modelContext)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteEvent() {
        do {
            try WorkoutScheduler.deleteEvent(event, context: modelContext)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct EventDetailRow: View {
    let label: String
    let value: String
    let symbol: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.brand)
                .frame(width: 24, height: 24)
                .background(Theme.brand.opacity(0.10), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
