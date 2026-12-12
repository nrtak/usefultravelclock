import SwiftUI
import UIKit

private enum PickerSide: String, Identifiable { case source, target; var id: String { rawValue } }

struct CurrencyConverterView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var store: ConverterStore
    @ObservedObject var saved: SavedConversions
    var onBack: (() -> Void)? = nil
    var onSettings: (() -> Void)? = nil
    @Environment(\.scenePhase) private var scenePhase
    @State private var picker: PickerSide?
    @State private var draft: SavedConversion?
    @State private var showsSaved = false
    @State private var showsItems = false
    @State private var showsPhotoPrices = false
    @State private var copiedAmount = false
    @AppStorage("trip-currency-color") private var boxColor = "F3F3F3"
    @FocusState private var editingSide: AmountSide?
    private var editing: Bool { editingSide != nil }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 14) {
                        VStack(spacing: 4) {
                            amountCard(source: true)
                            Button {
                                editingSide = nil
                                store.swap()
                            } label: {
                                Label("Swap", systemImage: "arrow.up.arrow.down")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(minHeight: 44).padding(.horizontal, 10)
                                    .contentShape(Rectangle())
                            }.accessibilityLabel("Swap currencies")
                            amountCard(source: false)
                            rateDetails
                        }.tripPanel().id("amounts")

                        if !editing {
                            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))) {
                                featureTile("Add prices", detail: "Convert their total.", icon: "list.bullet.rectangle") { showsItems = true }
                                featureTile("Scan prices", detail: "Use the camera or a photo.", icon: "camera.viewfinder") { showsPhotoPrices = true }
                            }
                            .frame(minHeight: typeSize.isAccessibilitySize ? nil : min(132, geometry.size.height * 0.19))
                            .fixedSize(horizontal: false, vertical: true)
                            saveButtons
                            SavedConversionNotice(saved: saved) { showsSaved = true }
                            Text("Rates by Frankfurter · Bank rates may differ.")
                                .font(.footnote).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity).multilineTextAlignment(.center)
                        }
                    }
                    .padding(12)
                }.scrollDismissesKeyboard(.interactively).scrollBounceBehavior(.basedOnSize)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Currency")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let onBack, !editing {
                    ToolbarItem(placement: .topBarTrailing) {
                        TripNavigationButton(title: "Done") { editingSide = nil; onBack() }
                    }.tripToolbarBackground()
                }
                if let onSettings {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { editingSide = nil; onSettings() } label: { Image(systemName: "gearshape") }
                            .tripToolbarButtonStyle().accessibilityLabel("Settings")
                    }
                }
                if editing {
                    ToolbarItem(placement: .topBarLeading) {
                        TripNavigationButton(title: "Done") { editingSide = nil }
                    }.tripToolbarBackground()
                }
                if editing {
                    ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { editingSide = nil } }
                }
            }
            .sheet(item: $picker) { side in CurrencyPicker(selectedCode: side == .source ? store.source : store.target, title: side == .source ? "Convert from" : "Convert to", select: { code in
                if side == .source { store.source = code } else { store.target = code }; picker = nil
            }) }
            .sheet(isPresented: $showsItems) { NavigationStack { ItemConversionView(store: store) } }
            .sheet(isPresented: $showsPhotoPrices) { NavigationStack { PriceImageView(store: store, savedPrices: saved).toolbar { ToolbarItem(placement: .confirmationAction) { TripNavigationButton(title: "Done") { showsPhotoPrices = false }  }.tripToolbarBackground() } } }
            .sheet(item: $draft) { entry in SaveConversionView(draft: entry, saved: saved) }
            .sheet(isPresented: $showsSaved) { SavedConversionsView(saved: saved) }
            .task { await store.refresh() }
            .onChange(of: store.source + "/" + store.target) { _, _ in
                if store.source != store.target, store.snapshot?.multiplier(from: store.source, to: store.target) == nil {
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
            .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await store.refresh() } } }
        }
    }

    private func featureTile(_ title: String, detail: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                TripFeatureIcon(symbol: icon, color: icon == "camera.viewfinder" ? .indigo : .sapphire, size: 40)
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.9)
            }.padding(12).frame(maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize ? 80 : 112, maxHeight: .infinity)
                .background { TripCardBackground(accent: icon == "camera.viewfinder" ? .indigo : .sapphire, cornerRadius: 16) }
        }.buttonStyle(.plain).frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHint(Text(detail))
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
                .font(.title.weight(source ? .medium : .semibold))
                .monospacedDigit().keyboardType(.decimalPad)
                .focused($editingSide, equals: source ? .source : .target)
                .accessibilityLabel("\(source ? "From" : "To") amount in \(Currency.named(code).name)")
                if !source {
                    Button {
                        UIPasteboard.general.string = Currency.named(code).symbol + " " + store.result(for: code) + " " + code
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
        .padding(12)
        .background(scheme == .dark ? Color(hex: boxColor).opacity(0.11) : Color(hex: boxColor),
                    in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12)
            .stroke(Color.secondary.opacity(0.12), lineWidth: 1))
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

    private var saveButtons: some View {
        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))) {
            Button { draft = store.savedDraft() } label: {
                Label("Save conversion", systemImage: "bookmark")
                    .frame(maxWidth: .infinity, minHeight: 32)
            }.tripButtonStyle(primary: true)
                .disabled(store.savedDraft() == nil || saved.loadError != nil)
            Button { showsSaved = true } label: {
                Text("Saved (\(saved.items.count))").frame(minHeight: 32)
            }.tripButtonStyle()
        }.font(.subheadline)
    }

    private var favorites: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Favorites").font(.subheadline.weight(.semibold))
                Spacer()
                Button { picker = .target } label: {
                    Label("Search", systemImage: "magnifyingglass")
                }.font(.subheadline).frame(minHeight: 44)
            }
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(store.favorites, id: \.self) { code in
                        Button { store.target = code } label: {
                            VStack(alignment: .leading, spacing: 2) {
                              HStack(spacing: 4) {
                                Text(code).font(.subheadline.weight(.semibold))
                                Spacer(minLength: 0)
                                Text("\(Currency.named(code).symbol) \(store.result(for: code))")
                                    .font(.subheadline.weight(.medium)).monospacedDigit()
                                    .lineLimit(1).minimumScaleFactor(0.9)
                              }
                                Text(Currency.named(code).countryLabel).font(.footnote)
                                    .foregroundStyle(.secondary).lineLimit(1)
                            }.frame(maxWidth: .infinity, minHeight: 36, alignment: .leading).padding(8)
                                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8)
                                    .stroke(store.target == code ? Color.sapphire : Color.clear, lineWidth: 1.5))
                        }.buttonStyle(.plain)
                            .accessibilityLabel("Convert to \(Currency.named(code).name), \(store.result(for: code)) \(code)")
                            .accessibilityAddTraits(store.target == code ? [.isSelected] : [])
                    }
                }.padding(2)
            if store.favorites.isEmpty {
                Text("Star currencies in Search to keep them here.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func currencyButton(_ code: String, side: PickerSide) -> some View {
        Button { editingSide = nil; picker = side } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(side == .source ? "From" : "To").font(.subheadline).foregroundStyle(.secondary)
                        (Text(code).fontWeight(.semibold) + Text(" (\(Currency.named(code).name))"))
                            .font(.headline).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "magnifyingglass")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.sapphire)
                    .padding(.horizontal, 10).frame(minHeight: 44)
                    .background(Color.sapphire.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            }.foregroundStyle(.primary).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("\(side == .source ? "From" : "To"): \(Currency.named(code).name), \(Currency.named(code).countryLabel). Change currency")
    }

}

private struct ConverterPageLayout: Layout {
    let availableHeight: CGFloat
    let expandsCards: Bool
    private let spacing: CGFloat = 8

    private func heights(width: CGFloat, subviews: Subviews) -> [CGFloat] {
        subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let naturalHeight = heights(width: width, subviews: subviews).reduce(0, +)
            + spacing * CGFloat(max(0, subviews.count - 1))
        return CGSize(width: width, height: expandsCards ? max(availableHeight, naturalHeight) : naturalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var sizes = heights(width: bounds.width, subviews: subviews)
        let naturalHeight = sizes.reduce(0, +) + spacing * CGFloat(max(0, sizes.count - 1))
        if expandsCards, !sizes.isEmpty { sizes[0] += max(0, bounds.height - naturalHeight) }
        var y = bounds.minY
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading,
                          proposal: ProposedViewSize(width: bounds.width, height: sizes[index]))
            y += sizes[index] + spacing
        }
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
