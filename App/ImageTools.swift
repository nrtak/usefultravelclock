import SwiftUI
import PhotosUI
import Vision
import UIKit

struct RecognizedLine: Identifiable {
    let id = UUID()
    let text: String
}
enum ImageText {
    static func read(_ data: Data) async throws -> [RecognizedLine] {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.automaticallyDetectsLanguage = true
            try VNImageRequestHandler(data: data).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first }.map { RecognizedLine(text: $0.string) }
        }.value
    }
}
struct PriceImageView: View {
    @ObservedObject var store: ConverterStore
    @State private var photo: PhotosPickerItem?
    @State private var data: Data?
    @State private var prices: [RecognizedPrice] = []
    @State private var error = ""
    @State private var photoRevision = UUID()
    @State private var busy = false
    @State private var live = true
    @State private var page = 0
    @State private var pricesHeld = false
    @State private var scanID = UUID()
    @State private var includeUnmarked = false
    @State private var editingPrice: RecognizedPrice?
    @State private var choosingCurrency = false
    @State private var recognizedPhotoText: String?
    @State private var choosesPhoto = false
    @State private var captureID: UUID?
    @State private var capturingPhoto = false
    @State private var scanningPaused = false
    @ObservedObject var savedPrices: SavedConversions
    @State private var priceDraft: SavedConversion?
    let active: Bool
    let openSaved: () -> Void
    @State private var referencePhoto: Data?
    @State private var noPriceFound = false
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                content(cameraHeight: max(250, min(430, geometry.size.height * 0.53)), pageSize: geometry.size.height < 650 ? 2 : 4)
            }.scrollBounceBehavior(.basedOnSize)
        }
        .background(Color(.systemGroupedBackground))
        .sheet(item: $editingPrice) { price in
            PriceCorrectionView(price: price, currency: .named(store.source)) { text in
                guard let corrected = PriceRecognition.correcting(prices, id: price.id, text: text) else { return false }
                prices = corrected
                return true
            }
        }
    }
    private func content(cameraHeight: CGFloat, pageSize: Int) -> some View {
        VStack(spacing: 10) {
            CurrencyPairControl(store: store) { choosingCurrency = $0 }
            Toggle("Include unmarked numbers", isOn: $includeUnmarked).font(.subheadline)
            HStack {
                if !live {
                    Button("Camera", systemImage: "camera") {
                        photoRevision = UUID()
                        recognizedPhotoText = nil
                        photo = nil
                        busy = false
                        live = true
                        data = nil
                        restartScan()
                    }
                    Spacer()
                }
                Button("Choose photo", systemImage: "photo") {
                    photo = nil
                    choosesPhoto = true
                }
            }.frame(minHeight: 44)
            .photosPicker(isPresented: $choosesPhoto, selection: $photo, matching: .images)
            SavedConversionNotice(saved: savedPrices, openSaved: openSaved)
            if live && (!pricesHeld || referencePhoto == nil) {
                LiveTextCamera(guidance: priceGuidance, covered: !active || choosingCurrency || choosesPhoto || priceDraft != nil || editingPrice != nil, recognitionEnabled: live && !pricesHeld && !scanningPaused && !busy, onText: captureLivePrices, onError: { error = $0; capturingPhoto = false; captureID = nil }, resetID: scanID, captureID: captureID, onPhoto: { image in
                    guard active, live else { return }
                    captureID = nil
                    let manualCapture = capturingPhoto
                    capturingPhoto = false
                    guard let raw = ConversionPhoto.jpeg(from: image) else { error = "Couldn’t read that photo."; return }
                    referencePhoto = raw
                    if manualCapture { startRecognition(raw) }
                }).frame(height: pricesHeld || scanningPaused ? 150 : cameraHeight).clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(alignment: .bottom) {
                        if !pricesHeld && !scanningPaused {
                            Button { capturingPhoto = true; captureID = UUID() } label: {
                                ZStack {
                                    Circle().fill(.white).frame(width: 54, height: 54)
                                    Circle().stroke(.black.opacity(0.35), lineWidth: 2).frame(width: 44, height: 44)
                                    if capturingPhoto { ProgressView().tint(.black) }
                                    else { Image(systemName: "camera.fill").foregroundStyle(.black) }
                                }.frame(width: 64, height: 64).contentShape(Circle())
                            }.buttonStyle(.plain).disabled(capturingPhoto).accessibilityLabel("Take photo of prices")
                                .padding(.bottom, 8)
                        }
                    }
            }
            if let preview = live ? referencePhoto : data, let image = UIImage(data: preview) {
                Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 160)
                    .accessibilityLabel("Price photo")
                Label("Photo captured", systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(.secondary)
            }
            if live {
                ScanActions(paused: scanningPaused, busy: capturingPhoto, canRestart: pricesHeld || scanningPaused, hasResults: pricesHeld) {
                    if scanningPaused { restartScan() }
                    else { scanningPaused = true }
                } restart: {
                    restartScan()
                }
            }
            if busy { ProgressView("Reading prices…") }
            if !live, !busy, recognizedPhotoText == nil, let data {
                Button("Retry photo", systemImage: "arrow.clockwise") { startRecognition(data) }
                    .tripButtonStyle()
            }
            if !prices.isEmpty { priceResults(pageSize: pageSize) }
            if includeUnmarked {
                Text("Check for quantities and product numbers.").font(.footnote).foregroundStyle(.secondary)
            }
            TripRateStatus(store: store).font(.footnote).foregroundStyle(.secondary)
            if store.source != store.target {
                TripRefreshStamp(success: store.lastManualRefresh, detail: store.rateDetail, checked: store.rateCheckStamp)
                    .font(.footnote)
            }
            if !error.isEmpty { Text(error).font(.subheadline).foregroundStyle(.red) }
        }.padding(12)
        .sheet(item: $priceDraft) { draft in SaveConversionView(draft: draft, initialPhoto: live ? referencePhoto : data, saved: savedPrices) }
        .task(id: scanID) {
            noPriceFound = false
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            if live && prices.isEmpty { noPriceFound = true }
        }
        .onChange(of: pageSize) { _, _ in page = 0 }
        .onChange(of: includeUnmarked) { _, _ in refreshRecognizedPrices() }
        .onChange(of: store.source) { _, _ in refreshRecognizedPrices() }
        .task(id: photo) {
            guard let selected = photo else { return }
            let revision = UUID()
            photoRevision = revision
            live = false; busy = true; error = ""; recognizedPhotoText = nil
            data = nil; referencePhoto = nil; prices = []; page = 0
            captureID = nil; capturingPhoto = false
            defer {
                if photoRevision == revision { busy = false }
                if !Task.isCancelled, photo == selected { photo = nil }
            }
            do {
                let raw = try await selected.loadTransferable(type: Data.self)
                guard !Task.isCancelled, photoRevision == revision else { return }
                guard let raw else { error = "Couldn’t read that photo. Choose another image."; return }
                let cleaned = await ConversionPhoto.preparedJPEG(from: raw)
                guard !Task.isCancelled, photoRevision == revision else { return }
                guard let cleaned else { error = "Couldn’t read that image."; return }
                await recognize(cleaned, revision: revision)
            } catch { if !Task.isCancelled && photoRevision == revision { self.error = error.localizedDescription } }
        }
        .onDisappear {
            if busy && photo == nil {
                error = "Reading interrupted. Try the photo again."
            }
            photoRevision = UUID()
            busy = false
            capturingPhoto = false
            captureID = nil
        }
    }
    @ViewBuilder private func priceResults(pageSize: Int) -> some View {
        // A size change can arrive before onChange has reset the old page.
        let lastPage = max(0, prices.count - 1) / pageSize
        let start = min(max(0, page), lastPage) * pageSize
        let visiblePrices = Array(prices.dropFirst(start).prefix(pageSize))
        ForEach(visiblePrices) { price in
            Button { editingPrice = price } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(Currency.named(store.source).symbol + " " + Amount.format(price.value, currency: .named(store.source))).font(.subheadline)
                        Text(convert(price.value)).font(.headline)
                    }
                    Spacer()
                    Image(systemName: "pencil").foregroundStyle(Color.sapphire)
                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(8)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(.plain).accessibilityLabel("Edit recognized price " + Amount.format(price.value, currency: .named(store.source)))
        }
        if live && referencePhoto == nil && captureID == nil {
            Text("Photo unavailable. You can still save the price.").font(.footnote).foregroundStyle(.secondary)
        }
        Text(Currency.named(store.source).fractionDigits == 3
             ? "Check the decimal point. A single separator before three digits is treated as a decimal. Tap a price to correct it."
             : "Tap a price to correct it.")
            .font(.footnote).foregroundStyle(.secondary)
        if prices.count > pageSize {
            HStack {
                Button("Previous") { page = max(0, page - 1) }.disabled(page == 0)
                Spacer()
                Button("Next") { page = min(page + 1, lastPage) }.disabled(page >= lastPage)
            }
        }
        if !canConvert {
            Button {
                Task { await store.refresh(force: true) }
            } label: {
                Label(store.isLoading ? "Refreshing rates…" : "Refresh rates", systemImage: "arrow.clockwise")
            }.tripButtonStyle().disabled(store.isLoading)
        } else {
            ForEach(visiblePrices) { price in
                Button { preparePriceSave(price.value) } label: {
                    Label("Save " + Currency.named(store.source).symbol + " " + Amount.format(price.value, currency: .named(store.source)), systemImage: "bookmark")
                }.tripButtonStyle().disabled((live && referencePhoto == nil && captureID != nil) || savedPrices.loadError != nil)
            }
        }
    }

    private var priceGuidance: String {
        if noPriceFound { return includeUnmarked ? "Move closer and hold steady" : "Include the currency symbol or code" }
        return includeUnmarked ? "Hold steady over a price" : "Point at a price with a currency symbol"
    }

    private func restartScan() {
        prices = []
        page = 0
        pricesHeld = false
        scanningPaused = false
        captureID = nil
        capturingPhoto = false
        referencePhoto = nil
        error = ""
        noPriceFound = false
        scanID = UUID()
    }

    private func captureLivePrices(_ text: String) {
        guard active && !choosingCurrency && !choosesPhoto && live && !pricesHeld && !scanningPaused && !busy && !capturingPhoto else { return }
        let captured = PriceRecognition.read(text, currency: .named(store.source), includeUnmarked: includeUnmarked)
        guard !captured.isEmpty else { return }
        prices = captured
        page = 0
        pricesHeld = true
        referencePhoto = nil; captureID = UUID()
    }
    private func startRecognition(_ raw: Data) {
        let revision = UUID()
        photoRevision = revision
        Task { await recognize(raw, revision: revision) }
    }
    private func recognize(_ sanitized: Data, revision: UUID) async {
        guard !Task.isCancelled, photoRevision == revision else { return }
        live = false; data = sanitized; recognizedPhotoText = nil; referencePhoto = nil; prices = []; page = 0; busy = true; error = ""; defer { if photoRevision == revision { busy = false } }
        do {
            let text = try await ImageText.read(sanitized).map(\.text).joined(separator: "\n")
            guard !Task.isCancelled, photoRevision == revision else { return }
            recognizedPhotoText = text
            refreshRecognizedPrices()
        } catch { if !Task.isCancelled && photoRevision == revision { self.error = error.localizedDescription } }
    }
    private func refreshRecognizedPrices() {
        page = 0
        prices = []
        error = ""
        if live {
            referencePhoto = nil; pricesHeld = false; captureID = nil
            capturingPhoto = false; scanID = UUID()
        } else if let recognizedPhotoText {
            prices = PriceRecognition.read(recognizedPhotoText, currency: .named(store.source), includeUnmarked: includeUnmarked)
            if prices.isEmpty { error = "No matching prices found. Check the From currency or choose another photo." }
        }
    }
    private var canConvert: Bool {
        store.source == store.target || store.snapshot?.multiplier(from: store.source, to: store.target) != nil
    }
    private func preparePriceSave(_ value: Decimal) {
        guard let rate = store.source == store.target ? Decimal(1) : store.snapshot?.multiplier(from: store.source, to: store.target) else {
            error = "Rate unavailable. Tap Refresh rates."; return
        }
        priceDraft = SavedConversion(id: UUID(), savedAt: Date(), source: store.source, target: store.target,
            amount: value, multiplier: rate, convertedAmount: value * rate,
            rateDates: store.source == store.target ? [] : store.snapshot?.dates(from: store.source, to: store.target) ?? [],
            ratesCheckedAt: store.source == store.target ? nil : store.snapshot?.fetchedAt, note: "", photoFilename: nil)
    }
    private func convert(_ value: Decimal) -> String {
        guard let rate = store.source == store.target ? Decimal(1) : store.snapshot?.multiplier(from: store.source, to: store.target) else { return "Rate unavailable" }
        return "≈ " + Currency.named(store.target).symbol + " " + Amount.format(value * rate, currency: .named(store.target))
    }
}
#if DEBUG
extension PriceImageView {
    init(tutorialStore store: ConverterStore, saved: SavedConversions, photo: Data, held: Bool) {
        self.init(store: store, savedPrices: saved, active: true, openSaved: {})
        _prices = State(initialValue: held ? [RecognizedPrice(value: 500), RecognizedPrice(value: 400), RecognizedPrice(value: 650)] : [])
        _pricesHeld = State(initialValue: held)
        _referencePhoto = State(initialValue: held ? photo : nil)
    }
}
#endif
