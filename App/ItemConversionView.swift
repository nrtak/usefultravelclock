import SwiftUI

struct ItemPrice: Identifiable {
    let id = UUID()
    var text = ""
    var subtract = false
}

extension ConverterStore {
    func updatePrice(_ price: ItemPrice) {
        guard let index = multiplePriceItems.firstIndex(where: { $0.id == price.id }) else { return }
        multiplePriceItems[index] = price
    }

    func removePrices(at offsets: IndexSet) -> Set<UUID> {
        let removed = Set<UUID>(offsets.compactMap { multiplePriceItems.indices.contains($0) ? multiplePriceItems[$0].id : nil })
        guard !removed.isEmpty else { return [] }
        let remaining = multiplePriceItems.filter { !removed.contains($0.id) }
        multiplePriceItems = remaining.isEmpty ? [ItemPrice()] : remaining
        return removed
    }
}

struct ItemConversionView: View {
    @ObservedObject var store: ConverterStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var focusedPrice: UUID?
    @State private var confirmClear = false
    @State private var newPriceToFocus: UUID?
    @State private var didFocusOnOpen = false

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
                    ForEach(items) { item in
                        priceRow(binding(for: item)).id(item.id)
                            .onAppear {
                                if newPriceToFocus == item.id {
                                    focusedPrice = item.id
                                    newPriceToFocus = nil
                                }
                            }
                    }
                    .onDelete { offsets in
                        let removed = store.removePrices(at: offsets)
                        if let focusedPrice, removed.contains(focusedPrice) { self.focusedPrice = nil }
                        if let newPriceToFocus, removed.contains(newPriceToFocus) { self.newPriceToFocus = nil }
                    }
                    Button("Add price", systemImage: "plus") { appendPrice() }
                        .frame(minHeight: 44)
                } header: { Text("Prices · " + store.source) }
                if focusedPrice == nil {
                    Section { summary }
                }
            }
            .listStyle(.insetGrouped)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: newPriceToFocus) { _, id in
                if let id { proxy.scrollTo(id, anchor: .center) }
            }
            .onChange(of: focusedPrice) { _, id in
                if let id { proxy.scrollTo(id, anchor: .center) }
            }
            .task {
                guard !didFocusOnOpen else { return }
                didFocusOnOpen = true
                await Task.yield()
                if !Task.isCancelled && !hasEntry { focusedPrice = items.first?.id }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if focusedPrice != nil {
                HStack {
                    Text("Total · " + store.target).font(.subheadline)
                    Spacer(minLength: 6)
                    Text(convertedTotal).font(.headline).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
                .accessibilityElement(children: .combine)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.regularMaterial)
            }
        }
        .navigationTitle("Add prices")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if items.count > 1 || hasEntry || items.first?.subtract == true {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear", role: .destructive) {
                        focusedPrice = nil
                        confirmClear = true
                    }.accessibilityLabel("Clear all prices")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Close") { dismiss() }
            }.tripToolbarBackground()
            if focusedPrice != nil {
                ToolbarItemGroup(placement: .keyboard) {
                    Button("Next") { focusNextPrice() }
                    Spacer()
                    if typeSize < .xxLarge {
                        Button("Use total") { useTotal() }.disabled(usableTotal == nil)
                        Spacer()
                    }
                    Button("Done") { focusedPrice = nil }
                }
            }
        }
        .confirmationDialog("Clear all prices?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear all", role: .destructive) { store.multiplePriceItems = [ItemPrice()] }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func appendPrice() {
        let price = ItemPrice()
        newPriceToFocus = price.id
        store.multiplePriceItems.append(price)
    }

    private func focusNextPrice() {
        guard let index = items.firstIndex(where: { $0.id == focusedPrice }) else { return }
        if items.indices.contains(index + 1) {
            focusedPrice = items[index + 1].id
        } else {
            appendPrice()
        }
    }

    private var convertedTotal: String {
        let value = hasEntry ? total.flatMap(converted) : Decimal.zero
        return value.map { Amount.format($0, currency: .named(store.target)) } ?? "—"
    }

    // A text field can deliver its last edit while a deletion animation is running.
    // Resolve its row by identity so the edit never lands on its former neighbor.
    private func binding(for price: ItemPrice) -> Binding<ItemPrice> {
        Binding(get: { items.first(where: { $0.id == price.id }) ?? price },
                set: { store.updatePrice($0) })
    }

    private func priceRow(_ item: Binding<ItemPrice>) -> some View {
        let price = item.wrappedValue
        let invalid = !price.text.isEmpty && Amount.parse(price.text) == nil
        return VStack(alignment: .leading, spacing: 4) {
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 12))) {
                Picker("Operation", selection: item.subtract) {
                    Image(systemName: "plus").accessibilityLabel("Add").tag(false)
                    Image(systemName: "minus").accessibilityLabel("Subtract").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 108)
                .accessibilityValue(price.subtract ? "Subtract" : "Add")
                TextField("0", text: Binding(
                    get: {
                        let text = item.wrappedValue.text
                        return focusedPrice == price.id ? text : Amount.groupedInput(text)
                    },
                    set: { item.wrappedValue.text = Amount.editableInput($0) }
                ))
                .font(.title3.monospacedDigit()).keyboardType(.decimalPad)
                .focused($focusedPrice, equals: price.id)
                .submitLabel(.next)
                .onSubmit { focusNextPrice() }
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                .frame(minHeight: 44)
                .accessibilityLabel("\(price.subtract ? "Subtraction" : "Price") in \(store.source)")
            }
            if invalid { Text("Check this amount.").font(.footnote).foregroundStyle(.red) }
        }
    }

    private var usableTotal: String? {
        hasEntry ? total.flatMap { ItemAmounts.converterInput($0) } : nil
    }

    private func useTotal() {
        guard let amount = usableTotal else { return }
        store.edit(amount, side: .source)
        dismiss()
    }

    private var summary: some View {
        let sum = total
        let usable = usableTotal
        return VStack(alignment: .leading, spacing: 12) {
            LabeledContent("Total · " + store.source) {
                Text(sum.map { Amount.format($0, currency: .named(store.source)) } ?? "—").monospacedDigit()
            }
            Divider()
            Text("Converted total · " + store.target).font(.subheadline).foregroundStyle(.secondary)
            Text(convertedTotal)
                .font(.system(.largeTitle, design: .rounded).weight(.semibold)).monospacedDigit()
            if let sum, sum < 0 {
                Text("Subtractions exceed the prices.").font(.footnote)
            } else if hasEntry && sum != nil && usable == nil {
                Text("This total is too large to use in the converter.").font(.footnote)
            } else if hasEntry && sum != nil {
                Text(store.rateDetail).font(.footnote).foregroundStyle(.secondary)
                TripRateStatus(store: store).font(.footnote).foregroundStyle(.secondary)
            }
            Button(action: useTotal) {
                Text("Use total").frame(maxWidth: .infinity, minHeight: 32)
            }.tripButtonStyle(primary: true).disabled(usable == nil)
        }.padding(.vertical, 6)
    }
}
