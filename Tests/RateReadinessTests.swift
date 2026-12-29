import XCTest
@testable import UsefulTravelClock

@MainActor final class RateReadinessTests: XCTestCase {
    private func folder() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }

    func testRateReadinessDoesNotDependOnAmountField() throws {
        let directory = folder(); defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let cache = directory.appendingPathComponent("rates.json")
        let snapshot = RateSnapshot(fetchedAt: Date(), rows: [Rate(date: "2026-10-12", base: "USD", quote: "EUR", rate: 0.9)])
        try JSONEncoder().encode(snapshot).write(to: cache)
        let suite = UUID().uuidString; let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let currency = ConverterStore(preferences: defaults, cacheURL: cache, isOffline: { true })
        currency.amount = "not a number"
        XCTAssertEqual(currency.detail, "Enter an amount.")
        XCTAssertTrue(currency.rateDetail.contains("2026-10-12"))
        XCTAssertNotNil(currency.snapshot?.multiplier(from: currency.source, to: currency.target))
    }

}
