import Foundation
import SwiftUI
import SwiftData

struct WorkoutHistoryView: View {
    @Environment(AppRouter.self) private var router
    @Query(sort: \WorkoutSession.startDate, order: .reverse) private var sessions: [WorkoutSession]

    private var activeSessions: [WorkoutSession] {
        sessions.filter { $0.completedAt == nil }
    }

    private var completedSessions: [WorkoutSession] {
        sessions.filter { $0.completedAt != nil }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if let active = activeSessions.first {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "Allenamento in corso", subtitle: "Riprendi la sessione già avviata.")
                        NavigationLink {
                            ActiveWorkoutView(sessionID: active.id)
                        } label: {
                            HStack(spacing: 12) {
                                IconTile(symbol: "figure.run", tint: Theme.brand, size: 42)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(active.planNameSnapshot.isEmpty ? "Allenamento" : active.planNameSnapshot)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.primary)
                                    Text("Iniziato \(Formatters.dateTime(active.startDate))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(12)
                            .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .cardStyle()
                }

                if completedSessions.isEmpty {
                    EmptyStateView(
                        symbol: "clock.arrow.circlepath",
                        title: "Nessun allenamento nello storico",
                        message: "Avvia un allenamento dal calendario: al termine troverai qui serie, carichi, volume e durata della sessione.",
                        actionTitle: "Apri calendario",
                        action: {
                            router.workoutSection = .calendar
                        }
                    )
                    .cardStyle(padding: 8)
                } else {
                    historySummary
                    ForEach(completedSessions) { session in
                        NavigationLink {
                            WorkoutSessionDetailView(sessionID: session.id)
                        } label: {
                            HistorySessionCard(session: session)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .background(Theme.background.ignoresSafeArea())
    }

    private var historySummary: some View {
        let totalDuration = completedSessions.reduce(0) { $0 + $1.durationSeconds }
        let totalVolume = completedSessions.reduce(0) { $0 + $1.totalVolume }
        return HStack(spacing: 0) {
            summaryColumn(value: "\(completedSessions.count)", label: "Sessioni")
            summaryDivider
            summaryColumn(value: Formatters.duration(seconds: totalDuration), label: "Durata totale")
            summaryDivider
            summaryColumn(value: totalVolume > 0 ? Formatters.kg(totalVolume) : "—", label: "Volume totale")
        }
        .cardStyle(padding: 14, cornerRadius: 20)
    }

    private var summaryDivider: some View {
        Rectangle()
            .fill(Theme.separator)
            .frame(width: 1, height: 32)
    }

    private func summaryColumn(value: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct HistorySessionCard: View {
    let session: WorkoutSession

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(symbol: "checkmark.seal.fill", tint: Theme.brand, size: 44)

            VStack(alignment: .leading, spacing: 5) {
                Text(session.planNameSnapshot.isEmpty ? "Allenamento" : session.planNameSnapshot)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text(Formatters.dateTime(session.startDate))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    TagChip(text: Formatters.duration(seconds: session.durationSeconds), color: Theme.brand, symbol: "clock.fill")
                    TagChip(text: "\(session.completedSetCount) serie", color: Theme.progress, symbol: "repeat")
                    if session.totalVolume > 0 {
                        TagChip(text: Formatters.kg(session.totalVolume), color: Theme.energy, symbol: "scalemass.fill")
                    }
                }
            }

            Spacer(minLength: 4)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tertiary)
                .padding(.top, 6)
        }
        .cardStyle(padding: 14, cornerRadius: 22)
        .contentShape(Rectangle())
    }
}
