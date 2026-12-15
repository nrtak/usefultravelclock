import XCTest
@testable import UsefulTravelClock

@MainActor final class TranslationPersistenceTests: XCTestCase {
    private func folder() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }

    func testTextDraftSurvivesRescansWithoutAttachingItsNoteToNewImages() {
        var drafts = TranslationDrafts()
        drafts.current.input = "出口"
        drafts.current.output = "Exit"
        drafts.current.note = "Station"
        let originalID = drafts.current.id
        drafts.beginCapture(fromText: true)
        XCTAssertTrue(drafts.current.note.isEmpty)
        drafts.current.image = Data([1, 2, 3])
        drafts.current.output = "Cafe"
        drafts.beginCapture(fromText: false)
        drafts.current.input = "Next"
        drafts.returnToText()
        XCTAssertEqual(drafts.current.id, originalID)
        XCTAssertEqual(drafts.current.input, "出口")
        XCTAssertEqual(drafts.current.output, "Exit")
        XCTAssertEqual(drafts.current.note, "Station")
        XCTAssertNil(drafts.current.image)
        drafts.current.output = "Another exit"
        XCTAssertNotEqual(drafts.current.id, originalID)
    }

    func testChangedLanguageInvalidatesParkedResultAndBlankResultsCannotBeSaved() {
        var drafts = TranslationDrafts()
        drafts.current.input = "出口"
        drafts.current.output = "Exit"
        drafts.beginCapture(fromText: true)
        drafts.changeLanguages()
        drafts.returnToText()
        XCTAssertEqual(drafts.current.input, "出口")
        XCTAssertTrue(drafts.current.output.isEmpty)
        drafts.current.output = "  \n "
        XCTAssertFalse(drafts.current.canSave)
    }

    func testPhotoTextCanBeEditedWhenThereIsNoPriorDraft() {
        var drafts = TranslationDrafts()
        drafts.beginCapture(fromText: true)
        drafts.current.image = Data([1])
        XCTAssertTrue(drafts.current.canSave)
        drafts.current.input = "Coffee"
        drafts.returnToText()
        XCTAssertNil(drafts.current.image)
        XCTAssertEqual(drafts.current.input, "Coffee")
    }

    func testUnreadableTranslationsAreNotOverwritten() throws {
        let directory = folder(); defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("translations.json")
        let damaged = Data("unreadable translations".utf8); try damaged.write(to: file)
        let value = TranslationStore(directory: directory)
        XCTAssertFalse(value.saveTranslation(TranslationRecord(text: "New translation", note: "", image: nil)))
        XCTAssertEqual(try Data(contentsOf: file), damaged)
        XCTAssertNotNil(value.error)
        XCTAssertNotNil(value.loadError)
        value.retryLoading()
        XCTAssertNotNil(value.loadError)
        XCTAssertEqual(try Data(contentsOf: file), damaged)

        let restored = TranslationRecord(text: "Ticket office", note: "Station", image: nil)
        try JSONEncoder().encode([restored]).write(to: file)
        value.retryLoading()
        XCTAssertNil(value.loadError)
        XCTAssertNil(value.error)
        XCTAssertEqual(value.translations.map(\.id), [restored.id])
        XCTAssertTrue(value.saveTranslation(TranslationRecord(text: "Hello", note: "", image: nil)))
        XCTAssertEqual(TranslationStore(directory: directory).translations.count, 2)
    }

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

    func testLegacyTranslationSearchRenameDeleteUndoAndPersistence() throws {
        let directory = folder(); defer { try? FileManager.default.removeItem(at: directory) }
        let value = TranslationStore(directory: directory)
        var entry = try JSONDecoder().decode(TranslationRecord.self, from: Data("{\"id\":\"00000000-0000-0000-0000-000000000001\",\"text\":\"Ticket office\",\"note\":\"Station directions\"}".utf8))
        XCTAssertNil(entry.title)
        XCTAssertTrue(entry.matches("ticket")); XCTAssertTrue(entry.matches("station"))
        entry.title = "Train station"
        XCTAssertTrue(value.saveTranslation(entry))
        let second = TranslationRecord(text: "Restaurant", note: "", image: nil)
        XCTAssertTrue(value.saveTranslation(second))
        XCTAssertTrue(value.deleteTranslation(entry.id))
        XCTAssertEqual(value.translations.count, 1)
        XCTAssertTrue(value.canUndoTranslationDeletion)
        XCTAssertTrue(value.undoTranslationDeletion())
        XCTAssertEqual(value.translations.map(\.id), [second.id, entry.id])
        XCTAssertFalse(value.canUndoTranslationDeletion)
        let reopened = TranslationStore(directory: directory)
        XCTAssertEqual(reopened.translations.last?.displayTitle, "Train station")
        XCTAssertTrue(reopened.translations.last?.matches("TRAIN") == true)
    }

    func testRepeatedTranslationSaveDoesNotCreateDuplicates() throws {
        let directory = folder(); defer { try? FileManager.default.removeItem(at: directory) }
        let value = TranslationStore(directory: directory)
        var entry = TranslationRecord(text: "Ticket office", note: "", image: nil)
        XCTAssertTrue(value.saveTranslation(entry)); XCTAssertTrue(value.saveTranslation(entry))
        XCTAssertEqual(value.translations.count, 1)
        entry.note = "Station entrance"
        XCTAssertTrue(value.saveTranslation(entry))
        let reopened = TranslationStore(directory: directory)
        XCTAssertEqual(reopened.translations.count, 1)
        XCTAssertEqual(reopened.translations.first?.note, "Station entrance")
    }

    func testResavingDeletedTranslationClearsObsoleteUndo() throws {
        let directory = folder()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = TranslationStore(directory: directory)
        let entry = TranslationRecord(text: "Hello", note: "", image: nil)
        XCTAssertTrue(store.saveTranslation(entry))
        XCTAssertTrue(store.deleteTranslation(entry.id))
        XCTAssertTrue(store.saveTranslation(entry))
        XCTAssertFalse(store.canUndoTranslationDeletion)
        XCTAssertFalse(store.undoTranslationDeletion())
        XCTAssertEqual(store.translations.map(\.id), [entry.id])
    }

    func testFailedTranslationDeletionPreservesEntryAndUndo() throws {
        let directory = folder(); defer { try? FileManager.default.removeItem(at: directory) }
        let value = TranslationStore(directory: directory)
        let first = TranslationRecord(text: "First", note: "", image: nil)
        let second = TranslationRecord(text: "Second", note: "", image: nil)
        XCTAssertTrue(value.saveTranslation(first)); XCTAssertTrue(value.saveTranslation(second))
        XCTAssertTrue(value.deleteTranslation(first.id))
        let file = directory.appendingPathComponent("translations.json")
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        XCTAssertFalse(value.deleteTranslation(second.id))
        XCTAssertEqual(value.translations.map(\.id), [second.id])
        XCTAssertTrue(value.canUndoTranslationDeletion)
        XCTAssertFalse(value.undoTranslationDeletion())
        XCTAssertTrue(value.canUndoTranslationDeletion)
        try FileManager.default.removeItem(at: file)
        XCTAssertTrue(value.undoTranslationDeletion())
        XCTAssertEqual(value.translations.map(\.id), [second.id, first.id])
    }

    func testStoragePressureShowsRecoveryInstructions() {
        XCTAssertTrue(TripSaveError.message(CocoaError(.fileWriteOutOfSpace)).contains("free storage"))
        let nested = NSError(domain: NSCocoaErrorDomain, code: CocoaError.fileWriteUnknown.rawValue, userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: 28)])
        XCTAssertTrue(TripSaveError.message(nested).contains("retry"))
    }

    func testTranslationKeepsTextNotesAndImageTogether() throws {
        let record = TranslationRecord(text: "Green tea", note: "Menu at the station", image: Data([1,2,3]))
        let copy = try JSONDecoder().decode(TranslationRecord.self, from: JSONEncoder().encode(record))
        XCTAssertEqual(copy.id, record.id)
        XCTAssertEqual(copy.text, record.text)
        XCTAssertEqual(copy.note, record.note)
        XCTAssertEqual(copy.image, record.image)
    }

    func testSavingATranslationLeavesLegacyTripFilesIntact() throws {
        let directory = folder()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let legacy = directory.appendingPathComponent("travel.sealed")
        let existing = Data([7, 4, 9])
        try existing.write(to: legacy)
        let store = TranslationStore(directory: directory)
        XCTAssertTrue(store.saveTranslation(TranslationRecord(text: "Hello", note: "", image: nil)))
        XCTAssertEqual(try Data(contentsOf: legacy), existing)
    }
}
