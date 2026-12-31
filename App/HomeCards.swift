import SwiftUI

struct HomeClockPair: View {
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("trip-home-color") private var homeColor = "D9F6EC"
    @AppStorage("trip-destination-color") private var destinationColor = "FFF9E6"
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
                    .strokeBorder(Look.rgb(0xF56B72), lineWidth: 2).allowsHitTesting(false).accessibilityHidden(true)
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
            return Self("FAF7EF", "EAE3D7", .light, light: "625445", dark: "ECE2D4")
        }
        let hour = Calendar(identifier: .gregorian).dateComponents(in: timeZone, from: instant).hour ?? 0
        switch TimeEngine.dayPhase(Double(hour)) {
        case .day:       return Self("EBFFF4", "9DECE0", .light, light: "085956", dark: "C9FFEE")
        case .afternoon: return Self("FFF1B2", "FFD586", .light, light: "71411B", dark: "FFE0AD")
        case .dusk:      return Self("FFEABC", "FFAEA7", .light, light: "79313F", dark: "FFD0BD")
        case .evening:   return Self("49365E", "97516D", .dark, light: "713F3A", dark: "FFE1DA")
        case .night:     return Self("25474F", "172C3D", .dark, light: "135B5C", dark: "B2F9EA")
        }
    }
}
