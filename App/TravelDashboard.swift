import SwiftUI
import UIKit
import AlarmKit

struct TravelDashboard: View {
    @ObservedObject var currency: ConverterStore
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @StateObject private var savedConversions = SavedConversions()
    @EnvironmentObject private var calico: CalicoStore
    @AppStorage("timi-clock-mode") private var clockMode = ClockMode.local
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("travel-destination") private var destinationID = "tyo"
    @Binding var sessionTab: Int?
    @AppStorage("trip-clock-home-sections") private var savedHomeSections = HomeSection.defaults
    @AppStorage("trip-tab-order-v2") private var previousTabs = ""
    @AppStorage("trip-tab-order-v3") private var previousFourTabs = ""
    @AppStorage("trip-tab-order-v4") private var previousThreeTabs = ""
    @AppStorage("trip-tab-order-v5") private var previousCurrencyTabs = ""
    @AppStorage("trip-tab-order-v6") private var savedTabs = ""
    @State private var editingTabs = false
    @ScaledMetric(relativeTo: .title2) private var comparisonTimeWidth: CGFloat = 110
    @State private var editingCities = false
    @State private var cityEditFeedback = 0
    @State private var customizingHome = false
    @State private var customizingTabs = false
    @State private var picker: String?
    @State private var settings = false
    @State private var showingSaved = false
    @State private var comparison = ClockComparisonSession()
    private var shift: Double { comparison.hours }
    @State private var comparisonAlarm: Wake?
    @State private var moreCitiesBelow = false
    private var destination: City? { clock.allCities.first { $0.id == destinationID } }
    private var effectiveTabOrder: String {
        if !savedTabs.isEmpty { return savedTabs }
        if !previousCurrencyTabs.isEmpty {
            return DashboardTab.upgradedOrder(previousCurrencyTabs, preserveOrder: true)
        }
        if !previousThreeTabs.isEmpty { return DashboardTab.upgradedOrder(previousThreeTabs) }
        return DashboardTab.addingCurrency(to: previousFourTabs.isEmpty ? previousTabs : previousFourTabs)
    }
    private var selectedTab: Int {
        DashboardTab.selection(in: effectiveTabOrder, current: sessionTab)
    }
    private var tabSelection: Binding<Int> {
        Binding(get: { selectedTab }, set: { sessionTab = $0 })
    }
    var body: some View {
        TabView(selection: tabSelection) {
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
                DashboardTabEditor(savedTabs: $savedTabs, selection: tabSelection) { editingTabs = false }
            }
        }
        .tripNavigationAppearance()
        .tint(.curranAccent)
        .overlay { if phase != .active { Color(.systemBackground).ignoresSafeArea().overlay(Label("Curran", systemImage: "lock").font(.title)) } }
        .sheet(isPresented: Binding(get: { picker != nil }, set: { if !$0 { picker = nil } })) { cityPicker }
        .sheet(isPresented: $customizingHome) { HomeCustomizationView(savedSections: $savedHomeSections) }
        .sheet(isPresented: $customizingTabs) {
            NavigationStack {
                DashboardTabSettings().toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Done") { customizingTabs = false } }
                }
            }
        }
        .sheet(isPresented: $showingSaved) {
            SavedItemsView(saved: savedConversions)
                .onAppear { savedConversions.clearSaveNotice() }
        }
        .sheet(isPresented: $settings) { TripSettingsView() }
        .sheet(item: $comparisonAlarm) { alarm in
            if #available(iOS 26.0, *) {
                AlarmEditor(draft: alarm).buttonStyle(.automatic)
            }
        }
        .onAppear {
            let selection = selectedTab
            if savedTabs.isEmpty { savedTabs = effectiveTabOrder }
            if sessionTab != selection { sessionTab = selection }
        }
        .onChange(of: savedTabs) { _, _ in if sessionTab != selectedTab { sessionTab = selectedTab } }
        .onChange(of: typeSize) { _, size in
            if size.isAccessibilitySize && editingTabs {
                editingTabs = false
                if phase == .active && !hasModal { customizingTabs = true }
            }
        }
        .onChange(of: sessionTab) { _, _ in resetComparison() }
        .onChange(of: phase) { _, value in
            if value == .background { editingTabs = false; picker = nil; resetComparison() }
            if value == .inactive { comparison.interruptInteractions() }
            if value == .active { comparison.expireIfNeeded() }
        }
        .onChange(of: clockMode) { _, _ in resetComparison() }
        .onChange(of: savedHomeSections) { _, _ in resetComparison() }
        .onChange(of: editingCities) { _, editing in if editing { comparison.preview(nil) } }
        .fullScreenCover(item: $calico.stage) { mode in ClockStage(bedside: mode == .bedside) }
        .task(id: phase) {
            guard phase == .active else {
                if phase == .background { calico.stage = nil }
                return
            }
            calico.retryStorage()
            if #available(iOS 26.0, *) {
                calico.synchronizeAlarms()
                await calico.updateLegacyWakeSound()
                for await _ in AlarmManager.shared.alarmUpdates {
                    if Task.isCancelled { break }
                    calico.synchronizeAlarms()
                }
            }
        }
    }

    private func resetComparison() {
        comparison.reset()
        editingCities = false
    }

    private func tabContent(_ item: DashboardTab) -> some View {
        let active = phase == .active && selectedTab == item.rawValue && !hasModal && !editingTabs
        return NavigationStack {
            Group {
                switch item {
                case .home:
                    VStack(spacing: 0) {
                        TripModeBar(modes: ClockMode.allCases, selection: clockMode) { clockMode = $0 }
                            .padding(.horizontal, 12).padding(.top, 6)
                        if clockMode == .world {
                            homeClocks
                        } else if selectedTab == item.rawValue && phase != .background && calico.stage == nil {
                            LocalClockDashboard(active: active)
                        }
                    }
                case .currency:
                    CurrencyConverterView(store: currency, saved: savedConversions, active: active) {
                        showingSaved = true
                    }
                case .alarms:
                    if #available(iOS 26.0, *) {
                        AlarmDashboard()
                    } else {
                        ContentUnavailableView("Alarms require iOS 26", systemImage: "alarm",
                            description: Text("Update iOS to use system alarms. Currency and Clocks are still available."))
                    }
                }
            }
            .background { CurranShoreline() }
            .navigationTitle(item.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if item == .currency {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { showingSaved = true } label: {
                            Label("Saved", systemImage: "bookmark").labelStyle(.titleAndIcon).lineLimit(1)
                        }.tripToolbarButtonStyle()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { settings = true } label: { Image(systemName: "gearshape") }
                        .tripToolbarButtonStyle().accessibilityLabel("Settings")
                }
            }
        }
    }
    private var hasModal: Bool { calico.stage != nil || picker != nil || comparisonAlarm != nil || showingSaved || settings || customizingHome || customizingTabs }
    private var cityPicker: some View {
        TripCityPicker { city in
            if picker == "home" {
                clock.edit { clock.homeMode = .manual; clock.homeCityID = city.id }
            } else if picker == "add" {
                if worldPairVisible && (city.id == destinationID || (clock.homeMode == .manual && city.id == clock.homeCityID)) {
                    return "This city is already shown. Choose another city."
                }
                if let error = clock.addLocalCity(city) { return error }
            } else if let selection = picker, selection.hasPrefix("city:") {
                let previous = String(selection.dropFirst(5))
                if city.id != previous && !clock.replaceComparisonCity(previous, with: city.id, destinationID: visibleDestinationID) {
                    return "This city is already shown or is no longer available to change. Choose another city."
                }
            } else { destinationID = city.id }
            comparison.preview(nil)
            picker = nil
            return nil
        }
    }

    @Environment(\.dynamicTypeSize) private var typeSize
    private var worldPairVisible: Bool { HomeSection.decode(savedHomeSections).contains(.clocks) }
    private var visibleDestinationID: String? { worldPairVisible ? destinationID : nil }
    private var worldCities: WorldCityPreview {
        WorldCityPreview(destination: worldPairVisible ? destination : nil,
                         others: clock.comparisonCities(destinationID: visibleDestinationID),
                         selectedID: editingCities ? nil : comparison.previewID)
    }
    private var comparisonCities: [City] { worldCities.others }
    private var homeClocks: some View {
        TripVisibleTimeline(enabled: phase == .active && selectedTab == DashboardTab.home.rawValue && !hasModal && !editingTabs) { context in
            let date = ClockComparison(reference: context.date, hours: shift).selected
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
                    .onScrollPhaseChange { _, value in comparison.setScrolling(value != .idle) }
                } else {
                    clockSections(sections, at: date, timeWidth: width, scrollCities: true)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !sections.isEmpty {
                    comparisonControls(at: date).padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.regularMaterial)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: hasModal) { _, presented in
            if presented { comparison.interruptInteractions() }
        }
        .onChange(of: typeSize) { _, _ in comparison.interruptInteractions() }
        .task(id: comparison.deadline) {
            guard let deadline = comparison.deadline else { return }
            do { try await ContinuousClock().sleep(until: deadline) }
            catch { return }
            comparison.expireIfNeeded()
        }
    }

    private func clockSections(_ sections: [HomeSection], at date: Date, timeWidth: CGFloat, scrollCities: Bool) -> some View {
        VStack(spacing: 12) {
            ForEach(sections) { section in
                switch section {
                case .clocks:
                    HomeClockPair(date: date, destination: worldCities.destination, comparing: shift != 0) { picker = $0 }
                        .contextMenu { Button("Clock layout") { customizingHome = true } }
                case .cities:
                    if scrollCities {
                        ScrollView { otherCities(at: date, timeWidth: timeWidth) }
                            .scrollBounceBehavior(.basedOnSize)
                            .onScrollPhaseChange { _, value in comparison.setScrolling(value != .idle, in: .cities) }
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
                Text(worldPairVisible ? "Other cities" : "Cities").font(.headline).accessibilityAddTraits(.isHeader)
                    .contextMenu { Button("Clock layout") { customizingHome = true } }
                Spacer(minLength: 8)
                Button { picker = "add" } label: {
                    Image(systemName: "plus.circle.fill").font(.title2)
                        .symbolRenderingMode(.hierarchical).frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(Color.curranAccent).accessibilityLabel("Add a city")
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
        }.padding(.horizontal, 12).padding(.vertical, 6)
            .background(TripCardBackground(accent: .curranDetail, surface: Color.curranSurface))
    }
    private func comparisonControls(at date: Date) -> some View {
        let name = clock.homeMode == .manual ? clock.homeCity?.name ?? "Home" : "Device time"
        let zone = clock.homeTimeZoneID
        let weekday = date.formatted(Date.FormatStyle(timeZone: TimeEngine.zone(zone)).weekday(.abbreviated))
        let reference = "\(name) · \(weekday), \(time(date, zone: zone))"
        let direction = shift == 0 ? "Live time" : "\(abs(shift).formatted()) \(abs(shift) == 1 ? "hour" : "hours") \(shift > 0 ? "later" : "earlier")"
        let hours = Binding<Double>(get: { shift }, set: { comparison.select($0) })
        let slider = Slider(value: hours, in: -24...24, step: 0.5,
                            onEditingChanged: { comparison.setSliding($0) })
                .tint(.curranDetail)
                .overlay(alignment: .bottom) {
                    Capsule().fill(Color.secondary.opacity(0.6)).frame(width: 2, height: 7)
                        .offset(y: 4).allowsHitTesting(false).accessibilityHidden(true)
                }
                .accessibilityLabel("Compare city times")
                .accessibilityValue("\(reference), \(direction)")
        return VStack(alignment: .leading, spacing: 4) {
            if typeSize.isAccessibilitySize {
                HStack {
                    comparisonHeading
                    Spacer()
                    alarmShortcut(at: date)
                }
                HStack {
                    slider
                    Button { resetComparison() } label: {
                        Image(systemName: "arrow.counterclockwise").frame(minWidth: 44, minHeight: 44)
                    }.tripButtonStyle(primary: shift != 0).disabled(shift == 0 && !worldCities.previewing).accessibilityLabel("Reset comparison")
                }
                if let notice = calico.confirmation {
                    Text("Alarm saved · \(AlarmTimeLabels.local(notice.date, use24: clock.use24))")
                        .font(.footnote).foregroundStyle(Color.curranDetail)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        comparisonHeading.fixedSize()
                        Spacer(minLength: 4)
                        alarmShortcut(at: date)
                        returnToNowButton.fixedSize()
                    }
                    HStack(spacing: 4) {
                        comparisonHeading.fixedSize()
                        Spacer(minLength: 0)
                        alarmShortcut(at: date)
                        Button { resetComparison() } label: {
                            Image(systemName: "arrow.counterclockwise").frame(width: 44, height: 44)
                        }.accessibilityLabel("Reset comparison").disabled(shift == 0 && !worldCities.previewing)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        comparisonHeading
                        HStack { alarmShortcut(at: date); returnToNowButton }
                    }
                }
                slider
                Group {
                    if let notice = calico.confirmation {
                        Label("Alarm saved · \(AlarmTimeLabels.local(notice.date, use24: clock.use24))", systemImage: "alarm.fill")
                            .foregroundStyle(Color.curranDetail)
                    } else if shift == 0 {
                        HStack { Text("24 h earlier"); Spacer(); Text("24 h later") }
                    } else {
                        Text("\(reference) · \(direction)")
                    }
                }
                .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true).accessibilityHidden(calico.confirmation == nil)
            }
        }.padding(.horizontal, 14).padding(.vertical, 6)
            .background(TripCardBackground(accent: .curranAccent, cornerRadius: 22, surface: Color.curranSurface))
    }
    @ViewBuilder private func alarmShortcut(at date: Date) -> some View {
        if #available(iOS 26.0, *), shift > 0, worldPairVisible, let city = worldCities.destination {
            Button {
                comparisonAlarm = Wake.comparisonDraft(for: city, at: date)
            } label: {
                Label("Set alarm", systemImage: "alarm").labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
            }
            .foregroundStyle(Color.curranAccent)
            .background(Color.curranAccent.opacity(0.09), in: Circle())
            .accessibilityLabel("Set alarm for \(city.name) at \(time(date, zone: city.timeZoneID))")
            .disabled(calico.alarmBusy || calico.storageError)
        }
    }
    private var comparisonHeading: some View {
        HStack(spacing: 6) {
            if shift != 0 {
                Image(systemName: "clock.arrow.circlepath").foregroundStyle(Color.curranCoral).accessibilityHidden(true)
            }
            Text(shift == 0 ? "Compare times" : "Comparing")
        }.font(.headline)
    }
    private var returnToNowButton: some View {
        Group {
            if shift == 0 && !worldCities.previewing {
                Text("Now").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Button(shift == 0 ? "Reset cities" : "Return to now") { resetComparison() }
                    .font(.subheadline.weight(.semibold)).tripButtonStyle(primary: true)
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
                    return withAnimation { clock.moveComparisonCity(moved, to: city.id, destinationID: visibleDestinationID) }
                }
                .accessibilityActions {
                    Button("Move up") { moveComparisonCity(city.id, by: -1) }
                    Button("Move down") { moveComparisonCity(city.id, by: 1) }
                    Button("Change city") { picker = "city:" + city.id }
                }
        } else {
            Group {
                if worldPairVisible && destination != nil {
                    Button {
                        guard !editingCities else { return }
                        comparison.preview(city.id == destinationID ? nil : city.id)
                    } label: {
                        comparisonCityRow(city, at: date, timeWidth: timeWidth)
                    }.buttonStyle(.plain).accessibilityHint("Compare with Home")
                } else {
                    comparisonCityRow(city, at: date, timeWidth: timeWidth)
                }
            }
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.6).onEnded { _ in
                    editingCities = true
                    cityEditFeedback += 1
                })
                .accessibilityAction(named: "Reorder cities") { editingCities = true }
                .accessibilityAction(named: "Change city") {
                    picker = city.id == visibleDestinationID ? "destination" : "city:" + city.id
                }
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
        clock.moveComparisonCity(id, to: cities[index + offset].id, destinationID: visibleDestinationID)
    }
    private func alignedComparisonTimeWidth(at date: Date) -> CGFloat {
        let font = UIFont.monospacedDigitSystemFont(ofSize: 22 * comparisonTimeWidth / 110, weight: .semibold)
        let cities = worldCities
        let zones = [clock.homeTimeZoneID, cities.destination?.timeZoneID].compactMap { $0 } + cities.others.map(\.timeZoneID)
        let measured = zones.map { (time(date, zone: $0) as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        return max(comparisonTimeWidth, measured.rounded(.up) + 4)
    }
    private func comparisonClockContent(name: String, location: String, zone: String?, at date: Date, timeWidth: CGFloat) -> some View {
        let stacked = typeSize >= .xxLarge
        let offset = zone.map { TimeEngine.timeDifferenceMinutes(date, timeZoneID: $0, homeTimeZoneID: clock.homeTimeZoneID) }
        let day = zone.map { TimeEngine.compactDate(date, timeZoneID: $0, date: clock.showDate, weekday: clock.showWeekday) } ?? ""
        return (stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))) {
            HStack(spacing: 8) {
                if let zone {
                    Image(systemName: HomeClockPalette.symbol(at: date, zone: zone))
                        .font(.subheadline).foregroundStyle(.secondary).frame(width: 20).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.headline)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 5) {
                            cityDetails(location: location, offset: offset)
                        }.fixedSize(horizontal: true, vertical: false)
                        VStack(alignment: .leading, spacing: 2) {
                            cityDetails(location: location, offset: offset)
                        }
                    }.font(.footnote)
                }.fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: stacked ? .leading : .trailing, spacing: 3) {
                Text(zone.map { time(date, zone: $0) } ?? "—")
                    .font(.title3.weight(.semibold)).monospacedDigit()
                if !day.isEmpty { Text(day).font(.footnote).foregroundStyle(.secondary) }
            }.frame(minWidth: stacked ? nil : timeWidth, alignment: stacked ? .leading : .trailing)
        }.padding(.vertical, 10)
    }
    @ViewBuilder private func cityDetails(location: String, offset: Int?) -> some View {
        Text(location).foregroundStyle(.secondary)
        if clock.showDifference, let offset {
            Text(TimeEngine.formatCityOffset(offset))
                .fontWeight(.medium).foregroundStyle(Color.curranDetail)
                .accessibilityLabel(TimeEngine.differenceFromHome(offset))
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
    init(tutorialCurrency currency: ConverterStore, selected: DashboardTab, shift: Double = 0, reordering: Bool = false) {
        self.init(currency: currency, sessionTab: .constant(selected.rawValue))
        var session = ClockComparisonSession()
        session.select(shift)
        _comparison = State(initialValue: session)
        _editingCities = State(initialValue: reordering)
    }
}
#endif
