import SwiftUI
import PhotosUI
import Vision
import Translation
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
struct TripTranslateView: View {
    var active = true
    private enum EditorField: Hashable { case input, output, note }
    @FocusState private var focusedField: EditorField?
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var choosingTranslationPhoto = false
    @State private var loadingTranslationPhoto = false
    private var translationCovered: Bool { !active || choosingTranslationPhoto || languageSide != nil }
    @State private var drafts = TranslationDrafts()
    @discardableResult
    private func saveCurrentTranslation() -> Bool {
        guard drafts.current.canSave else { return false }
        if trip.translations.contains(where: { $0.id == drafts.current.id }) {
            message = "Saved on this iPhone"
            return true
        }
        if trip.saveTranslation(TranslationRecord(id: drafts.current.id, text: drafts.current.output, note: drafts.current.note, image: drafts.current.image)) {
            message = "Saved on this iPhone"
            return true
        }
        message = trip.error ?? "Could not save. Keep this screen open and tap Save to retry."
        trip.error = nil
        return false
    }
    @EnvironmentObject private var trip: TranslationStore
    @State private var photo: PhotosPickerItem?
    @AppStorage("trip-translation-source") private var source = "ja"
    @AppStorage("trip-translation-target") private var target = "en"
    @State private var config: TranslationSession.Configuration?
    @State private var preparationConfig: TranslationSession.Configuration?
    @State private var languageStatus = "Checking offline languages…"
    @ObservedObject private var connection = TripConnectionStore.shared
    @State private var message = ""
    @State private var liveTranslation = false
    @State private var liveText = ""
    @State private var livePaused = false
    @State private var liveCaptureID: UUID?
    @State private var liveScanID = UUID()
    @State private var keepingPhoto = false
    @State private var noTextFound = false
    @State private var languageSide: TranslationLanguageSide?
    @State private var showingNote = false
    @State private var copiedTranslation = false
    private var translationContent: some View {
        VStack(spacing: 0) {
            TripModeBar(modes: TranslationMode.allCases, selection: inputMode, select: selectInputMode)
                .padding(.horizontal, 12).padding(.top, 8)
                .photosPicker(isPresented: $choosingTranslationPhoto, selection: $photo, matching: .images)
            ScrollView {
                translationFields
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color(.systemGroupedBackground))
        .toolbar {
            if focusedField != nil {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focusedField = nil }
                        .accessibilityHint("Hides the keyboard")
                }
            }
        }
        .onChange(of: focusedField) { _, field in
            guard field != nil, liveTranslation else { return }
            if message == "Reading photo…" || message == "Translating…" { message = "" }
            livePaused = true
            keepingPhoto = false
            loadingTranslationPhoto = false
            liveCaptureID = nil
            liveScanID = UUID()
            config = nil
        }
        .onChange(of: showingNote) { _, expanded in
            if !expanded && focusedField == .note { focusedField = nil }
        }
        .onChange(of: drafts.current.output) { _, _ in copiedTranslation = false }
        .sheet(item: $languageSide) { side in
            TranslationLanguagePicker(selection: side == .source ? $source : $target, title: side == .source ? "From language" : "To language")
        }
    }
    private var inputMode: TranslationMode {
        if photo != nil { return .photo }
        if liveTranslation { return .live }
        return drafts.current.image == nil ? .text : .photo
    }

    private var translationFields: some View {
        VStack(spacing: 12) {
            languagePair
            VStack(alignment: .leading, spacing: 8) {
                if liveTranslation || drafts.current.image != nil { captureContent }
                sourceEditor
            }
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))

            translationResult
            if !message.isEmpty {
                Text(message).font(.subheadline).accessibilityAddTraits(.updatesFrequently)
            }
            offlineLanguages.padding(.horizontal, 8)
            if drafts.current.canSave {
                Button {
                    focusedField = nil
                    saveCurrentTranslation()
                } label: {
                    Label("Save translation", systemImage: "bookmark")
                        .frame(maxWidth: .infinity, minHeight: 32)
                }.tripButtonStyle(primary: true).disabled(loadingTranslationPhoto)
            }
        }.padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 12)
    }

    private var languagePair: some View {
        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout())) {
            languageButton("From", selection: $source, side: .source)
            Button {
                focusedField = nil
                let previous = source
                source = target
                target = previous
            } label: {
                Image(systemName: typeSize.isAccessibilitySize ? "arrow.up.arrow.down" : "arrow.left.arrow.right")
                    .frame(width: 44, height: 44)
                    .background(Color.sapphire.opacity(0.09), in: Circle())
            }.buttonStyle(.plain).foregroundStyle(Color.sapphire).accessibilityLabel("Swap languages")
            languageButton("To", selection: $target, side: .target)
        }.fixedSize(horizontal: false, vertical: true)
    }

    private var offlineLanguages: some View {
        DisclosureGroup("Offline languages") {
            VStack(alignment: .leading, spacing: 6) {
                Text(languageStatus).foregroundStyle(.secondary)
                Button("Prepare for offline use", systemImage: "arrow.down.circle") {
                    focusedField = nil
                    let next = TranslationSession.Configuration(source: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
                    if preparationConfig == next { preparationConfig?.invalidate() } else { preparationConfig = next }
                }.disabled(connection.isOffline || Locale.Language(identifier: source).isEquivalent(to: Locale.Language(identifier: target)))
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.font(.subheadline)
    }

    @ViewBuilder private var captureContent: some View {
        if liveTranslation && photo == nil {
            LiveTextCamera(guidance: noTextFound && liveText.isEmpty ? "Move closer and hold steady" : "Point at text to translate", covered: translationCovered, recognitionEnabled: liveTranslation && !livePaused && !keepingPhoto, onText: { if liveTranslation && !livePaused { liveText = $0 } }, onError: { message = $0; keepingPhoto = false }, resetID: liveScanID, captureID: liveCaptureID, onPhoto: { photo in
                guard active, liveTranslation, keepingPhoto else { return }
                keepingPhoto = false
                guard let captured = ConversionPhoto.jpeg(from: photo) else { message = "Couldn’t keep photo. Tap Scan again to retry."; return }
                config = nil
                drafts.current.image = captured; livePaused = true; drafts.current.input = ""; drafts.current.output = ""; message = "Reading photo…"
                loadingTranslationPhoto = true
                let generation = liveScanID
                Task {
                    defer { if generation == liveScanID { loadingTranslationPhoto = false } }
                    do {
                        let recognized = try await ImageText.read(captured).map(\.text).joined(separator: "\n")
                        guard generation == liveScanID, liveTranslation, !translationCovered else { return }
                        drafts.current.input = recognized
                        if drafts.current.input.isEmpty { message = "No text found. Move closer or try another photo."; return }
                        guard !Locale.Language(identifier: source).isEquivalent(to: Locale.Language(identifier: target)) else {
                            message = "Choose two different languages to translate."
                            return
                        }
                        let next = TranslationSession.Configuration(source: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
                        if config == next { config?.invalidate() } else { config = next }
                    } catch { if generation == liveScanID && liveTranslation { message = "Couldn’t read photo. Tap Scan again to retry." } }
                }
            }).frame(height: livePaused ? 150 : 340).clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(alignment: .bottom) {
                    if !livePaused {
                        Button { focusedField = nil; keepingPhoto = true; liveCaptureID = UUID() } label: {
                            Image(systemName: "camera.fill").foregroundStyle(.black).frame(width: 56, height: 56).background(.white, in: Circle())
                        }.buttonStyle(.plain).padding(8).disabled(keepingPhoto).accessibilityLabel("Capture translation photo")
                    }
                }
            ScanActions(paused: livePaused, busy: keepingPhoto) {
                if livePaused { resetTranslationScan() }
                else { keepingPhoto = true; liveCaptureID = UUID(); livePaused = true }
            } restart: {
                resetTranslationScan()
            }
        }
        if let image = drafts.current.image, let ui = UIImage(data: image) { Image(uiImage: ui).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 100) }
    }

    @ViewBuilder private var sourceEditor: some View {
        Text(TranslationLanguageLabel.compactName(source)).font(.subheadline).foregroundStyle(.secondary)
        TextField("Enter text to translate", text: Binding(get: { drafts.current.input }, set: { value in
            guard drafts.current.input != value else { return }
            if loadingTranslationPhoto { photo = nil; liveScanID = UUID(); loadingTranslationPhoto = false }
            config = nil; drafts.current.input = value; drafts.current.output = ""; message = ""
        }), axis: .vertical).focused($focusedField, equals: .input).lineLimit(3...6).textFieldStyle(.plain).font(.title3).padding(.vertical, 6).accessibilityLabel("Text to translate")
        Button {
            focusedField = nil
            drafts.current.output = ""; message = "Translating…"
            let next = TranslationSession.Configuration(source: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
            if config == next { config?.invalidate() } else { config = next }
        } label: { Label("Translate", systemImage: "arrow.right").frame(maxWidth: .infinity) }
        .tripButtonStyle(primary: drafts.current.output.isEmpty).disabled(loadingTranslationPhoto || drafts.current.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || Locale.Language(identifier: source).isEquivalent(to: Locale.Language(identifier: target)))
    }

    private var translationResult: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(TranslationLanguageLabel.compactName(target))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.sapphire)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                copyTranslationButton
            }
            TextField("Your translation appears here", text: Binding(get: { drafts.current.output }, set: { edited in
                guard edited != drafts.current.output else { return }
                if loadingTranslationPhoto { photo = nil; liveScanID = UUID(); loadingTranslationPhoto = false }
                config = nil
                message = ""
                drafts.current.output = edited
            }), axis: .vertical).focused($focusedField, equals: .output).lineLimit(2...6).textFieldStyle(.plain).font(.title3).accessibilityLabel("Translation result, editable")
            if !drafts.current.output.isEmpty || drafts.current.image != nil || !drafts.current.note.isEmpty {
                DisclosureGroup("Note", isExpanded: $showingNote) {
                    TextField("Add a note", text: $drafts.current.note, axis: .vertical)
                        .disabled(loadingTranslationPhoto)
                        .focused($focusedField, equals: .note).lineLimit(1...4)
                        .textFieldStyle(.plain).padding(.vertical, 6)
                }.font(.subheadline)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Color.sapphire.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
    }

    var body: some View {
        translationContent
        .task(id: liveScanID) {
            guard active, liveTranslation, !livePaused else { return }
            noTextFound = false
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            if liveTranslation && !livePaused && liveText.isEmpty { noTextFound = true }
        }
        .task(id: liveText) {
            guard liveTranslation && !livePaused && !translationCovered else { return }
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            guard !Task.isCancelled, liveTranslation, !livePaused, !keepingPhoto, !translationCovered else { return }
            guard !Locale.Language(identifier: source).isEquivalent(to: Locale.Language(identifier: target)) else { return }
            drafts.current.input = liveText; drafts.current.output = ""
            guard !liveText.isEmpty else { config = nil; return }
            let next = TranslationSession.Configuration(source: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
            if config == next { config?.invalidate() } else { config = next }
        }
        .onChange(of: translationCovered) { _, covered in
            guard covered else { return }
            focusedField = nil
            config = nil
            if message == "Translating…" { message = "" }
            if liveTranslation && loadingTranslationPhoto && photo == nil {
                liveScanID = UUID()
                loadingTranslationPhoto = false
                message = "Reading interrupted. Tap Scan again to retry."
            }
        }
        .onChange(of: source) { _, _ in resetLanguagePair() }
        .onChange(of: target) { _, _ in resetLanguagePair() }
        .task(id: source + "|" + target) { await checkOfflineLanguages() }
        .translationTask(preparationConfig) { session in
            let selectedSource = source, selectedTarget = target
            do {
                try await session.prepareTranslation()
                guard !Task.isCancelled, preparationConfig != nil, selectedSource == source, selectedTarget == target else { return }
                await checkOfflineLanguages()
            } catch {
                guard !Task.isCancelled, preparationConfig != nil, selectedSource == source, selectedTarget == target else { return }
                message = "Languages were not prepared. Connect and try Prepare for offline use again."
            }
        }
        .translationTask(config) { session in await translate(using: session) }
        .task(id: photo) {
            guard active, let selected = photo else {
                if !liveTranslation { loadingTranslationPhoto = false }
                return
            }
            let generation = UUID()
            let fromText = !liveTranslation && drafts.current.image == nil
            // Keep the prior mode until import succeeds, including on cancellation.
            if liveTranslation { livePaused = true }
            liveScanID = generation; liveCaptureID = nil
            keepingPhoto = false; config = nil; loadingTranslationPhoto = true
            message = "Reading photo…"
            defer {
                if generation == liveScanID { loadingTranslationPhoto = false }
                if !Task.isCancelled, photo == selected { photo = nil }
            }
            do {
                let raw = try await selected.loadTransferable(type: Data.self)
                guard !Task.isCancelled, generation == liveScanID else { return }
                let cleaned: Data?
                if let raw { cleaned = await ConversionPhoto.preparedJPEG(from: raw) } else { cleaned = nil }
                guard !Task.isCancelled, generation == liveScanID else { return }
                guard let cleaned else {
                    message = "Couldn’t read that photo. Choose another image."
                    return
                }
                let recognized = try await ImageText.read(cleaned).map(\.text).joined(separator: "\n")
                guard !Task.isCancelled, generation == liveScanID else { return }
                // Only replace the current draft after a successful import.
                liveTranslation = false
                drafts.beginCapture(fromText: fromText)
                showingNote = false
                drafts.current.image = cleaned
                drafts.current.input = recognized
                message = drafts.current.input.isEmpty ? "No text found. Choose a clearer photo or enter text." : "Photo ready · tap Translate"
            } catch { if !Task.isCancelled && generation == liveScanID { message = error.localizedDescription } }
        }
        .onChange(of: active) { _, active in
            if !active { pauseTranslationWork() }
        }
        .onDisappear { pauseTranslationWork() }
    }
    private func pauseTranslationWork() {
        if message == "Reading photo…" || message == "Translating…" { message = "" }
        focusedField = nil
        photo = nil
        loadingTranslationPhoto = false
        config = nil
        preparationConfig = nil
        liveCaptureID = nil
        liveScanID = UUID()
        keepingPhoto = false
        livePaused = true
    }

    private func translate(using session: TranslationSession) async {
            let requested = drafts.current.input
            guard !requested.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let requestedSource = source, requestedTarget = target
            do {
                let status = await LanguageAvailability().status(from: Locale.Language(identifier: requestedSource), to: Locale.Language(identifier: requestedTarget))
                guard !Task.isCancelled, config != nil, requested == drafts.current.input, requestedSource == source, requestedTarget == target else { return }
                if connection.isOffline && status != .installed {
                    message = "Offline · these languages are not downloaded. Prepare them while connected. Saved translations are still available."
                    return
                }
                let response = try await session.translate(requested)
                if !Task.isCancelled && config != nil && requested == drafts.current.input && requestedSource == source && requestedTarget == target {
                    drafts.current.output = response.targetText; message = ""; await checkOfflineLanguages()
                }
            } catch {
                if !Task.isCancelled && config != nil && requested == drafts.current.input && requestedSource == source && requestedTarget == target {
                    message = error.localizedDescription
                }
            }
    }
    private func checkOfflineLanguages() async {
        let from = source, to = target
        let status = await LanguageAvailability().status(from: Locale.Language(identifier: from), to: Locale.Language(identifier: to))
        guard !Task.isCancelled, from == source, to == target else { return }
        switch status {
        case .installed: languageStatus = "Languages downloaded · ready offline"
        case .supported: languageStatus = "Language download needed · prepare while online"
        case .unsupported: languageStatus = "This language pair is unavailable"
        @unknown default: languageStatus = "Offline language availability unknown"
        }
    }
    private func resetLanguagePair() {
        config = nil; preparationConfig = nil; drafts.changeLanguages(); liveText = ""
        languageStatus = "Checking offline languages…"
        message = Locale.Language(identifier: source).isEquivalent(to: Locale.Language(identifier: target))
            ? "Choose two different languages to translate." : ""
    }
    private func resetTranslationScan() {
        focusedField = nil
        let fromText = !liveTranslation && drafts.current.image == nil
        drafts.beginCapture(fromText: fromText)
        showingNote = false
        livePaused = false; liveText = ""; message = ""
        keepingPhoto = false; loadingTranslationPhoto = false
        liveCaptureID = nil; liveScanID = UUID(); config = nil
    }
    private var copyTranslationButton: some View {
        Button {
            focusedField = nil
            UIPasteboard.general.string = drafts.current.output
            copiedTranslation = true
        } label: {
            Image(systemName: copiedTranslation ? "checkmark" : "doc.on.doc")
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(copiedTranslation ? "Translation copied" : "Copy translation")
        .disabled(loadingTranslationPhoto || drafts.current.output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        .task(id: copiedTranslation) {
            guard copiedTranslation else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            copiedTranslation = false
        }
    }
    private func selectInputMode(_ mode: TranslationMode) {
        focusedField = nil
        switch mode {
        case .text:
            guard inputMode != .text || photo != nil else { return }
            photo = nil
            liveScanID = UUID()
            keepingPhoto = false
            loadingTranslationPhoto = false
            liveTranslation = false
            liveCaptureID = nil
            config = nil
            drafts.returnToText()
            showingNote = !drafts.current.note.isEmpty
            message = ""
        case .live:
            guard !liveTranslation || photo != nil else { return }
            photo = nil
            resetTranslationScan()
            liveTranslation = true
        case .photo:
            photo = nil
            choosingTranslationPhoto = true
        }
    }
    private func languageButton(_ role: String, selection: Binding<String>, side: TranslationLanguageSide) -> some View {
        Button { focusedField = nil; languageSide = side } label: {
            HStack(spacing: 6) {
                Text(TranslationLanguageLabel.compactName(selection.wrappedValue))
                    .font(.body.weight(.semibold)).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                    .foregroundStyle(Color.sapphire).accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityLabel("\(role) language: \(TranslationLanguageLabel.name(selection.wrappedValue))")
        .accessibilityHint("Search supported languages")
    }

}
struct SavedTranslationEditor: View {
    @EnvironmentObject private var trip: TranslationStore
    @Environment(\.dismiss) private var dismiss
    @State var record: TranslationRecord
    @State private var deleting = false
    @State private var original: TranslationRecord?
    @State private var leaving = false
    private var hasChanges: Bool {
        guard let original else { return false }
        return original.title != record.title || original.text != record.text || original.note != record.note
    }
    var body: some View {
        Form {
            Section("Title") { TextField("Optional title", text: Binding(get: { record.title ?? "" }, set: { record.title = $0 })) }
            if let data = record.image, let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 180).accessibilityLabel("Saved reference photo") }
            Section("Translation") { TextEditor(text: $record.text).frame(minHeight: 150).accessibilityLabel("Saved translation text") }
            Section("Notes") { TextEditor(text: $record.note).frame(minHeight: 100).accessibilityLabel("Translation notes") }
            if let error = trip.error { Section { Text(error).foregroundStyle(.red); Button("Retry save") { save() } } }
            Section { Button("Delete translation", role: .destructive) { deleting = true } }
        }.navigationTitle("Saved translation")
            .navigationBarBackButtonHidden(true)
            .interactiveDismissDisabled(hasChanges)
            .onAppear { if original == nil { original = record } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Back") { if hasChanges { leaving = true } else { dismiss() } } }
                ToolbarItem(placement: .confirmationAction) { TripActionButton("Save", primary: true) { save() } }.tripToolbarBackground()
            }
            .confirmationDialog("Save your changes before leaving?", isPresented: $leaving, titleVisibility: .visible) {
                Button("Save changes") { save() }
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) { }
            }
            .confirmationDialog("Delete this saved translation?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete translation", role: .destructive) { if trip.deleteTranslation(record.id) { dismiss() } }
            } message: { Text("Undo is available in Saved while the app remains open.") }
    }
    private func save() { if trip.saveTranslation(record) { dismiss() } }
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
extension TripTranslateView {
    init(tutorialPhoto: Data?, completed: Bool) {
        self.init()
        var example = TranslationDrafts()
        example.current.image = tutorialPhoto
        example.current.input = "出口\n切符売り場"
        example.current.output = completed ? "Exit\nTicket office" : ""
        example.current.note = completed ? "Station directions · example" : ""
        _drafts = State(initialValue: example)
        _showingNote = State(initialValue: completed)
    }
}
#endif
