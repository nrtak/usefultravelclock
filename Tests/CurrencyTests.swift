import XCTest
@testable import UsefulTravelClock

final class CurrencyTests: XCTestCase {
    private let snapshot = RateSnapshot(fetchedAt: Date(), rows: [
        Rate(date: "2026-09-25", base: "USD", quote: "EUR", rate: Decimal(string: "0.8")!),
        Rate(date: "2026-09-24", base: "USD", quote: "JPY", rate: 160)
    ])

    func testUnitQuotesUseReadableDirectionAndLocalizedNumbers() {
        let us = Locale(identifier: "en_US")
        let de = Locale(identifier: "de_DE")
        XCTAssertEqual(snapshot.unitRate(from: "EUR", to: "JPY", locale: us), "1 EUR ≈ 200 JPY")
        XCTAssertEqual(snapshot.unitRate(from: "JPY", to: "EUR", locale: us), "1 EUR ≈ 200 JPY")
        XCTAssertEqual(snapshot.unitRate(from: "USD", to: "EUR", locale: us), "1 EUR ≈ 1.25 USD")
        XCTAssertEqual(snapshot.unitRate(from: "EUR", to: "USD", locale: de), "1 EUR ≈ 1,25 USD")
        let won = RateSnapshot(fetchedAt: Date(), rows: [
            Rate(date: "2026-09-25", base: "USD", quote: "KRW", rate: 1324)
        ])
        XCTAssertEqual(won.unitRate(from: "KRW", to: "USD", locale: us), "1 USD ≈ 1,324 KRW")
        XCTAssertEqual(won.unitRate(from: "USD", to: "KRW", locale: us), "1 USD ≈ 1,324 KRW")
    }

    func testSwappingAtRoundingBoundaryPreservesQuote() {
        let pair = RateSnapshot(fetchedAt: Date(), rows: [
            Rate(date: "2026-10-05", base: "USD", quote: "JMD", rate: Decimal(string: "158.25")!),
            Rate(date: "2026-10-05", base: "USD", quote: "CUP", rate: 24)
        ])
        for (from, to) in [("JMD", "CUP"), ("CUP", "JMD")] {
            XCTAssertEqual(pair.unitRate(from: from, to: to, locale: Locale(identifier: "en_US")), "1 CUP ≈ 6.5938 JMD")
        }
    }

    func testUnitQuotesSkipUnavailableOrIdenticalPairs() {
        XCTAssertNil(snapshot.unitRate(from: "USD", to: "USD"))
        XCTAssertNil(snapshot.unitRate(from: "JPY", to: "XPF"))
        let bad = RateSnapshot(fetchedAt: Date(), rows: [
            Rate(date: "2026-09-25", base: "USD", quote: "KRW", rate: 0)
        ])
        XCTAssertNil(bad.unitRate(from: "KRW", to: "USD"))
    }

    func testCrossRateAndInverse() {
        XCTAssertEqual(snapshot.multiplier(from: "EUR", to: "JPY"), 200)
        XCTAssertEqual(snapshot.multiplier(from: "EUR", to: "USD"), Decimal(string: "1.25"))
        XCTAssertEqual(snapshot.multiplier(from: "USD", to: "EUR"), Decimal(string: "0.8"))
        XCTAssertEqual(snapshot.multiplier(from: "JPY", to: "JPY"), 1)
        XCTAssertNil(snapshot.multiplier(from: "USD", to: "XPF"))
    }

    func testRateDatesPreserveBothLegs() {
        XCTAssertEqual(snapshot.dates(from: "EUR", to: "JPY"), ["2026-09-24", "2026-09-25"])
        XCTAssertEqual(snapshot.dates(from: "USD", to: "EUR"), ["2026-09-25"])
        XCTAssertNil(RateSnapshot.validDate("2026-02-30"))
    }

    func testBadRatesCannotConvert() {
        let bad = RateSnapshot(fetchedAt: Date(), rows: [
            Rate(date: "2026-09-25", base: "USD", quote: "EUR", rate: 0),
            Rate(date: "bad", base: "USD", quote: "JPY", rate: 160)
        ])
        XCTAssertNil(bad.multiplier(from: "EUR", to: "JPY"))
    }

