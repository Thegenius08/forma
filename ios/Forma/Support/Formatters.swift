import Foundation

@MainActor
enum Formatters {
    // MARK: Numeri

    private static let decimal0 = makeNumberFormatter(digits: 0)
    private static let decimal1 = makeNumberFormatter(digits: 1)
    private static let decimal2 = makeNumberFormatter(digits: 2)

    private static func makeNumberFormatter(digits: Int) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = AppCalendar.italianLocale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        formatter.usesGroupingSeparator = true
        return formatter
    }

    static func decimal(_ value: Double, maxDigits: Int = 1) -> String {
        guard value.isFinite else { return "—" }
        let formatter: NumberFormatter
        switch maxDigits {
        case ...0: formatter = decimal0
        case 1: formatter = decimal1
        default: formatter = decimal2
        }
        return formatter.string(from: NSNumber(value: value)) ?? "—"
    }

    static func integer(_ value: Int) -> String {
        decimal0.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func kcal(_ value: Double) -> String {
        "\(decimal(value, maxDigits: 0)) kcal"
    }

    static func grams(_ value: Double) -> String {
        "\(decimal(value, maxDigits: value == value.rounded() ? 0 : 1)) g"
    }

    static func kg(_ value: Double) -> String {
        "\(decimal(value, maxDigits: value == value.rounded() ? 0 : 2)) kg"
    }

    static func quantity(_ value: Double, unit: String) -> String {
        "\(decimal(value, maxDigits: value == value.rounded() ? 0 : 2)) \(unit)"
    }

    static func percent(_ fraction: Double) -> String {
        "\(decimal(fraction * 100, maxDigits: 0))%"
    }

    static func decimalInput(_ value: Double) -> String {
        decimal(value, maxDigits: 2)
    }

    // MARK: Durate

    static func duration(seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0 min" }
        let totalMinutes = Int(seconds / 60)
        if totalMinutes < 1 {
            return "\(max(1, Int(seconds))) s"
        }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return "\(hours) h \(String(format: "%02d", minutes)) min"
        }
        return "\(minutes) min"
    }

    static func durationPrecise(seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0 min" }
        let total = Int(seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return "\(hours) h \(String(format: "%02d", minutes)) min \(String(format: "%02d", secs)) s"
        }
        if minutes > 0 {
            return "\(minutes) min \(String(format: "%02d", secs)) s"
        }
        return "\(secs) s"
    }

    /// Tempo residuo o trascorso in formato cronometro.
    static func timer(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    static func rest(_ seconds: Int) -> String {
        if seconds <= 0 { return "Nessun recupero" }
        return duration(seconds: TimeInterval(seconds))
    }

    static func distance(meters: Double) -> String {
        if meters >= 1000 {
            return "\(decimal(meters / 1000, maxDigits: 2)) km"
        }
        return "\(decimal(meters, maxDigits: 0)) m"
    }

    static func heartRate(_ bpm: Double) -> String {
        "\(decimal(bpm, maxDigits: 0)) bpm"
    }

    // MARK: Date

    private static func makeDateFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = AppCalendar.italianLocale
        formatter.calendar = AppCalendar.calendar
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = format
        return formatter
    }

    private static let dateLongFormatter = makeDateFormatter("EEEE d MMMM yyyy")
    private static let dateShortFormatter = makeDateFormatter("d MMM yyyy")
    private static let dateCompactFormatter = makeDateFormatter("d MMM")
    private static let dateTimeFormatter = makeDateFormatter("d MMM yyyy, HH:mm")
    private static let timeFormatter = makeDateFormatter("HH:mm")
    private static let monthYearFormatter = makeDateFormatter("MMMM yyyy")
    private static let weekdayDateFormatter = makeDateFormatter("EEEE d MMMM")
    private static let weekdayShortFormatter = makeDateFormatter("EEE d MMM")
    private static let dateNumericFormatter = makeDateFormatter("dd/MM/yyyy")
    private static let isoDateFormatter = makeDateFormatter("yyyy-MM-dd")
    private static let csvDateTimeFormatter = makeDateFormatter("yyyy-MM-dd HH:mm")
    private static let chartWeekFormatter = makeDateFormatter("d MMM")
    private static let chartMonthFormatter = makeDateFormatter("MMM yy")
    private static let weekdayNarrowFormatter = makeDateFormatter("EEE")

    static func capitalizeFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased() + text.dropFirst()
    }

    static func dateLong(_ date: Date) -> String {
        capitalizeFirst(dateLongFormatter.string(from: date))
    }

    static func dateShort(_ date: Date) -> String {
        dateShortFormatter.string(from: date)
    }

    static func dateCompact(_ date: Date) -> String {
        dateCompactFormatter.string(from: date)
    }

    static func dateTime(_ date: Date) -> String {
        dateTimeFormatter.string(from: date)
    }

    static func time(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }

    static func monthYear(_ date: Date) -> String {
        capitalizeFirst(monthYearFormatter.string(from: date))
    }

    static func weekdayDate(_ date: Date) -> String {
        capitalizeFirst(weekdayDateFormatter.string(from: date))
    }

    static func weekdayShort(_ date: Date) -> String {
        capitalizeFirst(weekdayShortFormatter.string(from: date))
    }

    static func weekdayNarrow(_ date: Date) -> String {
        capitalizeFirst(weekdayNarrowFormatter.string(from: date))
    }

    static func dateNumeric(_ date: Date) -> String {
        dateNumericFormatter.string(from: date)
    }

    static func isoDate(_ date: Date) -> String {
        isoDateFormatter.string(from: date)
    }

    static func csvDateTime(_ date: Date) -> String {
        csvDateTimeFormatter.string(from: date)
    }

    static func chartWeek(_ date: Date) -> String {
        chartWeekFormatter.string(from: date)
    }

    static func chartMonth(_ date: Date) -> String {
        chartMonthFormatter.string(from: date)
    }

    static func relativeDay(_ date: Date, reference: Date = Date()) -> String {
        let target = AppCalendar.startOfDay(date)
        let today = AppCalendar.startOfDay(reference)
        let difference = AppCalendar.daysBetween(today, target)
        switch difference {
        case 0: return "Oggi"
        case 1: return "Domani"
        case -1: return "Ieri"
        case 2...: return "Tra \(difference) giorni"
        default: return weekdayDate(target)
        }
    }

    static func rangeLabel(_ interval: DateInterval) -> String {
        let start = interval.start
        let lastMoment = max(start, interval.end.addingTimeInterval(-1))
        let lastDay = AppCalendar.startOfDay(lastMoment)
        if AppCalendar.isSameDay(start, lastDay) {
            return dateShort(start)
        }
        let sameYear = AppCalendar.calendar.component(.year, from: start) == AppCalendar.calendar.component(.year, from: lastDay)
        if sameYear {
            let startText = dateCompactFormatter.string(from: start)
            let endText = dateCompactFormatter.string(from: lastDay)
            return "\(startText) – \(endText) \(AppCalendar.calendar.component(.year, from: start))"
        }
        return "\(dateShort(start)) – \(dateShort(lastDay))"
    }
}
