import XCTest
@testable import UsefulTravelClock

final class DeepReliabilityTests: XCTestCase {
    @MainActor
    func testRepeatedCurrencySaveCannotDuplicateOrReplaceCommittedPhoto() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = SavedConversions(directory: directory)
        var draft = SavedConversion(id: UUID(), savedAt: Date(), source: "USD", target: "EUR", amount: 10, multiplier: 0.9, convertedAmount: 9, rateDates: [], ratesCheckedAt: nil, note: "Original", photoFilename: nil)
        let photo = Data([1, 2, 3])
        try library.save(draft, photo: photo)
        let first = try XCTUnwrap(library.items.first)
        draft.note = "Repeated callback"
        try library.save(draft, photo: Data([9, 9, 9]))
        XCTAssertEqual(library.items, [first])
        XCTAssertEqual(library.lastSavedID, first.id)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(library.photoURL(for: first))), photo)
        XCTAssertEqual(SavedConversions(directory: directory).items, [first])
    }

    func testRateValidationRecoversUsableQuoteAndDropsFutureRows() throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-30T12:00:00Z"))
        let valid = Rate(date: "2026-10-29", base: "USD", quote: "EUR", rate: 0.9)
        let future = Rate(date: "2026-11-02", base: "USD", quote: "EUR", rate: 5)
        let wrongBase = Rate(date: "2026-10-30", base: "JPY", quote: "EUR", rate: 10)
        let bad = Rate(date: "invalid", base: "USD", quote: "JPY", rate: 0)
        let snapshot = RateSnapshot(fetchedAt: now, rows: [future, valid, wrongBase, bad])
        XCTAssertEqual(snapshot.validated(at: now)?.rows, [valid])
        XCTAssertNil(RateSnapshot(fetchedAt: now, rows: [future, bad]).validated(at: now))
    }

    func testCrossRateReadinessChecksBothLegs() throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-30T12:00:00Z"))
        let recent = Rate(date: "2026-10-29", base: "USD", quote: "EUR", rate: 0.9)
        let incomplete = RateSnapshot(fetchedAt: now, rows: [recent])
        XCTAssertTrue(incomplete.needsRefresh(from: "EUR", to: "JPY", now: now))
        let future = Rate(date: "2026-11-02", base: "USD", quote: "JPY", rate: 150)
        let unexpected = RateSnapshot(fetchedAt: now, rows: [recent, future])
        XCTAssertTrue(unexpected.needsRefresh(from: "EUR", to: "JPY", now: now))
        XCTAssertTrue(unexpected.needsRefresh(from: "JPY", to: "EUR", now: now))
        let valid = RateSnapshot(fetchedAt: now, rows: [recent, Rate(date: "2026-10-29", base: "USD", quote: "JPY", rate: 150)])
        XCTAssertFalse(valid.needsRefresh(from: "EUR", to: "JPY", now: now))
        XCTAssertFalse(incomplete.needsRefresh(from: "USD", to: "USD", now: now))
    }
}
