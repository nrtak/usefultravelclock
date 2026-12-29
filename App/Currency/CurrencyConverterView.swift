import SwiftUI
import UIKit

private enum PickerSide: String, Identifiable { case source, target; var id: String { rawValue } }

enum CurrencyMode: String, CaseIterable {
    case convert = "Convert", prices = "Add prices", scan = "Scan"
}

struct CurrencyConverterView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var store: ConverterStore
    @ObservedObject var saved: SavedConversions
    let active: Bool
    let openSaved: () -> Void
    @State private var mode: CurrencyMode = .convert
    @State private var picker: PickerSide?
    @State private var draft: SavedConversion?
    @State private var copiedAmount = false
    @AppStorage("trip-currency-color") private var boxColor = "F3F3F3"
    @FocusState private var editingSide: AmountSide?
    private var editing: Bool { editingSide != nil }

    var body: some View {
        VStack(spacing: 0) {
            modeBar.padding(.horizontal, 12).padding(.top, 8)
            switch mode {
            case .convert:
                converter
            case .prices:
                ItemConversionView(store: store, active: active) { mode = .convert }
            case .scan:
                PriceImageView(store: store, savedPrices: saved, active: active, openSaved: openSaved)
            }
        }
        .background(Color(.systemGroupedBackground))
        .onChange(of: active) { _, visible in if !visible { editingSide = nil } }
        .sheet(item: $picker) { side in CurrencyPicker(selectedCode: side == .source ? store.source : store.target, title: side == .source ? "Convert from" : "Convert to", select: { code in
            if side == .source { store.source = code } else { store.target = code }; picker = nil
        }) }
        .sheet(item: $draft) { entry in SaveConversionView(draft: entry, saved: saved) }
        .task(id: active) { if active { await store.refresh() } }
        .onChange(of: store.source + "/" + store.target) { _, _ in
            if active, store.source != store.target, store.snapshot?.needsRefresh(from: store.source, to: store.target) != false {
                Task { await store.refresh() }
            }
        }
        .onChange(of: store.amount) { _, _ in copiedAmount = false }
        .onChange(of: store.target) { _, _ in copiedAmount = false }
        .onChange(of: store.source) { _, _ in copiedAmount = false }
        .task(id: copiedAmount) {
            if copiedAmount {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if !Task.isCancelled { copiedAmount = false }
            }
        }
    }

    private var modeBar: some View {
        TripModeBar(modes: CurrencyMode.allCases, selection: mode) { next in
            editingSide = nil
            mode = next
        }
    }

    private var converter: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 4) {
                        amountCard(source: true)
                        HStack(spacing: 0) {
                            Rectangle().fill(Color(.separator)).frame(height: 0.5)
                            Button {
                                editingSide = nil
                                store.swap()
                            } label: {
                                Image(systemName: "arrow.up.arrow.down")
                                    .frame(width: 44, height: 44)
                                    .background(Color.sapphire.opacity(0.09), in: Circle())
                            }.accessibilityLabel("Swap currencies")
                        }
                        amountCard(source: false)
                    }.padding(16)
                        .background {
                            RoundedRectangle(cornerRadius: 22).fill(Color(.secondarySystemGroupedBackground))
                                .overlay(RoundedRectangle(cornerRadius: 22)
                                    .fill(Color(hex: boxColor).opacity(scheme == .dark ? 0.08 : 0.32)))
                        }
                    rateDetails
                    if !editing {
                        SavedConversionNotice(saved: saved, openSaved: openSaved)
                        Spacer(minLength: 0)
                        Text("Rates by Frankfurter · Bank rates may differ.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button { draft = store.savedDraft() } label: {
                            Label("Save conversion", systemImage: "bookmark")
                                .frame(maxWidth: .infinity, minHeight: 32)
                        }.tripButtonStyle(primary: true)
                            .disabled(store.savedDraft() == nil || saved.loadError != nil)
                    }
                }
                .frame(minHeight: max(0, geometry.size.height - 24), alignment: .top)
                .padding(12)
            }.scrollDismissesKeyboard(.interactively).scrollBounceBehavior(.basedOnSize)
        }
        .toolbar {
            if editing {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { editingSide = nil }
                }
            }
        }
    }

    private func amountCard(source: Bool) -> some View {
        let code = source ? store.source : store.target
        return VStack(alignment: .leading, spacing: 6) {
            currencyButton(code, side: source ? .source : .target)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Currency.named(code).symbol)
                    .font(.title2.weight(.medium)).foregroundStyle(.secondary)
                    .fixedSize().accessibilityHidden(true)
                TextField("Amount", text: Binding(
                    get: { store.fieldText(for: source ? .source : .target,
                                           focused: editingSide == (source ? .source : .target)) },
                    set: { store.edit($0, side: source ? .source : .target) }
                ))
                .font(.largeTitle.weight(source ? .medium : .semibold))
                .foregroundStyle(source ? Color.primary : Color.sapphire)
                .minimumScaleFactor(0.65)
                .monospacedDigit().keyboardType(.decimalPad)
                .focused($editingSide, equals: source ? .source : .target)
                .accessibilityLabel("\(source ? "From" : "To") amount in \(Currency.named(code).name)")
                if !source {
                    Button {
                        guard let text = store.copyableTarget else { return }
                        UIPasteboard.general.string = text
                        copiedAmount = true
                    } label: {
                        Image(systemName: copiedAmount ? "checkmark" : "doc.on.doc")
                            .font(.subheadline).foregroundStyle(Color.sapphire).frame(width: 44, height: 44)
                    }.buttonStyle(.plain).disabled(store.value(for: code) == nil)
                        .accessibilityLabel(copiedAmount ? "Amount copied" : "Copy converted amount")
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    private var rateDetails: some View {
        let quote = store.snapshot?.unitRate(from: store.source, to: store.target)
        return VStack(alignment: .leading, spacing: 4) {
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 6))) {
                Text(quote ?? store.rateDetail)
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    Button("Clear") { store.edit("", side: editingSide ?? store.inputSide) }
                        .frame(minHeight: 44).accessibilityLabel("Clear amount")
                    if store.source != store.target {
                        Button { Task { await store.refresh(force: true) } } label: {
                            Group {
                                if store.isLoading { ProgressView() }
                                else { Image(systemName: "arrow.clockwise") }
                            }.frame(width: 44, height: 44)
                        }.disabled(store.isLoading).accessibilityLabel("Refresh rates")
                    }
                }.font(.subheadline)
            }
            if !store.amount.isEmpty && Amount.parse(store.amount) == nil {
                Text("Check the amount and decimal separator.").foregroundStyle(.red)
            }
            if quote != nil {
                TripRefreshStamp(success: store.lastManualRefresh, detail: store.rateDetail, checked: store.rateCheckStamp)
                    .accessibilityHint(store.lastChecked ?? "")
            }
            TripRateStatus(store: store)
        }.font(.footnote).foregroundStyle(.secondary).padding(.top, 4)
    }

    private func currencyButton(_ code: String, side: PickerSide) -> some View {
        Button { editingSide = nil; picker = side } label: {
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 12))) {
                HStack(spacing: 5) {
                    Text(code).font(.headline)
                    Image(systemName: "chevron.down").font(.caption.bold()).foregroundStyle(Color.sapphire)
                }.fixedSize()
                Text(Currency.named(code).name).font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                    .frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .leading : .trailing)
            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("\(side == .source ? "From" : "To"): \(Currency.named(code).name), \(Currency.named(code).countryLabel). Change currency")
    }
}

struct CurrencyPicker: View {
    let selectedCode: String
    let title: String
    let select: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    var body: some View {
        let results = Currency.searchResults(for: query)
        NavigationStack {
            List {
                ForEach(results) { currency in
                    Button { select(currency.code) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(currency.name).font(.headline)
                                Text("\(currency.code) · \(currency.countryLabel(matching: query))")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if currency.code == selectedCode {
                                Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true)
                            }
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityAddTraits(currency.code == selectedCode ? .isSelected : [])
                }
                if results.isEmpty { ContentUnavailableView.search(text: query) }
            }.scrollDismissesKeyboard(.interactively)
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Country, currency or code")
                .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { TripNavigationButton(title: "Done") { dismiss() } }.tripToolbarBackground() }
        }
    }
}
