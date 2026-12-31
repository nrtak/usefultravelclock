import XCTest
@testable import UsefulTravelClock

final class CityAlarmTests: XCTestCase {
    private func utc(_ iso: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: iso))
    }

    func testPreviewPreservesCityOrderAndResetsIfCityDisappears() {
        let tokyo = City(id: "tyo", name: "Tokyo", country: "Japan", timeZoneID: "Asia/Tokyo")
        let london = City(id: "lon", name: "London", country: "UK", timeZoneID: "Europe/London")
        let paris = City(id: "par", name: "Paris", country: "France", timeZoneID: "Europe/Paris")
        let saved = [london, paris]
        let preview = WorldCityPreview(destination: tokyo, others: saved, selectedID: paris.id)
        XCTAssertEqual(preview.destination, paris)
        XCTAssertEqual(preview.others, [london, tokyo])
        XCTAssertEqual(saved, [london, paris])
        let restored = WorldCityPreview(destination: tokyo, others: [london], selectedID: paris.id)
        XCTAssertFalse(restored.previewing)
        XCTAssertEqual(restored.destination, tokyo)
        XCTAssertEqual(restored.others, [london])
    }

    func testComparisonDraftUsesDisplayedCityMinute() throws {
        let tokyo = City(id: "tyo", name: "Tokyo", country: "Japan", timeZoneID: "Asia/Tokyo")
        let instant = try utc("2026-12-14T08:00:42Z")
        let draft = try XCTUnwrap(Wake.comparisonDraft(for: tokyo, at: instant))
        XCTAssertEqual(draft.hour, 17)
        XCTAssertEqual(draft.minute, 0)
        XCTAssertEqual(draft.zoneName, "Tokyo")
        XCTAssertEqual(draft.zoneID, tokyo.timeZoneID)
        XCTAssertTrue(draft.weekdays.isEmpty)
        XCTAssertEqual(draft.fixedDate, try utc("2026-12-14T08:00:00Z"))
        let invalid = City(id: "test", name: "Test", country: "", timeZoneID: "Invalid/Zone")
        XCTAssertNil(Wake.comparisonDraft(for: invalid, at: instant))
    }

    func testComparisonDraftKeepsBothOccurrencesOfRepeatedHour() throws {
        let city = City(id: "nyc", name: "New York", country: "USA", timeZoneID: "America/New_York")
        let now = try utc("2026-11-01T04:00:00Z")
        for iso in ["2026-11-01T05:30:00Z", "2026-11-01T06:30:00Z"] {
            let occurrence = try utc(iso)
            var draft = try XCTUnwrap(Wake.comparisonDraft(for: city, at: occurrence))
            XCTAssertEqual(draft.hour, 1)
            XCTAssertEqual(draft.minute, 30)
            XCTAssertEqual(draft.cityOccurrence(after: now, on: draft.fixedDate), occurrence)
            draft.minute = 35
            XCTAssertEqual(draft.cityOccurrence(after: now, on: draft.fixedDate), occurrence.addingTimeInterval(300))
            draft.minute = 15
            XCTAssertEqual(draft.cityOccurrence(after: now, on: draft.fixedDate), occurrence.addingTimeInterval(-900))
            let nextDay = try utc("2026-11-02T12:00:00Z")
            XCTAssertEqual(draft.cityOccurrence(after: now, on: nextDay), try utc("2026-11-02T06:15:00Z"))
        }
    }

    func testNextAlarmIncludesSleepAndExcludesInactiveOrUnconfirmedAlarms() throws {
        let now = try utc("2026-12-14T04:00:00Z")
        let calendar = Wake.calendar(in: Wake.wheelZone)
        var sleep = SleepPlan()
        sleep.wake = Wake(hour: 6)
        let later = Wake(hour: 7)
        let earlier = Wake(hour: 5)
        let off = Wake(hour: 4, minute: 15, enabled: false)
        let data = CalicoData(alarms: [later, earlier, off], sleepPlan: sleep)
        var states: [UUID: AlarmActivity] = [later.id: .scheduled, earlier.id: .snoozed,
                                           off.id: .scheduled, sleep.wake.id: .scheduled]
        XCTAssertEqual(data.nextScheduledID(at: now, activities: states, calendar: calendar), sleep.wake.id)
        states[earlier.id] = .scheduled
        XCTAssertEqual(data.nextScheduledID(at: now, activities: states, calendar: calendar), earlier.id)
        XCTAssertNil(data.nextScheduledID(at: now, activities: [:], calendar: calendar))
    }

    func testTokyoAtFiveUsesLosAngelesDateAndSeason() throws {
        let la = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var call = Wake(name: "Call Japan", hour: 17, minute: 0)
        call.zoneID = "Asia/Tokyo"
        let winter = try XCTUnwrap(call.cityOccurrence(after: utc("2026-12-14T07:00:00Z")))
        let summer = try XCTUnwrap(call.cityOccurrence(after: utc("2026-07-14T07:00:00Z")))
        XCTAssertEqual(winter, try utc("2026-12-14T08:00:00Z"))
        XCTAssertEqual(clockText(winter, la, false), "12:00 AM")
        XCTAssertEqual(clockText(summer, la, false), "1:00 AM")
        XCTAssertEqual(call.cityOccurrence(after: winter), winter.addingTimeInterval(86400))
    }

    func testTokyoMorningRingsPreviousDayAndKeepsItsInstantWhenTraveling() throws {
        var call = Wake(name: "Call Japan", hour: 9, minute: 0)
        call.zoneID = "Asia/Tokyo"
        call.zoneName = "Tokyo"
        let now = try utc("2026-12-14T22:00:00Z")
        let ring = try XCTUnwrap(call.cityOccurrence(after: now))
        call.fixedDate = ring
        let restored = try JSONDecoder().decode(Wake.self, from: JSONEncoder().encode(call))
        let la = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let paris = try XCTUnwrap(TimeZone(identifier: "Europe/Paris"))
        XCTAssertEqual(restored.next(now, calendar: Wake.calendar(in: paris)), ring)
        XCTAssertEqual(restored.next(now, calendar: Wake.calendar(in: la)), ring)
        XCTAssertEqual(Wake.calendar(in: la).component(.day, from: ring), 14)
        XCTAssertEqual(Wake.calendar(in: try XCTUnwrap(call.zone)).component(.day, from: ring), 15)
        XCTAssertNil(restored.next(ring))
    }

    func testExplicitDateRejectsNonexistentTimeAndUsesFirstRepeatedHour() throws {
        var alarm = Wake(hour: 2, minute: 30)
        alarm.zoneID = "America/Los_Angeles"
        let spring = try utc("2026-03-08T12:00:00Z")
        XCTAssertNil(alarm.cityOccurrence(after: .distantPast, on: spring))
        alarm.hour = 1
        let fall = try utc("2026-11-01T12:00:00Z")
        XCTAssertEqual(alarm.cityOccurrence(after: .distantPast, on: fall), try utc("2026-11-01T08:30:00Z"))
    }

    func testInvalidZonesRepeatsAndDisabledAlarmsNeverFallBackToPhoneTime() throws {
        var alarm = Wake(hour: 17, minute: 0)
        alarm.zoneID = "Invalid/Unknown"
        XCTAssertNil(alarm.cityOccurrence(after: Date()))
        XCTAssertNil(alarm.next(Date()))
        alarm.zoneID = "Asia/Kathmandu"
        let now = try utc("2026-06-02T00:00:00Z")
        alarm.fixedDate = alarm.cityOccurrence(after: now)
        XCTAssertEqual(alarm.next(now), try utc("2026-06-02T11:15:00Z"))
        alarm.weekdays = [1]
        XCTAssertNil(alarm.next(now))
        alarm.weekdays = []
        alarm.enabled = false
        XCTAssertNil(alarm.next(now))
    }

    func testCityDefaultDateDoesNotSilentlySkipSpringForward() throws {
        var alarm = Wake(hour: 2, minute: 30)
        alarm.zoneID = "America/Los_Angeles"
        let beforeGap = try utc("2026-03-08T09:45:00Z")
        let previousEvening = try utc("2026-03-08T04:00:00Z")
        for now in [beforeGap, previousEvening] {
            XCTAssertEqual(alarm.suggestedCityDay(after: now), try utc("2026-03-08T08:00:00Z"))
            XCTAssertNil(alarm.cityOccurrence(after: now))
        }
        let afterGap = try utc("2026-03-08T10:15:00Z")
        XCTAssertEqual(alarm.cityOccurrence(after: afterGap), try utc("2026-03-09T09:30:00Z"))
    }

    func testSecondRepeatedHourDoesNotBecomeTomorrowOrMoveOnEdit() throws {
        var alarm = Wake(hour: 1, minute: 30)
        alarm.zoneID = "America/Los_Angeles"
        let between = try utc("2026-11-01T08:40:00Z")
        let second = try utc("2026-11-01T09:30:00Z")
        XCTAssertEqual(alarm.cityOccurrence(after: between), second)
        alarm.fixedDate = second
        XCTAssertEqual(alarm.cityOccurrence(after: .distantPast, on: second), second)
        alarm.fixedDate = try utc("2026-11-01T08:30:00Z")
        XCTAssertEqual(alarm.cityOccurrence(after: between, on: second), alarm.fixedDate)
    }

    @MainActor func testStatusAndDismissalPersistAcrossRelaunch() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("alarms.json")
        let store = CalicoStore(file: file)
        let local = Wake()
        let sleep = SleepPlan()
        store.data.alarms = [local]
        store.data.sleepPlan = sleep
        store.confirmation = RingConfirmation(source: local.id, date: Date(), title: "Test")
        store.reconcileAlarms([local.id: .ringing, sleep.wake.id: .scheduled])
        XCTAssertEqual(store.activityLabel(for: local), "Ringing")
        XCTAssertTrue(store.data.sleepPlan?.wake.enabled == true)
        XCTAssertNil(store.confirmation)
        store.reconcileAlarms([local.id: .snoozed])
        XCTAssertEqual(store.activityLabel(for: local), "Snoozed")
        store.reconcileAlarms([:])
        XCTAssertNil(store.activityLabel(for: local))
        let reopened = CalicoStore(file: file)
        XCTAssertEqual(reopened.data.alarms?.first?.enabled, false)
        XCTAssertEqual(reopened.data.sleepPlan?.wake.enabled, false)
    }

    @MainActor func testRetryDoesNotOverwriteUnreadableSettings() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let unavailable = Data("unreadable".utf8)
        try unavailable.write(to: file)
        let store = CalicoStore(file: file)
        XCTAssertTrue(store.storageError)
        store.persist()
        store.retryStorage()
        XCTAssertEqual(try Data(contentsOf: file), unavailable)
        var restored = CalicoData()
        restored.alarms = [Wake(name: "Call Japan")]
        try JSONEncoder().encode(restored).write(to: file)
        store.retryStorage()
        XCTAssertFalse(store.storageError)
        XCTAssertEqual(store.data.alarms?.first?.name, "Call Japan")
    }

    func testReturningToDeviceRestoresRepeatsAndClearsCityDate() {
        var draft = Wake(hour: 17, minute: 0, weekdays: [0, 2, 4])
        var days = Set<Int>()
        draft.selectZone("Asia/Tokyo", name: "Tokyo", localDays: &days)
        XCTAssertTrue(draft.weekdays.isEmpty)
        draft.fixedDate = Date()
        draft.selectZone("Europe/Paris", name: "Paris", localDays: &days)
        XCTAssertNil(draft.fixedDate)
        XCTAssertTrue(draft.weekdays.isEmpty)
        draft.selectZone(nil, name: nil, localDays: &days)
        XCTAssertEqual(draft.weekdays, [0, 2, 4])
        XCTAssertNil(draft.zoneID)
        XCTAssertNil(draft.zoneName)
    }

    @MainActor func testPersistenceAndCitySharing() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("alarm.json")
        let store = CalicoStore(file: file)
        XCTAssertFalse(store.storageError)
        store.chooseFace(.minimal)
        let first = Wake(), second = Wake()
        store.data.alarms = [first, second]
        XCTAssertTrue(store.moveAlarm(second.id, to: first.id))
        let next = CalicoStore(file: file)
        XCTAssertEqual(next.data.currentFace, .minimal)
        XCTAssertEqual(next.data.alarms?.first?.id, second.id)
        let suite = UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        let clock = UsefulTravelClockStore(defaults: prefs)
        XCTAssertEqual(Set(clock.allCities.map(\.id)).count, clock.allCities.count)
        let city = try XCTUnwrap(clock.allCities.first(where: { !clock.cityIDs.contains($0.id) }))
        XCTAssertNil(clock.addLocalCity(city))
        XCTAssertNotNil(clock.addLocalCity(city))
        XCTAssertTrue(clock.comparisonCities(destinationID: "tyo").contains(city))
        let originalFirst = try XCTUnwrap(clock.cityIDs.first)
        XCTAssertTrue(clock.moveLocalCity(city.id, to: originalFirst))
        XCTAssertEqual(clock.cityIDs.first, city.id)
        XCTAssertFalse(clock.moveLocalCity(city.id, to: "missing"))
    }
}
