import XCTest
@testable import UsefulTravelClock

final class DashboardClockTests: XCTestCase {
    func testCityOffsetLabelsPreserveDirectionMinutesAndSameZone() {
        XCTAssertEqual(TimeEngine.formatCityOffset(17 * 60), "+17 hr")
        XCTAssertEqual(TimeEngine.formatCityOffset(-9 * 60), "-9 hr")
        XCTAssertEqual(TimeEngine.formatCityOffset(0), "0 hr")
        XCTAssertEqual(TimeEngine.formatCityOffset(345), "+5 hr 45 min")
        XCTAssertEqual(TimeEngine.formatCityOffset(-210), "-3 hr 30 min")
        XCTAssertEqual(TimeEngine.formatCityOffset(30), "+30 min")
        XCTAssertEqual(TimeEngine.formatCityOffset(-45), "-45 min")
    }

    func testWidgetCaptionsRespectHiddenComponentsAndLocalDate() {
        let instant = Date(timeIntervalSince1970: 0)
        func caption(_ date: Bool, _ weekday: Bool, _ offset: Bool, zone: String = "UTC") -> String {
            TimeEngine.clockCaption(instant, timeZoneID: zone, homeTimeZoneID: "UTC",
                                    showDate: date, showWeekday: weekday, showDifference: offset)
        }
        XCTAssertEqual(caption(false, false, false), "")
        XCTAssertEqual(caption(false, false, true), "0 hr")
        XCTAssertEqual(caption(false, true, false), "Thu")
        XCTAssertEqual(caption(true, false, false, zone: "America/Los_Angeles"), "Dec 31")
        XCTAssertEqual(caption(true, true, true, zone: "Asia/Kolkata"), "Thu, Jan 1 · +5 hr 30 min")
    }

    func testSpokenOffsetsAreRelativeToHome() {
        XCTAssertEqual(TimeEngine.differenceFromHome(60), "1 hour ahead of Home")
        XCTAssertEqual(TimeEngine.differenceFromHome(-210), "3 hours 30 minutes behind Home")
        XCTAssertEqual(TimeEngine.differenceFromHome(0), "Same time as Home")
    }

    func testCityOffsetsFollowHomeDaylightSavingAtTheComparedInstant() throws {
        let formatter = ISO8601DateFormatter()
        let winter = try XCTUnwrap(formatter.date(from: "2026-11-04T12:00:00Z"))
        let summer = try XCTUnwrap(formatter.date(from: "2026-07-04T12:00:00Z"))
        let tokyoWinter = TimeEngine.timeDifferenceMinutes(winter, timeZoneID: "Asia/Tokyo", homeTimeZoneID: "America/Los_Angeles")
        let tokyoSummer = TimeEngine.timeDifferenceMinutes(summer, timeZoneID: "Asia/Tokyo", homeTimeZoneID: "America/Los_Angeles")
        XCTAssertEqual(TimeEngine.formatCityOffset(tokyoWinter), "+17 hr")
        XCTAssertEqual(TimeEngine.formatCityOffset(tokyoSummer), "+16 hr")
        XCTAssertEqual(TimeEngine.formatCityOffset(TimeEngine.timeDifferenceMinutes(winter, timeZoneID: "America/Los_Angeles", homeTimeZoneID: "Asia/Tokyo")), "-17 hr")
        XCTAssertEqual(TimeEngine.formatCityOffset(TimeEngine.timeDifferenceMinutes(winter, timeZoneID: "Asia/Kathmandu", homeTimeZoneID: "America/Los_Angeles")), "+13 hr 45 min")
    }

    @MainActor func testAllSavedCitiesAreVisibleAndOnlyActiveManualHomeIsExcluded() {
        let suite = "comparison." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UsefulTravelClockStore(defaults: defaults)
        store.cityIDs = ["nyc", "lon", "tyo", "mel", "sfo", "dxb", "sin", "ber", "syd", "mil"]
        store.homeCityID = "nyc"
        store.homeMode = .manual
        XCTAssertEqual(store.comparisonCities(destinationID: "tyo").map(\.id), ["lon", "mel", "sfo", "dxb", "sin", "ber", "syd", "mil"])
        store.homeMode = .automatic
        XCTAssertEqual(store.comparisonCities(destinationID: "tyo").map(\.id), ["nyc", "lon", "mel", "sfo", "dxb", "sin", "ber", "syd", "mil"])
    }