    func testLocalizedAmountsAndInvalidInput() {
        XCTAssertEqual(Amount.parse("12,50", locale: Locale(identifier: "fr_FR")), Decimal(string: "12.5"))
        for text in ["", "-1", "1,00", "1.2.3", "$12", "NaN", "1e9"] {
            XCTAssertNil(Amount.parse(text, locale: Locale(identifier: "en_US")), text)
        }
        XCTAssertEqual(Amount.parse("0", locale: Locale(identifier: "en_US")), 0)
    }

    func testLocalDigitsWorkWhenEnteringAndPastingPrices() {
        let us = Locale(identifier: "en_US")
        let arabic = Locale(identifier: "ar_EG")
        for locale in [us, arabic, Locale(identifier: "de_DE")] {
            let price = "١٬٢٣٤٫٥٠"
            let editable = Amount.editableInput(price, locale: locale)
            XCTAssertEqual(Amount.parse(price, locale: locale), Decimal(string: "1234.50"))
            XCTAssertEqual(Amount.parse(Amount.groupedInput(editable, locale: locale), locale: locale), Decimal(string: "1234.50"))
            XCTAssertTrue(editable.hasSuffix("٥٠"))
            XCTAssertNil(Amount.parse("١٢٬٣٤٫٥٠", locale: locale))
        }
        XCTAssertEqual(Amount.parse("١٢٫٥٠", locale: us), Amount.parse("12.50", locale: us))
        XCTAssertEqual(Amount.parse("۱۲۳", locale: us), 123)
        XCTAssertEqual(Amount.parse("५६", locale: us), 56)
        XCTAssertNil(Amount.parse("½", locale: us))
        XCTAssertNil(Amount.parse("1.2٫3", locale: us))
    }

    func testPastedDecimalPointKeepsValueWhenFrenchFieldLosesFocus() {
        let french = Locale(identifier: "fr_FR")
        let input = "1234.50"
        let grouping = french.groupingSeparator ?? "\u{202f}"
        XCTAssertEqual(Amount.editableInput(input, locale: french), "1234,50")
        let display = Amount.groupedInput(input, locale: french)
        XCTAssertEqual(display, "1" + grouping + "234,50")
        XCTAssertEqual(Amount.parse(display, locale: french), Decimal(string: "1234.5"))
        XCTAssertNil(Amount.parse("1,23.45", locale: french))
        XCTAssertNil(Amount.parse(input, locale: Locale(identifier: "de_DE")))
    }

