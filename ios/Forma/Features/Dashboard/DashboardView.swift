import Foundation
import SwiftUI
import SwiftData
import Combine
import UIKit

enum DashboardRoute: Hashable {
    case active(UUID)
    case session(UUID)
}

struct HeroDetail: Identifiable {
    let id = UUID()
    let label: String
    let value: String
}

struct DashboardHeroModel {
    let eyebrow: String
    let title: String
    let subtitle: String
    let footnote: String?
    let statusText: String
    let statusSymbol: String
    let gradient: LinearGradient
    let details: [HeroDetail]
    let primaryTitle: String?
    let primarySymbol: String
    let primaryAction: (() -> Void)?
    let secondaryTitle: String?
    let secondaryAction: (() -> Void)?
}

struct DashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppRouter.self) private var router
    @Query(sort: \CalendarEvent.date) private var events: [CalendarEvent]
    @Query(sort: \WorkoutSession.startDate, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \HealthWorkout.startDate, order: .reverse) private var healthWorkouts: [HealthWorkout]
    @Query private var nutritionDays: [NutritionDay]
    @Query private var workoutPlans: [WorkoutPlan]
    @Query private var settingsList: [UserSettings]

    @AppStorage(DefaultsKey.showNutrition) private var showNutrition = true
    @AppStorage(DefaultsKey.showHealth) private var showHealth = true
    @AppStorage(DefaultsKey.showUpcoming) private var showUpcoming = true
    @AppStorage(DefaultsKey.showProgress) private var showProgress = true

    @State private var today = AppCalendar.startOfDay(Date())
    @State private var route: DashboardRoute?
    @State private var showCustomize = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    greetingHeader

                    if let model = heroModel {
                        DashboardHeroCard(model: model)
                    }

                    if showNutrition {
                        DashboardNutritionCard(
                            day: todayNutritionDay,
                            settings: settingsList.first,
                            today: today,
                            onPlan: openNutritionCalendar
                        )
                    }

                    if showHealth {
                        DashboardHealthCard(onConnect: openSettings)
                    }

                    if showUpcoming {
                        DashboardUpcomingCard(events: upcomingEvents)
                    }

                    if showProgress {
                        DashboardProgressCard(
                            manualCount: weeklyManualSessions.count,
                            healthCount: weeklyHealthCount,
                            completedEvents: weeklyCompletedEvents,
                            totalEvents: weeklyTotalEvents,
                            volume: weeklyVolume,
                            onOpen: {
                                router.progressSection = .training
                                router.selectedTab = .progress
                            }
                        )
                    }

                    if !showNutrition && !showHealth && !showUpcoming && !showProgress {
                        InfoBanner(
                            text: "Tutte le schede della Home sono nascoste. Riattivale da Personalizza per vedere i riepiloghi.",
                            symbol: "rectangle.3.group"
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Oggi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCustomize = true
                    } label: {
                        Label("Personalizza Home", systemImage: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Personalizza Home")
                }
            }
            .navigationDestination(item: $route) { destination in
                switch destination {
                case .active(let id):
                    ActiveWorkoutView(sessionID: id)
                case .session(let id):
                    WorkoutSessionDetailView(sessionID: id)
                }
            }
            .sheet(isPresented: $showCustomize) {
                NavigationStack {
                    DashboardSettingsView()
                }
            }
            .alert("Operazione non riuscita", isPresented: errorAlertBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                refreshToday()
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                refreshToday()
            }
        }
    }

    // MARK: Intestazione

    private var greetingHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(greeting)
                    .font(.system(.title, design: .rounded, weight: .bold))
                Text(Formatters.dateLong(today))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "leaf.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.brand)
                .frame(width: 44, height: 44)
                .background(Theme.brand.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
        }
        .padding(.top, 4)
    }

    private var greeting: String {
        let hour = AppCalendar.calendar.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Buongiorno"
        case 12..<18: return "Buon pomeriggio"
        default: return "Buonasera"
        }
    }

    // MARK: Dati derivati

    private var activeSession: WorkoutSession? {
        sessions.first { $0.completedAt == nil }
    }

    private var todayEvents: [CalendarEvent] {
        WorkoutScheduler.sortedEvents(events.filter { AppCalendar.isSameDay($0.date, today) })
    }

    private var primaryScheduledEvent: CalendarEvent? {
        todayEvents.first { $0.kind == .scheduled }
    }

    private var todayNutritionDay: NutritionDay? {
        let key = AppCalendar.dayKey(today)
        return nutritionDays.first { $0.dayKey == key }
    }

    private func plan(for event: CalendarEvent) -> WorkoutPlan? {
        guard let planID = event.planID else { return nil }
        return workoutPlans.first { $0.id == planID }
    }

    private func event(for session: WorkoutSession) -> CalendarEvent? {
        guard let eventID = session.eventID else { return nil }
        return events.first { $0.id == eventID }
    }

    private var upcomingEvents: [CalendarEvent] {
        var excluded = Set<UUID>()
        if let activeSession, let activeEventID = activeSession.eventID {
            excluded.insert(activeEventID)
        }
        if activeSession == nil, let primaryScheduledEvent {
            excluded.insert(primaryScheduledEvent.id)
        }
        let upcoming = events.filter { event in
            event.kind == .scheduled && event.date >= today && !excluded.contains(event.id)
        }
        return Array(WorkoutScheduler.sortedEvents(upcoming).prefix(3))
    }

    private var weeklyManualSessions: [WorkoutSession] {
        let week = AppCalendar.weekInterval(containing: today)
        return sessions.filter { $0.completedAt != nil && AnalyticsDate.isIn($0.startDate, week) }
    }

    private var weeklyHealthCount: Int {
        let week = AppCalendar.weekInterval(containing: today)
        return healthWorkouts.filter { AnalyticsDate.isIn($0.startDate, week) }.count
    }

    private var weeklyEvents: [CalendarEvent] {
        let week = AppCalendar.weekInterval(containing: today)
        return events.filter { $0.kind != .rest && AnalyticsDate.isIn($0.date, week) }
    }

    private var weeklyCompletedEvents: Int {
        weeklyEvents.filter { $0.kind == .completed }.count
    }

    private var weeklyTotalEvents: Int {
        weeklyEvents.count
    }

    private var weeklyVolume: Double {
        weeklyManualSessions.reduce(0) { $0 + $1.totalVolume }
    }

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { isPresented in
                if !isPresented { errorMessage = nil }
            }
        )
    }

    // MARK: Hero

    private var heroModel: DashboardHeroModel? {
        if let active = activeSession {
            let linkedEvent = event(for: active)
            return DashboardHeroModel(
                eyebrow: "Allenamento in corso",
                title: active.planNameSnapshot.isEmpty ? "Allenamento" : active.planNameSnapshot,
                subtitle: "Iniziato alle \(Formatters.time(active.startDate))",
                footnote: linkedEvent?.notes,
                statusText: "In corso",
                statusSymbol: "figure.run",
                gradient: Theme.brandGradient,
                details: [
                    HeroDetail(label: "Serie", value: "\(active.completedSetCount)/\(active.totalSetCount)"),
                    HeroDetail(label: "Volume", value: Formatters.kg(active.totalVolume)),
                    HeroDetail(label: "Esercizi", value: "\(active.sortedExercises.count)")
                ],
                primaryTitle: "Riprendi allenamento",
                primarySymbol: "play.fill",
                primaryAction: { route = .active(active.id) },
                secondaryTitle: "Apri calendario",
                secondaryAction: { openTrainingCalendar() }
            )
        }

        if let scheduled = primaryScheduledEvent {
            let linkedPlan = plan(for: scheduled)
            let title = linkedPlan?.name ?? (scheduled.planNameSnapshot.isEmpty ? "Allenamento programmato" : scheduled.planNameSnapshot)
            var details: [HeroDetail] = []
            if let time = scheduled.time {
                details.append(HeroDetail(label: "Orario", value: Formatters.time(time)))
            }
            if let linkedPlan {
                details.append(HeroDetail(label: "Esercizi", value: "\(linkedPlan.exercises.count)"))
                details.append(HeroDetail(label: "Serie", value: "\(linkedPlan.totalTargetSets)"))
            }
            let canStart = linkedPlan != nil && !(linkedPlan?.exercises.isEmpty ?? true)
            let footnote: String?
            if linkedPlan == nil {
                footnote = "La scheda collegata non è più disponibile. Modifica l'evento dal calendario."
            } else if linkedPlan?.exercises.isEmpty ?? false {
                footnote = "La scheda non contiene esercizi. Aggiungine almeno uno prima di iniziare."
            } else {
                footnote = scheduled.notes.isEmpty ? "Scheda pronta per l'allenamento di oggi." : scheduled.notes
            }

            return DashboardHeroModel(
                eyebrow: "Oggi",
                title: title,
                subtitle: "Allenamento programmato",
                footnote: footnote,
                statusText: "Programmato",
                statusSymbol: "calendar.badge.clock",
                gradient: Theme.gradient(for: .scheduled),
                details: details,
                primaryTitle: canStart ? "Avvia allenamento" : "Apri calendario",
                primarySymbol: canStart ? "play.fill" : "calendar",
                primaryAction: canStart ? { startWorkout(scheduled) } : { openTrainingCalendar() },
                secondaryTitle: canStart ? "Apri calendario" : nil,
                secondaryAction: canStart ? { openTrainingCalendar() } : nil
            )
        }

        if let completed = todayEvents
            .filter({ $0.kind == .completed })
            .sorted(by: { $0.updatedAt > $1.updatedAt })
            .first {
            let linkedSession = completed.sessionID.flatMap { id in
                sessions.first { $0.id == id && $0.completedAt != nil }
            }
            if let linkedSession {
                var details: [HeroDetail] = [
                    HeroDetail(label: "Durata", value: Formatters.duration(seconds: linkedSession.durationSeconds)),
                    HeroDetail(label: "Serie", value: "\(linkedSession.completedSetCount)/\(linkedSession.totalSetCount)"),
                    HeroDetail(label: "Volume", value: Formatters.kg(linkedSession.totalVolume))
                ]
                if details.count > 3 { details = Array(details.prefix(3)) }
                return DashboardHeroModel(
                    eyebrow: "Oggi",
                    title: linkedSession.planNameSnapshot.isEmpty ? "Allenamento completato" : linkedSession.planNameSnapshot,
                    subtitle: "Completato alle \(Formatters.time(linkedSession.completedAt ?? linkedSession.startDate))",
                    footnote: completed.notes.isEmpty ? nil : completed.notes,
                    statusText: "Completato",
                    statusSymbol: "checkmark.circle.fill",
                    gradient: Theme.brandGradient,
                    details: details,
                    primaryTitle: "Vedi sessione",
                    primarySymbol: "doc.text.magnifyingglass",
                    primaryAction: { route = .session(linkedSession.id) },
                    secondaryTitle: "Apri calendario",
                    secondaryAction: { openTrainingCalendar() }
                )
            } else {
                let linkedPlan = plan(for: completed)
                let canRecord = linkedPlan != nil && !(linkedPlan?.exercises.isEmpty ?? true)
                return DashboardHeroModel(
                    eyebrow: "Oggi",
                    title: linkedPlan?.name ?? (completed.planNameSnapshot.isEmpty ? "Allenamento completato" : completed.planNameSnapshot),
                    subtitle: "Segnato come completato senza dettagli",
                    footnote: canRecord ? "Puoi registrare serie e carichi in qualsiasi momento." : "La scheda collegata non è più disponibile.",
                    statusText: "Completato",
                    statusSymbol: "checkmark.circle.fill",
                    gradient: Theme.brandGradient,
                    details: [],
                    primaryTitle: canRecord ? "Registra esecuzione" : "Apri calendario",
                    primarySymbol: canRecord ? "square.and.pencil" : "calendar",
                    primaryAction: canRecord ? { startWorkout(completed) } : { openTrainingCalendar() },
                    secondaryTitle: canRecord ? "Apri calendario" : nil,
                    secondaryAction: canRecord ? { openTrainingCalendar() } : nil
                )
            }
        }

        if todayEvents.contains(where: { $0.kind == .skipped }) {
            return DashboardHeroModel(
                eyebrow: "Oggi",
                title: "Allenamento saltato",
                subtitle: "L'allenamento previsto per oggi è stato contrassegnato come saltato.",
                footnote: "Puoi ripristinarlo dal calendario se desideri recuperarlo.",
                statusText: "Saltato",
                statusSymbol: "forward.end.circle.fill",
                gradient: Theme.gradient(for: .skipped),
                details: [],
                primaryTitle: "Apri calendario",
                primarySymbol: "calendar",
                primaryAction: { openTrainingCalendar() },
                secondaryTitle: nil,
                secondaryAction: nil
            )
        }

        if todayEvents.contains(where: { $0.kind == .rest }) {
            return DashboardHeroModel(
                eyebrow: "Oggi",
                title: "Giorno di riposo",
                subtitle: "Recupero e rigenerazione: nessun allenamento previsto.",
                footnote: nil,
                statusText: "Riposo",
                statusSymbol: "moon.zzz.fill",
                gradient: Theme.restGradient,
                details: [],
                primaryTitle: nil,
                primarySymbol: "calendar",
                primaryAction: nil,
                secondaryTitle: "Apri calendario",
                secondaryAction: { openTrainingCalendar() }
            )
        }

        return DashboardHeroModel(
            eyebrow: "Oggi",
            title: "Nessun allenamento previsto",
            subtitle: "Programma una scheda dal calendario oppure concediti una giornata di recupero.",
            footnote: nil,
            statusText: "Libero",
            statusSymbol: "sparkles",
            gradient: Theme.brandGradient,
            details: [],
            primaryTitle: "Programma allenamento",
            primarySymbol: "plus",
            primaryAction: { openTrainingCalendar() },
            secondaryTitle: nil,
            secondaryAction: nil
        )
    }

    // MARK: Azioni

    private func startWorkout(_ event: CalendarEvent) {
        do {
            let id = try WorkoutScheduler.startSession(for: event, context: modelContext)
            route = .active(id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func openTrainingCalendar() {
        router.workoutSection = .calendar
        router.selectedTab = .training
    }

    private func openNutritionCalendar() {
        router.nutritionSection = .calendar
        router.selectedTab = .nutrition
    }

    private func openSettings() {
        router.selectedTab = .settings
    }

    private func refreshToday() {
        today = AppCalendar.startOfDay(Date())
    }
}

// MARK: - Hero card

struct DashboardHeroCard: View {
    let model: DashboardHeroModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(model.eyebrow.uppercased())
                        .font(.caption.weight(.heavy))
                        .tracking(1.1)
                        .opacity(0.82)
                    Text(model.title)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(model.subtitle)
                        .font(.subheadline)
                        .opacity(0.92)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 6)
                Label(model.statusText, systemImage: model.statusSymbol)
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.18), in: Capsule())
                    .lineLimit(1)
            }

            if !model.details.isEmpty {
                HStack(spacing: 0) {
                    ForEach(Array(model.details.enumerated()), id: \.offset) { index, detail in
                        if index > 0 {
                            Rectangle()
                                .fill(Color.white.opacity(0.25))
                                .frame(width: 1, height: 30)
                        }
                        VStack(spacing: 3) {
                            Text(detail.value)
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(detail.label)
                                .font(.caption2)
                                .opacity(0.82)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 6)
                .background(Color.white.opacity(0.11), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            if let footnote = model.footnote, !footnote.isEmpty {
                Text(footnote)
                    .font(.footnote)
                    .opacity(0.9)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if model.primaryTitle != nil || model.secondaryTitle != nil {
                HStack(spacing: 10) {
                    if let primaryTitle = model.primaryTitle, let primaryAction = model.primaryAction {
                        Button(action: primaryAction) {
                            Label(primaryTitle, systemImage: model.primarySymbol)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Theme.brandDeep)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    if let secondaryTitle = model.secondaryTitle, let secondaryAction = model.secondaryAction {
                        Button(action: secondaryAction) {
                            Text(secondaryTitle)
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(model.gradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 8)
    }
}

// MARK: - Alimentazione

struct DashboardNutritionCard: View {
    let day: NutritionDay?
    let settings: UserSettings?
    let today: Date
    let onPlan: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                SectionHeader(
                    title: "Alimentazione di oggi",
                    subtitle: subtitle
                )
                Spacer(minLength: 6)
                IconTile(symbol: "fork.knife", tint: Theme.nutrition)
            }

            if let day {
                MacroSummaryStrip(totals: day.consumedTotals)

                let plannedCount = day.plannedMeals.count
                let consumedCount = day.plannedMeals.filter { day.isConsumed($0) }.count
                if plannedCount > 0 {
                    HStack(spacing: 8) {
                        Image(systemName: "checklist")
                            .foregroundStyle(Theme.nutrition)
                        Text("Pasti previsti consumati: \(consumedCount) di \(plannedCount)")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(day.sortedPlannedMeals) { meal in
                                let consumed = day.isConsumed(meal)
                                TagChip(
                                    text: meal.name,
                                    color: consumed ? Theme.completed : .secondary,
                                    symbol: consumed ? "checkmark.circle.fill" : "circle"
                                )
                            }
                        }
                    }
                } else if !day.hasConsumedFood {
                    Text("Nessun pasto pianificato o registrato per oggi.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let settings, settings.hasAnyGoal {
                    Divider().overlay(Theme.separator)
                    MacroProgressList(totals: day.consumedTotals, settings: settings, showsCalories: true)
                } else {
                    HStack(spacing: 8) {
                        Text("Obiettivi giornalieri non impostati.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        NavigationLink("Imposta obiettivi") {
                            GoalsSettingsView()
                        }
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.nutrition)
                    }
                }

                HStack(spacing: 10) {
                    NavigationLink {
                        NutritionDayView(date: today)
                    } label: {
                        Label("Gestisci giornata", systemImage: "square.and.pencil")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.nutrition)
                    .controlSize(.large)
                }
            } else {
                EmptyStateView(
                    symbol: "fork.knife",
                    title: "Nessun piano per oggi",
                    message: "Assegna un piano alimentare o registra i pasti realmente consumati.",
                    actionTitle: "Pianifica alimentazione",
                    action: onPlan
                )
                .padding(.vertical, -8)
            }
        }
        .cardStyle()
    }

    private var subtitle: String {
        guard let day else { return "Nessun piano assegnato" }
        if day.planNameSnapshot.isEmpty {
            return day.plannedMeals.isEmpty ? "Pasti registrati manualmente" : "Pasti programmati manualmente"
        }
        return "Piano: \(day.planNameSnapshot)"
    }
}

// MARK: - Apple Salute

struct DashboardHealthCard: View {
    let onConnect: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(HealthKitManager.self) private var healthManager
    @Query(sort: \HealthWorkout.startDate, order: .reverse) private var healthWorkouts: [HealthWorkout]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                SectionHeader(
                    title: "Apple Watch e Apple Salute",
                    subtitle: "Ultimo allenamento importato"
                )
                Spacer(minLength: 6)
                IconTile(symbol: "heart.fill", tint: Theme.health)
            }

            if !healthManager.isAvailable {
                Text("Apple Salute non è disponibile su questo dispositivo.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if let latest = healthWorkouts.first {
                NavigationLink {
                    HealthWorkoutDetailView(workout: latest)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: latest.symbolName)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(Theme.healthGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(latest.activityName)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                            Text(Formatters.dateTime(latest.startDate))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                TagChip(text: Formatters.duration(seconds: latest.durationSeconds), color: Theme.health, symbol: "clock.fill")
                                if let energy = latest.activeEnergyKcal {
                                    TagChip(text: Formatters.kcal(energy), color: Theme.energy, symbol: "flame.fill")
                                }
                                if let heartRate = latest.averageHeartRate {
                                    TagChip(text: "FC \(Formatters.heartRate(heartRate))", color: Theme.health, symbol: "heart.fill")
                                }
                            }
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(12)
                    .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                Text(
                    healthManager.hasRequestedAuthorization
                        ? "Nessun allenamento importato. Se hai allenamenti in Apple Salute, verifica l'accesso in Impostazioni > Salute."
                        : "Collega Apple Salute per importare gli allenamenti registrati con Apple Watch."
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            if healthManager.isSyncing {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(healthManager.syncPhase ?? "Sincronizzazione in corso…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if let error = healthManager.lastError {
                ErrorBanner(message: error)
            }

            HStack(spacing: 10) {
                if !healthManager.isAvailable {
                    Button(action: onConnect) {
                        Label("Apri Impostazioni", systemImage: "gearshape.fill")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(Theme.health)
                    .controlSize(.large)
                } else if healthManager.hasRequestedAuthorization {
                    Button {
                        Task { await healthManager.sync(context: modelContext) }
                    } label: {
                        Label("Sincronizza ora", systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(Theme.health)
                    .controlSize(.large)
                    .disabled(healthManager.isSyncing)
                } else {
                    Button(action: onConnect) {
                        Label("Collega Apple Salute", systemImage: "heart.text.square")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.health)
                    .controlSize(.large)
                }
            }
        }
        .cardStyle()
    }
}

// MARK: - Prossimi allenamenti

struct DashboardUpcomingCard: View {
    let events: [CalendarEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                SectionHeader(title: "Prossimi allenamenti", subtitle: "Eventi programmati nel calendario")
                Spacer(minLength: 6)
                IconTile(symbol: "calendar", tint: Theme.scheduled)
            }

            if events.isEmpty {
                Text("Nessun altro allenamento programmato.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(events) { event in
                        NavigationLink {
                            EventDetailView(event: event)
                        } label: {
                            HStack(spacing: 12) {
                                VStack(spacing: 2) {
                                    Text(Formatters.weekdayNarrow(event.date))
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(Theme.scheduled)
                                    Text("\(AppCalendar.calendar.component(.day, from: event.date))")
                                        .font(.system(.title3, design: .rounded, weight: .bold))
                                }
                                .frame(width: 42, height: 48)
                                .background(Theme.scheduled.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(event.planNameSnapshot.isEmpty ? "Allenamento" : event.planNameSnapshot)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(upcomingSubtitle(event))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(10)
                            .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .cardStyle()
    }

    private func upcomingSubtitle(_ event: CalendarEvent) -> String {
        let relative = Formatters.relativeDay(event.date)
        if let time = event.time {
            return "\(relative) · ore \(Formatters.time(time))"
        }
        return relative
    }
}

// MARK: - Progressi settimanali

struct DashboardProgressCard: View {
    let manualCount: Int
    let healthCount: Int
    let completedEvents: Int
    let totalEvents: Int
    let volume: Double
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                SectionHeader(title: "Questa settimana", subtitle: "Riepilogo dei progressi")
                Spacer(minLength: 6)
                IconTile(symbol: "chart.bar.fill", tint: Theme.progress)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                miniStat(title: "In app", value: "\(manualCount)", symbol: "iphone", tint: Theme.brand)
                miniStat(title: "Apple Watch", value: "\(healthCount)", symbol: "applewatch", tint: Theme.health)
                miniStat(
                    title: "Completati / programmati",
                    value: totalEvents > 0 ? "\(completedEvents)/\(totalEvents)" : "—",
                    symbol: "checkmark.seal.fill",
                    tint: Theme.scheduled
                )
                miniStat(
                    title: "Volume sollevato",
                    value: volume > 0 ? Formatters.kg(volume) : "—",
                    symbol: "scalemass.fill",
                    tint: Theme.progress
                )
            }

            Button(action: onOpen) {
                HStack {
                    Text("Vai ai Progressi")
                        .font(.subheadline.weight(.bold))
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.subheadline.weight(.bold))
                }
                .foregroundStyle(Theme.progress)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Theme.progress.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .cardStyle()
    }

    private func miniStat(title: String, value: String, symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(value)")
    }
}
