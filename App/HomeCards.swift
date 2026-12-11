import SwiftUI
import UIKit

struct DashboardHome: View {
    @ObservedObject var currency: ConverterStore
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @Binding var savedSections: String
    @AppStorage("travel-destination") private var destinationID = "tyo"
    @ScaledMetric(relativeTo: .body) private var cardHeight: CGFloat = 200
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var clockTimeWidth: CGFloat = 110
    @ScaledMetric(relativeTo: .body) private var clockRowHeight: CGFloat = 72
    private let analogClockSize: CGFloat = 54
    @Binding var capacity: Int
    @State private var editingCurrency = false
    let active: Bool
    var editingLayout = false
    var beginEditing: () -> Void = {}
    let open: (HomeSection) -> Void
    let chooseCity: (String) -> Void
    private var destination: City? { clock.allCities.first { $0.id == destinationID } }
    var body: some View {
        GeometryReader { geometry in
            let slots = HomeLayout.capacity(height: geometry.size.height, cardHeight: cardHeight)
            let sections = HomeSection.decode(savedSections)
            let displayed = editingCurrency && sections.contains(.currency) ? [.currency] : Array(sections.prefix(slots))
            let available = HomeLayout.heightPerCard(in: geometry.size.height, count: displayed.count)
            let height = editingCurrency ? min(cardHeight, available) : available
            let spacious = height >= cardHeight + 50 && !typeSize.isAccessibilitySize && !editingCurrency
            let comparison = spacious && height >= 280 && geometry.size.width >= 360 && typeSize <= .xLarge
            VStack(spacing: HomeLayout.spacing) {
                ForEach(displayed) { section in
                    detail(section, spacious: spacious, comparison: comparison)
                    .allowsHitTesting(!editingLayout)
                    .padding(comparison && section == .clocks ? 0 : (spacious ? 16 : 12)).frame(maxWidth: .infinity)
                    .frame(height: height)
                    .background {
                        if section != .clocks || !comparison {
                            TripCardBackground(accent: section == .clocks ? .gray : section.accent, surface: Color(.systemBackground))
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 22))
                    .onLongPressGesture(minimumDuration: 0.8) {
                        if active && !editingLayout && !editingCurrency { beginEditing() }
                    }
                    .overlay(alignment: .topLeading) {
                        if editingLayout {
                            Button { remove(section) } label: {
                                Image(systemName: "minus.circle.fill").symbolRenderingMode(.palette)
                                    .font(.title3).foregroundStyle(.white, .red).frame(width: 44, height: 44)
                            }.buttonStyle(.plain).offset(x: -8, y: -8).accessibilityLabel("Remove \(section.title) from Home")
                        }
                    }
                    .modifier(TripReorderable(id: "home:\(section.rawValue)", enabled: editingLayout) { source, target in
                        guard let from = homeID(source), let to = homeID(target), from != to else { return false }
                        withAnimation { savedSections = HomeSection.moving(from, to: to, in: savedSections) }
                        return true
                    })
                    .modifier(TripEditingMotion(editing: editingLayout))
                    .accessibilityActions {
                        Button("Edit Home") { beginEditing() }
                        Button("Move up") { move(section, offset: -1) }
                        Button("Move down") { move(section, offset: 1) }
                        Button("Remove from Home") { remove(section) }
                    }
                }
                if !editingCurrency && (sections.isEmpty || slots == 0) {
                    ViewThatFits(in: .vertical) {
                        VStack(spacing: 12) {
                            Text(slots == 0 ? "Home cards need more room" : "Make Home your own").font(.headline)
                            Text(slots == 0 ? "Your card choices are saved. Use the tabs below to open your tools." : "Tap Customize to add clocks or currency to Home.").font(.subheadline)
                        }.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        Color.clear.frame(height: 0)
                    }
                }
            }
            .padding(HomeLayout.padding)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            .onChange(of: slots, initial: true) { _, value in capacity = value }
            .onChange(of: savedSections) { _, saved in
                if !HomeSection.decode(saved).contains(.currency) { editingCurrency = false }
            }
        }.navigationBarTitleDisplayMode(.inline)
    }
    private func homeID(_ value: String) -> HomeSection? {
        guard value.hasPrefix("home:") else { return nil }
        return HomeSection(rawValue: String(value.dropFirst(5)))
    }
    private func remove(_ section: HomeSection) {
        savedSections = HomeSection.encode(HomeSection.decode(savedSections).filter { $0 != section })
    }
    private func move(_ section: HomeSection, offset: Int) {
        let items = HomeSection.decode(savedSections)
        guard let index = items.firstIndex(of: section), items.indices.contains(index + offset) else { return }
        savedSections = HomeSection.moving(section, to: items[index + offset], in: savedSections)
    }
    @ViewBuilder
    private func detail(_ section: HomeSection, spacious: Bool, comparison: Bool) -> some View {
        switch section {
        case .clocks:
            TripVisibleTimeline(enabled: active) { context in
                if comparison {
                    HStack(spacing: 0) {
                        comparisonCity(home: true, at: context.date)
                        Rectangle().fill(Color(uiColor: .separator)).frame(width: 1)
                        comparisonCity(home: false, at: context.date)
                    }.clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                } else if typeSize.isAccessibilitySize {
                    ViewThatFits(in: .vertical) {
                        accessibleClocks(at: context.date, showingDates: true).fixedSize(horizontal: false, vertical: true)
                        accessibleClocks(at: context.date, showingDates: false).fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    VStack(spacing: 6) {
                        homeClock(at: context.date).frame(maxHeight: .infinity)
                        Divider()
                        destinationClock(at: context.date).frame(maxHeight: .infinity)
                        if spacious, clock.showDifference, let destination {
                            let offset = TimeEngine.timeDifferenceMinutes(context.date, timeZoneID: destination.timeZoneID, homeTimeZoneID: clock.homeTimeZoneID)
                            Text(TimeEngine.differenceFromHome(offset))
                                .font(.subheadline).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }.frame(maxHeight: .infinity)
                }
            }
        case .currency:
            HomeCurrencyCard(store: currency, active: active, spacious: spacious, editingChanged: { editingCurrency = $0 }) { open(section) }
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
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    Text(role).font(.subheadline.weight(.medium))
                    if offsetDescription != nil, let offset {
                        Text(TimeEngine.formatCityOffset(offset)).font(.caption.weight(.semibold))
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(palette.ink.opacity(0.12), in: Capsule())
                    }
                }.foregroundStyle(palette.ink.opacity(0.83))
                Spacer(minLength: 8)
                if clock.showAnalog {
                    Group {
                        if let zone { TripAnalogClock(date: date, zone: zone, size: 64) }
                        else { Color.clear.frame(width: 64, height: 64) }
                    }.foregroundStyle(palette.accent(on: palette.scheme))
                    Spacer(minLength: 8)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.title3.bold()).lineLimit(2)
                    Text(location).font(.footnote).foregroundStyle(palette.ink.opacity(0.8)).lineLimit(2)
                }
                Spacer(minLength: 8)
                clockReading(time, accent: palette.accent(on: palette.scheme)).font(.system(.largeTitle, design: .rounded).weight(.medium))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                if !day.isEmpty { Text(day).font(.footnote).foregroundStyle(palette.ink.opacity(0.8)) }
            }.foregroundStyle(palette.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(16)
                .background(LinearGradient(colors: palette.surface, startPoint: .topLeading, endPoint: .bottomTrailing))
                .environment(\.colorScheme, palette.scheme)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(([role, name, location, time, day] + [offsetDescription].compactMap { $0 }).filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityHint("Choose a city")
    }

    private func accessibleClocks(at date: Date, showingDates: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            homeClock(at: date, showingDate: showingDates)
            Divider()
            destinationClock(at: date, showingDate: showingDates)
        }
    }
    private func homeClock(at date: Date, showingDate: Bool = true) -> some View {
        clockColumn(role: "Home", name: clock.homeMode == .manual ? clock.homeCity?.name ?? "Home" : "Device time",
                    city: clock.homeMode == .manual ? clock.homeCity : nil, zone: clock.homeTimeZoneID, date: date, selection: "home", showingDate: showingDate)
    }
    private func destinationClock(at date: Date, showingDate: Bool = true) -> some View {
        clockColumn(role: "Destination", name: destination?.name ?? "Choose city", city: destination,
                    zone: destination?.timeZoneID, date: date, selection: "destination", showingDate: showingDate)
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
            reading[period...].foregroundColor = accent
        }
        return Text(reading)
    }
    private func alignedTimeWidth(at date: Date) -> CGFloat {
        let font = UIFont.monospacedDigitSystemFont(ofSize: 22 * clockTimeWidth / 110, weight: .semibold)
        let times = [clockTime(at: date, zone: clock.homeTimeZoneID), clockTime(at: date, zone: destination?.timeZoneID)]
        let measured = times.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        return max(clockTimeWidth, measured.rounded(.up) + 4)
    }
    private func clockColumn(role: String, name: String, city: City?, zone: String?, date: Date, selection: String, showingDate: Bool) -> some View {
        let time = clockTime(at: date, zone: zone)
        let accent = HomeClockPalette.at(date, zone: zone).accent(on: scheme)
        let localDate = zone.map { TimeEngine.compactDate(date, timeZoneID: $0, date: clock.showDate, weekday: clock.showWeekday) } ?? "Choose destination"
        let location = city?.clockLocationLabel ?? (selection == "home" ? "Device time zone" : "Choose destination")
        let compactLocation = city.map { city in
            guard location != city.country, let region = city.region else { return location }
            return region.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() + ", " + city.country
        } ?? location
        return Button { chooseCity(selection) } label: {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    if showingDate {
                        Text([role, localDate].filter { !$0.isEmpty }.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(name).font(.title2.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                    Text(location).font(.subheadline).fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        if clock.showAnalog, let zone { TripAnalogClock(date: date, zone: zone, size: analogClockSize) }
                        clockReading(time, accent: accent).font(.title2.weight(.semibold)).monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            } else {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name).font(.title2.weight(.bold)).lineLimit(2)
                        ViewThatFits(in: .horizontal) {
                            Text(location).fixedSize(horizontal: true, vertical: false)
                            Text(compactLocation).lineLimit(2)
                        }.font(.footnote).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 3) {
                        clockReading(time, accent: accent).font(.title2.weight(.semibold)).monospacedDigit()
                        if !localDate.isEmpty { Text(localDate).font(.footnote).foregroundStyle(.secondary).lineLimit(2) }
                    }.frame(width: alignedTimeWidth(at: date), alignment: .trailing)
                    if clock.showAnalog {
                        Group {
                            if let zone { TripAnalogClock(date: date, zone: zone, size: analogClockSize) }
                            else { Color.clear.frame(width: analogClockSize, height: analogClockSize) }
                        }.foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                }.frame(maxWidth: .infinity, minHeight: clockRowHeight)
            }
        }.buttonStyle(.plain).accessibilityLabel([role, name, location, time, localDate].filter { !$0.isEmpty }.joined(separator: ", ")).accessibilityHint("Choose a city")
    }
}

