import XCTest
import SwiftUI
import UIKit
@testable import UsefulTravelClock

final class HomeLayoutTests: XCTestCase {
    func testClockSectionsRememberOrderAndDeliberatelyEmptyHome() {
        XCTAssertEqual(HomeSection.decode(HomeSection.defaults), [.clocks, .cities])
        XCTAssertEqual(HomeSection.decode("cities,clocks,cities"), [.cities, .clocks])
        XCTAssertEqual(HomeSection.decode(""), [])
        XCTAssertEqual(HomeSection.decode("unknown"), [.clocks, .cities])
        XCTAssertEqual(HomeSection.decode(HomeSection.encode([.cities])), [.cities])
    }

    func testColorPalettesRetainPreviousSelections() {
        XCTAssertEqual(BoxTheme.matching(["E4F4F2", "E8EDFA", "F3F5F7"]), .coastal)
        for theme in BoxTheme.allCases {
            XCTAssertEqual(BoxTheme.matching(theme.colors), theme)
        }
    }

    @MainActor func testCameraControlsFitNarrowCardsInDarkMode() {
        // Each control needs its own usable touch height. Summing heights let
        // one tall control mask a collapsed row, and depended on a retired tab.
        for size in [DynamicTypeSize.large, .xxLarge, .accessibility5] {
            let modes = TripModeBar(modes: CurrencyMode.allCases, selection: .scan) { _ in }
            let clocks = TripModeBar(modes: ClockMode.allCases, selection: .world) { _ in }
            let actions = ScanActions(paused: false, busy: false, togglePause: {}, restart: {})
            for (label, row) in [("Currency", AnyView(modes)), ("Clocks", AnyView(clocks)), ("Scan", AnyView(actions))] {
                let controls = row.environment(\.dynamicTypeSize, size).environment(\.colorScheme, .dark)
                let controller = UIHostingController(rootView: controls)
                let measured = controller.sizeThatFits(in: CGSize(width: 272, height: 2200))
                XCTAssertLessThanOrEqual(measured.width, 273, "\(label) at \(size)")
                XCTAssertGreaterThanOrEqual(measured.height, 44, "\(label) at \(size)")
            }
        }
    }

    func testCitySymbolsRespectTheLocalDateAcrossMidnight() {
        let instant = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(HomeClockPalette.symbol(at: instant, zone: "Etc/UTC"), "moon")
        XCTAssertEqual(HomeClockPalette.symbol(at: instant, zone: "Asia/Tokyo"), "sun.max")
        XCTAssertEqual(HomeClockPalette.symbol(at: instant, zone: "America/Los_Angeles"), "sunset")
    }

    @MainActor func testClockPairFitsNarrowWidthsAtLargerTextSizes() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let clock = UsefulTravelClockStore(defaults: defaults)
        for size in [DynamicTypeSize.large, .accessibility3, .accessibility5] {
            for comparing in [false, true] {
                let pair = HomeClockPair(date: Date(), destination: clock.allCities.first, comparing: comparing) { _ in }
                    .environmentObject(clock).environment(\.dynamicTypeSize, size)
                    .environment(\.colorScheme, comparing ? .dark : .light)
                let controller = UIHostingController(rootView: pair)
                let measured = controller.sizeThatFits(in: CGSize(width: 320, height: 2000))
                XCTAssertLessThanOrEqual(measured.width, 321)
                XCTAssertGreaterThan(measured.height, 44)
            }
        }
    }
}
