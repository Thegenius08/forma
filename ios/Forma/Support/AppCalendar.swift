import Foundation

enum AppCalendar {
    static var italianLocale: Locale { Locale(identifier: "it_IT") }

    /// Calendario gregoriano italiano con la settimana che inizia il lunedì.
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = italianLocale
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }

    static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    static func startOfMonth(_ date: Date) -> Date {
        let components = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: components) ?? startOfDay(date)
    }

    static func dayKey(_ date: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }

    static func date(fromDayKey key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var components = DateComponents()
        components.year = parts[0]
        components.month = parts[1]
        components.day = parts[2]
        return calendar.date(from: components).map { startOfDay($0) }
    }

    static func addingDays(_ value: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: value, to: date) ?? date
    }

    static func addingMonths(_ value: Int, to date: Date) -> Date {
        calendar.date(byAdding: .month, value: value, to: date) ?? date
    }

    static func addingWeeks(_ value: Int, to date: Date) -> Date {
        calendar.date(byAdding: .weekOfYear, value: value, to: date) ?? date
    }

    static func isSameDay(_ lhs: Date, _ rhs: Date) -> Bool {
        calendar.isDate(lhs, inSameDayAs: rhs)
    }

    static func dayInterval(containing date: Date) -> DateInterval {
        let start = startOfDay(date)
        let end = addingDays(1, to: start)
        return DateInterval(start: start, end: end)
    }

    static func weekInterval(containing date: Date) -> DateInterval {
        if let interval = calendar.dateInterval(of: .weekOfYear, for: date) {
            return DateInterval(start: startOfDay(interval.start), end: startOfDay(interval.end))
        }
        let start = startOfDay(date)
        return DateInterval(start: start, end: addingDays(7, to: start))
    }

    static func monthInterval(containing date: Date) -> DateInterval {
        if let interval = calendar.dateInterval(of: .month, for: date) {
            return DateInterval(start: startOfDay(interval.start), end: startOfDay(interval.end))
        }
        let start = startOfMonth(date)
        return DateInterval(start: start, end: addingMonths(1, to: start))
    }

    static func yearInterval(containing date: Date) -> DateInterval {
        if let interval = calendar.dateInterval(of: .year, for: date) {
            return DateInterval(start: startOfDay(interval.start), end: startOfDay(interval.end))
        }
        let start = startOfMonth(date)
        return DateInterval(start: start, end: addingMonths(12, to: start))
    }

    /// 42 giorni (6 settimane) che coprono il mese, a partire dal lunedì.
    static func monthGridDays(for month: Date) -> [Date] {
        let monthStart = startOfMonth(month)
        let weekday = calendar.component(.weekday, from: monthStart)
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        let gridStart = addingDays(-offset, to: monthStart)
        return (0..<42).map { addingDays($0, to: gridStart) }
    }

    /// Etichette brevi dei giorni della settimana nell'ordine di `firstWeekday`.
    static func weekdayInitials() -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        guard symbols.count == 7 else { return symbols }
        let shift = max(0, calendar.firstWeekday - 1)
        return (0..<7).map { index in
            let symbol = symbols[(index + shift) % 7]
            return String(symbol.prefix(1)).uppercased()
        }
    }

    static func weekDays(containing date: Date) -> [Date] {
        let interval = weekInterval(containing: date)
        return (0..<7).map { addingDays($0, to: interval.start) }
    }

    static func combine(day: Date, time: Date?) -> Date? {
        guard let time else { return nil }
        let dayComponents = calendar.dateComponents([.year, .month, .day], from: day)
        let timeComponents = calendar.dateComponents([.hour, .minute], from: time)
        var combined = DateComponents()
        combined.year = dayComponents.year
        combined.month = dayComponents.month
        combined.day = dayComponents.day
        combined.hour = timeComponents.hour
        combined.minute = timeComponents.minute
        return calendar.date(from: combined)
    }

    static func daysBetween(_ start: Date, _ end: Date) -> Int {
        let from = startOfDay(start)
        let to = startOfDay(end)
        return calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }
}
