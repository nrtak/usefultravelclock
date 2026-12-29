import SwiftUI
import UIKit
struct TripSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var clock: UsefulTravelClockStore
    @EnvironmentObject private var calico: CalicoStore
    @EnvironmentObject private var appLock: TripAppLock
    @AppStorage("trip-home-color") private var home = "EAF4ED"
    @AppStorage("trip-destination-color") private var destination = "EAF1FC"
    @AppStorage("trip-currency-color") private var currency = "F3F3F3"
    @AppStorage("trip-clock-home-sections") private var homeSections = HomeSection.defaults
    private var palette: Binding<BoxTheme> {
        Binding(get: {
            BoxTheme.matching([home, destination, currency])
        }, set: { theme in
            home = theme.colors[0]
            destination = theme.colors[1]
            currency = theme.colors[2]
        })
    }

    var body: some View {
        NavigationStack {
            List {
                DisclosureGroup {
                    Picker("Theme", selection: $clock.theme) { ForEach(ThemeMode.allCases) { Text($0.rawValue.capitalized).tag($0) } }.pickerStyle(.menu)
                    Picker(selection: palette) {
                        ForEach(BoxTheme.allCases) { theme in
                            Text(theme.rawValue).tag(theme)
                        }
                    } label: {
                        HStack {
                            Text("Color palette")
                            HStack(spacing: 3) {
                                ForEach(Array(palette.wrappedValue.colors.enumerated()), id: \.offset) { _, hex in
                                    Circle().fill(Color(hex: hex)).frame(width: 14, height: 14)
                                        .overlay(Circle().stroke(Color.secondary.opacity(0.35)))
                                }
                            }.accessibilityHidden(true)
                        }
                    }.pickerStyle(.menu)
                    NavigationLink { DashboardTabSettings() } label: { Label("Bottom tabs", systemImage: "square.grid.2x2") }
                } label: { Label("Appearance", systemImage: "paintpalette") }
                DisclosureGroup {
                    NavigationLink { Form { ClockAppearanceSettings() }.navigationTitle("Local clock") } label: {
                        Label("Local clock face", systemImage: "clock")
                    }
                    if #available(iOS 26.0, *) {
                        Toggle("Confirm disabling repeating alarms", isOn: Binding(
                            get: { calico.data.confirmOff == true },
                            set: { calico.data.confirmOff = $0; calico.persist() }
                        ))
                    }
                    NavigationLink { HomeLayoutList(savedSections: $homeSections) } label: {
                        Label("World clock layout", systemImage: "rectangle.3.group")
                    }
                    Toggle("24-hour time", isOn: $clock.use24)
                    Toggle("World analog clocks", isOn: $clock.showAnalog)
                    Toggle("World clock dates", isOn: $clock.showDate)
                    Toggle("Day of the week", isOn: $clock.showWeekday)
                    Toggle("Time difference", isOn: $clock.showDifference)
                    Picker("Home location", selection: $clock.homeMode) {
                        ForEach(HomeMode.allCases) { Text($0.rawValue.capitalized).tag($0) }
                    }.pickerStyle(.menu)
                    if clock.homeMode == .manual {
                        Picker("Home city", selection: $clock.homeCityID) {
                            ForEach(clock.allCities) { Text($0.label).tag($0.id) }
                        }
                    }
                } label: { Label("Clock preferences", systemImage: "clock") }
                DisclosureGroup {
                    Toggle("Lock app", isOn: Binding(get: { appLock.enabled }, set: { value in
                        Task { await appLock.setEnabled(value) }
                    })).disabled(appLock.authenticating)
                    if !appLock.error.isEmpty { Text(appLock.error).foregroundStyle(.secondary) }
                    Text("Require Face ID, Touch ID or your passcode when you return. Widgets stay visible.")
                        .font(.footnote).foregroundStyle(.secondary)
                    NavigationLink { TripPrivacySupportView() } label: { Label("Privacy & support", systemImage: "hand.raised") }
                } label: { Label("Privacy & security", systemImage: "lock") }
                DisclosureGroup {
                    NavigationLink { TripGettingStartedView() } label: { Label("App guide", systemImage: "questionmark.circle") }
                    NavigationLink { TripCreditsView() } label: {
                        HStack { Label("About Timi Clock", systemImage: "info.circle"); Spacer(); Text(TripAppInformation.version).foregroundStyle(.secondary).font(.subheadline) }
                    }
                } label: { Label("Help & about", systemImage: "questionmark.circle") }
            }.navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .confirmationAction) { TripNavigationButton(title: "Done") { dismiss() } }.tripToolbarBackground() }
            .onAppear {
                if [home, destination, currency] == BoxTheme.legacyCoastal {
                    palette.wrappedValue = .coastal
                }
            }
        }
    }
}
extension Color {
    init(hex: String) { let value = UInt32(hex, radix: 16) ?? 0xF3F3F3; self.init(red: Double((value >> 16) & 255)/255, green: Double((value >> 8) & 255)/255, blue: Double(value & 255)/255) }
    static func readable(on hex: String) -> Color {
        surfaceScheme(on: hex) == .light ? .black : .white
    }
    static func surfaceScheme(on hex: String) -> ColorScheme {
        let rgb = UInt32(hex, radix: 16) ?? 0xF3F3F3
        let channels = [(rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255].map { component -> Double in
            let value = Double(component) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let luminance = channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722
        return luminance > 0.179 ? .light : .dark
    }
}


enum BoxTheme: String, CaseIterable, Identifiable {
    case standard = "Standard", coastal = "Coastal", warm = "Warm", outline = "Outline"
    var id: String { rawValue }
    static let legacyCoastal = ["E4F4F2", "E8EDFA", "F3F5F7"]
    static func matching(_ colors: [String]) -> Self {
        if colors == legacyCoastal { return .coastal }
        return allCases.first { $0.colors == colors } ?? .standard
    }

    var colors: [String] {
        switch self {
        case .standard: return ["EAF4ED", "EAF1FC", "F3F3F3"]
        case .coastal: return ["92E0D6", "AFCBFF", "DAF0F9"]
        case .warm: return ["FFF3DB", "F4EAF7", "F5F2EE"]
        case .outline: return ["FFFFFF", "FFFFFF", "FFFFFF"]
        }
    }
}

private enum TripAppInformation {
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unavailable" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "Unavailable" }
}
private struct TripCreditsView: View {
    var body: some View {
        List {
            Section("Installed app") { LabeledContent("App", value: "Timi World Clock & Utilities"); LabeledContent("Version", value: TripAppInformation.version); LabeledContent("Build", value: TripAppInformation.build); LabeledContent("Developer", value: "Irvine Dynamics"); Text("© 2026 Irvine Dynamics").font(.subheadline) }
            Section("Project foundations") { Text("Clock, alarm and currency tools build on Calico Clock, UsefulTravelClock and SimpleCurrency. Original contributor and license notices are retained in the source repository.") }
            Section("Services & frameworks") {
                LabeledContent("Reference rates", value: "Frankfurter")
                LabeledContent("Text recognition", value: "Apple Vision & VisionKit")
                if #available(iOS 26.0, *) { LabeledContent("Alarms", value: "Apple AlarmKit") }
            }
        }.navigationTitle("About Timi Clock").navigationBarTitleDisplayMode(.inline)
    }
}