private struct HomeClockPalette {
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

    static func at(_ instant: Date, zone: String?) -> Self {
        guard let zone, let timeZone = TimeZone(identifier: zone) else {
            return Self("F3F4F6", "E4E8EC", .light, light: "475365", dark: "D0D8E2")
        }
        let hour = Calendar(identifier: .gregorian).dateComponents(in: timeZone, from: instant).hour ?? 0
        switch TimeEngine.dayPhase(Double(hour)) {
        case .day:       return Self("FFF8E9", "F5DDAA", .light, light: "79470F", dark: "FFDC91")
        case .afternoon: return Self("EEF7FC", "C8E4F2", .light, light: "24536F", dark: "A7DEFB")
        case .dusk:      return Self("FCEFE8", "F0CBBD", .light, light: "7F3E30", dark: "FFD0BD")
        case .evening:   return Self("4B496B", "30364F", .dark, light: "514776", dark: "E0D5FF")
        case .night:     return Self("1A3357", "0F1C36", .dark, light: "324F7A", dark: "BFD9FF")
        }
    }
}

struct HomeCurrencyCard: View {
    @ObservedObject var store: ConverterStore
    let active: Bool
    let spacious: Bool
    let editingChanged: (Bool) -> Void
    let openConverter: () -> Void
    @FocusState private var editingSide: AmountSide?
    private var editing: Bool { editingSide != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: spacious ? 12 : 8) {
            if editing { currencyHeading }
            else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        currencyHeading.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 8)
                        fullConverterButton.fixedSize(horizontal: true, vertical: false)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        currencyHeading
                        fullConverterButton.frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            (spacious ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 10))) {
                amountField(.source)
                HStack(spacing: 10) {
                    if spacious { Rectangle().fill(Color(uiColor: .separator)).frame(height: 1) }
                    Button { editingSide = nil; store.swap() } label: {
                        Image(systemName: spacious ? "arrow.up.arrow.down" : "arrow.left.arrow.right")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 32, height: 32)
                            .background(Color.accentColor.opacity(0.1), in: Circle())
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(.blue).accessibilityLabel("Swap currencies")
                    if spacious { Rectangle().fill(Color(uiColor: .separator)).frame(height: 1) }
                }.fixedSize(horizontal: !spacious, vertical: true)
                amountField(.target)
            }
            if !editing {
                Text(store.homeDetail).font(.footnote).foregroundStyle(.secondary).lineLimit(spacious ? 2 : 1)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Button("Converter") { editingSide = nil; openConverter() }
                    .fontWeight(.semibold).accessibilityLabel("Full converter")
                Spacer()
                Button("Done") { editingSide = nil }
            }
        }
        .onDisappear { editingSide = nil; editingChanged(false) }
        .onChange(of: editing) { _, value in editingChanged(value) }
        .onChange(of: active) { _, value in if !value { editingSide = nil } }
    }

    private var currencyHeading: some View {
        Text("Currency").font(spacious ? .title2.bold() : .headline)
    }

    private func amountField(_ side: AmountSide) -> some View {
        let code = side == .source ? store.source : store.target
        return (spacious ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 4))) {
            VStack(alignment: .leading, spacing: 3) {
                Text(code).font(spacious ? .headline : .subheadline.weight(.semibold)).lineLimit(1)
                if spacious {
                    Text(Currency.named(code).name).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            TextField("Amount", text: Binding(
                get: { store.fieldText(for: side, focused: editingSide == side) },
                set: { store.edit($0, side: side) }
            ))
            .multilineTextAlignment(spacious ? .trailing : .leading)
            .textFieldStyle(.plain).keyboardType(.decimalPad).monospacedDigit()
            .font(spacious ? .title.weight(.semibold) : .title2.weight(.semibold)).focused($editingSide, equals: side)
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityLabel("\(side == .source ? "From" : "To") amount in \(Currency.named(code).name)")
            .accessibilityIdentifier(side == .source ? "home-currency-amount" : "home-currency-target")
        }.padding(.horizontal, spacious ? 2 : 12).padding(.vertical, spacious ? 0 : 8)
            .frame(maxWidth: .infinity, maxHeight: spacious ? .infinity : nil, alignment: .leading)
            .background(spacious ? Color.clear : Color(.systemBackground), in: RoundedRectangle(cornerRadius: 12))
            .frame(maxWidth: .infinity)
    }

    private var fullConverterButton: some View {
        Button { editingSide = nil; openConverter() } label: {
            HStack(spacing: 8) {
                Text("Full converter").font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                Image(systemName: "arrow.right").font(.body.weight(.semibold))
            }.frame(minHeight: 32)
        }.foregroundStyle(.blue).tripButtonStyle().controlSize(.regular)
            .frame(minHeight: 44)
            .accessibilityHint("Open all currency conversion tools")
            .accessibilityIdentifier("home-full-converter")
    }
}

extension HomeSection {
    var accent: Color {
        switch self {
        case .clocks: return .indigo
        case .currency: return .blue
        }
    }
}
