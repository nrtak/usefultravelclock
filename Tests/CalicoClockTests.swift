import XCTest
@testable import UsefulTravelClock

final class CalicoClockTests: XCTestCase {
    let zero = Date(timeIntervalSinceReferenceDate: 600000000)
    func at(_ t: Double) -> Date { zero.addingTimeInterval(t) }

    func testBeachDefaultAndSavedAccents() {
        XCTAssertEqual(CalicoColors.named(nil).name, "Beach")
        XCTAssertEqual(CalicoColors.named("Forest").name, "Forest")
        XCTAssertEqual(CalicoColors.named("Light Blue").name, "Sky Blue")
        XCTAssertEqual(CalicoColors.named("Unknown").name, "Beach")
        XCTAssertEqual(CalicoColors.named("Green").name, "Green")
        XCTAssertEqual(Set(CalicoColors.options.map(\.name)).count, 10)
        for option in CalicoColors.options {
            XCTAssertEqual(CalicoColors.named(option.name).name, option.name)
        }
    }

    func testWakeCountdownAndWeekends() {
        var wake = Wake()
        wake.weekdays = [5,6]
        XCTAssertEqual(wake.summary,"Weekends")
        XCTAssertEqual(Wake.countdown(to:at(3600),from:zero),"1h")
        XCTAssertEqual(Wake.countdown(to:at(3601),from:zero),"1h 1m")
        XCTAssertEqual(Wake.countdown(to:at(59),from:zero),"1m")
    }

    func testWakeUsesStandardTones() throws {
        XCTAssertEqual(WakeSound.allCases.map(\.rawValue),["System","Classic","Chime","Pulse","Bell","Sunrise"])
        var plan = SleepPlan()
        var alarm = Wake()
        XCTAssertEqual(plan.sound,.system)
        XCTAssertEqual(alarm.alarmSound,.system)
        XCTAssertNil(plan.filename)
        for sound in WakeSound.allCases {
            plan.sound = sound
            alarm.sound = sound
            let restored = try JSONDecoder().decode(Wake.self,from:JSONEncoder().encode(alarm))
            XCTAssertEqual(restored.alarmSound,sound)
            let sleep = try JSONDecoder().decode(SleepPlan.self,from:JSONEncoder().encode(plan))
            XCTAssertEqual(sleep.sound,sound)
            XCTAssertEqual(plan.filename,restored.alarmSound.filename)
            if sound == .system { XCTAssertNil(plan.filename) }
            else {
                XCTAssertEqual(plan.filename,"Alarm" + sound.rawValue + ".wav")
                XCTAssertNotNil(Bundle.main.url(forResource:try XCTUnwrap(plan.filename),withExtension:nil))
            }
        }
    }

    func testLegacySleepSoundsKeepAlarmIdentityAndSchedule() throws {
        for enabled in [true,false] {
            var plan = SleepPlan()
            plan.wake.enabled = enabled
            plan.wake.hour = 6
            plan.wake.minute = 35
            var json = try XCTUnwrap(JSONSerialization.jsonObject(with:JSONEncoder().encode(plan)) as? [String:Any])
            for old in ["Ocean Waves","Jungle Dawn","Forest Birds","Soft Rain","Beach","System"] {
                json["sound"] = old
                let decoded = try JSONDecoder().decode(SleepPlan.self,from:JSONSerialization.data(withJSONObject:json))
                XCTAssertEqual(decoded.sound,.system)
                XCTAssertEqual(decoded.wake.id,plan.wake.id)
                XCTAssertEqual(decoded.wake.hour,6)
                XCTAssertEqual(decoded.wake.minute,35)
                XCTAssertEqual(decoded.wake.enabled,enabled)
                XCTAssertEqual(decoded.needsSoundUpdate == true,enabled && old != "System")
            }
        }
    }

