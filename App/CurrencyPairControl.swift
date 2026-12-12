import SwiftUI

/// Shared searchable currency selection for photo prices and item totals.
struct CurrencyPairControl: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject var store: ConverterStore
    var onPickerVisibilityChange: (Bool) -> Void = { _ in }
    @State private var selection: Side?
    private enum Side: String, Identifiable {
        case source, target
        var id: String { rawValue }
    }
    var body: some View {
        (typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))) {
            currencyButton("From", code: store.source, side: .source)
            Button {
                store.swap()
            } label: { Image(systemName: typeSize >= .xxLarge ? "arrow.up.arrow.down" : "arrow.left.arrow.right").frame(width: 44, height: 44) }
                .buttonStyle(.borderless).accessibilityLabel("Swap currencies")
            currencyButton("To", code: store.target, side: .target)
        }
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: selection) { _, side in onPickerVisibilityChange(side != nil) }
        .sheet(item: $selection) { side in
            CurrencyPicker(selectedCode: side == .source ? store.source : store.target, title: side == .source ? "Convert from" : "Convert to") { code in
                if side == .source { store.source = code } else { store.target = code }
                selection = nil
            }
        }
    }
    private func currencyButton(_ label: String, code: String, side: Side) -> some View {
        let currency = Currency.named(code)
        return Button { selection = side } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack { Text(label).font(.subheadline).foregroundStyle(.secondary); Spacer(); Image(systemName: "magnifyingglass").font(.subheadline) }
                Text("\(currency.symbol) \(code)").font(.headline)
                Text(currency.countryLabel).font(.subheadline).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).padding(8)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain).accessibilityLabel("\(label): \(currency.name), \(currency.countryLabel). Change currency")
    }
}
