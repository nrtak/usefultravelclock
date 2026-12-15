import SwiftUI

struct SavedItemsView: View {
    @ObservedObject var saved: SavedConversions
    @EnvironmentObject private var trip: TranslationStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var deleting: TranslationRecord?
    var body: some View {
        let conversions = saved.items.filter { $0.matches(query) }
        let translations = trip.translations.filter { $0.matches(query) }
        return NavigationStack {
            List {
                if let error = saved.loadError ?? saved.actionError {
                    Text(error).foregroundStyle(.red)
                }
                if let error = trip.loadError {
                    Section("Saved translations unavailable") {
                        Text(error)
                        Button("Retry") { trip.retryLoading() }
                    }
                }
                if saved.canUndo || trip.canUndoTranslationDeletion {
                    Section {
                        if saved.canUndo {
                            Button("Undo conversion deletion", systemImage: "arrow.uturn.backward") { saved.undoDelete() }
                        }
                        if trip.canUndoTranslationDeletion {
                            Button("Undo translation deletion", systemImage: "arrow.uturn.backward") { trip.undoTranslationDeletion() }
                        }
                    }
                }
                if conversions.isEmpty && translations.isEmpty && saved.loadError == nil && trip.loadError == nil {
                    if query.isEmpty {
                        ContentUnavailableView("Nothing saved yet", systemImage: "bookmark",
                            description: Text("Save a conversion or translation to find it here."))
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
                if !conversions.isEmpty {
                    Section("Currency") {
                        ForEach(conversions) { item in
                            SavedConversionRow(item: item, photoURL: saved.photoURL(for: item))
                                .swipeActions {
                                    Button("Delete", role: .destructive) { saved.remove(id: item.id) }
                                }
                        }
                    }
                }
                if !translations.isEmpty {
                    Section("Translations") {
                        ForEach(translations) { record in
                            NavigationLink { SavedTranslationEditor(record: record) } label: {
                                HStack {
                                    if let data = record.image { TripPhotoThumbnail(id: "translation-" + record.id.uuidString, data: data).accessibilityHidden(true) }
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(record.displayTitle).font(.headline).lineLimit(2)
                                        if !record.note.isEmpty { Text(record.note).font(.subheadline).foregroundStyle(.secondary).lineLimit(2) }
                                    }
                                }.accessibilityElement(children: .combine)
                            }.swipeActions { Button("Delete", role: .destructive) { deleting = record } }
                            .accessibilityAction(named: "Delete translation") { deleting = record }
                        }
                    }
                }
            }.searchable(text: $query, prompt: "Currency, translation or note")
                .navigationTitle("Saved")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .confirmationDialog("Delete this saved translation?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { record in
                    Button("Delete translation", role: .destructive) { trip.deleteTranslation(record.id) }
                } message: { _ in Text("Undo restores the most recent deletion while the app remains open.") }
                .alert("Couldn’t save changes", isPresented: Binding(get: { trip.error != nil }, set: { if !$0 { trip.error = nil } })) { Button("OK") { trip.error = nil } } message: { Text(trip.error ?? "") }
        }
    }
}
