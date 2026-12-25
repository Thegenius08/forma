import Foundation
import SwiftUI

struct CalendarDayMarker {
    let color: Color
    var symbol: String? = nil
}

struct MonthGrid: View {
    let month: Date
    @Binding var selectedDate: Date
    let markers: (Date) -> [CalendarDayMarker]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    var body: some View {
        let days = AppCalendar.monthGridDays(for: month)
        let initials = AppCalendar.weekdayInitials()

        VStack(spacing: 8) {
            HStack(spacing: 0) {
                ForEach(Array(initials.enumerated()), id: \.offset) { _, initial in
                    Text(initial)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(days, id: \.self) { day in
                    let inMonth = AppCalendar.calendar.isDate(day, equalTo: month, toGranularity: .month)
                    let isSelected = AppCalendar.isSameDay(day, selectedDate)
                    let isToday = AppCalendar.isSameDay(day, Date())
                    let dayMarkers = markers(day)

                    Button {
                        selectedDate = AppCalendar.startOfDay(day)
                    } label: {
                        VStack(spacing: 3) {
                            Text("\(AppCalendar.calendar.component(.day, from: day))")
                                .font(.system(.subheadline, design: .rounded, weight: isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? Color.white : (inMonth ? Color.primary : Color.secondary.opacity(0.45)))
                                .frame(width: 34, height: 34)
                                .background {
                                    if isSelected {
                                        Circle().fill(Theme.brand)
                                    } else if isToday {
                                        Circle().strokeBorder(Theme.brand, lineWidth: 1.5)
                                    }
                                }
                            HStack(spacing: 3) {
                                ForEach(Array(dayMarkers.prefix(3).enumerated()), id: \.offset) { _, marker in
                                    Circle()
                                        .fill(marker.color)
                                        .frame(width: 5, height: 5)
                                }
                            }
                            .frame(height: 6)
                            .opacity(inMonth ? 1 : 0.35)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(accessibilityLabel(for: day, markers: dayMarkers))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private func accessibilityLabel(for day: Date, markers: [CalendarDayMarker]) -> String {
        var label = Formatters.dateLong(day)
        if AppCalendar.isSameDay(day, Date()) {
            label += ", oggi"
        }
        if !markers.isEmpty {
            label += ", \(markers.count) \(markers.count == 1 ? "voce" : "voci")"
        }
        return label
    }
}