    @MainActor func testListOnlyLayoutCanSeeAndEditAllSavedCities() {
        let suite = "comparison." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UsefulTravelClockStore(defaults: defaults)
        store.homeMode = .manual
        store.homeCityID = "nyc"
        store.cityIDs = ["nyc", "lon", "tyo"]
        XCTAssertEqual(store.comparisonCities(destinationID: nil).map(\.id), ["nyc", "lon", "tyo"])
        XCTAssertTrue(store.moveComparisonCity("tyo", to: "nyc", destinationID: nil))
        XCTAssertEqual(store.cityIDs, ["tyo", "nyc", "lon"])
        XCTAssertTrue(store.replaceComparisonCity("nyc", with: "mel", destinationID: nil))
        XCTAssertEqual(store.homeCityID, "nyc")
        XCTAssertEqual(store.comparisonCities(destinationID: "tyo").map(\.id), ["mel", "lon"])
    }

    @MainActor func testReplacementCannotHideCityBehindPrimaryClocks() {
        let suite = "comparison." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UsefulTravelClockStore(defaults: defaults)
        store.homeMode = .manual; store.homeCityID = "nyc"
        store.cityIDs = ["lon", "mel"] // Primary clocks need not be in the saved list.
        XCTAssertFalse(store.replaceComparisonCity("lon", with: "tyo", destinationID: "tyo"))
        XCTAssertFalse(store.replaceComparisonCity("lon", with: "nyc", destinationID: "tyo"))
        XCTAssertFalse(store.replaceComparisonCity("lon", with: "mel", destinationID: "tyo"))
        XCTAssertEqual(store.cityIDs, ["lon", "mel"])
        XCTAssertTrue(store.replaceComparisonCity("lon", with: "sfo", destinationID: "tyo"))
        XCTAssertEqual(store.comparisonCities(destinationID: "tyo").map(\.id), ["sfo", "mel"])
    }

    @MainActor func testReorderingPreservesPrimaryPositionsAndSupportsUndo() {
        let suite = "comparison." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UsefulTravelClockStore(defaults: defaults)
        store.homeMode = .manual; store.homeCityID = "nyc"
        store.cityIDs = ["nyc", "lon", "tyo", "mel", "sfo"]
        XCTAssertFalse(store.moveComparisonCity("nyc", to: "mel", destinationID: "tyo"))
        XCTAssertFalse(store.moveComparisonCity("lon", to: "tyo", destinationID: "tyo"))
        XCTAssertTrue(store.moveComparisonCity("lon", to: "sfo", destinationID: "tyo"))
        XCTAssertEqual(store.cityIDs, ["nyc", "mel", "tyo", "sfo", "lon"])
        store.undoLastEdit()
        XCTAssertEqual(store.cityIDs, ["nyc", "lon", "tyo", "mel", "sfo"])
    }

    @MainActor func testUnavailableManualHomeUsesDeviceTimeAndValidPickerSelection() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("manual", forKey: "usefultravelclock-home-mode")
        defaults.set("removed-city", forKey: "usefultravelclock-home-city")
        let store = UsefulTravelClockStore(defaults: defaults)
        XCTAssertEqual(store.homeMode, .automatic)
        XCTAssertEqual(store.homeTimeZoneID, store.deviceTimeZoneID)
        XCTAssertNotNil(store.homeCity)
    }

    @MainActor func testRestoredCitiesDiscardDuplicatesAndInvalidIDsBeforeLimit() throws {
        let suite = "comparison." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let valid = ["nyc", "lon", "tyo", "mel", "sfo", "dxb", "sin", "ber", "syd", "mil"]
        defaults.set(try JSONEncoder().encode(["invalid"] + Array(repeating: "nyc", count: 5) + valid), forKey: "usefultravelclock-cities")
        let store = UsefulTravelClockStore(defaults: defaults)
        XCTAssertEqual(store.cityIDs, valid)
        XCTAssertEqual(store.selectedCities.count, 10)
    }
}
