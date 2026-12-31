import SwiftUI

// A preview exchanges two visible positions without writing the user's saved order.
struct WorldCityPreview {
    let destination: City?
    let others: [City]
    let previewing: Bool

    init(destination: City?, others: [City], selectedID: String?) {
        guard let destination, let selectedID, let index = others.firstIndex(where: { $0.id == selectedID }) else {
            self.destination = destination
            self.others = others
            previewing = false
            return
        }
        self.destination = others[index]
        var rows = others
        rows[index] = destination
        self.others = rows
        previewing = true
    }
}

enum HomeSection: String, CaseIterable, Identifiable {
    case clocks, cities
    var id: Self { self }
    static let defaults = "clocks,cities"
    var title: String { self == .clocks ? "Home & destination" : "Other cities" }
    var symbol: String { self == .clocks ? "clock" : "globe" }

    static func decode(_ saved: String) -> [Self] {
        var seen = Set<Self>()
        let items = saved.split(separator: ",").compactMap { Self(rawValue: String($0)) }
            .filter { seen.insert($0).inserted }
        return items.isEmpty && !saved.isEmpty ? allCases : items
    }
    static func encode(_ sections: [Self]) -> String {
        sections.map(\.rawValue).joined(separator: ",")
    }
}

struct HomeCustomizationView: View {
    @Binding var savedSections: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        NavigationStack {
            HomeLayoutList(savedSections: $savedSections)
            .scrollContentBackground(.hidden)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { TripNavigationButton(title: "Done") { dismiss() } }.tripToolbarBackground()
            }
        }
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .modifier(HomeCustomizationSurface(reduceTransparency: reduceTransparency))
    }
}

struct HomeLayoutList: View {
    @Binding var savedSections: String
    private var sections: [HomeSection] { HomeSection.decode(savedSections) }

    var body: some View {
        List {
            Section("Shown in Clocks") {
                ForEach(sections) { section in
                    Label(section.title, systemImage: section.symbol)
                }
                .onMove { from, to in
                    var items = sections
                    items.move(fromOffsets: from, toOffset: to)
                    savedSections = HomeSection.encode(items)
                }
                .onDelete { offsets in
                    var items = sections
                    items.remove(atOffsets: offsets)
                    savedSections = HomeSection.encode(items)
                }
            }
            let hidden = HomeSection.allCases.filter { !sections.contains($0) }
            if !hidden.isEmpty {
                Section("Add to Clocks") {
                    ForEach(hidden) { section in
                        Button { savedSections = HomeSection.encode(sections + [section]) } label: {
                            Label(section.title, systemImage: "plus.circle")
                        }
                    }
                }
            }
        }
        .navigationTitle("Clock layout").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) { EditButton() } }
    }
}

private struct HomeCustomizationSurface: ViewModifier {
    let reduceTransparency: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if reduceTransparency {
            content.presentationBackground(Color(.systemBackground))
        } else {
            // Frost the layout underneath so its text cannot compete with this menu.
            content.presentationBackground(.regularMaterial)
        }
    }
}
