import XCTest
@testable import UsefulTravelClock

final class DashboardCustomizationTests: XCTestCase {
    func testTabsKeepStableIdentitiesAndAlwaysOfferAVisibleTab() {
        XCTAssertEqual(DashboardTab.decode("4,0,4,99,1"), [.translate, .home])
        XCTAssertEqual(DashboardTab.decode("obsolete"), DashboardTab.allCases)
        XCTAssertEqual(DashboardTab.decode(DashboardTab.defaults), [.home, .currency, .time, .translate])
        let moved = DashboardTab.moving(.home, to: .translate, in: DashboardTab.defaults)
        XCTAssertEqual(DashboardTab.decode(moved), [.currency, .time, .translate, .home])
        let hidden = DashboardTab.removing(.translate, from: moved)
        XCTAssertEqual(DashboardTab.decode(hidden), [.currency, .time, .home])
        XCTAssertEqual(DashboardTab.decode(DashboardTab.showing(.translate, in: hidden)), [.currency, .time, .home, .translate])
        XCTAssertEqual(DashboardTab.removing(.time, from: "3"), "3")
        XCTAssertEqual(DashboardTab.showing(.time, in: "3"), "3")
        XCTAssertFalse(DashboardTab.allCases.contains { $0.rawValue == 2 }, "Retired Tools selections must not open a different feature")
    }

    func testNewNavigationMigratesExistingHiddenAndReorderedTabs() {
        XCTAssertEqual(DashboardTab.migratingLegacy("0,1,2"), DashboardTab.defaults)
        XCTAssertEqual(DashboardTab.decode(DashboardTab.migratingLegacy("2,0,1")), [.time, .translate, .home])
        XCTAssertEqual(DashboardTab.decode(DashboardTab.migratingLegacy("2,0")), [.time, .translate, .home])
        XCTAssertEqual(DashboardTab.decode(DashboardTab.migratingLegacy("0,1")), [.home, .time, .translate])
        XCTAssertEqual(DashboardTab.decode(DashboardTab.migratingLegacy("1")), [.time, .translate])
        XCTAssertEqual(DashboardTab.decode(DashboardTab.migratingLegacy("1,0")), [.time, .translate, .home])
        XCTAssertEqual(DashboardTab.migratingLegacy("obsolete"), DashboardTab.defaults)
        XCTAssertEqual(DashboardTab.decode("1"), [.home, .currency, .time, .translate])
    }

    func testCurrencyMigrationPreservesOrderAndCanBeHiddenAfterwards() {
        XCTAssertEqual(DashboardTab.addingCurrency(to: "0,3,4,1"), DashboardTab.defaults)
        XCTAssertEqual(DashboardTab.addingCurrency(to: "4,0,3"), "4,0,5,3")
        XCTAssertEqual(DashboardTab.addingCurrency(to: "4,3"), "5,4,3")
        XCTAssertEqual(DashboardTab.addingCurrency(to: "5,4,3"), "5,4,3")
        XCTAssertEqual(DashboardTab.removing(.currency, from: DashboardTab.defaults), "0,3,4")
    }

    func testMovingCardsAcrossAFormerTripLayout() {
        let moved = HomeSection.moving(.clocks, to: .currency, in: "clocks,trip,currency")
        XCTAssertEqual(HomeSection.decode(moved), [.currency, .clocks])
    }
}
