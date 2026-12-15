import Foundation
import SwiftUI

struct SavedConversion: Codable, Identifiable, Equatable {
    let id: UUID
    let savedAt: Date
    let source: String
    let target: String
    let amount: Decimal
    let multiplier: Decimal
    let convertedAmount: Decimal
    let rateDates: [String]
    let ratesCheckedAt: Date?
    var note: String
    var photoFilename: String?

    func matches(_ query: String) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty || [note, summary, Currency.named(source).name, Currency.named(target).name]
            .contains { $0.localizedStandardContains(term) }
    }

    var summary: String {
        "\(Amount.format(amount, currency: .named(source))) \(source) → \(Amount.format(convertedAmount, currency: .named(target))) \(target)"
    }
}

@MainActor
final class SavedConversions: ObservableObject {
    @Published private(set) var items: [SavedConversion] = []
    @Published private(set) var loadError: String?
    @Published private(set) var lastSavedID: UUID?
    func clearSaveNotice() { lastSavedID = nil }
    @Published private(set) var canUndo = false
    @Published var actionError: String?
    private struct RemovedItem {
        let entry: SavedConversion
        let nextID: UUID?
        let photo: Data?
    }
    private var removed: [RemovedItem] = []
    private let directory: URL
    private var indexURL: URL { directory.appendingPathComponent("conversions.json") }

    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SimpleCurrency/Saved")
        guard FileManager.default.fileExists(atPath: indexURL.path) else { return }
        do { items = try JSONDecoder().decode([SavedConversion].self, from: Data(contentsOf: indexURL)) }
        catch { loadError = "Saved conversions couldn’t be opened. Existing files have been preserved. Try reopening the app." }
    }

    func photoURL(for item: SavedConversion) -> URL? {
        guard let name = item.photoFilename, name == "\(item.id.uuidString).jpg" else { return nil }
        return directory.appendingPathComponent(name)
    }

    // Search results have different indices from the stored list.
    func remove(id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        remove(at: IndexSet(integer: index))
    }

    func remove(at offsets: IndexSet) {
        let valid = offsets.filter { items.indices.contains($0) }
        guard !valid.isEmpty, loadError == nil else { return }
        var next = items
        next.remove(atOffsets: IndexSet(valid))
        do {
            let deleted = try valid.map { index -> RemovedItem in
                let entry = items[index]
                var photo: Data?
                if let url = photoURL(for: entry) {
                    do { photo = try Data(contentsOf: url, options: .mappedIfSafe) }
                    catch let error as CocoaError where error.code == .fileReadNoSuchFile { }
                }
                return RemovedItem(entry: entry, nextID: items.dropFirst(index + 1).first?.id, photo: photo)
            }
            try JSONEncoder().encode(next).write(to: indexURL, options: [.atomic, .completeFileProtection])
            if let lastSavedID, deleted.contains(where: { $0.entry.id == lastSavedID }) { self.lastSavedID = nil }
            items = next; removed = deleted; canUndo = true; actionError = nil
            for item in deleted where item.photo != nil {
                if let url = photoURL(for: item.entry) {
                    do { try FileManager.default.removeItem(at: url) }
                    catch { actionError = "Conversion deleted. Its photo could not be removed from storage." }
                }
            }
        } catch { actionError = "Couldn’t delete. Your saved entries were kept. Try again." }
    }
    func undoDelete() {
        guard canUndo, loadError == nil else { return }
        var next = items
        var restoredFiles: [URL] = []
        do {
            for item in removed.reversed() where !next.contains(where: { $0.id == item.entry.id }) {
                if let photo = item.photo, let url = photoURL(for: item.entry) {
                    try photo.write(to: url, options: [.atomic, .completeFileProtection])
                    restoredFiles.append(url)
                }
                let index = item.nextID.flatMap { id in next.firstIndex { $0.id == id } } ?? next.endIndex
                next.insert(item.entry, at: index)
            }
            try JSONEncoder().encode(next).write(to: indexURL, options: [.atomic, .completeFileProtection])
            items = next; removed = []; canUndo = false; actionError = nil
        } catch {
            for url in restoredFiles { try? FileManager.default.removeItem(at: url) }
            actionError = "Couldn’t restore. Tap Undo to retry."
        }
    }

    func save(_ draft: SavedConversion, photo: Data?) throws {
        lastSavedID = nil
        guard loadError == nil else { throw CocoaError(.fileReadCorruptFile) }
        // A draft ID identifies one save action. Retrying it must neither append
        // another row nor overwrite the already committed reference photo.
        if items.contains(where: { $0.id == draft.id }) { lastSavedID = draft.id; return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var entry = draft
        entry.photoFilename = nil
        let photoURL = directory.appendingPathComponent("\(entry.id.uuidString).jpg")
        if let photo {
            try photo.write(to: photoURL, options: [.atomic, .completeFileProtection])
            entry.photoFilename = photoURL.lastPathComponent
        }
        let next = [entry] + items
        do {
            try JSONEncoder().encode(next).write(to: indexURL, options: [.atomic, .completeFileProtection])
            items = next
            removed.removeAll { $0.entry.id == entry.id }
            canUndo = !removed.isEmpty
            lastSavedID = entry.id
        } catch {
            if photo != nil { try? FileManager.default.removeItem(at: photoURL) }
            throw error
        }
    }
}
