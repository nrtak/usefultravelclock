import SwiftUI

struct SavedItemsView: View {
    @ObservedObject var saved: SavedConversions
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    var body: some View {
        let conversions = saved.items.filter { $0.matches(query) }
        return NavigationStack {
            List {
                if let error = saved.loadError ?? saved.actionError {
                    Text(error).foregroundStyle(.red)
                }
                if saved.canUndo {
                    Button("Undo conversion deletion", systemImage: "arrow.uturn.backward") { saved.undoDelete() }
                }
                if conversions.isEmpty && saved.loadError == nil {
                    if query.isEmpty {
                        ContentUnavailableView("Nothing saved yet", systemImage: "bookmark",
                            description: Text("Save a conversion to find it here."))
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
            }.searchable(text: $query, prompt: "Currency or note")
                .navigationTitle("Saved")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
