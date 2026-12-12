import SwiftUI
import UIKit

struct TravelDashboard: View {
    @ObservedObject var currency: ConverterStore
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @StateObject private var savedConversions = SavedConversions()
    @StateObject private var translations = TranslationStore()
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("travel-destination") private var destinationID = "tyo"
    @AppStorage("trip-navigation-tab-v2") private var tab = 0
    @AppStorage("trip-clock-home-sections") private var savedHomeSections = HomeSection.defaults
    @AppStorage("trip-tab-order") private var legacySavedTabs = "0,1,2"
    @AppStorage("trip-tab-order-v2") private var previousTabs = ""
    @AppStorage("trip-tab-order-v3") private var previousFourTabs = ""
    @AppStorage("trip-tab-order-v4") private var savedTabs = ""
    @State private var editingTabs = false
    @ScaledMetric(relativeTo: .title2) private var comparisonTimeWidth: CGFloat = 110
    @State private var editingCities = false
    @State private var cityEditFeedback = 0
    @State private var customizingHome = false
    @State private var customizingTabs = false
    @State private var picker: String?
    @State private var settings = false
    @State private var shift: Double = 0
    @State private var moreCitiesBelow = false
    private var destination: City? { clock.allCities.first { $0.id == destinationID } }
    private var effectiveTabOrder: String {
        if !savedTabs.isEmpty { return savedTabs }
        let previous = previousTabs.isEmpty ? DashboardTab.migratingLegacy(legacySavedTabs) : previousTabs
        return DashboardTab.addingCurrency(to: previousFourTabs.isEmpty ? previous : previousFourTabs)
    }
    private var selectedTab: Int {
        let visible = DashboardTab.decode(effectiveTabOrder)
        let wasLegacyTime = tab == 3 || (previousFourTabs.isEmpty && previousTabs.isEmpty && tab == 2)
        let preferred = savedTabs.isEmpty && wasLegacyTime ? DashboardTab.home.rawValue : tab
        return visible.first(where: { $0.rawValue == preferred })?.rawValue ?? visible[0].rawValue
    }
    var body: some View {
        TabView(selection: Binding(get: { selectedTab }, set: { tab = $0 })) {
            ForEach(DashboardTab.decode(effectiveTabOrder)) { item in
                tabContent(item)
                    .toolbar(editingTabs ? .hidden : .automatic, for: .tabBar)
                    .tabItem { Label(item.title, systemImage: item.symbol) }.tag(item.rawValue)
            }
        }
        .background {
            TripTabBarHold(enabled: phase == .active && !hasModal && !editingTabs) {
                guard phase == .active && !hasModal && !editingTabs else { return }
                if typeSize.isAccessibilitySize { customizingTabs = true }
                else { editingTabs = true }
            }.frame(width: 0, height: 0)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if editingTabs {
                DashboardTabEditor(savedTabs: $savedTabs, selection: $tab) { editingTabs = false }
            }
        }
        .tripNavigationAppearance()
        .tint(.sapphire)
        .overlay { if phase != .active { Color(.systemBackground).ignoresSafeArea().overlay(Label("Timi Clock", systemImage: "lock").font(.title)) } }
        .sheet(isPresented: Binding(get: { picker != nil }, set: { if !$0 { picker = nil } })) { cityPicker }
        .sheet(isPresented: $customizingHome) { HomeCustomizationView(savedSections: $savedHomeSections) }
        .sheet(isPresented: $customizingTabs) {
            NavigationStack {
                DashboardTabSettings().toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Done") { customizingTabs = false } }
                }
            }
        }
        .sheet(isPresented: $settings) { TripSettingsView() }
        .onAppear {
            let selection = selectedTab
            if savedTabs.isEmpty { savedTabs = effectiveTabOrder }
            if tab != selection { tab = selection }
        }
        .onChange(of: savedTabs) { _, _ in if tab != selectedTab { tab = selectedTab } }
        .onChange(of: typeSize) { _, size in
            if size.isAccessibilitySize && editingTabs {
                editingTabs = false
                if phase == .active && !hasModal { customizingTabs = true }
            }
        }
        .onChange(of: tab) { _, _ in shift = 0; editingCities = false }
        .onChange(of: phase) { _, value in
            if value == .background { editingTabs = false; picker = nil; shift = 0; editingCities = false }
        }
        .environmentObject(translations)
    }

    @ViewBuilder
    private func tabContent(_ item: DashboardTab) -> some View {
        switch item {
        case .home:
            NavigationStack {
                homeClocks.navigationTitle("Home")
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { settingsButton } }
            }
        case .currency:
            CurrencyConverterView(store: currency, saved: savedConversions, onSettings: { settings = true })
        case .translate:
            NavigationStack {
                TripTranslateView(active: phase == .active && selectedTab == DashboardTab.translate.rawValue && !hasModal && !editingTabs)
                    .navigationTitle("Translate")
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { settingsButton } }
            }
        }
    }
    private var settingsButton: some View {
        Button { settings = true } label: { Image(systemName: "gearshape") }
            .tripToolbarButtonStyle().accessibilityLabel("Settings")
    }
    private var hasModal: Bool { picker != nil || settings || customizingHome || customizingTabs }
    private var cityPicker: some View {
        TripCityPicker { city in
            if picker == "home" {
                clock.edit { clock.homeMode = .manual; clock.homeCityID = city.id }
            } else if picker == "add" {
                if city.id == destinationID || (clock.homeMode == .manual && city.id == clock.homeCityID) || clock.cityIDs.contains(city.id) {
                    return "This city is already shown. Choose another city."
                }
                guard clock.cityIDs.count < UsefulTravelClockStore.maxCities else {
                    return "Your saved city list is full. Remove a city before adding another."
                }
                clock.toggleCity(city.id)
            } else if let selection = picker, selection.hasPrefix("city:") {
                let previous = String(selection.dropFirst(5))
                if city.id != previous && !clock.replaceComparisonCity(previous, with: city.id, destinationID: destinationID) {
                    return "This city is already shown or is no longer available to change. Choose another city."
                }
            } else { destinationID = city.id }
            picker = nil
            return nil
        }
    }

    @Environment(\.dynamicTypeSize) private var typeSize
    private var comparisonCities: [City] {
        clock.comparisonCities(destinationID: destinationID)
    }
    private var homeClocks: some View {
        TripVisibleTimeline(enabled: phase == .active && selectedTab == DashboardTab.home.rawValue && !hasModal && !editingTabs) { context in
            let date = context.date.addingTimeInterval(shift * 3600)
            let width = typeSize < .xxLarge ? alignedComparisonTimeWidth(at: date) : comparisonTimeWidth
            let sections = HomeSection.decode(savedHomeSections)
            GeometryReader { geometry in
                let scrollTogether = typeSize >= .xxLarge || geometry.size.height < 360
                if sections.isEmpty {
                    ContentUnavailableView {
                        Label("No clock sections", systemImage: "clock")
                    } actions: {
                        Button("Choose sections") { customizingHome = true }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if scrollTogether {
                    ScrollView {
                        clockSections(sections, at: date, timeWidth: width, scrollCities: false)
                    }
                } else {
                    clockSections(sections, at: date, timeWidth: width, scrollCities: true)
                }
            }
            .background(Color(.systemGroupedBackground))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !sections.isEmpty {
                    comparisonControls(at: date).padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.regularMaterial)
                }
            }
        }.navigationBarTitleDisplayMode(.inline)
    }

    private func clockSections(_ sections: [HomeSection], at date: Date, timeWidth: CGFloat, scrollCities: Bool) -> some View {
        VStack(spacing: 12) {
            ForEach(sections) { section in
                switch section {
                case .clocks:
                    HomeClockPair(date: date, destination: destination, comparing: shift != 0) { picker = $0 }
                        .contextMenu { Button("Customize Home") { customizingHome = true } }
                case .cities:
                    if scrollCities {
                        ScrollView { otherCities(at: date, timeWidth: timeWidth) }
                            .scrollBounceBehavior(.basedOnSize)
                            .onScrollGeometryChange(for: Bool.self) { geometry in
                                geometry.visibleRect.maxY + 1 < geometry.contentSize.height
                            } action: { _, hasMore in
                                moreCitiesBelow = hasMore
                            }
                            .mask {
                                VStack(spacing: 0) {
                                    Color.black
                                    if moreCitiesBelow {
                                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                                            .frame(height: 18)
                                    }
                                }
                            }
                    } else {
                        otherCities(at: date, timeWidth: timeWidth)
                    }
                }
            }
        }.padding(12)
    }

    private func otherCities(at date: Date, timeWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                TripSectionLabel(title: "Other cities", symbol: "globe", color: .indigo)
                    .contextMenu { Button("Customize Home") { customizingHome = true } }
                Spacer(minLength: 8)
                Button { picker = "add" } label: {
                    Image(systemName: "plus.circle.fill").font(.title2)
                        .symbolRenderingMode(.hierarchical).frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(Color.sapphire).accessibilityLabel("Add a city")
                if editingCities || !comparisonCities.isEmpty {
                    Button(editingCities ? "Done" : "Edit") { editingCities.toggle() }
                        .tripButtonStyle()
                        .accessibilityLabel(editingCities ? "Finish editing cities" : "Edit and reorder cities")
                }
            }.padding(.bottom, 6)
            if editingCities && !comparisonCities.isEmpty {
                Text("Drag cities to reorder. Tap a pencil to change a city.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(.vertical, 6)
            }
            if comparisonCities.isEmpty {
                Text("Add a city to compare its local time.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(comparisonCities) { city in
                Divider()
                reorderableCity(city, at: date, timeWidth: timeWidth)
            }
        }.tripPanel(accent: .indigo)
    }
    private func comparisonControls(at date: Date) -> some View {
        let name = clock.homeMode == .manual ? clock.homeCity?.name ?? "Home" : "Device time"
        let zone = clock.homeTimeZoneID
        let weekday = date.formatted(Date.FormatStyle(timeZone: TimeEngine.zone(zone)).weekday(.abbreviated))
        let reference = "\(name) · \(weekday), \(time(date, zone: zone))"
        let direction = shift == 0 ? "Live time" : "\(abs(shift).formatted()) \(abs(shift) == 1 ? "hour" : "hours") \(shift > 0 ? "later" : "earlier")"
        let slider = Slider(value: $shift, in: -24...24, step: 0.5)
                .overlay(alignment: .bottom) {
                    Capsule().fill(Color.secondary.opacity(0.6)).frame(width: 2, height: 7)
                        .offset(y: 4).allowsHitTesting(false).accessibilityHidden(true)
                }
                .accessibilityLabel("Compare city times")
                .accessibilityValue("\(reference), \(direction)")
        return VStack(alignment: .leading, spacing: 4) {
            if typeSize.isAccessibilitySize {
                comparisonHeading
                HStack {
                    slider
                    Button { shift = 0 } label: {
                        Image(systemName: "arrow.counterclockwise").frame(minWidth: 44, minHeight: 44)
                    }.tripButtonStyle(primary: shift != 0).disabled(shift == 0).accessibilityLabel("Return to now")
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        comparisonHeading.fixedSize()
                        Spacer(minLength: 12)
                        returnToNowButton.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        comparisonHeading
                        returnToNowButton
                    }
                }
                slider
                Text(shift == 0 ? reference : "\(reference) · \(direction)")
                    .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
            }
        }.tripPanel(accent: shift == 0 ? .sapphire : .orange)
    }
    private var comparisonHeading: some View {
        HStack(spacing: 6) {
            if shift != 0 {
                Image(systemName: "clock.arrow.circlepath").foregroundStyle(.orange).accessibilityHidden(true)
            }
            Text(shift == 0 ? "Compare times" : "Comparing")
        }.font(.headline)
    }
    private var returnToNowButton: some View {
        Group {
            if shift == 0 {
                Label("Live time", systemImage: "clock").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Button("Return to now") { shift = 0 }.font(.subheadline.weight(.semibold)).tripButtonStyle(primary: true)
            }
        }.frame(minHeight: 44)
    }

    @ViewBuilder
    private func reorderableCity(_ city: City, at date: Date, timeWidth: CGFloat) -> some View {
        if editingCities {
            comparisonCityRow(city, at: date, timeWidth: timeWidth)
                .draggable(city.id)
                .dropDestination(for: String.self) { items, _ in
                    guard items.count == 1, let moved = items.first else { return false }
                    return withAnimation { clock.moveComparisonCity(moved, to: city.id, destinationID: destinationID) }
                }
                .accessibilityActions {
                    Button("Move up") { moveComparisonCity(city.id, by: -1) }
                    Button("Move down") { moveComparisonCity(city.id, by: 1) }
                    Button("Change city") { picker = "city:" + city.id }
                }
        } else {
            comparisonCityRow(city, at: date, timeWidth: timeWidth)
                .onLongPressGesture(minimumDuration: 0.6) {
                    editingCities = true
                    cityEditFeedback += 1
                }
                .accessibilityAction(named: "Reorder cities") { editingCities = true }
                .accessibilityAction(named: "Change city") { picker = "city:" + city.id }
        }
    }
    private func comparisonCityRow(_ city: City, at date: Date, timeWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if editingCities {
                HStack {
                    Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).accessibilityHidden(true)
                    Spacer()
                    Button(role: .destructive) { clock.removeCity(city.id) } label: {
                        Image(systemName: "minus.circle").frame(minWidth: 44, minHeight: 44)
                    }.tripButtonStyle().accessibilityLabel("Remove " + city.name)
                    Button { picker = "city:" + city.id } label: {
                        Image(systemName: "pencil").frame(minWidth: 44, minHeight: 44)
                    }.tripButtonStyle().accessibilityLabel("Change " + city.name)
                }
            }
            comparisonClockContent(name: city.name, location: city.clockLocationLabel, zone: city.timeZoneID, at: date, timeWidth: timeWidth)
        }
        .contentShape(Rectangle())
        .rotationEffect(.degrees(editingCities && !reduceMotion ? 0.5 : 0))
        .animation(editingCities && !reduceMotion ? .easeInOut(duration: 0.18).repeatForever(autoreverses: true) : .default, value: editingCities)
        .sensoryFeedback(.impact(weight: .light), trigger: cityEditFeedback)
        .accessibilityElement(children: editingCities ? .contain : .combine)
        .accessibilityHint(editingCities ? "Use Move up or Move down actions to reorder" : "Use Reorder cities or Change city actions")
    }
    private func moveComparisonCity(_ id: String, by offset: Int) {
        let cities = comparisonCities
        guard let index = cities.firstIndex(where: { $0.id == id }), cities.indices.contains(index + offset) else { return }
        clock.moveComparisonCity(id, to: cities[index + offset].id, destinationID: destinationID)
    }
    private func alignedComparisonTimeWidth(at date: Date) -> CGFloat {
        let font = UIFont.monospacedDigitSystemFont(ofSize: 22 * comparisonTimeWidth / 110, weight: .semibold)
        let zones = [clock.homeTimeZoneID, destination?.timeZoneID].compactMap { $0 } + comparisonCities.map(\.timeZoneID)
        let measured = zones.map { (time(date, zone: $0) as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        return max(comparisonTimeWidth, measured.rounded(.up) + 4)
    }
    private func comparisonClockContent(name: String, location: String, zone: String?, at date: Date, timeWidth: CGFloat, showsOffset: Bool = true) -> some View {
        ViewThatFits(in: .horizontal) {
            if typeSize < .xxLarge {
                HStack(spacing: 12) {
                    comparisonCityHeading(name: name, location: location, zone: zone, at: date, showsOffset: showsOffset)
                        .frame(minWidth: 100, maxWidth: .infinity, alignment: .leading)
                    comparisonClockReading(zone: zone, at: date, alignment: .trailing)
                        .frame(width: timeWidth, alignment: .trailing)
                    comparisonAnalogClock(zone: zone, at: date)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                comparisonCityHeading(name: name, location: location, zone: zone, at: date, showsOffset: showsOffset)
                HStack(alignment: .center, spacing: 12) {
                    comparisonAnalogClock(zone: zone, at: date)
                    comparisonClockReading(zone: zone, at: date, alignment: .leading)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.vertical, 10)
    }
    private func comparisonCityHeading(name: String, location: String, zone: String?, at date: Date, showsOffset: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.title2.weight(.bold)).fixedSize(horizontal: false, vertical: true)
            Text(location).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if showsOffset, clock.showDifference, let zone {
                let minutes = TimeEngine.timeDifferenceMinutes(date, timeZoneID: zone, homeTimeZoneID: clock.homeTimeZoneID)
                Text(TimeEngine.formatCityOffset(minutes)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(TimeEngine.differenceFromHome(minutes))
            }
        }
    }
    private func comparisonClockReading(zone: String?, at date: Date, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Text(zone.map { time(date, zone: $0) } ?? "—")
                .font(.title2.weight(.semibold)).monospacedDigit().fixedSize(horizontal: false, vertical: true)
            if let zone, clock.showDate || clock.showWeekday {
                Text(TimeEngine.compactDate(date, timeZoneID: zone, date: clock.showDate, weekday: clock.showWeekday))
                    .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    @ViewBuilder
    private func comparisonAnalogClock(zone: String?, at date: Date) -> some View {
        if clock.showAnalog {
            if let zone { TripAnalogClock(date: date, zone: zone).foregroundStyle(Color.primary.opacity(0.76)) }
            else { Color.clear.frame(width: 54, height: 54).accessibilityHidden(true) }
        }
    }
    private func time(_ date: Date, zone: String) -> String { let f = DateFormatter(); f.timeZone = TimeZone(identifier: zone); f.dateFormat = clock.use24 ? "HH:mm" : "h:mm a"; return f.string(from: date) }
}
struct TripCityPicker: View {
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selectionError: String?
    let select: (City) -> String?
    var body: some View {
        NavigationStack {
            List {
                let results = CitySearch.search(query, in: clock.allCities)
                if results.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    ForEach(results) { city in
                        Button(city.label) { selectionError = select(city) }
                    }
                }
            }.searchable(text: $query).navigationTitle("Choose city")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { TripActionButton("Cancel", primary: false) { dismiss() } }
                        .tripToolbarBackground()
                }
                .alert("Choose another city", isPresented: Binding(get: { selectionError != nil }, set: { if !$0 { selectionError = nil } })) {
                    Button("OK") { selectionError = nil }
                } message: { Text(selectionError ?? "") }
        }
    }
}

#if DEBUG
extension TravelDashboard {
    init(tutorialCurrency currency: ConverterStore, translations: TranslationStore, shift: Double = 0, reordering: Bool = false) {
        self.init(currency: currency)
        _translations = StateObject(wrappedValue: translations)
        _shift = State(initialValue: shift)
        _editingCities = State(initialValue: reordering)
    }
}
#endif
