import SwiftUI

struct HomeClockPair: View {
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("trip-home-color") private var homeColor = "EAF4ED"
    @AppStorage("trip-destination-color") private var destinationColor = "EAF1FC"
    @ScaledMetric(relativeTo: .largeTitle) private var periodSize: CGFloat = 20
    let date: Date
    let destination: City?
    var comparing = false
    let chooseCity: (String) -> Void

    var body: some View {
        let stacked = typeSize >= .xxLarge
        (stacked ? AnyLayout(VStackLayout(spacing: 1)) : AnyLayout(HStackLayout(spacing: 1))) {
            comparisonCity(home: true, at: date)
            comparisonCity(home: false, at: date)
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(uiColor: .separator))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            if comparing {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.orange, lineWidth: 2).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
    private func comparisonCity(home: Bool, at date: Date) -> some View {
        let city = home ? (clock.homeMode == .manual ? clock.homeCity : nil) : destination
        let zone = home ? clock.homeTimeZoneID : city?.timeZoneID
        let palette = HomeClockPalette.at(date, zone: zone)
        let role = home ? "Home" : "Destination"
        let name = city?.name ?? (home ? "Device time" : "Choose city")
        let location = city?.clockLocationLabel ?? (home ? "Device time zone" : "Choose destination")
        let offset = zone.map { TimeEngine.timeDifferenceMinutes(date, timeZoneID: $0, homeTimeZoneID: clock.homeTimeZoneID) }
        let time = clockTime(at: date, zone: zone)
        let day = zone.map { TimeEngine.compactDate(date, timeZoneID: $0, date: clock.showDate, weekday: clock.showWeekday) } ?? ""
        let offsetDescription = !home && clock.showDifference ? offset.map { TimeEngine.differenceFromHome($0) } : nil
        return Button { chooseCity(home ? "home" : "destination") } label: {
            VStack(spacing: 0) {
                let badge = home ? homeColor : destinationColor
                HStack(spacing: 5) {
                    if let zone { Image(systemName: HomeClockPalette.symbol(at: date, zone: zone)) }
                    if offsetDescription != nil, let offset {
                        Text(TimeEngine.formatCityOffset(offset))
                    } else {
                        Text(role)
                    }
                }
                .font(.footnote.weight(.semibold))
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.85)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Color(hex: badge).opacity(palette.scheme == .light ? 0.55 : 0.14), in: Capsule())
                Color.clear.frame(height: 8).accessibilityHidden(true)
                if clock.showAnalog {
                    Group {
                        if let zone { TripAnalogClock(date: date, zone: zone, size: 72) }
                        else { Color.clear.frame(width: 72, height: 72) }
                    }.frame(maxWidth: .infinity).foregroundStyle(palette.accent(on: palette.scheme))
                    Color.clear.frame(height: 8).accessibilityHidden(true)
                }
                VStack(spacing: 2) {
                    Text(name).font(.title3.bold()).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    Text(location).font(.footnote).foregroundStyle(palette.ink.opacity(0.8)).lineLimit(2)
                }
                Spacer(minLength: 8)
                clockReading(time, accent: palette.accent(on: palette.scheme)).font(.system(.largeTitle, design: .rounded).weight(.medium))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                if !day.isEmpty { Text(day).font(.footnote).foregroundStyle(palette.ink.opacity(0.8)) }
            }.multilineTextAlignment(.center).foregroundStyle(palette.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .padding(12)
                .background(LinearGradient(colors: palette.surface, startPoint: .topLeading, endPoint: .bottomTrailing))
                .environment(\.colorScheme, palette.scheme)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(([comparing ? "Comparison" : "", role, name, location, time, day] + [offsetDescription].compactMap { $0 }).filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityHint("Choose a city")
    }

    private func clockTime(at date: Date, zone: String?) -> String {
        guard let zone else { return "—" }
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: zone)
        formatter.dateFormat = clock.use24 ? "HH:mm" : "h:mm a"
        return formatter.string(from: date)
    }
    private func clockReading(_ value: String, accent: Color) -> Text {
        // clockTime uses an explicit space before the localized AM/PM marker.
        var reading = AttributedString(value)
        if !clock.use24, let space = reading.characters.firstIndex(of: " ") {
            let period = reading.characters.index(after: space)
            reading[period...].font = SwiftUI.Font.system(size: periodSize, weight: .medium, design: .rounded)
            reading[period...].foregroundColor = accent
        }
        return Text(reading)
    }
}

struct HomeClockPalette {
    let surface: [Color]
    let scheme: ColorScheme
    private let lightAccent: Color
    private let darkAccent: Color

    var ink: Color { scheme == .light ? Color(hex: "302D30") : .white }
    func accent(on background: ColorScheme) -> Color {
        background == .light ? lightAccent : darkAccent
    }

    private init(_ start: String, _ end: String, _ scheme: ColorScheme, light: String, dark: String) {
        surface = [Color(hex: start), Color(hex: end)]
        self.scheme = scheme
        lightAccent = Color(hex: light)
        darkAccent = Color(hex: dark)
    }

    static func symbol(at date: Date, zone: String) -> String {
        let hour = Calendar(identifier: .gregorian).dateComponents(in: TimeEngine.zone(zone), from: date).hour ?? 0
        switch TimeEngine.dayPhase(Double(hour)) {
        case .day, .afternoon: return "sun.max"
        case .dusk: return "sunset"
        case .evening, .night: return "moon"
        }
    }

    static func at(_ instant: Date, zone: String?) -> Self {
        guard let zone, let timeZone = TimeZone(identifier: zone) else {
            return Self("F3F4F6", "E4E8EC", .light, light: "475365", dark: "D0D8E2")
        }
        let hour = Calendar(identifier: .gregorian).dateComponents(in: timeZone, from: instant).hour ?? 0
        switch TimeEngine.dayPhase(Double(hour)) {
        case .day:       return Self("FFF4D9", "FFD598", .light, light: "79470F", dark: "FFDC91")
        case .afternoon: return Self("EEF7FC", "C8E4F2", .light, light: "24536F", dark: "A7DEFB")
        case .dusk:      return Self("FCEFE8", "F0CBBD", .light, light: "7F3E30", dark: "FFD0BD")
        case .evening:   return Self("14264E", "554F88", .dark, light: "514776", dark: "E0D5FF")
        case .night:     return Self("1A3357", "0F1C36", .dark, light: "324F7A", dark: "BFD9FF")
        }
    }
}