    func testSleepIsSeparateAndOneShot() {
        var ledger = CalicoData()
        var plan = SleepPlan()
        XCTAssertEqual(plan.wake.hour,7)
        XCTAssertFalse(plan.wake.enabled)
        XCTAssertTrue(plan.wake.weekdays.isEmpty)
        let normal = Wake()
        ledger.alarms = [normal]
        plan.wake.enabled = true
        ledger.sleepPlan = plan
        XCTAssertEqual(ledger.allAlarms.count,2)
        XCTAssertEqual(ledger.alarms?.first?.id,normal.id)
        XCTAssertNotEqual(plan.wake.id,normal.id)
        XCTAssertNotNil(plan.wake.next(zero))
        ledger.sleepPlan?.wake.enabled = false
        XCTAssertNil(ledger.sleepPlan?.wake.next(zero))
        XCTAssertEqual(ledger.alarms?.first?.enabled,true)
    }

    func testAlarmWeekdaysAndStorage() throws {
        var wake = Wake()
        XCTAssertEqual(wake.summary,"Once")
        wake.weekdays = Set(0...4)
        XCTAssertEqual(wake.summary,"Weekdays")
        var data = CalicoData()
        data.alarms = [wake]
        let saved = try JSONDecoder().decode(CalicoData.self,from:JSONEncoder().encode(data))
        XCTAssertEqual(saved.alarms?.first?.weekdays,Set(0...4))
    }