    @MainActor
    func testFailedRateSaveCanBeRetriedOfflineBeforeReopening() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = directory.appendingPathComponent("rates.json")
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data([1]).write(to: directory)
        var offline = false
        let store = ConverterStore(cacheURL: url, service: StubService(snapshot: snapshot), isOffline: { offline })
        await store.refresh(force: true)
        XCTAssertTrue(store.cacheWriteFailed)
        offline = true
        try FileManager.default.removeItem(at: directory)
        store.retrySavingRates()
        XCTAssertFalse(store.cacheWriteFailed)
        let reopened = ConverterStore(cacheURL: url, service: FailedService(), isOffline: { true })
        XCTAssertEqual(reopened.snapshot?.multiplier(from: "EUR", to: "JPY"), 200)
        XCTAssertEqual(reopened.snapshot?.fetchedAt, snapshot.fetchedAt)
    }

    func testGroupedPastedAmountsAndMalformedSeparators() {
        let us = Locale(identifier: "en_US")
        XCTAssertEqual(Amount.parse("1,234,567.8900", locale: us), Decimal(string: "1234567.89"))
        XCTAssertEqual(Amount.editableInput("1,234,567.8900", locale: us), "1234567.8900")
        XCTAssertEqual(Amount.groupedInput("1,234,567.8900", locale: us), "1,234,567.8900")
        for invalid in [",123", "123,", "1,,234", "12,34", "1234,567", "1.23,4", "1,234.5,6"] {
            XCTAssertNil(Amount.parse(invalid, locale: us), invalid)
            XCTAssertEqual(Amount.editableInput(invalid, locale: us), invalid)
        }
        let de = Locale(identifier: "de_DE")
        XCTAssertEqual(Amount.parse("1.234.567,89", locale: de), Decimal(string: "1234567.89"))
        XCTAssertEqual(Amount.editableInput("1.234,5600", locale: de), "1234,5600")
        XCTAssertNil(Amount.parse("1.23,45", locale: de))
        let french = Locale(identifier: "fr_FR")
        let separator = french.groupingSeparator ?? "\u{202f}"
        XCTAssertEqual(Amount.parse("1" + separator + "234,50", locale: french), Decimal(string: "1234.5"))
        let indian = Locale(identifier: "en_IN")
        let displayed = Amount.groupedInput("1234567.8900", locale: indian)
        XCTAssertEqual(Amount.parse(displayed, locale: indian), Decimal(string: "1234567.89"))
        XCTAssertEqual(Amount.groupedInput(displayed, locale: indian), displayed)
        XCTAssertEqual(Amount.parse("123,456,789,012,345,678", locale: us), Decimal(string: "123456789012345678"))
        XCTAssertNil(Amount.parse("1,234,567,890,123,456,789", locale: us))
    }

    @MainActor
    func testPastingDisplayedCurrencyKeepsConversionAndEditablePrecision() throws {
        let suite = "CurrencyPaste-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ConverterStore(preferences: defaults, isOffline: { true })
        store.source = "USD"; store.target = "USD"
        let raw = ItemAmounts.editable(Decimal(string: "12345.6789")!)
        store.edit(Amount.groupedInput(raw), side: .target)
        XCTAssertEqual(store.amount, raw)
        XCTAssertEqual(store.fieldText(for: .target, focused: true), raw)
        XCTAssertEqual(store.value(for: "USD"), Decimal(string: "12345.6789"))
        store.swap()
        XCTAssertEqual(store.value(for: "USD"), Decimal(string: "12345.6789"))
        let restored = ConverterStore(preferences: defaults, isOffline: { true })
        XCTAssertEqual(restored.amount, raw)
    }

    @MainActor
    func testCopyFollowsResultBeforeAndAfterSwapping() throws {
        let suite = "CurrencyCopy-\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let store = ConverterStore(preferences: preferences, isOffline: { true })
        store.source = "EUR"
        store.target = "USD"
        let raw = ItemAmounts.editable(try XCTUnwrap(Decimal(string: "12345.6789")))
        store.edit(raw, side: .target)
        XCTAssertEqual(store.fieldText(for: .target, focused: false), Amount.groupedInput(raw))
        let eur = Currency.named("EUR").symbol + " " + store.fieldText(for: .source, focused: false) + " EUR"
        XCTAssertEqual(store.copyableResult, eur)
        store.swap()
        XCTAssertEqual(store.fieldText(for: .source, focused: false), Amount.groupedInput(raw))
        XCTAssertEqual(store.copyableResult, eur)
        store.edit("15", side: .target)
        XCTAssertEqual(store.copyableResult, Currency.named("USD").symbol + " " + store.fieldText(for: .source, focused: false) + " USD")
        store.edit("", side: .target)
        XCTAssertNil(store.copyableResult)
    }

    func testRoundingForCurrencyMinorUnits() {
        let us = Locale(identifier: "en_US")
        XCTAssertEqual(Amount.format(Decimal(string: "12.345")!, currency: .named("USD"), locale: us), "12.35")
        XCTAssertEqual(Amount.format(Decimal(string: "123.6")!, currency: .named("JPY"), locale: us), "124")
    }

    func testGroupingPreservesInputPrecisionAndLocale() {
        let us = Locale(identifier: "en_US")
        XCTAssertEqual(Amount.groupedInput("1234567.8900", locale: us), "1,234,567.8900")
        XCTAssertEqual(Amount.groupedInput("1000.", locale: us), "1,000.")
        XCTAssertEqual(Amount.groupedInput("123456789012345678", locale: us), "123,456,789,012,345,678")
        XCTAssertEqual(Amount.groupedInput("999", locale: us), "999")
        XCTAssertEqual(Amount.groupedInput("", locale: us), "")
        XCTAssertEqual(Amount.groupedInput("1.2.3", locale: us), "1.2.3")
        let german = Locale(identifier: "de_DE")
        XCTAssertEqual(Amount.groupedInput("1234567,8900", locale: german), "1.234.567,8900")
        XCTAssertEqual(Amount.format(1234567, currency: .named("USD"), locale: us), "1,234,567.00")
        XCTAssertEqual(Amount.format(1234567, currency: .named("JPY"), locale: us), "1,234,567")
    }

    @MainActor
    func testGroupedConverterDisplayNeverChangesStoredInputOrConversion() throws {
        let suite = "GroupedConverter-\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let store = ConverterStore(preferences: preferences, isOffline: { true })
        store.source = "USD"; store.target = "USD"
        let raw = ItemAmounts.editable(Decimal(string: "12345.6789")!)
        store.edit(raw, side: .source)
        XCTAssertEqual(store.fieldText(for: .source, focused: false), Amount.groupedInput(raw))
        XCTAssertEqual(store.fieldText(for: .source, focused: true), raw)
        XCTAssertEqual(store.amount, raw)
        XCTAssertEqual(store.value(for: "USD"), Decimal(string: "12345.6789"))
        store.edit("", side: .source)
        XCTAssertEqual(store.fieldText(for: .source, focused: false), "")
        store.edit("0", side: .target)
        XCTAssertEqual(store.fieldText(for: .target, focused: false), "0")
    }

    func testPickerBrowsesTheCatalogueAndFiltersByCodeOrCountry() {
        XCTAssertEqual(Set(Currency.searchResults(for: "").map(\.code)), Set(Currency.all.map(\.code)))
        XCTAssertEqual(Currency.searchResults(for: " \n "), Currency.searchResults(for: ""))
        XCTAssertEqual(Currency.searchResults(for: " jPy ").map(\.code), ["JPY"])
        XCTAssertTrue(Currency.searchResults(for: "Bora Bora").contains { $0.code == "XPF" })
        XCTAssertTrue(Currency.searchResults(for: "zzzzzz").isEmpty)
    }

    func testAllRequestedCurrenciesAndAliases() {
        let required = Set(["USD", "CAD", "MXN", "EUR", "JPY", "TWD", "KRW", "HKD", "CNY", "VND", "GBP", "AED", "QAR", "SAR", "ILS", "XPF", "FJD", "BRL"])
        XCTAssertTrue(required.isSubset(of: Set(Currency.all.map(\.code))))
        XCTAssertTrue(Currency.named("EUR").matches("Croatia"))
        XCTAssertTrue(Currency.named("XPF").matches("Bora Bora"))
        XCTAssertTrue(Currency.named("CNY").matches("RMB"))
        XCTAssertTrue(Currency.named("AED").matches("dubai"))
        XCTAssertTrue(Currency.named("EUR").matches("Germany"))
        XCTAssertTrue(Currency.named("EUR").matches("Malta"))
        XCTAssertTrue(Currency.named("EUR").matches("Bulgaria"))
        XCTAssertTrue(Currency.named("GBP").matches("England"))
        XCTAssertEqual(Currency.named("EUR").countryLabel(matching: "Germany"), "Germany")
        XCTAssertTrue(Currency.named("GBP").countries.contains("United Kingdom"))
        XCTAssertEqual(Currency.all.filter { $0.countries.isEmpty }.map(\.code), [])
    }

    func testWorldwideCountrySearchAndCurrencyPrecision() {
        XCTAssertGreaterThan(Currency.all.count, 150)
        for (query, code) in [("Malaysia", "MYR"), ("Kuwait", "KWD"), ("Kenya", "KES"),
                              ("Germany", "EUR"), ("Senegal", "XOF"), ("Ecuador", "USD"),
                              ("Polish", "PLN"), ("Turkey", "TRY"), ("Curaçao", "XCG")] {
            XCTAssertTrue(Currency.all.contains { $0.code == code && $0.matches(query) }, query)
        }
        XCTAssertEqual(Currency.named("KWD").fractionDigits, 3)
        XCTAssertEqual(Currency.named("JPY").fractionDigits, 0)
        XCTAssertEqual(Currency.named("USD").symbol, "$")
        XCTAssertEqual(Currency.named("JPY").symbol, "¥")
        XCTAssertEqual(Amount.format(Decimal(string: "12.3456")!, currency: .named("KWD"), locale: Locale(identifier: "en_US")), "12.346")
        XCTAssertEqual(Currency.named("XYZ").code, "XYZ")
    }

    @MainActor
    func testEditingEitherAmountPersistsAndSavesWithoutRoundingDrift() async throws {
        let suite = "SimpleCurrencyTests-\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = directory.appendingPathComponent("rates.json")
        defer { preferences.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        let store = ConverterStore(preferences: preferences, cacheURL: url, service: StubService(snapshot: snapshot), isOffline: { false })
        await store.refresh(force: true)
        store.source = "USD"
        store.target = "EUR"
        store.edit("25", side: .source)
        XCTAssertEqual(store.value(for: "EUR"), 20)
        store.edit("18", side: .target)
        XCTAssertEqual(store.value(for: "USD"), Decimal(string: "22.5"))
        XCTAssertEqual(store.value(for: "EUR"), 18)
        let saved = try XCTUnwrap(store.savedDraft())
        XCTAssertEqual(saved.amount, Decimal(string: "22.5"))
        XCTAssertEqual(saved.convertedAmount, 18)
        let reopened = ConverterStore(preferences: preferences, cacheURL: url, service: FailedService(), isOffline: { false })
        XCTAssertEqual(reopened.inputSide, .target)
        XCTAssertEqual(reopened.amount, "18")
        XCTAssertEqual(reopened.value(for: "USD"), Decimal(string: "22.5"))
        reopened.swap()
        XCTAssertEqual(reopened.source, "EUR")
        XCTAssertEqual(reopened.inputSide, .source)
        XCTAssertEqual(reopened.value(for: "USD"), Decimal(string: "22.5"))
        reopened.swap()
        XCTAssertEqual(reopened.value(for: "EUR"), 18)
        XCTAssertEqual(reopened.fieldText(for: .source, focused: true), Amount.format(Decimal(string: "22.5")!, currency: .named("USD")))
        reopened.edit("", side: .target)
        XCTAssertNil(reopened.value(for: "USD"))
        XCTAssertNil(reopened.savedDraft())
        reopened.edit("0", side: .target)
        XCTAssertEqual(reopened.value(for: "USD"), 0)
    }

    @MainActor
    func testFocusedQuickConverterSupportsEditingComputedSideAndSwap() async throws {
        let suite = "QuickConverterTests-\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { preferences.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        let store = ConverterStore(preferences: preferences, cacheURL: directory.appendingPathComponent("rates.json"), service: StubService(snapshot: snapshot), isOffline: { false })
        await store.refresh(force: true)
        store.source = "USD"; store.target = "JPY"
        store.edit("100", side: .source)
        let editable = store.fieldText(for: .target, focused: true)
        XCTAssertEqual(Amount.parse(editable), 16_000)
        store.edit(editable, side: .target)
        XCTAssertEqual(store.value(for: "USD"), 100)
        store.edit("32000", side: .target)
        XCTAssertEqual(store.value(for: "USD"), 200)
        store.swap()
        XCTAssertEqual(store.source, "JPY")
        XCTAssertEqual(store.inputSide, .source)
        XCTAssertEqual(store.value(for: "USD"), 200)
    }

    @MainActor
    func testReverseInputWithMissingRatesAndCurrencyChanges() async throws {
        let suite = "SimpleCurrencyTests-\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { preferences.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        let store = ConverterStore(preferences: preferences, cacheURL: directory.appendingPathComponent("rates.json"), service: StubService(snapshot: snapshot), isOffline: { false })
        store.source = "USD"
        store.target = "EUR"
        store.edit("80", side: .target)
        XCTAssertNil(store.value(for: "USD"))
        XCTAssertEqual(store.value(for: "EUR"), 80)
        XCTAssertNil(store.savedDraft())
        await store.refresh(force: true)
        XCTAssertEqual(store.value(for: "USD"), 100)
        store.target = "JPY"
        XCTAssertEqual(store.value(for: "USD"), Decimal(string: "0.5"))
        store.source = "JPY"
        XCTAssertEqual(store.value(for: "JPY"), 80)
        XCTAssertEqual(store.savedDraft()?.convertedAmount, 80)
        store.edit("invalid", side: .source)
        XCTAssertNil(store.savedDraft())
    }

    @MainActor
    func testOfflineCacheAndFailedRefresh() async throws {
        let suite = "SimpleCurrencyTests-\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = directory.appendingPathComponent("rates.json")
        defer { preferences.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        let store = ConverterStore(preferences: preferences, cacheURL: url, service: StubService(snapshot: snapshot), isOffline: { false })
        await store.refresh(force: true)
        XCTAssertNotNil(store.snapshot)
        XCTAssertFalse(store.cacheWriteFailed)
        store.source = "EUR"
        store.target = "JPY"
        store.amount = "250"
        store.toggleFavorite("XPF")
        let offline = ConverterStore(preferences: preferences, cacheURL: url, service: FailedService(), isOffline: { false })
        XCTAssertEqual(offline.source, "EUR")
        XCTAssertEqual(offline.target, "JPY")
        XCTAssertEqual(offline.amount, "250")
        XCTAssertTrue(offline.favorites.contains("XPF"))
        await offline.refresh(force: true)
        XCTAssertTrue(offline.updateFailed)
        XCTAssertEqual(offline.snapshot?.fetchedAt, snapshot.fetchedAt)
        XCTAssertNotNil(offline.lastChecked)
        XCTAssertEqual(offline.snapshot?.multiplier(from: "EUR", to: "JPY"), 200)
        XCTAssertEqual(offline.result, Amount.format(50000, currency: .named("JPY")))
        offline.amount = ""
        let reopened = ConverterStore(preferences: preferences, cacheURL: url, service: FailedService(), isOffline: { false })
        XCTAssertEqual(reopened.amount, "")
    }

    @MainActor
    func testSavedConversionKeepsOriginalEstimateAndPhotoAcrossReopen() async throws {
        let suite = "SimpleCurrencyTests-\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { preferences.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        let converter = ConverterStore(preferences: preferences, cacheURL: directory.appendingPathComponent("rates.json"), service: StubService(snapshot: snapshot), isOffline: { false })
        XCTAssertNil(converter.savedDraft())
        await converter.refresh(force: true)
        converter.source = "EUR"
        converter.target = "JPY"
        converter.amount = "25"
        var draft = try XCTUnwrap(converter.savedDraft())
        draft.note = "Blue bowl at the station shop"
        let photo = Data([1, 2, 3, 4])
        let library = SavedConversions(directory: directory.appendingPathComponent("Saved"))
        try library.save(draft, photo: photo)
        converter.amount = "100"
        converter.target = "USD"
        let reopened = SavedConversions(directory: directory.appendingPathComponent("Saved"))
        let entry = try XCTUnwrap(reopened.items.first)
        XCTAssertEqual(entry.amount, 25)
        XCTAssertEqual(entry.convertedAmount, 5000)
        XCTAssertEqual(entry.target, "JPY")
        XCTAssertEqual(entry.note, draft.note)
        XCTAssertEqual(entry.rateDates, ["2026-09-24", "2026-09-25"])
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(reopened.photoURL(for: entry))), photo)
        converter.amount = "invalid"
        XCTAssertNil(converter.savedDraft())
    }

    @MainActor
    func testCorruptSavedIndexIsNotOverwritten() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let index = directory.appendingPathComponent("conversions.json")
        let original = Data("incomplete file".utf8)
        try original.write(to: index)
        let library = SavedConversions(directory: directory)
        XCTAssertNotNil(library.loadError)
        let draft = SavedConversion(id: UUID(), savedAt: Date(), source: "USD", target: "EUR", amount: 10, multiplier: 1, convertedAmount: 10, rateDates: [], ratesCheckedAt: nil, note: "", photoFilename: nil)
        XCTAssertThrowsError(try library.save(draft, photo: nil))
        XCTAssertEqual(try Data(contentsOf: index), original)
    }

    func testDraftAmountKeepsItsValueAndPrecisionWhenRegionChanges() {
        let us = Locale(identifier: "en_US"), de = Locale(identifier: "de_DE")
        XCTAssertEqual(Amount.restoredInput("1.234,50", from: de, to: us), "1234.50")
        XCTAssertEqual(Amount.restoredInput("1.234", from: us, to: de), "1,234")
        XCTAssertEqual(Amount.restoredInput("12,34", from: us, to: de), "")
        XCTAssertEqual(Amount.restoredInput("", from: us, to: de), "")
    }

    @MainActor
    func testSavedAmountRestoresAfterChangingRegionAndRelaunching() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("1.234,50", forKey: "amount")
        defaults.set("de_DE", forKey: "amountLocale")
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        for _ in 0..<2 {
            let store = ConverterStore(preferences: defaults, cacheURL: file, isOffline: { true })
            XCTAssertEqual(store.value(for: store.source), Decimal(string: "1234.50"))
            XCTAssertEqual(defaults.string(forKey: "amountLocale"), Locale.current.identifier)
        }
    }

    @MainActor
    func testCancelledRateRequestDoesNotReportNetworkFailure() async {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = ConverterStore(preferences: defaults, cacheURL: file, service: CancelledService(), isOffline: { false })
        await store.refresh(force: true)
        XCTAssertFalse(store.isLoading)
        XCTAssertFalse(store.updateFailed)
        XCTAssertNil(store.lastManualRefresh)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    @MainActor
    func testIncompleteFreshCacheRetriesForSelectedPair() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let cache = directory.appendingPathComponent("rates.json")
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let partial = RateSnapshot(fetchedAt: Date(), rows: [snapshot.rows[0]])
        try JSONEncoder().encode(partial).write(to: cache)
        let converter = ConverterStore(preferences: defaults, cacheURL: cache, service: StubService(snapshot: snapshot), isOffline: { false })
        converter.source = "EUR"
        converter.target = "JPY"
        XCTAssertNil(converter.snapshot?.multiplier(from: "EUR", to: "JPY"))
        await converter.refresh()
        XCTAssertEqual(converter.snapshot?.multiplier(from: "EUR", to: "JPY"), 200)
        XCTAssertNil(converter.lastManualRefresh)
    }

    @MainActor
    func testRecentlyFetchedCacheWithOneStaleLegRetries() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: cache) }
        let now = Date()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        let today = formatter.string(from: now)
        let old = formatter.string(from: now.addingTimeInterval(-10 * 86400))
        let eur = Rate(date: today, base: "USD", quote: "EUR", rate: 0.8)
        let partial = RateSnapshot(fetchedAt: now, rows: [eur, Rate(date: old, base: "USD", quote: "JPY", rate: 120)])
        let fresh = RateSnapshot(fetchedAt: now, rows: [eur, Rate(date: today, base: "USD", quote: "JPY", rate: 160)])
        try JSONEncoder().encode(partial).write(to: cache)
        let store = ConverterStore(preferences: defaults, cacheURL: cache, service: StubService(snapshot: fresh), isOffline: { false })
        store.source = "EUR"
        store.target = "JPY"
        XCTAssertEqual(store.snapshot?.multiplier(from: "EUR", to: "JPY"), 150)
        await store.refresh()
        XCTAssertEqual(store.snapshot?.multiplier(from: "EUR", to: "JPY"), 200)
    }

    @MainActor
    func testPartialUpdatePreservesOriginalDate() async throws {
        let suite = "SimpleCurrencyTests-\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = directory.appendingPathComponent("rates.json")
        defer { preferences.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: url)
        let partial = RateSnapshot(fetchedAt: Date(), rows: [Rate(date: "2026-09-26", base: "USD", quote: "EUR", rate: 1)])
        let store = ConverterStore(preferences: preferences, cacheURL: url, service: StubService(snapshot: partial), isOffline: { false })
        await store.refresh(force: true)
        XCTAssertEqual(store.snapshot?.row("JPY")?.date, "2026-09-24")
        XCTAssertEqual(store.snapshot?.row("EUR")?.date, "2026-09-26")
    }
}

private struct StubService: RateService {
    let snapshot: RateSnapshot
    func fetch() async throws -> RateSnapshot { snapshot }
}
private struct CancelledService: RateService {
    func fetch() async throws -> RateSnapshot { throw URLError(.cancelled) }
}
private struct FailedService: RateService {
    func fetch() async throws -> RateSnapshot { throw URLError(.notConnectedToInternet) }
}
