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

    @MainActor func testClockPairFitsNarrowWidthsAtLargerTextSizes() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let clock = UsefulTravelClockStore(defaults: defaults)
        for size in [DynamicTypeSize.large, .accessibility3, .accessibility5] {
            let pair = HomeClockPair(date: Date(), destination: clock.allCities.first) { _ in }
                .environmentObject(clock).environment(\.dynamicTypeSize, size)
            let controller = UIHostingController(rootView: pair)
            let measured = controller.sizeThatFits(in: CGSize(width: 320, height: 2000))
            XCTAssertLessThanOrEqual(measured.width, 321)
            XCTAssertGreaterThan(measured.height, 44)
        }
    }
}
