import Foundation

/// Dates in lists: "Today", "Yesterday", the weekday within a week, else a
/// short date.
public enum RelativeDateText {
    public static func string(for date: Date, now: Date = Date(), calendar: Calendar = .current, locale: Locale = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return "Today"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        let startOfToday = calendar.startOfDay(for: now)
        if let weekAgo = calendar.date(byAdding: .day, value: -6, to: startOfToday), date >= weekAgo, date < startOfToday {
            return date.formatted(Date.FormatStyle(locale: locale, calendar: calendar).weekday(.wide))
        }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        let style = Date.FormatStyle(locale: locale, calendar: calendar)
        return sameYear
            ? date.formatted(style.day().month(.abbreviated))
            : date.formatted(style.day().month(.abbreviated).year())
    }

    /// "Updated 5 min ago" for a feed's last refresh, or "Never updated".
    public static func lastUpdated(_ date: Date?, now: Date = Date(), locale: Locale = .current) -> String {
        guard let date else {
            return "Never updated"
        }
        if now.timeIntervalSince(date) < 60 {
            return "Updated just now"
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .short
        return "Updated \(formatter.localizedString(for: date, relativeTo: now))"
    }
}
