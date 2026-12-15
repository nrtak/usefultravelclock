import SwiftUI

// A draft stays in memory only. Its identity survives a mode switch, so saving
// an unchanged draft again cannot duplicate or overwrite a saved record.
struct TranslationDraft {
    private(set) var id = UUID()
    var input = "" { didSet { if input != oldValue { id = UUID() } } }
    var output = "" { didSet { if output != oldValue { id = UUID() } } }
    var note = "" { didSet { if note != oldValue { id = UUID() } } }
    var image: Data? { didSet { if image != oldValue { id = UUID() } } }

    var canSave: Bool {
        image != nil || !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct TranslationDrafts {
    var current = TranslationDraft()
    private var typed: TranslationDraft?

    mutating func beginCapture(fromText: Bool) {
        if fromText && (!current.input.isEmpty || !current.output.isEmpty || !current.note.isEmpty) {
            typed = current
        }
        current = TranslationDraft()
    }

    mutating func returnToText() {
        if let typed { current = typed }
        else { current.image = nil } // Keep recognized text available for editing.
        typed = nil
    }

    mutating func changeLanguages() {
        current.output = ""
        typed?.output = ""
    }
}

struct TranslationRecord: Codable, Identifiable {
    var id = UUID()
    var text: String
    var note: String
    var image: Data?
    var title: String? = nil
    var displayTitle: String {
        if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return title }
        return text.isEmpty ? "Saved image" : text
    }
    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty || [title ?? "", text, note].contains { $0.localizedStandardContains(query) }
    }
}

enum TripSaveError {
    static func message(_ error: Error) -> String {
        let failure = error as NSError
        if failure.domain == NSCocoaErrorDomain && failure.code == CocoaError.fileWriteOutOfSpace.rawValue {
            return "Your iPhone does not have enough free storage. Free space in iPhone Settings, then return here and retry."
        }
        if let underlying = failure.userInfo[NSUnderlyingErrorKey] as? Error {
            let nested = underlying as NSError
            if nested.domain == NSPOSIXErrorDomain && nested.code == 28 {
                return "Your iPhone does not have enough free storage. Free space in iPhone Settings, then return here and retry."
            }
        }
        return failure.localizedDescription
    }
}

@MainActor final class TranslationStore: ObservableObject {
    @Published private(set) var translations: [TranslationRecord] = []
    @Published var error: String?
    @Published private(set) var loadError: String?
    private var deletedTranslation: (record: TranslationRecord, index: Int)?
    @Published private(set) var canUndoTranslationDeletion = false
    private let directory: URL
    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("TripNotes")
        loadTranslations()
    }

    func retryLoading() {
        if loadError != nil { loadTranslations() }
    }

    private func loadTranslations() {
        let file = directory.appendingPathComponent("translations.json")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            do {
                let data = try Data(contentsOf: file)
                translations = try JSONDecoder().decode([TranslationRecord].self, from: data)
            } catch let readError as CocoaError where readError.code == .fileReadNoSuchFile {
                translations = []
            }
            loadError = nil
            error = nil
        } catch {
            loadError = "Your saved translations could not be opened. " + TripSaveError.message(error)
        }
    }
    func saveTranslation(_ entry: TranslationRecord) -> Bool {
        guard loadError == nil else { error = "Open Saved and tap Retry before saving."; return false }
        do {
            var next = translations
            if let index = next.firstIndex(where: { $0.id == entry.id }) { next[index] = entry } else { next.insert(entry, at: 0) }
            try JSONEncoder().encode(next).write(to: directory.appendingPathComponent("translations.json"), options: [.atomic, .completeFileProtection])
            translations = next
            if deletedTranslation?.record.id == entry.id {
                deletedTranslation = nil
                canUndoTranslationDeletion = false
            }
            error = nil
            return true
        } catch { self.error = TripSaveError.message(error); return false }
    }
    @discardableResult
    func deleteTranslation(_ id: UUID) -> Bool {
        guard loadError == nil, let index = translations.firstIndex(where: { $0.id == id }) else { return false }
        let entry = translations[index]
        var next = translations; next.remove(at: index)
        do {
            try JSONEncoder().encode(next).write(to: directory.appendingPathComponent("translations.json"), options: [.atomic, .completeFileProtection])
            translations = next; deletedTranslation = (entry, index); canUndoTranslationDeletion = true; error = nil
            return true
        } catch { self.error = TripSaveError.message(error); return false }
    }
    @discardableResult
    func undoTranslationDeletion() -> Bool {
        guard loadError == nil, let deletedTranslation else { return false }
        var next = translations
        guard !next.contains(where: { $0.id == deletedTranslation.record.id }) else { return false }
        next.insert(deletedTranslation.record, at: min(deletedTranslation.index, next.count))
        do {
            try JSONEncoder().encode(next).write(to: directory.appendingPathComponent("translations.json"), options: [.atomic, .completeFileProtection])
            translations = next; self.deletedTranslation = nil; canUndoTranslationDeletion = false; error = nil
            return true
        } catch { self.error = TripSaveError.message(error); return false }
    }
}
