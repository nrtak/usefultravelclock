import XCTest
@testable import UsefulTravelClock

final class DashboardCustomizationTests: XCTestCase {
    func testMenuLabelsMatchTheStoredTabsAndToolOrder() {
        XCTAssertEqual(DashboardTab.decode(DashboardTab.defaults).map(\.title), ["Currency", "Clocks", "Translate"])
        XCTAssertEqual(DashboardTab.decode("3").first?.symbol, "clock")
        XCTAssertEqual(CurrencyMode.allCases.map(\.rawValue), ["Convert", "Add prices", "Scan"])
        XCTAssertEqual(TranslationMode.allCases.map(\.rawValue), ["Text", "Camera", "Photo"])
    }

    func testOpeningTabUsesFirstVisibleTabAndKeepsInSessionSelection() {
        XCTAssertEqual(DashboardTab.selection(in: DashboardTab.defaults, current: nil), DashboardTab.currency.rawValue)
        XCTAssertEqual(DashboardTab.selection(in: "4,5,0", current: nil), DashboardTab.translate.rawValue)
        XCTAssertEqual(DashboardTab.selection(in: "0,4", current: 5), DashboardTab.home.rawValue)
        XCTAssertEqual(DashboardTab.selection(in: DashboardTab.defaults, current: 4), DashboardTab.translate.rawValue)
        XCTAssertEqual(DashboardTab.selection(in: "invalid", current: nil), DashboardTab.currency.rawValue)
    }

    func testCurrencyFirstUpgradePreservesCustomAndHiddenTabs() {
        XCTAssertEqual(DashboardTab.upgradedOrder("0,5,4"), "5,0,4")
        XCTAssertEqual(DashboardTab.upgradedOrder("4,0,5"), "4,0,5")
        XCTAssertEqual(DashboardTab.upgradedOrder("0,4"), "0,4")
        XCTAssertEqual(DashboardTab.upgradedOrder("4"), "4")
        XCTAssertEqual(DashboardTab.moving(.home, to: .currency, in: DashboardTab.defaults), "0,5,4")
    }

    func testTabsKeepStableIdentitiesAndAlwaysOfferAVisibleTab() {
        XCTAssertEqual(DashboardTab.decode("4,0,4,99,1"), [.translate, .home])
        XCTAssertEqual(DashboardTab.decode("obsolete"), DashboardTab.allCases)
        XCTAssertEqual(DashboardTab.decode(DashboardTab.defaults), [.currency, .home, .translate])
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
        XCTAssertEqual(DashboardTab.decode("1"), [.currency, .home, .translate])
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
