import XCTest
import SwiftUI
import UIKit
@testable import UsefulTravelClock

// Capture the production views with explicit example data. No substitute layouts.
final class TutorialCaptureTests: XCTestCase {
    @MainActor
    func testCaptureTutorialScreens() async throws {
        let suite = "TutorialCaptures-\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        let standard = UserDefaults.standard
        let keys = ["travel-destination", "trip-navigation-tab-v2", "trip-tab-order", "trip-tab-order-v2", "trip-tab-order-v3", "trip-tab-order-v4", "trip-clock-home-sections", "trip-translation-source", "trip-translation-target"]
        let old = keys.map { standard.object(forKey: $0) }
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer {
            for (key, value) in zip(keys, old) { if let value { standard.set(value, forKey: key) } else { standard.removeObject(forKey: key) } }
            preferences.removePersistentDomain(forName: suite)
            LiveTextCamera.tutorialImage = nil
            TripConnectionStore.shared.setTutorialOffline(nil)
            try? FileManager.default.removeItem(at: temporary)
        }
        let bundle = Bundle(for: Self.self)
        let menu = try Data(contentsOf: XCTUnwrap(bundle.url(forResource: "cafe-menu", withExtension: "jpg")))
        let sign = try Data(contentsOf: XCTUnwrap(bundle.url(forResource: "station-sign", withExtension: "jpg")))
        let now = Date()
        let rates = RateSnapshot(fetchedAt: now, rows: [Rate(date: "2026-10-05", base: "USD", quote: "JPY", rate: 150)])
        let ratesURL = temporary.appendingPathComponent("rates.json")
        try JSONEncoder().encode(rates).write(to: ratesURL)
        let converter = ConverterStore(preferences: preferences, cacheURL: ratesURL, isOffline: { true })
        converter.source = "JPY"; converter.target = "USD"; converter.amount = "500"
        converter.multiplePriceItems = [ItemPrice(text: "500"), ItemPrice(text: "400"), ItemPrice(text: "650")]
        let saved = SavedConversions(directory: temporary.appendingPathComponent("Saved"))
        var draft = try XCTUnwrap(converter.savedDraft())
        draft.note = "Coffee at the station cafe · example"
        try saved.save(draft, photo: menu)
        saved.clearSaveNotice()
        let savedItem = try XCTUnwrap(saved.items.first)
        let clock = UsefulTravelClockStore(defaults: preferences)
        let la = try XCTUnwrap(clock.allCities.first { $0.name == "Los Angeles" })
        let tokyo = try XCTUnwrap(clock.allCities.first { $0.name == "Tokyo" })
        clock.homeMode = .manual; clock.homeCityID = la.id
        clock.cityIDs = [la.id, tokyo.id] + ["London", "Melbourne", "Paris"].compactMap { name in clock.allCities.first { $0.name == name }?.id }
        standard.set(tokyo.id, forKey: "travel-destination")
        standard.set(HomeSection.defaults, forKey: "trip-clock-home-sections")
        standard.set(DashboardTab.defaults, forKey: "trip-tab-order-v4")
        standard.set("ja", forKey: "trip-translation-source")
        standard.set("en", forKey: "trip-translation-target")
        let translations = TranslationStore(directory: temporary.appendingPathComponent("Trip"))
        TripConnectionStore.shared.setTutorialOffline(true)
        let lock = TripAppLock(defaults: preferences)
        func screen<V: View>(_ name: String, _ view: V, bottom: Bool = false) async throws {
            try await capture(name, view: view.environmentObject(clock).environmentObject(translations).environmentObject(lock).environment(\.scenePhase, .active).preferredColorScheme(.light), bottom: bottom)
        }
        func dashboard(tab: Int, shift: Double = 0, reorder: Bool = false) -> TravelDashboard {
            let selected: DashboardTab = [1: DashboardTab.currency, 2: .home, 4: .translate][tab] ?? .home
            standard.set(selected.rawValue, forKey: "trip-navigation-tab-v2")
            return TravelDashboard(tutorialCurrency: converter, translations: translations, shift: shift, reordering: reorder)
        }
        try await screen("00-home", dashboard(tab: 0))
        try await screen("01-currency", dashboard(tab: 1))
        func currencyScreen<Content: View>(_ mode: CurrencyMode, @ViewBuilder content: () -> Content) -> some View {
            NavigationStack {
                VStack(spacing: 0) {
                    TripModeBar(modes: CurrencyMode.allCases, selection: mode) { _ in }
                        .padding(.horizontal, 12).padding(.top, 8)
                    content()
                }.navigationTitle("Currency").navigationBarTitleDisplayMode(.inline)
            }
        }
        try await screen("02-multiple", currencyScreen(.prices) {
            ItemConversionView(store: converter, active: true) {}
        })
        LiveTextCamera.tutorialImage = UIImage(data: menu)
        try await screen("03-camera", currencyScreen(.scan) {
            PriceImageView(tutorialStore: converter, saved: saved, photo: menu, held: false)
        })
        try await screen("04-prices", currencyScreen(.scan) {
            PriceImageView(tutorialStore: converter, saved: saved, photo: menu, held: true)
        }, bottom: true)
        LiveTextCamera.tutorialImage = nil
        try await screen("05-save", SaveConversionView(tutorialDraft: draft, photo: menu, saved: saved))
        try await screen("05-save-note", SaveConversionView(tutorialDraft: draft, photo: menu, saved: saved), bottom: true)
        try await screen("06-saved", SavedItemsView(saved: saved))
        try await screen("06-saved-detail", TutorialSavedViews.detail(savedItem, photoURL: saved.photoURL(for: savedItem)))
        try await screen("08-world-now", dashboard(tab: 2))
        try await screen("08-world-compare", dashboard(tab: 2, shift: 3))
        try await screen("09-translate", NavigationStack { TripTranslateView(tutorialPhoto: sign, completed: false).navigationTitle("Translate") })
        try await screen("09-translate-result", NavigationStack { TripTranslateView(tutorialPhoto: sign, completed: true).navigationTitle("Translate") }, bottom: true)
        try await screen("13-reorder", dashboard(tab: 2, reorder: true))
        try await screen("15-settings", TripSettingsView())
        try await screen("15-settings-help", TripSettingsView(), bottom: true)
        try await screen("16-offline", dashboard(tab: 0))
        try await screen("21-home-large-text", dashboard(tab: 0).environment(\.dynamicTypeSize, .accessibility3))
        try await screen("23-home-dark", dashboard(tab: 0).environment(\.colorScheme, .dark))
        try await screen("24-app-guide", NavigationStack { TripGettingStartedView() })
        try await screen("25-privacy-support", NavigationStack { TripPrivacySupportView() })
        try await screen("26-guide-largest-text", NavigationStack { TripGettingStartedView() }.environment(\.dynamicTypeSize, .accessibility5))
        try await screen("28-translate-tab", dashboard(tab: 4))
        try await screen("29-time-large-text", dashboard(tab: 2).environment(\.dynamicTypeSize, .accessibility3))
        try await screen("30-time-dark", dashboard(tab: 2).environment(\.colorScheme, .dark))
        try await screen("31-time-largest-text", dashboard(tab: 2).environment(\.dynamicTypeSize, .accessibility5))
        clock.showDate = false; clock.showWeekday = false
        try await screen("32-time-dates-hidden", dashboard(tab: 2))
        try await screen("33-home-dates-hidden", dashboard(tab: 0))
        clock.showDate = true; clock.showWeekday = false
        try await screen("34-time-date-only", dashboard(tab: 2))
        clock.showWeekday = true
        clock.cityIDs = Array(clock.allCities.prefix(10).map(\.id))
        clock.homeMode = .automatic
        try await screen("35-time-all-cities", dashboard(tab: 2), bottom: true)
        try await screen("38-home-customize", dashboard(tab: 0).sheet(isPresented: .constant(true)) {
            HomeCustomizationView(savedSections: Binding(get: { standard.string(forKey: "trip-clock-home-sections") ?? HomeSection.defaults }, set: { standard.set($0, forKey: "trip-clock-home-sections") }))
        })



    }
    @MainActor
    private func capture<V: View>(_ name: String, view: V, bottom: Bool) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let controller = UIHostingController(rootView: view)
        window.rootViewController = controller; window.makeKeyAndVisible()
        defer { window.isHidden = true; previous?.makeKeyAndVisible() }
        try await Task.sleep(for: .milliseconds(700))
        controller.view.layoutIfNeeded()
        if bottom {
            func scroll(_ view: UIView) {
                if let scroll = view as? UIScrollView, scroll.contentSize.height > scroll.bounds.height {
                    scroll.setContentOffset(CGPoint(x: 0, y: max(-scroll.adjustedContentInset.top, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)), animated: false)
                }
                for child in view.subviews { scroll(child) }
            }
            scroll(controller.view)
            try await Task.sleep(for: .milliseconds(200))
        }
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        let png = try XCTUnwrap(image.pngData())
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("TutorialCaptures")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try png.write(to: directory.appendingPathComponent(name + ".png"))
        XCTAssertGreaterThan(png.count, 10000, "Capture should contain the rendered app screen")
    }
}

