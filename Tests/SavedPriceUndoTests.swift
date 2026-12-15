import XCTest
@testable import UsefulTravelClock

final class SavedPriceUndoTests: XCTestCase {
    @MainActor
    func testDeletingFilteredConversionKeepsNonmatchingEntriesAndSupportsUndo() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SavedConversions(directory: folder)
        func entry(_ note: String) -> SavedConversion {
            SavedConversion(id: UUID(), savedAt: Date(), source: "JPY", target: "USD", amount: 100,
                            multiplier: 0.01, convertedAmount: 1, rateDates: [], ratesCheckedAt: nil,
                            note: note, photoFilename: nil)
        }
        let tea = entry("Tea at the station"), ticket = entry("Train ticket")
        try store.save(tea, photo: nil)
        try store.save(ticket, photo: nil)
        XCTAssertTrue(tea.matches(" jpy "))
        XCTAssertTrue(tea.matches("USD"))
        XCTAssertTrue(tea.matches("  "))
        let matches = store.items.filter { $0.matches(" STATION ") }
        XCTAssertEqual(matches.map(\.id), [tea.id])
        store.remove(id: try XCTUnwrap(matches.first).id)
        store.remove(id: tea.id)
        XCTAssertEqual(store.items.map(\.id), [ticket.id])
        store.undoDelete()
        XCTAssertEqual(store.items.map(\.id), [ticket.id, tea.id])
    }

    @MainActor
    func testFailedUndoLeavesPhotoRecoverableForRetry() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SavedConversions(directory: folder)
        let entry = SavedConversion(id: UUID(), savedAt: Date(), source: "EUR", target: "EUR", amount: 1,
                                    multiplier: 1, convertedAmount: 1, rateDates: [], ratesCheckedAt: nil,
                                    note: "", photoFilename: nil)
        let bytes = Data([1, 2, 3])
        try store.save(entry, photo: bytes)
        let saved = try XCTUnwrap(store.items.first)
        let photo = try XCTUnwrap(store.photoURL(for: saved))
        store.remove(at: IndexSet(integer: 0))
        let index = folder.appendingPathComponent("conversions.json")
        try FileManager.default.removeItem(at: index)
        try FileManager.default.createDirectory(at: index, withIntermediateDirectories: false)
        store.undoDelete()
        XCTAssertTrue(store.canUndo)
        XCTAssertTrue(store.items.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: photo.path))
        try FileManager.default.removeItem(at: index)
        store.undoDelete()
        XCTAssertEqual(store.items, [saved])
        XCTAssertEqual(try Data(contentsOf: photo), bytes)
        XCTAssertFalse(store.canUndo)
    }

    @MainActor
    func testUndoRestoresPhotoAndOrderWithoutLosingANewerSave() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SavedConversions(directory: folder)
        func entry(_ note: String) -> SavedConversion {
            SavedConversion(id: UUID(), savedAt: Date(), source: "JPY", target: "USD", amount: 1000,
                multiplier: Decimal(string: "0.0067")!, convertedAmount: Decimal(string: "6.7")!,
                rateDates: [], ratesCheckedAt: nil, note: note, photoFilename: nil)
        }
        let first = entry("Tea"), second = entry("Lunch"), newest = entry("Train")
        let photo = Data([1, 2, 3])
        try store.save(first, photo: photo)
        try store.save(second, photo: nil)
        let original = store.items
        let originalPhoto = try XCTUnwrap(store.photoURL(for: original[1]))
        store.remove(at: IndexSet(integer: 1))
        XCTAssertFalse(FileManager.default.fileExists(atPath: originalPhoto.path))
        XCTAssertTrue(store.canUndo)
        XCTAssertEqual(SavedConversions(directory: folder).items.map(\.id), [second.id])
        try store.save(newest, photo: nil)
        store.undoDelete()
        XCTAssertFalse(store.canUndo)
        XCTAssertEqual(store.items.map(\.id), [newest.id, second.id, first.id])
        let restored = try XCTUnwrap(store.items.first { $0.id == first.id })
        XCTAssertEqual(restored, original[1])
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(store.photoURL(for: restored))), photo)
        XCTAssertEqual(SavedConversions(directory: folder).items, store.items)
    }
}
