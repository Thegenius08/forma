import Foundation
import SwiftUI
import SwiftData

struct WorkoutSessionDetailView: View {
    let sessionID: UUID
    @Query private var sessions: [WorkoutSession]

    init(sessionID: UUID) {
        self.sessionID = sessionID
        let targetID = sessionID
        _sessions = Query(filter: #Predicate<WorkoutSession> { $0.id == targetID })
    }

    var body: some View {
        if let session = sessions.first {
            WorkoutSessionDetailContent(session: session)
        } else {
            ContentUnavailableView(
                "Sessione non trovata",
                systemImage: "exclamationmark.triangle",
                description: Text("La sessione potrebbe essere stata eliminata.")
            )
            .background(Theme.background.ignoresSafeArea())
        }
    }
}

struct WorkoutSessionDetailContent: View {
    let session: WorkoutSession

    private var isCompleted: Bool { session.completedAt != nil }

    private var duration: TimeInterval {
        if let completedAt = session.completedAt {
            return max(0, completedAt.timeIntervalSince(session.startDate))
        }
        return max(0, Date().timeIntervalSince(session.startDate))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                summaryCard

                if !session.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeader(title: "Note dell'allenamento")
                        Text(session.notes)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .cardStyle()
                }

                if session.sortedExercises.isEmpty {
                    EmptyStateView(
                        symbol: "list.bullet.clipboard",
                        title: "Nessun esercizio registrato",
                        message: "Questa sessione è stata salvata senza esercizi o serie."
                    )
                    .cardStyle(padding: 8)
                } else {
                    ForEach(Array(session.sortedExercises.enumerated()), id: \.element.id) { index, exercise in
                        SessionExerciseCard(exercise: exercise, number: index + 1)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Sessione")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title2.weight(.semibold))
                    .frame(width: 46, height: 46)
                    .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.planNameSnapshot.isEmpty ? "Allenamento" : session.planNameSnapshot)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(Formatters.dateTime(session.startDate))
                        .font(.subheadline)
                        .opacity(0.9)
                    if let completedAt = session.completedAt {
                        Text("Fine: \(Formatters.time(completedAt))")
                            .font(.caption)
                            .opacity(0.82)
                    }
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 0) {
                summaryStat(value: Formatters.duration(seconds: duration), label: "Durata")
                Rectangle().fill(Color.white.opacity(0.25)).frame(width: 1, height: 30)
                summaryStat(value: "\(session.completedSetCount)/\(session.totalSetCount)", label: "Serie")
                Rectangle().fill(Color.white.opacity(0.25)).frame(width: 1, height: 30)
                summaryStat(value: Formatters.kg(session.totalVolume), label: "Volume")
            }
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 8)
    }

    private func summaryStat(value: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption2)
                .opacity(0.82)
        }
        .frame(maxWidth: .infinity)
    }
}

struct SessionExerciseCard: View {
    let exercise: PerformedExercise
    let number: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Text("\(number)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.color(for: exercise.muscleGroup))
                    .frame(width: 26, height: 26)
                    .background(Theme.color(for: exercise.muscleGroup).opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.name)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        TagChip(
                            text: exercise.muscleGroup.rawValue,
                            color: Theme.color(for: exercise.muscleGroup)
                        )
                        if exercise.isCompleted {
                            TagChip(text: "Completato", color: Theme.completed, symbol: "checkmark.circle.fill")
                        }
                    }
                }
                Spacer(minLength: 4)
            }

            if !exercise.exerciseDescription.isEmpty {
                Text(exercise.exerciseDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if exercise.sets.isEmpty {
                Text("Nessuna serie registrata per questo esercizio.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Text("Serie").frame(width: 38, alignment: .leading)
                        Text("Rip.").frame(maxWidth: .infinity)
                        Text("Peso").frame(maxWidth: .infinity)
                        Text("Volume").frame(maxWidth: .infinity)
                        Text("").frame(width: 22)
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)

                    ForEach(exercise.sortedSets) { set in
                        HStack(spacing: 6) {
                            Text("\(set.setNumber)")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .frame(width: 38, alignment: .leading)
                            Text("\(max(0, set.reps))")
                                .frame(maxWidth: .infinity)
                            Text(Formatters.kg(max(0, set.weight)))
                                .frame(maxWidth: .infinity)
                            Text(set.isCompleted ? Formatters.kg(set.volume) : "—")
                                .frame(maxWidth: .infinity)
                            Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(set.isCompleted ? Theme.completed : Color.secondary)
                                .frame(width: 22)
                        }
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(set.isCompleted ? Color.primary : Color.secondary)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 8)
                        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Serie \(set.setNumber): \(set.reps) ripetizioni, \(Formatters.kg(set.weight)), \(set.isCompleted ? "completata" : "non completata")")
                    }
                }
            }

            if !exercise.notes.isEmpty {
                Label(exercise.notes, systemImage: "note.text")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Text("Serie completate: \(exercise.completedSets.count) su \(exercise.sets.count)")
                Spacer(minLength: 4)
                Text("Volume \(Formatters.kg(exercise.volume))")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .cardStyle(padding: 14, cornerRadius: 22)
    }
}
