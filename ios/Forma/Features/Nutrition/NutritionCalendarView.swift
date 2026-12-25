import Foundation
import SwiftUI
import SwiftData

struct NutritionCalendarView: View {
    @Query(sort: \NutritionDay.date) private var days: [NutritionDay]
    @State private var selectedDate = AppCalendar.startOfDay(Date())

    private var selectedDay: NutritionDay? {
        let key = AppCalendar.dayKey(selectedDate)
        return days.first { $0.dayKey == key }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                calendarCard
                legend
                selectedDaySection
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .background(Theme.background.ignoresSafeArea())
    }

    private var calendarCard: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                periodButton(symbol: "chevron.left", label: "Mese precedente") {
                    selectedDate = AppCalendar.startOfMonth(AppCalendar.addingMonths(-1, to: selectedDate))
                }
                Spacer(minLength: 4)
                Button {
                    selectedDate = AppCalendar.startOfDay(Date())
                } label: {
                    Text(Formatters.monthYear(selectedDate))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .multilineTextAlignment(.center)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(Formatters.monthYear(selectedDate)). Tocca per tornare a oggi")
                Spacer(minLength: 4)
                periodButton(symbol: "chevron.right", label: "Mese successivo") {
                    selectedDate = AppCalendar.startOfMonth(AppCalendar.addingMonths(1, to: selectedDate))
                }
            }

            MonthGrid(
                month: AppCalendar.startOfMonth(selectedDate),
                selectedDate: $selectedDate,
                markers: { day in markers(for: day) }
            )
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

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem(color: Theme.nutrition, title: "Piano o pasti previsti")
            legendItem(color: Theme.completed, title: "Pasti consumati registrati")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func legendItem(color: Color, title: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }

    private func markers(for day: Date) -> [CalendarDayMarker] {
        let key = AppCalendar.dayKey(day)
        guard let entry = days.first(where: { $0.dayKey == key }) else { return [] }
        var result: [CalendarDayMarker] = []
        if entry.planID != nil || !entry.plannedMeals.isEmpty {
            result.append(CalendarDayMarker(color: Theme.nutrition))
        }
        if entry.hasConsumedFood {
            result.append(CalendarDayMarker(color: Theme.completed))
        }
        return result
    }

    private var selectedDaySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                SectionHeader(
                    title: Formatters.weekdayDate(selectedDate),
                    subtitle: "\(AppCalendar.calendar.component(.year, from: selectedDate))"
                )
                if AppCalendar.isSameDay(selectedDate, Date()) {
                    TagChip(text: "Oggi", color: Theme.nutrition)
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                if let day = selectedDay {
                    HStack(alignment: .top, spacing: 10) {
                        IconTile(symbol: "fork.knife", tint: Theme.nutrition, size: 42)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(planTitle(for: day))
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .fixedSize(horizontal: false, vertical: true)
                            Text("\(day.plannedMeals.count) pasti previsti · \(day.recordedConsumedMeals.count) pasti consumati registrati")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if day.hasConsumedFood {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Consumato")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            MacroSummaryStrip(totals: day.consumedTotals)
                        }
                    } else {
                        Text("Nessun pasto consumato registrato per questo giorno.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if !day.plannedMeals.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "list.bullet.clipboard")
                                .foregroundStyle(Theme.nutrition)
                            Text("Previsto: \(Formatters.kcal(day.plannedTotals.calories)) · Consumato: \(Formatters.kcal(day.consumedTotals.calories))")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Nessun piano assegnato")
                            .font(.system(.headline, design: .rounded, weight: .bold))
                        Text("Assegna un piano alimentare a questo giorno oppure registra direttamente i pasti realmente consumati.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                NavigationLink {
                    NutritionDayView(date: selectedDate)
                } label: {
                    Label(selectedDay == nil ? "Apri giornata" : "Gestisci giornata", systemImage: "square.and.pencil")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.nutrition)
                .controlSize(.large)
            }
            .cardStyle()
        }
    }

    private func planTitle(for day: NutritionDay) -> String {
        if !day.planNameSnapshot.isEmpty {
            return "Piano: \(day.planNameSnapshot)"
        }
        if !day.plannedMeals.isEmpty {
            return "Pasti previsti manualmente"
        }
        return "Nessun piano assegnato"
    }
}
