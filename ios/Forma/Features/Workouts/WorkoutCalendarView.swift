import Foundation
import SwiftUI
import SwiftData

enum CalendarViewMode: String, CaseIterable, Identifiable, Hashable {
    case month
    case week
    case day

    var id: String { rawValue }

    var title: String {
        switch self {
        case .month: "Mese"
        case .week: "Settimana"
        case .day: "Giorno"
        }
    }
}

struct WorkoutCalendarView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \CalendarEvent.date) private var events: [CalendarEvent]

    @State private var mode: CalendarViewMode = .month
    @State private var selectedDate = AppCalendar.startOfDay(Date())
    @State private var showNewEvent = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                Picker("Vista calendario", selection: $mode) {
                    ForEach(CalendarViewMode.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                calendarCard
                legend

                if mode == .week {
                    weekAgendaSection
                } else {
                    daySection
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .background(Theme.background.ignoresSafeArea())
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showNewEvent = true
                } label: {
                    Label("Nuovo allenamento", systemImage: "plus")
                }
                .accessibilityLabel("Nuovo allenamento")
            }
        }
        .sheet(isPresented: $showNewEvent) {
            NavigationStack {
                EventEditorView(event: nil, initialDate: selectedDate)
            }
        }
        .alert("Operazione non riuscita", isPresented: errorAlertBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Calendario

    private var calendarCard: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                periodButton(symbol: "chevron.left", label: "Periodo precedente") {
                    movePeriod(by: -1)
                }
                Spacer(minLength: 4)
                Button {
                    selectedDate = AppCalendar.startOfDay(Date())
                } label: {
                    VStack(spacing: 2) {
                        Text(periodTitle)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                        if let subtitle = periodSubtitle {
                            Text(subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(periodTitle). Tocca per tornare a oggi")
                Spacer(minLength: 4)
                periodButton(symbol: "chevron.right", label: "Periodo successivo") {
                    movePeriod(by: 1)
                }
            }

            switch mode {
            case .month:
                MonthGrid(
                    month: AppCalendar.startOfMonth(selectedDate),
                    selectedDate: $selectedDate,
                    markers: { day in markers(for: day) }
                )
            case .week, .day:
                weekStrip
            }
        }
        .cardStyle(padding: 14, cornerRadius: 24)
    }

    private func periodButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .frame(width: 36, height: 36)
                .background(Theme.elevated, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var weekStrip: some View {
        let days = AppCalendar.weekDays(containing: selectedDate)
        return HStack(spacing: 3) {
            ForEach(days, id: \.self) { day in
                let isSelected = AppCalendar.isSameDay(day, selectedDate)
                let isToday = AppCalendar.isSameDay(day, Date())
                Button {
                    selectedDate = AppCalendar.startOfDay(day)
                } label: {
                    VStack(spacing: 5) {
                        Text(Formatters.weekdayNarrow(day))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(isSelected ? Theme.brand : .secondary)
                        Text("\(AppCalendar.calendar.component(.day, from: day))")
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .frame(width: 36, height: 36)
                            .background {
                                if isSelected {
                                    Circle().fill(Theme.brand)
                                } else if isToday {
                                    Circle().strokeBorder(Theme.brand, lineWidth: 1.5)
                                }
                            }
                        HStack(spacing: 2) {
                            ForEach(Array(markers(for: day).prefix(3).enumerated()), id: \.offset) { _, marker in
                                Circle()
                                    .fill(isSelected ? Theme.brand : marker.color)
                                    .frame(width: 4, height: 4)
                            }
                        }
                        .frame(height: 5)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(isSelected ? Theme.brand.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Formatters.dateLong(day))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var legend: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CalendarEventKind.allCases) { kind in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Theme.color(for: kind))
                            .frame(width: 7, height: 7)
                        Text(kind.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Theme.card, in: Capsule())
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Legenda: programmato blu, completato verde, saltato arancione, riposo viola")
    }

    // MARK: Agenda settimanale

    private var weekAgendaSection: some View {
        let days = AppCalendar.weekDays(containing: selectedDate)
        let week = AppCalendar.weekInterval(containing: selectedDate)
        let weekEvents = events.filter { $0.kind != .rest && AnalyticsDate.isIn($0.date, week) }
        let weekRestDays = Set(events.filter { $0.kind == .rest && AnalyticsDate.isIn($0.date, week) }.map { AppCalendar.dayKey($0.date) })

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Agenda settimanale",
                subtitle: "\(Formatters.rangeLabel(week)) · \(weekEvents.count) \(weekEvents.count == 1 ? "allenamento" : "allenamenti") · \(weekRestDays.count) \(weekRestDays.count == 1 ? "giorno di riposo" : "giorni di riposo")"
            )

            ForEach(days, id: \.self) { day in
                let dayEvents = WorkoutScheduler.sortedEvents(events.filter { AppCalendar.isSameDay($0.date, day) })
                let isSelected = AppCalendar.isSameDay(day, selectedDate)
                let isToday = AppCalendar.isSameDay(day, Date())

                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        selectedDate = AppCalendar.startOfDay(day)
                        mode = .day
                    } label: {
                        HStack(spacing: 8) {
                            Text(Formatters.weekdayDate(day))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                            if isToday {
                                TagChip(text: "Oggi", color: Theme.brand)
                            }
                            Spacer(minLength: 4)
                            Text(dayEvents.isEmpty ? "Nessun evento" : "\(dayEvents.count) \(dayEvents.count == 1 ? "evento" : "eventi")")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Apre la vista giornaliera di questo giorno")

                    if dayEvents.isEmpty {
                        Text("Nessun allenamento o giorno di riposo programmato.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(dayEvents) { event in
                            NavigationLink {
                                EventDetailView(event: event)
                            } label: {
                                CompactCalendarEventRow(event: event)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .cardStyle(padding: 12, cornerRadius: 18)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(isSelected ? Theme.brand : Color.clear, lineWidth: 1.5)
                )
            }
        }
    }

    // MARK: Giorno selezionato

    private var selectedDayEvents: [CalendarEvent] {
        WorkoutScheduler.sortedEvents(events.filter { AppCalendar.isSameDay($0.date, selectedDate) })
    }

    private var selectedDayRest: CalendarEvent? {
        selectedDayEvents.first { $0.kind == .rest }
    }

    private var selectedDayWorkouts: [CalendarEvent] {
        selectedDayEvents.filter { $0.kind != .rest }
    }

    @ViewBuilder
    private var daySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                SectionHeader(
                    title: Formatters.weekdayDate(selectedDate),
                    subtitle: "\(AppCalendar.calendar.component(.year, from: selectedDate)) · \(daySummary)"
                )
                if AppCalendar.isSameDay(selectedDate, Date()) {
                    TagChip(text: "Oggi", color: Theme.brand)
                }
            }

            if selectedDayEvents.isEmpty {
                EmptyStateView(
                    symbol: "calendar.badge.plus",
                    title: "Nessun evento",
                    message: "Programma un allenamento con una delle tue schede oppure segna questo giorno come riposo.",
                    actionTitle: "Programma scheda",
                    action: { showNewEvent = true }
                )
                .cardStyle(padding: 8)

                Button {
                    markRest()
                } label: {
                    Label("Segna giorno di riposo", systemImage: "moon.zzz.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(Theme.rest)
                .controlSize(.large)
            } else {
                ForEach(selectedDayEvents) { event in
                    NavigationLink {
                        EventDetailView(event: event)
                    } label: {
                        CalendarEventCard(event: event)
                    }
                    .buttonStyle(.plain)
                }

                if selectedDayRest != nil {
                    HStack(spacing: 10) {
                        Button {
                            showNewEvent = true
                        } label: {
                            Label("Programma allenamento", systemImage: "plus")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.brand)
                        .controlSize(.large)

                        Button {
                            removeRest()
                        } label: {
                            Label("Rimuovi riposo", systemImage: "moon.zzz")
                                .font(.subheadline.weight(.bold))
                        }
                        .buttonStyle(.bordered)
                        .tint(Theme.rest)
                        .controlSize(.large)
                    }
                } else {
                    Button {
                        showNewEvent = true
                    } label: {
                        Label("Aggiungi allenamento", systemImage: "plus")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(Theme.brand)
                    .controlSize(.large)
                }
            }
        }
    }

    private var daySummary: String {
        if selectedDayEvents.isEmpty { return "nessun evento" }
        let workoutCount = selectedDayWorkouts.count
        let hasRest = selectedDayRest != nil
        var parts: [String] = []
        if workoutCount > 0 {
            parts.append("\(workoutCount) \(workoutCount == 1 ? "allenamento" : "allenamenti")")
        }
        if hasRest {
            parts.append("riposo")
        }
        return parts.joined(separator: " · ")
    }

    private func markers(for day: Date) -> [CalendarDayMarker] {
        let dayEvents = events.filter { AppCalendar.isSameDay($0.date, day) }
        guard !dayEvents.isEmpty else { return [] }
        let order: [CalendarEventKind] = [.completed, .scheduled, .skipped, .rest]
        var result: [CalendarDayMarker] = []
        for kind in order where dayEvents.contains(where: { $0.kind == kind }) {
            result.append(CalendarDayMarker(color: Theme.color(for: kind), symbol: kind.symbolName))
        }
        return result
    }

    // MARK: Navigazione periodo

    private var periodTitle: String {
        switch mode {
        case .month:
            return Formatters.monthYear(selectedDate)
        case .week:
            return Formatters.rangeLabel(AppCalendar.weekInterval(containing: selectedDate))
        case .day:
            return Formatters.weekdayDate(selectedDate)
        }
    }

    private var periodSubtitle: String? {
        switch mode {
        case .month:
            return nil
        case .week:
            return "Settimana"
        case .day:
            return "\(AppCalendar.calendar.component(.year, from: selectedDate))"
        }
    }

    private func movePeriod(by value: Int) {
        switch mode {
        case .month:
            let monthStart = AppCalendar.addingMonths(value, to: AppCalendar.startOfMonth(selectedDate))
            selectedDate = AppCalendar.startOfMonth(monthStart)
        case .week:
            selectedDate = AppCalendar.startOfDay(AppCalendar.addingWeeks(value, to: selectedDate))
        case .day:
            selectedDate = AppCalendar.startOfDay(AppCalendar.addingDays(value, to: selectedDate))
        }
    }

    // MARK: Azioni

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { isPresented in
                if !isPresented { errorMessage = nil }
            }
        )
    }

    private func markRest() {
        do {
            _ = try WorkoutScheduler.markRest(on: selectedDate, context: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func removeRest() {
        do {
            try WorkoutScheduler.removeRest(on: selectedDate, context: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct CompactCalendarEventRow: View {
    let event: CalendarEvent

    var body: some View {
        let tint = Theme.color(for: event.kind)
        HStack(spacing: 9) {
            Image(systemName: event.kind.symbolName)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(event.kind == .rest ? "Giorno di riposo" : (event.planNameSnapshot.isEmpty ? "Allenamento" : event.planNameSnapshot))
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(event.time.map { "Ore \(Formatters.time($0)) · \(event.kind.title)" } ?? event.kind.title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.tertiary)
        }
        .padding(9)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct CalendarEventCard: View {
    let event: CalendarEvent

    var body: some View {
        let tint = Theme.color(for: event.kind)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: event.kind.symbolName)
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(event.kind == .rest ? "Giorno di riposo" : (event.planNameSnapshot.isEmpty ? "Allenamento" : event.planNameSnapshot))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    StatusBadge(text: event.kind.title, color: tint, symbol: event.kind.symbolName)
                }

                Label(event.time.map { Formatters.time($0) } ?? "Senza orario", systemImage: "clock")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                if !event.notes.isEmpty {
                    Text(event.notes)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .cardStyle(padding: 14, cornerRadius: 20)
        .contentShape(Rectangle())
    }
}