    func testNextWeeklyAlarm() throws {
        var utc = Calendar(identifier:.gregorian)
        utc.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT:0))
        let monday = try XCTUnwrap(utc.date(from:DateComponents(year:2026,month:12,day:7,hour:7,minute:0)))
        var wake = Wake()
        wake.weekdays = [0]
        XCTAssertEqual(wake.next(monday,calendar:utc),monday.addingTimeInterval(7*86400))
        wake.enabled = false
        XCTAssertNil(wake.next(monday,calendar:utc))
    }

    func testClockTextAtNoonAndMidnight() throws {
        let zone = try XCTUnwrap(TimeZone(secondsFromGMT:0))
        let midnight = Date(timeIntervalSince1970:0)
        XCTAssertEqual(clockText(midnight,zone,false),"12:00 AM")
        XCTAssertEqual(clockText(midnight.addingTimeInterval(43200),zone,false),"12:00 PM")
        XCTAssertEqual(clockText(midnight,zone,true),"00:00")
    }

    func testAppPrivacyResources() throws {
        let app = Bundle.main
        XCTAssertNil(app.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription"))
        let usage = try XCTUnwrap(app.object(forInfoDictionaryKey: "NSAlarmKitUsageDescription") as? String)
        XCTAssertFalse(usage.isEmpty)
        let url = try XCTUnwrap(app.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), options: [], format: nil)
        let info = try XCTUnwrap(plist as? [String: Any])
        XCTAssertEqual(info["NSPrivacyTracking"] as? Bool, false)
        let entries = try XCTUnwrap(info["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let defaults = try XCTUnwrap(entries.first {
            ($0["NSPrivacyAccessedAPIType"] as? String) == "NSPrivacyAccessedAPICategoryUserDefaults"
        })
        let reasons = try XCTUnwrap(defaults["NSPrivacyAccessedAPITypeReasons"] as? [String])
        XCTAssertTrue(reasons.contains("CA92.1"))
    }

    func testSundayWakeKeepsLocalHourAcrossDaylightSavingChanges() throws {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var wake = Wake()
        wake.weekdays = [6]
        wake.hour = 7
        wake.minute = 15
        for (month, day, hours) in [(3, 7, 23), (10, 31, 25)] {
            let start = try XCTUnwrap(local.date(from: DateComponents(year: 2026, month: month, day: day, hour: 7, minute: 15)))
            let next = try XCTUnwrap(wake.next(start, calendar: local))
            XCTAssertEqual(next.timeIntervalSince(start), Double(hours * 3600))
            XCTAssertEqual(local.component(.hour, from: next), 7)
            XCTAssertEqual(local.component(.minute, from: next), 15)
        }
    }

    func testComparisonUsesOneInstantAndKeepsClockLive() throws {
        let reference = Date(timeIntervalSince1970: 0)
        let time = ClockComparison(reference: reference, hours: 5.5)
        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let honolulu = try XCTUnwrap(TimeZone(identifier: "Pacific/Honolulu"))
        let india = try XCTUnwrap(TimeZone(identifier: "Asia/Kolkata"))
        XCTAssertEqual(time.reference, reference)
        XCTAssertEqual(clockText(time.selected, tokyo, true), "14:30")
        XCTAssertEqual(clockText(time.selected, honolulu, false), "7:30 PM")
        XCTAssertEqual(clockText(time.selected, india, true), "11:00")
    }

    func testComparisonDateLabelsAcrossMidnightAndReset() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let midnight = Date(timeIntervalSince1970: 0)
        let earlier = ClockComparison(reference: midnight, hours: -0.5)
        XCTAssertEqual(earlier.localLabel(calendar: utc), "Yesterday")
        let today = ClockComparison(reference: midnight, hours: 12)
        XCTAssertEqual(today.localLabel(calendar: utc), "Today")
        let evening = midnight.addingTimeInterval(23.5 * 3600)
        let later = ClockComparison(reference: evening, hours: 0.5)
        XCTAssertEqual(later.localLabel(calendar: utc), "Tomorrow")
        let live = ClockComparison(reference: evening.addingTimeInterval(60), hours: 0)
        XCTAssertEqual(live.selected, live.reference)
        XCTAssertEqual(live.localLabel(calendar: utc), "Your time")
    }

    func testComparisonCueOnlyAppearsAwayFromNow() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let noon = Date(timeIntervalSince1970: 43200)
        for (hours, expected) in [(0.0, ""), (4, "4h ahead"), (-1, "1h behind"),
                                  (0.5, "30m ahead"), (-2.5, "2\u{00BD}h behind"),
                                  (12, "Tomorrow")] {
            let comparison = ClockComparison(reference: noon, hours: hours)
            XCTAssertEqual(comparison.comparisonCue(calendar: utc), expected)
        }
        let midnight = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(ClockComparison(reference: midnight, hours: -0.5).comparisonCue(calendar: utc), "Yesterday")
    }

    func testBackToNowClearsComparisonCue() {
        var session = ClockComparisonSession()
        session.select(4)
        session.reset()
        XCTAssertEqual(session.hours, 0)
        XCTAssertNil(session.deadline)
        XCTAssertEqual(ClockComparison(reference: Date(), hours: session.hours).comparisonCue(), "")
    }

    func testTemporaryCityExpiresEvenAtLiveTime() {
        var session = ClockComparisonSession()
        let start = ContinuousClock().now
        session.preview("lon", at: start)
        session.expireIfNeeded(at: start.advanced(by: .seconds(119)))
        XCTAssertEqual(session.previewID, "lon")
        session.expireIfNeeded(at: start.advanced(by: .seconds(120)))
        XCTAssertNil(session.previewID)
        XCTAssertNil(session.deadline)
    }

    func testCityAndShiftShareOneIdleDeadline() {
        var session = ClockComparisonSession()
        let start = ContinuousClock().now
        session.select(1.5, at: start)
        session.preview("mel", at: start.advanced(by: .seconds(20)))
        session.setScrolling(true, in: .cities, at: start.advanced(by: .seconds(30)))
        session.expireIfNeeded(at: start.advanced(by: .seconds(180)))
        XCTAssertEqual(session.previewID, "mel")
        XCTAssertEqual(session.hours, 1.5)
        session.setScrolling(false, in: .cities, at: start.advanced(by: .seconds(200)))
        session.expireIfNeeded(at: start.advanced(by: .seconds(320)))
        XCTAssertEqual(session.hours, 0)
        XCTAssertNil(session.previewID)
        session.preview("lon", at: start)
        session.preview(nil, at: start)
        XCTAssertNil(session.deadline)
    }

    func testComparisonExpiresOnlyAfterTwoIdleMinutes() {
        var session = ClockComparisonSession()
        let start = ContinuousClock().now
        session.select(4, at: start)
        session.expireIfNeeded(at: start.advanced(by: .seconds(119)))
        XCTAssertEqual(session.hours, 4)
        session.select(-2, at: start.advanced(by: .seconds(119)))
        session.expireIfNeeded(at: start.advanced(by: .seconds(120)))
        XCTAssertEqual(session.hours, -2)
        session.expireIfNeeded(at: start.advanced(by: .seconds(239)))
        XCTAssertEqual(session.hours, 0)
        XCTAssertNil(session.deadline)
    }

    func testComparisonWaitsForSliderAndScrollingToFinish() {
        var session = ClockComparisonSession()
        let start = ContinuousClock().now
        session.setSliding(true, at: start)
        session.select(3.5, at: start)
        session.expireIfNeeded(at: start.advanced(by: .seconds(160)))
        XCTAssertEqual(session.hours, 3.5)
        session.setSliding(false, at: start.advanced(by: .seconds(161)))
        session.setScrolling(true, at: start.advanced(by: .seconds(200)))
        session.expireIfNeeded(at: start.advanced(by: .seconds(400)))
        XCTAssertEqual(session.hours, 3.5)
        session.setScrolling(false, at: start.advanced(by: .seconds(410)))
        session.expireIfNeeded(at: start.advanced(by: .seconds(529)))
        XCTAssertEqual(session.hours, 3.5)
        session.expireIfNeeded(at: start.advanced(by: .seconds(530)))
        XCTAssertEqual(session.hours, 0)
    }

    func testComparisonTrackMovesLinearlyBetweenTicks() {
        let track = ComparisonTrack(width: 319)
        let start = track.center(for: 0)
        for point in -144...144 {
            let raw = track.hours(at: start + CGFloat(point), grab: 0)
            XCTAssertEqual(raw, Double(point) / 12, accuracy: 1e-10)
        }
        for width in [250, 305, 332, 360, 578] {
            let scale = ComparisonTrack(width: CGFloat(width))
            for tick in -24...24 {
                let hours = Double(tick) / 2
                let x = scale.center(for: hours)
                XCTAssertEqual(scale.hours(at: x, grab: 0), hours, accuracy: 1e-10)
            }
        }
    }

    func testComparisonTrackKeepsGrabPointThroughReversals() {
        let track = ComparisonTrack(width: 319)
        for edge in [-12, 0, 12] {
            let start = track.center(for: -4) + CGFloat(edge)
            let grab = track.grabOffset(start: start, hours: -4)
            XCTAssertEqual(grab, CGFloat(edge))
            for delta in [0, 1, 2, 48, 120, 48, 2, 0, -60] {
                let raw = track.hours(at: start + CGFloat(delta), grab: grab)
                XCTAssertEqual(raw, -4 + Double(delta) / 12, accuracy: 1e-10)
            }
        }
        let tap = track.center(for: 8)
        XCTAssertEqual(track.grabOffset(start: tap, hours: 0), 0)
        XCTAssertEqual(track.hours(at: tap, grab: 0), 8, accuracy: 1e-10)
        XCTAssertEqual(track.hours(at: -100, grab: 0), -12)
        XCTAssertEqual(track.hours(at: 500, grab: 0), 12)
    }

    func testComparisonSnapsSymmetricallyAndClampsVoiceOverSteps() {
        for sign in [-1.0, 1.0] {
            XCTAssertEqual(ComparisonTrack.snapped(sign * 0.249), 0)
            XCTAssertEqual(ComparisonTrack.snapped(sign * 0.25), sign * 0.5)
            XCTAssertEqual(ComparisonTrack.snapped(sign * 0.749), sign * 0.5)
            XCTAssertEqual(ComparisonTrack.snapped(sign * 0.75), sign)
            XCTAssertEqual(ComparisonTrack.snapped(sign * 12.5), sign * 12)
        }
    }

    func testCityListScrollKeepsComparisonActiveAfterDashboardStops() {
        var session = ClockComparisonSession()
        let start = ContinuousClock().now
        session.select(8.5, at: start)
        session.setScrolling(true, at: start)
        session.setScrolling(true, in: .cities, at: start)
        session.setScrolling(false, at: start)
        session.expireIfNeeded(at: start.advanced(by: .seconds(130)))
        XCTAssertEqual(session.hours, 8.5)
        session.setScrolling(false, in: .cities, at: start.advanced(by: .seconds(131)))
        session.expireIfNeeded(at: start.advanced(by: .seconds(251)))
        XCTAssertEqual(session.hours, 0)
    }

    func testSliderSelectionShiftsEveryCityFromOneLiveInstant() throws {
        let reference = Date(timeIntervalSince1970: 1797617400) // Dec 18, 2026 at 18:10 UTC
        let track = ComparisonTrack(width: 332)
        let cities = [("Asia/Tokyo", "11:40", "18:40"),
                      ("Europe/London", "02:40", "09:40"),
                      ("America/New_York", "21:40", "04:40")]
        for hours in [8.5, -8.5] {
            let raw = track.hours(at: track.center(for: hours), grab: 0)
            let time = ClockComparison(reference: reference, hours: ComparisonTrack.snapped(raw))
            for (id, later, earlier) in cities {
                let zone = try XCTUnwrap(TimeZone(identifier: id))
                XCTAssertEqual(clockText(time.selected, zone, true), hours > 0 ? later : earlier)
            }
            XCTAssertEqual(time.reference, reference)
        }
    }

    func testComparisonResumesTimeoutAfterInterruptedScrollAndDrag() {
        let start = ContinuousClock().now
        var session = ClockComparisonSession()
        session.setScrolling(true, at: start)
        session.setScrolling(true, in: .cities, at: start)
        session.setSliding(true, at: start)
        session.select(-8.5, at: start)
        XCTAssertNil(session.deadline)
        session.interruptInteractions(at: start.advanced(by: .seconds(20)))
        XCTAssertFalse(session.sliding)
        // A second interruption without interaction must not buy another two minutes.
        session.interruptInteractions(at: start.advanced(by: .seconds(100)))
        session.expireIfNeeded(at: start.advanced(by: .seconds(139)))
        XCTAssertEqual(session.hours, -8.5)
        session.expireIfNeeded(at: start.advanced(by: .seconds(140)))
        XCTAssertEqual(session.hours, 0)
        XCTAssertNil(session.deadline)
    }

    func testBackToNowCancelsActiveComparisonDrag() {
        var session = ClockComparisonSession()
        session.setSliding(true)
        session.select(2.5)
        session.reset()
        XCTAssertFalse(session.sliding)
        XCTAssertEqual(session.hours, 0)
        XCTAssertNil(session.deadline)
    }

    func testClockSpacingFitsThreeRowsAndReservesTheClockFace() {
        // Heights exclude the system status area and tab bar.
        for viewport in [CGSize(width: 320, height: 516), CGSize(width: 375, height: 543),
                         CGSize(width: 390, height: 697), CGSize(width: 430, height: 785)] {
            let layout = ClockSpacing(viewport)
            let title = layout.section + 24
            let controls: CGFloat = layout.narrow ? 130 : 114
            let rows = layout.rowHeight * 3 + 6
            let limit = layout.cityLimit(title: title, controls: controls)
            XCTAssertGreaterThanOrEqual(limit, rows)
            let top = viewport.height - title - controls - layout.gap - 1 - limit
            let header = 44 + 3 * layout.gap
            XCTAssertLessThanOrEqual(layout.faceHeight(in: top) + header, top + 0.01)
        }
    }

    func testClockSpacingKeepsRoomForTheReadoutAtNarrowWidths() {
        for width in 320...440 {
            let layout = ClockSpacing(CGSize(width: CGFloat(width), height: 697))
            let usable = CGFloat(width) - 2 * (layout.outer + layout.inset)
            let reserved: CGFloat = layout.narrow ? 0 : 120
            XCTAssertGreaterThanOrEqual(usable - reserved, 188)
        }
    }
}
