import Foundation
import SwiftUI
import SwiftData
import UIKit

private enum ActiveConfirmation: String, Identifiable {
    case finish
    case cancel

    var id: String { rawValue }
}

struct ActiveWorkoutView: View {
    let sessionID: UUID
    @Query private var sessions: [WorkoutSession]

    init(sessionID: UUID) {
        self.sessionID = sessionID
        let targetID = sessionID
        _sessions = Query(filter: #Predicate<WorkoutSession> { $0.id == targetID })
    }

    var body: some View {
        if let session = sessions.first {
            if session.completedAt != nil {
                WorkoutSessionDetailView(sessionID: sessionID)
            } else {
                ActiveWorkoutContent(session: session)
            }
        } else {
            ContentUnavailableView(
                "Sessione non trovata",
                systemImage: "exclamationmark.triangle",
                description: Text("L'allenamento potrebbe essere stato annullato o eliminato.")
            )
            .background(Theme.background.ignoresSafeArea())
        }
    }
}

struct ActiveWorkoutContent: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @Bindable var session: WorkoutSession

    @State private var restEndDate: Date?
    @State private var restTotal: TimeInterval = 0
    @State private var confirmation: ActiveConfirmation?
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                summaryCard

                if session.sortedExercises.isEmpty {
                    InfoBanner(
                        text: "Questa sessione non contiene esercizi. Puoi aggiungere note e terminarla per salvarla nello storico.",
                        symbol: "info.circle.fill",
                        tint: Theme.scheduled
                    )
                    .cardStyle(padding: 14, cornerRadius: 20)
                } else {
                    ForEach(session.sortedExercises) { exercise in
                        PerformedExerciseCard(exercise: exercise) { seconds in
                            startRest(seconds: seconds)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "Note allenamento", subtitle: "Facoltative: verranno salvate con la sessione.")
                    TextField("Scrivi qui le tue note…", text: $session.notes, axis: .vertical)
                        .lineLimit(3...6)
                        .padding(12)
                        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .cardStyle(padding: 14, cornerRadius: 20)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Allenamento in corso")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Termina") {
                    confirmation = .finish
                }
                .fontWeight(.semibold)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) {
                        confirmation = .cancel
                    } label: {
                        Label("Annulla allenamento", systemImage: "xmark.circle")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Altre azioni")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let endDate = restEndDate {
                RestTimerBar(
                    endDate: endDate,
                    total: restTotal,
                    onAdd: {
                        restEndDate = (restEndDate ?? endDate).addingTimeInterval(15)
                        restTotal += 15
                    },
                    onSkip: {
                        restEndDate = nil
                    }
                )
            }
        }
        .task(id: restEndDate) {
            await runRestTimer()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background || newPhase == .inactive {
                saveSilently()
            }
        }
        .confirmationDialog(
            confirmation == .finish ? "Terminare l'allenamento?" : "Annullare l'allenamento?",
            isPresented: confirmationBinding,
            titleVisibility: .visible,
            presenting: confirmation
        ) { action in
            switch action {
            case .finish:
                Button("Termina e salva") {
                    finishWorkout()
                }
                Button("Continua ad allenarti", role: .cancel) {}
            case .cancel:
                Button("Annulla allenamento", role: .destructive) {
                    cancelWorkout()
                }
                Button("Continua ad allenarti", role: .cancel) {}
            }
        } message: { action in
            switch action {
            case .finish:
                Text(finishMessage)
            case .cancel:
                Text("La sessione in corso e i valori inseriti verranno eliminati. La scheda originale non viene modificata.")
            }
        }
        .alert("Operazione non riuscita", isPresented: errorAlertBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var summaryCard: some View {
        let completedSets = session.completedSetCount
        let totalSets = session.totalSetCount
        let progress = totalSets > 0 ? Double(completedSets) / Double(totalSets) : 0
        let completedExercises = session.sortedExercises.filter(\.isCompleted).count

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.planNameSnapshot.isEmpty ? "Allenamento" : session.planNameSnapshot)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .lineLimit(2)
                    TimelineView(.periodic(from: session.startDate, by: 1)) { context in
                        Label(
                            "Tempo \(Formatters.timer(context.date.timeIntervalSince(session.startDate)))",
                            systemImage: "stopwatch.fill"
                        )
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .opacity(0.92)
                    }
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(completedSets)/\(totalSets)")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .monospacedDigit()
                    Text("serie completate")
                        .font(.caption2)
                        .opacity(0.82)
                }
            }

            ProgressView(value: min(max(progress, 0), 1))
                .tint(.white)

            HStack(spacing: 10) {
                Label("Volume \(Formatters.kg(session.totalVolume))", systemImage: "scalemass.fill")
                Spacer(minLength: 6)
                Label("\(completedExercises)/\(session.sortedExercises.count) esercizi", systemImage: "checkmark.circle.fill")
            }
            .font(.caption.weight(.semibold))
            .opacity(0.92)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 8)
    }

    private var finishMessage: String {
        let count = session.completedSetCount
        if count == 0 {
            return "Nessuna serie è stata contrassegnata come completata. La sessione verrà salvata nello storico con zero serie completate. Vuoi terminare comunque?"
        }
        return "Verranno salvate \(count) \(count == 1 ? "serie completata" : "serie completate"). La sessione sarà disponibile nello storico e negli esercizi collegati."
    }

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

    private func startRest(seconds: Int) {
        guard seconds > 0 else { return }
        let duration = TimeInterval(seconds)
        restTotal = duration
        restEndDate = Date().addingTimeInterval(duration)
    }

    private func runRestTimer() async {
        guard let endDate = restEndDate else { return }
        let remaining = endDate.timeIntervalSinceNow
        if remaining > 0 {
            try? await Task.sleep(for: .seconds(remaining))
        }
        guard !Task.isCancelled else { return }
        if restEndDate == endDate, Date() >= endDate {
            restEndDate = nil
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    private func saveSilently() {
        session.notes = session.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        try? modelContext.save()
    }

    private func finishWorkout() {
        do {
            session.notes = session.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            try WorkoutScheduler.finishSession(session, context: modelContext)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func cancelWorkout() {
        do {
            try WorkoutScheduler.cancelActiveSession(session, context: modelContext)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct PerformedExerciseCard: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var exercise: PerformedExercise
    let onSetCompleted: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.name)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(targetSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 6)
                Button {
                    toggleExerciseCompleted()
                } label: {
                    Image(systemName: exercise.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(exercise.isCompleted ? Theme.completed : Color.secondary)
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(exercise.isCompleted ? "Segna \(exercise.name) come non completato" : "Segna \(exercise.name) come completato")
            }

            if !exercise.exerciseDescription.isEmpty {
                Text(exercise.exerciseDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Text("Serie")
                        .frame(width: 44, alignment: .leading)
                    Text("Rip.")
                        .frame(maxWidth: .infinity)
                    Text("Peso (kg)")
                        .frame(maxWidth: .infinity)
                    Text("Fatto")
                        .frame(width: 40)
                }
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)

                ForEach(exercise.sortedSets) { set in
                    PerformedSetRow(set: set) {
                        toggleSet(set)
                    }
                    .contextMenu {
                        if exercise.sets.count > 1 {
                            Button(role: .destructive) {
                                deleteSet(set)
                            } label: {
                                Label("Elimina serie", systemImage: "trash")
                            }
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    addSet()
                } label: {
                    Label("Aggiungi serie", systemImage: "plus.circle.fill")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.brand)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                Text("Volume \(Formatters.kg(exercise.volume))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            TextField("Note esercizio (facoltative)", text: $exercise.notes, axis: .vertical)
                .font(.footnote)
                .lineLimit(1...3)
                .padding(10)
                .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .cardStyle(padding: 14, cornerRadius: 22)
    }

    private var targetSummary: String {
        var parts = ["Obiettivo: \(exercise.targetSets) × \(exercise.targetReps)"]
        if exercise.targetWeight > 0 {
            parts.append(Formatters.kg(exercise.targetWeight))
        } else {
            parts.append("corpo libero")
        }
        parts.append("recupero \(Formatters.rest(exercise.restSeconds))")
        return parts.joined(separator: " · ")
    }

    private func toggleSet(_ set: PerformedSet) {
        set.isCompleted.toggle()
        if set.isCompleted {
            exercise.isCompleted = exercise.sortedSets.allSatisfy(\.isCompleted)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onSetCompleted(exercise.restSeconds)
        } else {
            exercise.isCompleted = false
        }
        save()
    }

    private func toggleExerciseCompleted() {
        exercise.isCompleted.toggle()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        save()
    }

    private func addSet() {
        let nextNumber = (exercise.sets.map(\.setNumber).max() ?? 0) + 1
        let newSet = PerformedSet(setNumber: nextNumber, reps: 0, weight: 0, isCompleted: false)
        exercise.sets.append(newSet)
        exercise.isCompleted = false
        save()
    }

    private func deleteSet(_ set: PerformedSet) {
        guard exercise.sets.count > 1 else { return }
        exercise.sets.removeAll { $0.id == set.id }
        modelContext.delete(set)
        for (index, remaining) in exercise.sortedSets.enumerated() {
            remaining.setNumber = index + 1
        }
        if exercise.isCompleted && !exercise.sortedSets.allSatisfy(\.isCompleted) {
            exercise.isCompleted = false
        }
        save()
    }

    private func save() {
        try? modelContext.save()
    }
}

struct PerformedSetRow: View {
    @Bindable var set: PerformedSet
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text("\(set.setNumber)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .frame(width: 44, alignment: .leading)

            TextField("0", value: $set.reps, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .monospacedDigit()
                .padding(.vertical, 9)
                .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Ripetizioni serie \(set.setNumber)")

            TextField("0", value: $set.weight, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .monospacedDigit()
                .padding(.vertical, 9)
                .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Peso in chilogrammi serie \(set.setNumber)")

            Button(action: onToggle) {
                Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(set.isCompleted ? Theme.completed : Color.secondary)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(set.isCompleted ? "Segna serie \(set.setNumber) come non completata" : "Segna serie \(set.setNumber) come completata")
        }
    }
}

struct RestTimerBar: View {
    let endDate: Date
    let total: TimeInterval
    let onAdd: () -> Void
    let onSkip: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(0, endDate.timeIntervalSince(context.date))
            let fraction = total > 0 ? min(1, remaining / total) : 0

            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.25), lineWidth: 4)
                    Circle()
                        .trim(from: 0, to: fraction)
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "timer")
                        .font(.caption.weight(.bold))
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Recupero")
                        .font(.caption.weight(.bold))
                        .opacity(0.85)
                    Text(Formatters.timer(remaining))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .monospacedDigit()
                }

                Spacer(minLength: 4)

                Button(action: onAdd) {
                    Text("+15 s")
                        .font(.footnote.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.16), in: Capsule())
                }
                .buttonStyle(.plain)

                Button(action: onSkip) {
                    Text("Salta")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.brandDeep)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Theme.brandDeep, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 6)
        }
    }
}
