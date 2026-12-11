import SwiftUI

struct ItemPrice: Identifiable {
    let id = UUID()
    var text = ""
    var subtract = false
}

struct ItemConversionView: View {
    @ObservedObject var store: ConverterStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var focusedPrice: UUID?
    @State private var confirmClear = false
    @State private var newPriceToFocus: UUID?

    private var items: [ItemPrice] { store.multiplePriceItems }
    private var hasEntry: Bool { items.contains { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
    private var total: Decimal? {
        ItemAmounts.total(items.map(\.text), subtracting: Set(items.indices.filter { items[$0].subtract }))
    }
    private func converted(_ total: Decimal) -> Decimal? {
        if store.source == store.target { return total }
        return store.snapshot?.multiplier(from: store.source, to: store.target).map { total * $0 }
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    CurrencyPairControl(store: store) { showing in
                        if showing { focusedPrice = nil }
                    }
                }
                Section {
                    ForEach($store.multiplePriceItems) { $item in
                        priceRow($item).id(item.id)
                            .onAppear {
                                if newPriceToFocus == item.id {
                                    focusedPrice = item.id
                                    newPriceToFocus = nil
                                }
                            }
                    }
                    .onDelete { offsets in
                        if let focusedPrice, offsets.contains(where: { items[$0].id == focusedPrice }) {
                            self.focusedPrice = nil
                        }
                        store.multiplePriceItems.remove(atOffsets: offsets)
                        if items.isEmpty { store.multiplePriceItems = [ItemPrice()] }
                    }
                    Button("Add price", systemImage: "plus") {
                        let price = ItemPrice()
                        newPriceToFocus = price.id
                        store.multiplePriceItems.append(price)
                    }.frame(minHeight: 44)
                } header: { Text("Prices · " + store.source) }
                Section {
                    summary
                }
            }
            .listStyle(.insetGrouped)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: newPriceToFocus) { _, id in
                if let id { proxy.scrollTo(id, anchor: .center) }
            }
        }
        .navigationTitle("Add multiple prices")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                if focusedPrice != nil {
                    Button("Done") { focusedPrice = nil }.accessibilityHint("Hides the keyboard")
                } else {
                    Button("Close") { dismiss() }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Clear all prices", systemImage: "trash", role: .destructive) {
                        focusedPrice = nil
                        confirmClear = true
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("Price options")
                .disabled(items.count == 1 && items[0].text.isEmpty && !items[0].subtract)
            }
        }
        .confirmationDialog("Clear all prices?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear all", role: .destructive) { store.multiplePriceItems = [ItemPrice()] }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func priceRow(_ item: Binding<ItemPrice>) -> some View {
        let price = item.wrappedValue
        let invalid = !price.text.isEmpty && Amount.parse(price.text) == nil
        return VStack(alignment: .leading, spacing: 4) {
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 12))) {
                Button { item.wrappedValue.subtract.toggle() } label: {
                    Label(price.subtract ? "Subtract" : "Add", systemImage: price.subtract ? "minus.circle" : "plus.circle")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(price.subtract ? Color.orange : Color.accentColor)
                        .frame(minHeight: 44)
                }.buttonStyle(.borderless)
                    .accessibilityHint(price.subtract ? "Switch to adding this price" : "Switch to subtracting this price")
                TextField("0", text: Binding(
                    get: {
                        let text = item.wrappedValue.text
                        return focusedPrice == price.id ? text : Amount.groupedInput(text)
                    },
                    set: { item.wrappedValue.text = Amount.editableInput($0) }
                ))
                .font(.title3.monospacedDigit()).keyboardType(.decimalPad)
                .focused($focusedPrice, equals: price.id)
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                .frame(minHeight: 44)
                .accessibilityLabel("\(price.subtract ? "Subtraction" : "Price") in \(store.source)")
            }
            if invalid { Text("Check this amount.").font(.footnote).foregroundStyle(.red) }
        }
    }

    private var summary: some View {
        let sum = hasEntry ? total : nil
        let result = sum.flatMap(converted)
        let usable = sum.flatMap { ItemAmounts.converterInput($0) }
        return VStack(alignment: .leading, spacing: 12) {
            LabeledContent("Total · " + store.source) {
                Text(sum.map { Amount.format($0, currency: .named(store.source)) } ?? "—").monospacedDigit()
            }
            Divider()
            Text("Converted total · " + store.target).font(.subheadline).foregroundStyle(.secondary)
            Text(result.map { Amount.format($0, currency: .named(store.target)) } ?? "—")
                .font(.system(.largeTitle, design: .rounded).weight(.semibold)).monospacedDigit()
            if let sum, sum < 0 {
                Text("Subtractions exceed the prices.").font(.footnote)
            } else if sum != nil && usable == nil {
                Text("This total is too large to use in the converter.").font(.footnote)
            } else if hasEntry && sum != nil {
                Text(store.rateDetail).font(.footnote).foregroundStyle(.secondary)
                TripRateStatus(store: store).font(.footnote).foregroundStyle(.secondary)
            }
            Button {
                guard let usable else { return }
                store.edit(usable, side: .source)
                dismiss()
            } label: {
                Text("Use total").frame(maxWidth: .infinity, minHeight: 32)
            }.tripButtonStyle(primary: true).disabled(usable == nil)
        }.padding(.vertical, 6)
    }
}
