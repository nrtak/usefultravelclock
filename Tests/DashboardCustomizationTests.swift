import XCTest
@testable import UsefulTravelClock

final class DashboardCustomizationTests: XCTestCase {
    func testMenuLabelsMatchTheStoredTabsAndToolOrder() {
        XCTAssertEqual(DashboardTab.decode("0,5,4").map(\.title), ["Clocks", "Currency", "Translate"])
        XCTAssertEqual(DashboardTab.decode("3").first?.symbol, "clock")
        XCTAssertEqual(CurrencyMode.allCases.map(\.rawValue), ["Convert", "Add prices", "Scan"])
        XCTAssertEqual(TranslationMode.allCases.map(\.rawValue), ["Text", "Camera", "Photo"])
    }

    func testTabsKeepStableIdentitiesAndAlwaysOfferAVisibleTab() {
        XCTAssertEqual(DashboardTab.decode("4,0,4,99,1"), [.translate, .home])
        XCTAssertEqual(DashboardTab.decode("obsolete"), DashboardTab.allCases)
        XCTAssertEqual(DashboardTab.decode(DashboardTab.defaults), [.home, .currency, .translate])
        let moved = DashboardTab.moving(.home, to: .translate, in: DashboardTab.defaults)
        XCTAssertEqual(DashboardTab.decode(moved), [.currency, .translate, .home])
        let hidden = DashboardTab.removing(.translate, from: moved)
        XCTAssertEqual(DashboardTab.decode(hidden), [.currency, .home])
        XCTAssertEqual(DashboardTab.decode(DashboardTab.showing(.translate, in: hidden)), [.currency, .home, .translate])
        XCTAssertEqual(DashboardTab.removing(.home, from: "0"), "0")
        XCTAssertEqual(DashboardTab.showing(.home, in: "0"), "0")
        XCTAssertFalse(DashboardTab.allCases.contains { $0.rawValue == 2 }, "Retired Tools selections must not open a different feature")
    }

    func testNewNavigationMigratesExistingHiddenAndReorderedTabs() {
        XCTAssertEqual(DashboardTab.migratingLegacy("0,1,2"), DashboardTab.defaults)
        XCTAssertEqual(DashboardTab.decode(DashboardTab.migratingLegacy("2,0,1")), [.translate, .home])
        XCTAssertEqual(DashboardTab.decode(DashboardTab.migratingLegacy("2,0")), [.translate, .home])
        XCTAssertEqual(DashboardTab.decode(DashboardTab.migratingLegacy("0,1")), [.home, .translate])
        XCTAssertEqual(DashboardTab.decode(DashboardTab.migratingLegacy("1")), [.home, .translate])
        XCTAssertEqual(DashboardTab.decode(DashboardTab.migratingLegacy("1,0")), [.translate, .home])
        XCTAssertEqual(DashboardTab.migratingLegacy("obsolete"), DashboardTab.defaults)
        XCTAssertEqual(DashboardTab.decode("1"), [.home, .currency, .translate])
    }

    func testCurrencyMigrationPreservesOrderAndCanBeHiddenAfterwards() {
        XCTAssertEqual(DashboardTab.addingCurrency(to: "0,3,4,1"), DashboardTab.defaults)
        XCTAssertEqual(DashboardTab.addingCurrency(to: "4,0,3"), "4,0,5")
        XCTAssertEqual(DashboardTab.addingCurrency(to: "4,3"), "4,0,5")
        XCTAssertEqual(DashboardTab.addingCurrency(to: "5,4,3"), "5,4,0")
        XCTAssertEqual(DashboardTab.removing(.currency, from: DashboardTab.defaults), "0,4")
    }

    func testTimeMovesToHomeWithoutDuplicatingOrMovingExistingHome() {
        XCTAssertEqual(DashboardTab.decode("3,5,4,0"), [.currency, .translate, .home])
        XCTAssertEqual(DashboardTab.decode("4,3"), [.translate, .home])
        XCTAssertEqual(DashboardTab.decode("3"), [.home])
    }
}
