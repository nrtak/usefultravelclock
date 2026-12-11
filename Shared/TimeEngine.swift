
import Foundation

struct ZonedTime: Equatable {
    let hm: String
    let period: String
    let date: String
    let hourFloat: Double
    let hour24: Int
    let minute: Int
}

enum DayPhase: CaseIterable {
    case day, afternoon, dusk, evening, night
}

enum TimeEngine {
    static func displayDate(_ instant: Date, timeZoneID: String, date: Bool, weekday: Bool) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone(timeZoneID)
        formatter.dateFormat = [weekday ? "EEEE" : "", date ? "MMMM d" : ""].filter { !$0.isEmpty }.joined(separator: ", ")
        return date || weekday ? formatter.string(from: instant) : ""
    }

    static func zone(_ id: String) -> TimeZone {
        TimeZone(identifier: id) ?? .current
    }

    static func zonedTime(_ date: Date, timeZoneID: String) -> ZonedTime {
        let tz = zone(timeZoneID)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        let hour24 = comps.hour ?? 0
        let minute = comps.minute ?? 0

        let displayHour = hour24 % 12 == 0 ? 12 : hour24 % 12
        let hm = String(format: "%02d:%02d", displayHour, minute)
        let period = hour24 < 12 ? "am" : "pm"

        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: "en_US_POSIX")
        dateFmt.timeZone = tz
        dateFmt.dateFormat = "EEEE, d MMMM"
        let dateLabel = dateFmt.string(from: date)

        return ZonedTime(
            hm: hm,
            period: period,
            date: dateLabel,
            hourFloat: Double(hour24) + Double(minute) / 60,
            hour24: hour24,
            minute: minute
        )
    }

    static func zoneOffsetMinutes(_ date: Date, timeZoneID: String) -> Int {
        zone(timeZoneID).secondsFromGMT(for: date) / 60
    }

    static func timeDifferenceMinutes(_ date: Date, timeZoneID: String, homeTimeZoneID: String) -> Int {
        zoneOffsetMinutes(date, timeZoneID: timeZoneID)
            - zoneOffsetMinutes(date, timeZoneID: homeTimeZoneID)
    }

    static func formatDifference(_ minutes: Int) -> String {
        guard minutes != 0 else { return "Home" }
        let absolute = abs(minutes)
        let hours = absolute / 60
        let remainder = absolute % 60
        var parts: [String] = []
        if hours > 0 { parts.append("\(hours) \(hours == 1 ? "hour" : "hours")") }
        if remainder > 0 { parts.append("\(remainder) \(remainder == 1 ? "minute" : "minutes")") }
        return parts.joined(separator: " ") + (minutes > 0 ? " ahead" : " behind")
    }

    static func differenceFromHome(_ minutes: Int) -> String {
        guard minutes != 0 else { return "Same time as Home" }
        return formatDifference(minutes) + (minutes > 0 ? " of Home" : " Home")
    }

    static func formatDifferenceCompact(_ minutes: Int) -> String {
        guard minutes != 0 else { return "Home" }
        let absolute = abs(minutes)
        let hours = absolute / 60
        let remainder = absolute % 60
        var parts: [String] = []
        if hours > 0 { parts.append("\(hours) hrs") }
        if remainder > 0 { parts.append("\(remainder) mins") }
        return (minutes > 0 ? "+" : "-") + parts.joined(separator: " ")
    }

    // City offsets are relative to Home, including cities in the same time zone.
    static func formatCityOffset(_ minutes: Int) -> String {
        guard minutes != 0 else { return "0 hr" }
        let magnitude = minutes.magnitude
        let hours = magnitude / 60, remainder = magnitude % 60
        let duration = hours == 0 ? "\(remainder) min" : "\(hours) hr" + (remainder == 0 ? "" : " \(remainder) min")
        return (minutes > 0 ? "+" : "-") + duration
    }

    static func clockCaption(_ date: Date, timeZoneID: String, homeTimeZoneID: String,
                             showDate: Bool, showWeekday: Bool, showDifference: Bool) -> String {
        let day = compactDate(date, timeZoneID: timeZoneID, date: showDate, weekday: showWeekday)
        guard showDifference else { return day }
        let offset = formatCityOffset(timeDifferenceMinutes(date, timeZoneID: timeZoneID, homeTimeZoneID: homeTimeZoneID))
        return day.isEmpty ? offset : day + " · " + offset
    }

    static func dayPhase(_ hourFloat: Double) -> DayPhase {
        switch hourFloat {
        case 7..<12: return .day
        case 12..<16: return .afternoon
        case 16..<18: return .dusk
        case 18..<22: return .evening
        default: return .night
        }
    }

    static func compactDate(_ date: Date, timeZoneID: String, date showDate: Bool = true, weekday: Bool = true) -> String {
        guard showDate || weekday else { return "" }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.timeZone = zone(timeZoneID)
        fmt.dateFormat = showDate ? (weekday ? "EEE, MMM d" : "MMM d") : "EEE"
        return fmt.string(from: date)
    }


    static func fromZonedInput(day: String, time: String, timeZoneID: String,
                               repeatedTimePolicy: Calendar.RepeatedTimePolicy = .first) -> Date? {
        let dayParts = day.split(separator: "-").compactMap { Int($0) }
        let timeParts = time.split(separator: ":").compactMap { Int($0) }
        guard dayParts.count == 3, timeParts.count >= 2 else { return nil }
        let (year, month, dayNumber) = (dayParts[0], dayParts[1], dayParts[2])
        let (hour, minute) = (timeParts[0], timeParts[1])

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        guard let target = utc.date(from: DateComponents(year: year, month: month, day: dayNumber, hour: hour, minute: minute)) else {
            return nil
        }

        guard let tz = TimeZone(identifier: timeZoneID) else { return nil }
        let offsets = Set([-36, -12, 0, 12, 36].map { tz.secondsFromGMT(for: target.addingTimeInterval(Double($0) * 3600)) })
        let candidates = offsets.map { target.addingTimeInterval(-Double($0)) }.filter {
            let actual = toZonedInput($0, timeZoneID: timeZoneID)
            return actual.day == day && actual.time == time
        }
        return repeatedTimePolicy == .last ? candidates.max() : candidates.min()
    }

    static func toZonedInput(_ date: Date, timeZoneID: String) -> (day: String, time: String) {
        let tz = zone(timeZoneID)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let day = String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
        let time = String(format: "%02d:%02d", comps.hour ?? 0, comps.minute ?? 0)
        return (day, time)
    }

    static func readableZone(_ id: String) -> String {
        id.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "/", with: " · ")
    }
}
