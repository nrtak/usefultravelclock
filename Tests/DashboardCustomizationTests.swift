import XCTest
@testable import UsefulTravelClock

final class DashboardCustomizationTests: XCTestCase {
    func testMenuLabelsMatchTheStoredTabsAndToolOrder() {
        XCTAssertEqual(DashboardTab.decode(DashboardTab.defaults).map(\.title), ["Currency", "Clocks", "Alarms"])
        XCTAssertEqual(DashboardTab.decode("3").first?.symbol, "clock")
        XCTAssertEqual(CurrencyMode.allCases.map(\.rawValue), ["Convert", "Add prices", "Scan"])
        XCTAssertEqual(HomeSection.decode(HomeSection.defaults), [.clocks, .cities])
    }

    func testRetiredIDsNeverOpenADifferentTool() {
        for id in [1, 2, 3, 4] { XCTAssertNil(DashboardTab(rawValue: id)) }
        XCTAssertEqual(DashboardTab.selection(in: "4,5,0", current: nil), DashboardTab.currency.rawValue)
        XCTAssertEqual(DashboardTab.selection(in: "0,4", current: 5), DashboardTab.home.rawValue)
        XCTAssertEqual(DashboardTab.selection(in: DashboardTab.defaults, current: 4), DashboardTab.currency.rawValue)
        XCTAssertEqual(DashboardTab.selection(in: "invalid", current: nil), DashboardTab.currency.rawValue)
    }

    func testMigrationPreservesDeliberateOrderAndHiddenTabs() {
        XCTAssertEqual(DashboardTab.upgradedOrder("0,5,4"), "5,0,6")
        XCTAssertEqual(DashboardTab.upgradedOrder("4,0,5", preserveOrder: true), "0,5,6")
        XCTAssertEqual(DashboardTab.upgradedOrder("0,4", preserveOrder: true), "0,6")
        XCTAssertEqual(DashboardTab.upgradedOrder("5", preserveOrder: true), "5,6")
        XCTAssertEqual(DashboardTab.upgradedOrder("4"), DashboardTab.defaults)
        XCTAssertEqual(DashboardTab.addingCurrency(to: "4,3"), DashboardTab.defaults)
        XCTAssertEqual(DashboardTab.addingCurrency(to: ""), DashboardTab.defaults)
    }

    func testReorderHideAndRestoreAfterUpgrade() {
        let moved = DashboardTab.moving(.home, to: .alarms, in: DashboardTab.defaults)
        XCTAssertEqual(DashboardTab.decode(moved), [.currency, .alarms, .home])
        let hidden = DashboardTab.removing(.alarms, from: moved)
        XCTAssertEqual(DashboardTab.decode(hidden), [.currency, .home])
        XCTAssertEqual(DashboardTab.showing(.alarms, in: hidden), DashboardTab.defaults)
        XCTAssertEqual(DashboardTab.removing(.home, from: "0"), "0")
        XCTAssertEqual(DashboardTab.showing(.home, in: "0"), "0")
        XCTAssertEqual(DashboardTab.decode("3,5,4,0"), [.currency, .home])
        XCTAssertEqual(DashboardTab.decode("4,3"), [.home])
        XCTAssertEqual(DashboardTab.decode("4,0,4,99,1"), [.home])
    }
}
