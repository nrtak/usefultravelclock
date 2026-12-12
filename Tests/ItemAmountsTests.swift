import XCTest
@testable import UsefulTravelClock

final class ItemAmountsTests: XCTestCase {
    private let us = Locale(identifier: "en_US")
    @MainActor func testLateEditAfterDeletionCannotOverwriteNextPrice() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ConverterStore(preferences: defaults, cacheURL: FileManager.default.temporaryDirectory.appendingPathComponent(suite))
        var deleted = ItemPrice(text: "23")
        var retained = ItemPrice(text: "10", subtract: true)
        store.multiplePriceItems = [deleted, retained]
        XCTAssertEqual(store.removePrices(at: IndexSet([0, 99])), Set([deleted.id]))
        deleted.text = "42"
        store.updatePrice(deleted)
        XCTAssertEqual(store.multiplePriceItems.map(\.text), ["10"])
        retained.text = "20"
        store.updatePrice(retained)
        XCTAssertEqual(store.multiplePriceItems.first?.text, "20")
        XCTAssertEqual(store.multiplePriceItems.first?.subtract, true)
        _ = store.removePrices(at: IndexSet(integer: 0))
        XCTAssertEqual(store.multiplePriceItems.map(\.text), [""])
        XCTAssertNotEqual(store.multiplePriceItems.first?.id, retained.id)
    }

    func testShoppingTotalAndConversion() {
        let total = ItemAmounts.total(["1500", "800", "2200"], locale: us)
        XCTAssertEqual(total, 4500)
        let rates = RateSnapshot(fetchedAt: Date(), rows: [Rate(date: "2026-09-30", base: "USD", quote: "JPY", rate: 150)])
        let converted = total! * rates.multiplier(from: "JPY", to: "USD")!
        XCTAssertEqual(Amount.format(converted, currency: .named("USD"), locale: us), "30.00")
    }
    func testDecimalPricesAvoidBinaryRounding() {
        XCTAssertEqual(ItemAmounts.total(["0.1", "0.2"], locale: us), Decimal(string: "0.3"))
    }
    func testDiscountsAndMultipleSubtractions() {
        XCTAssertEqual(ItemAmounts.total(["100", "50", "20", "5"], subtracting: [2, 3], locale: us), 125)
        XCTAssertEqual(ItemAmounts.total(["0.30", "0.10"], subtracting: [1], locale: us), Decimal(string: "0.20"))
        XCTAssertEqual(ItemAmounts.total(["10", "10"], subtracting: [1], locale: us), 0)
        XCTAssertEqual(ItemAmounts.total(["10", "20"], subtracting: [1], locale: us), -10)
        XCTAssertNil(ItemAmounts.total(["10", "invalid"], subtracting: [1], locale: us))
    }
    func testInvalidItemsDoNotSilentlyDisappear() {
        XCTAssertEqual(ItemAmounts.total(["120", "1,500"], locale: us), 1620)
        XCTAssertNil(ItemAmounts.total(["120", "1,50"], locale: us))
        XCTAssertNil(ItemAmounts.total(["120", "-5"], locale: us))
        XCTAssertEqual(ItemAmounts.total(["120", "", "  "], locale: us), 120)
    }
    func testUseTotalAcceptsZeroAndRejectsAnOutOfRangeSum() {
        XCTAssertEqual(ItemAmounts.converterInput(0, locale: us), "0")
        XCTAssertNil(ItemAmounts.converterInput(-1, locale: us))
        let sum = ItemAmounts.total(["999999999999999999", "1"], locale: us)
        XCTAssertNotNil(sum)
        XCTAssertNil(sum.flatMap { ItemAmounts.converterInput($0, locale: us) })
    }

    func testLocaleAndEditableRoundTrip() {
        let locale = Locale(identifier: "de_DE")
        let total = ItemAmounts.total(["1,50", "2,25"], locale: locale)!
        XCTAssertEqual(total, Decimal(string: "3.75"))
        XCTAssertEqual(Amount.parse(ItemAmounts.editable(total, locale: locale), locale: locale), total)
    }
}
