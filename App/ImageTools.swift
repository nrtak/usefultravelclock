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
    @State private var showsSavedPrices = false
    @State private var referencePhoto: Data?
    @State private var noPriceFound = false
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                content(cameraHeight: max(240, min(360, geometry.size.height * 0.46)), pageSize: geometry.size.height < 650 ? 2 : 4)
            }.scrollBounceBehavior(.basedOnSize)
        }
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
            HStack(spacing: 8) {
                priceModeButton("Live Camera", icon: "camera.viewfinder", selected: live) {
                    photoRevision = UUID(); recognizedPhotoText = nil; photo = nil; busy = false; live = true; data = nil; prices = []; page = 0
                    pricesHeld = false; scanID = UUID(); error = ""
                    captureID = nil; capturingPhoto = false; referencePhoto = nil; noPriceFound = false
                    scanningPaused = false
                }
                priceModeButton("Photo", icon: "photo", selected: !live) {
                    photo = nil; choosesPhoto = true
                }
            }
            .photosPicker(isPresented: $choosesPhoto, selection: $photo, matching: .images)
            SavedConversionNotice(saved: savedPrices) { showsSavedPrices = true }
            if live {
                LiveTextCamera(covered: choosingCurrency || choosesPhoto || showsSavedPrices || priceDraft != nil || editingPrice != nil, recognitionEnabled: live && !pricesHeld && !scanningPaused && !busy, onText: captureLivePrices, onError: { error = $0; capturingPhoto = false }, resetID: scanID, captureID: captureID, onPhoto: { image in
                    guard live else { return }
                    let manualCapture = capturingPhoto
                    capturingPhoto = false
                    guard let raw = ConversionPhoto.jpeg(from: image) else { error = "Couldn’t read that photo."; return }
                    referencePhoto = raw
                    if manualCapture { startRecognition(raw) }
                }).frame(height: cameraHeight).clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(alignment: .bottom) {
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
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 160)
                Label("Photo captured", systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(.secondary)
            }
            if live {
                HStack {
                    Text(capturingPhoto ? "Capturing photo…" : scanningPaused ? "Paused" : pricesHeld ? "Prices held" : "Scanning for prices…").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        scanningPaused.toggle()
                        if !scanningPaused { prices = []; page = 0; pricesHeld = false; captureID = nil; scanID = UUID() }
                    } label: { Label(scanningPaused ? "Resume" : "Pause", systemImage: scanningPaused ? "play.fill" : "pause.fill") }
                        .font(.subheadline).frame(minHeight: 44).disabled(capturingPhoto)
                    Button { prices = []; page = 0; pricesHeld = false; scanningPaused = false; captureID = nil; capturingPhoto = false; referencePhoto = nil; scanID = UUID() } label: {
                        Label("Scan again", systemImage: "arrow.clockwise")
                    }.disabled(!pricesHeld)
                }
            }
            if busy { ProgressView("Reading prices…") }
            ForEach(Array(prices.dropFirst(page * pageSize).prefix(pageSize))) { price in
                Button { editingPrice = price } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(Currency.named(store.source).symbol + " " + Amount.format(price.value, currency: .named(store.source))).font(.subheadline)
                            Text(convert(price.value)).font(.headline)
                        }
                        Spacer()
                        Image(systemName: "pencil").foregroundStyle(.blue)
                    }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(8)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain).accessibilityLabel("Edit recognized price " + Amount.format(price.value, currency: .named(store.source)))
            }
            if !prices.isEmpty { Text("Tap a price to correct it.").font(.footnote).foregroundStyle(.secondary) }
            if prices.count > pageSize { HStack { Button("Previous") { page -= 1 }.disabled(page == 0); Spacer(); Button("Next") { page += 1 }.disabled((page+1)*pageSize >= prices.count) } }
            if !prices.isEmpty {
                ForEach(Array(prices.dropFirst(page * pageSize).prefix(pageSize))) { price in
                    Button { preparePriceSave(price.value) } label: {
                        Label("Save " + Currency.named(store.source).symbol + " " + Amount.format(price.value, currency: .named(store.source)), systemImage: "bookmark")
                    }.tripButtonStyle().disabled(live && referencePhoto == nil)
                }
            }
            if live && prices.isEmpty && noPriceFound && !scanningPaused {
                Text("No prices found yet. Move closer to a currency symbol or choose Photo.").font(.subheadline).foregroundStyle(.secondary)
            }
            TripRateStatus(store: store).font(.footnote).foregroundStyle(.secondary)
            if let checked = store.lastChecked { Text(checked).font(.footnote).foregroundStyle(.secondary) }
            Text(error).font(.subheadline).foregroundStyle(.red)
            Text(includeUnmarked ? "Unmarked numbers use the From currency. Check for product IDs or quantities. Prices stay until you scan again." : "Only marked prices are read. Prices stay until you scan again. Check the currency and values.").font(.subheadline).foregroundStyle(.secondary)
            Spacer()
        }.padding().navigationTitle("Photo prices").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsSavedPrices) { SavedConversionsView(saved: savedPrices) }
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
        .onDisappear { photoRevision = UUID(); busy = false }
    }
    private func priceModeButton(_ title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.title2)
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.9)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .foregroundStyle(selected ? Color.white : Color.blue)
            .background(selected ? Color.blue : Color.blue.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.blue, lineWidth: selected ? 0 : 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) { if selected { Image(systemName: "checkmark.circle.fill").font(.subheadline).padding(5).accessibilityHidden(true) } }
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func captureLivePrices(_ text: String) {
        guard live && !pricesHeld && !scanningPaused && !busy else { return }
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
    private func preparePriceSave(_ value: Decimal) {
        guard let rate = store.source == store.target ? Decimal(1) : store.snapshot?.multiplier(from: store.source, to: store.target) else {
            error = "Rate unavailable. Return to Currency and refresh rates."; return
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
    var onClose: (() -> Void)? = nil
    var active = true
    private enum EditorField: Hashable { case input, output, note }
    @FocusState private var focusedField: EditorField?
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var choosingTranslationPhoto = false
    @State private var loadingTranslationPhoto = false
    @State private var leavingTranslation = false
    private var translationCovered: Bool { !active || choosingTranslationPhoto || saved || languageSide != nil || leavingTranslation }
    @State private var savedTranslationID: UUID?
    private var hasUnsavedTranslation: Bool {
        (!input.isEmpty || !output.isEmpty || !note.isEmpty || image != nil) && savedTranslationID != translationSaveID
    }
    @discardableResult
    private func saveCurrentTranslation() -> Bool {
        if savedTranslationID == translationSaveID, trip.translations.contains(where: { $0.id == translationSaveID }) {
            message = "Saved on this iPhone"
            return true
        }
        if trip.saveTranslation(TranslationRecord(id: translationSaveID, text: output, note: note, image: image)) {
            savedTranslationID = translationSaveID
            message = "Saved on this iPhone"
            return true
        }
        message = trip.error ?? "Could not save. Keep this screen open and tap Save to retry."
        trip.error = nil
        return false
    }
    @EnvironmentObject private var trip: TranslationStore
    @State private var translationSaveID = UUID()
    @State private var photo: PhotosPickerItem?
    @State private var image: Data?
    @State private var input = ""
    @State private var output = ""
    @State private var note = ""
    @AppStorage("trip-translation-source") private var source = "ja"
    @AppStorage("trip-translation-target") private var target = "en"
    @State private var config: TranslationSession.Configuration?
    @State private var preparationConfig: TranslationSession.Configuration?
    @State private var languageStatus = "Checking offline languages…"
    @ObservedObject private var connection = TripConnectionStore.shared
    @State private var message = ""
    @State private var saved = false
    @State private var liveTranslation = false
    @State private var liveText = ""
    @State private var livePaused = false
    @State private var liveCaptureID: UUID?
    @State private var liveScanID = UUID()
    @State private var keepingPhoto = false
    @State private var noTextFound = false
    @State private var languageSide: TranslationLanguageSide?
    @State private var showingNote = false
    private var translationContent: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 10) {
                    (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout())) {
                        languageButton("From", selection: $source, side: .source)
                        Button {
                            focusedField = nil
                            let previous = source; source = target; target = previous
                        } label: { Image(systemName: typeSize.isAccessibilitySize ? "arrow.up.arrow.down" : "arrow.left.arrow.right").frame(width: 44, height: 44) }
                            .buttonStyle(.plain).accessibilityLabel("Swap languages")
                        languageButton("To", selection: $target, side: .target)
                    }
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
                }.tripPanel(accent: .purple)
                VStack(alignment: .leading, spacing: 10) {
                    (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())) {
                        translationModeButton("Text", icon: "text.alignleft", selected: !liveTranslation && image == nil) { photo = nil; liveScanID = UUID(); keepingPhoto = false; liveTranslation = false; image = nil }
                        translationModeButton("Live camera", icon: "camera.viewfinder", selected: liveTranslation) {
                            guard !liveTranslation else { return }
                            photo = nil
                            resetTranslationScan()
                            liveTranslation = true
                        }
                        translationModeButton("Photo", icon: "photo", selected: !liveTranslation && image != nil) {
                            photo = nil
                            choosingTranslationPhoto = true
                        }
                            .photosPicker(isPresented: $choosingTranslationPhoto, selection: $photo, matching: .images)
                            .accessibilityLabel("Choose photo to translate")

                    }
                    if liveTranslation {
                        LiveTextCamera(covered: translationCovered, recognitionEnabled: liveTranslation && !livePaused && !keepingPhoto, onText: { if liveTranslation && !livePaused { liveText = $0 } }, onError: { message = $0; keepingPhoto = false }, resetID: liveScanID, captureID: liveCaptureID, onPhoto: { photo in
                            guard active, liveTranslation, keepingPhoto else { return }
                            keepingPhoto = false
                            guard let captured = ConversionPhoto.jpeg(from: photo) else { message = "Couldn’t keep photo. Tap Scan again to retry."; return }
                            image = captured; livePaused = true; output = ""; message = "Reading photo…"
                            let generation = liveScanID
                            Task {
                                do {
                                    let recognized = try await ImageText.read(captured).map(\.text).joined(separator: "\n")
                                    guard generation == liveScanID && liveTranslation else { return }
                                    input = recognized
                                    if input.isEmpty { message = "No text found. Move closer or try another photo."; return }
                                    guard !Locale.Language(identifier: source).isEquivalent(to: Locale.Language(identifier: target)) else {
                                        message = "Choose two different languages to translate."
                                        return
                                    }
                                    let next = TranslationSession.Configuration(source: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
                                    if config == next { config?.invalidate() } else { config = next }
                                } catch { if generation == liveScanID && liveTranslation { message = "Couldn’t read photo. Tap Scan again to retry." } }
                            }
                        }).frame(height: 300).clipShape(RoundedRectangle(cornerRadius: 14))
                            .overlay(alignment: .bottom) {
                                Button { focusedField = nil; keepingPhoto = true; liveCaptureID = UUID() } label: {
                                    Image(systemName: "camera.fill").foregroundStyle(.black).frame(width: 56, height: 56).background(.white, in: Circle())
                                }.buttonStyle(.plain).padding(8).disabled(keepingPhoto).accessibilityLabel("Capture translation photo")
                            }
                        HStack {
                            Text(keepingPhoto ? "Keeping photo…" : livePaused ? "Paused · results held" : noTextFound && liveText.isEmpty ? "No text found · move closer" : "Scanning for text…").font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                            Button(livePaused ? "Resume" : "Pause", systemImage: livePaused ? "play.fill" : "pause.fill") {
                                if livePaused { resetTranslationScan() }
                                else { keepingPhoto = true; liveCaptureID = UUID(); livePaused = true }
                            }.font(.subheadline).frame(minHeight: 44).disabled(keepingPhoto)
                            Button("Scan again", systemImage: "arrow.clockwise") { resetTranslationScan() }.font(.subheadline).frame(minHeight: 44).disabled(keepingPhoto)
                        }
                        Text("Translates as you point the camera at text.").font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let image, let ui = UIImage(data: image) { Image(uiImage: ui).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 100) }
                    TextField("Enter text to translate", text: Binding(get: { input }, set: { value in
                        guard input != value else { return }
                        if loadingTranslationPhoto { photo = nil; liveScanID = UUID(); loadingTranslationPhoto = false }
                        config = nil; input = value; output = ""; message = ""
                    }), axis: .vertical).focused($focusedField, equals: .input).lineLimit(3...6).textFieldStyle(.plain).font(.title3).padding(.vertical, 6).accessibilityLabel("Text to translate")
                    Button {
                        focusedField = nil
                        output = ""; message = "Translating…"
                        let next = TranslationSession.Configuration(source: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
                        if config == next { config?.invalidate() } else { config = next }
                    } label: { Label("Translate", systemImage: "arrow.right").frame(maxWidth: .infinity) }
                    .tripButtonStyle(primary: true).disabled(loadingTranslationPhoto || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || Locale.Language(identifier: source).isEquivalent(to: Locale.Language(identifier: target)))
                }.tripPanel(accent: .blue)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Translation").font(.headline).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button("Save", systemImage: "bookmark") { focusedField = nil; saveCurrentTranslation() }
                            .disabled(loadingTranslationPhoto || (output.isEmpty && image == nil))
                            .frame(minHeight: 44)
                    }
                    TextField("Your translation appears here", text: Binding(get: { output }, set: { edited in
                        guard edited != output else { return }
                        config = nil
                        message = ""
                        output = edited
                    }), axis: .vertical).focused($focusedField, equals: .output).lineLimit(2...6).textFieldStyle(.plain).font(.title3).accessibilityLabel("Translation result, editable")
                    Divider()
                    DisclosureGroup("Note", isExpanded: $showingNote) {
                        TextField("Add a note", text: $note, axis: .vertical)
                            .focused($focusedField, equals: .note).lineLimit(1...4)
                            .textFieldStyle(.plain).padding(.vertical, 6)
                    }.font(.subheadline)
                }.tripPanel(accent: .purple)
                if !message.isEmpty { Text(message).font(.subheadline).accessibilityAddTraits(.updatesFrequently) }
            }.padding(12)
        }.scrollDismissesKeyboard(.interactively).scrollBounceBehavior(.basedOnSize).background(Color(.systemGroupedBackground)).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if focusedField != nil {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { focusedField = nil }
                        .accessibilityHint("Hides the keyboard")
                }
            } else if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { if hasUnsavedTranslation { leavingTranslation = true } else { onClose() } }
                }
                ToolbarItem(placement: .primaryAction) { savedTranslationsButton }
            } else {
                ToolbarItem(placement: .topBarLeading) { savedTranslationsButton }
            }
        }
        .interactiveDismissDisabled(onClose != nil && hasUnsavedTranslation)
        .confirmationDialog("Save before closing?", isPresented: $leavingTranslation, titleVisibility: .visible) {
            if !output.isEmpty || image != nil {
                Button("Save and close") { if saveCurrentTranslation() { onClose?() } }
            }
            Button("Discard and close", role: .destructive) { onClose?() }
            Button("Keep editing", role: .cancel) { }
        }
        .onChange(of: focusedField) { _, field in
            guard field != nil, liveTranslation else { return }
            if message == "Reading photo…" || message == "Translating…" { message = "" }
            livePaused = true
            keepingPhoto = false
            liveCaptureID = nil
            liveScanID = UUID()
            config = nil
        }
        .onChange(of: input) { _, _ in translationSaveID = UUID() }
        .onChange(of: output) { _, _ in translationSaveID = UUID() }
        .onChange(of: note) { _, _ in translationSaveID = UUID() }
        .onChange(of: image) { _, _ in translationSaveID = UUID() }
        .sheet(item: $languageSide) { side in
            TranslationLanguagePicker(selection: side == .source ? $source : $target, title: side == .source ? "From language" : "To language")
        }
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
            input = liveText; output = ""
            guard !liveText.isEmpty else { config = nil; return }
            let next = TranslationSession.Configuration(source: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
            if config == next { config?.invalidate() } else { config = next }
        }
        .onChange(of: translationCovered) { _, covered in if covered { focusedField = nil; config = nil } }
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
            guard active, let selected = photo else { loadingTranslationPhoto = false; return }
            let generation = UUID()
            liveScanID = generation; liveTranslation = false; liveCaptureID = nil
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
                liveTranslation = false; image = cleaned; input = recognized; output = ""
                message = input.isEmpty ? "No text found. Choose a clearer photo or enter text." : "Photo ready · tap Translate"
            } catch { if !Task.isCancelled && generation == liveScanID { message = error.localizedDescription } }
        }
        .onChange(of: active) { _, active in
            if !active { pauseTranslationWork() }
        }
        .onDisappear { pauseTranslationWork() }
        .sheet(isPresented: $saved) { SavedTranslationsView() }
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
            let requested = input
            guard !requested.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let requestedSource = source, requestedTarget = target
            do {
                let status = await LanguageAvailability().status(from: Locale.Language(identifier: requestedSource), to: Locale.Language(identifier: requestedTarget))
                guard !Task.isCancelled, config != nil, requested == input, requestedSource == source, requestedTarget == target else { return }
                if connection.isOffline && status != .installed {
                    message = "Offline · these languages are not downloaded. Prepare them while connected. Saved translations are still available."
                    return
                }
                let response = try await session.translate(requested)
                if !Task.isCancelled && config != nil && requested == input && requestedSource == source && requestedTarget == target {
                    output = response.targetText; message = ""; await checkOfflineLanguages()
                }
            } catch {
                if !Task.isCancelled && config != nil && requested == input && requestedSource == source && requestedTarget == target {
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
        config = nil; preparationConfig = nil; output = ""; liveText = ""
        languageStatus = "Checking offline languages…"
        message = Locale.Language(identifier: source).isEquivalent(to: Locale.Language(identifier: target))
            ? "Choose two different languages to translate." : ""
    }
    private func resetTranslationScan() {
        focusedField = nil
        livePaused = false; liveText = ""; image = nil; input = ""; output = ""; message = ""
        keepingPhoto = false; liveCaptureID = nil; liveScanID = UUID(); config = nil
    }
    private var savedTranslationsButton: some View {
        Button("Saved", systemImage: "bookmark") { focusedField = nil; saved = true }
            .accessibilityLabel("Saved translations")
    }
    private func translationModeButton(_ title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            focusedField = nil
            action()
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                .background(selected ? Color.accentColor.opacity(0.12) : Color.clear, in: Capsule())
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityValue(selected ? "Selected" : "Not selected")
    }
    private func languageButton(_ role: String, selection: Binding<String>, side: TranslationLanguageSide) -> some View {
        Button { focusedField = nil; languageSide = side } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(role).font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Text(TranslationLanguageLabel.name(selection.wrappedValue))
                        .font(.subheadline.weight(.semibold)).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold)).accessibilityHidden(true)
                }
            }.padding(10).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .background(Color.blue.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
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
            } message: { Text("Undo is available in Saved translations while the app remains open.") }
    }
    private func save() { if trip.saveTranslation(record) { dismiss() } }
}


#if DEBUG
extension PriceImageView {
    init(tutorialStore store: ConverterStore, saved: SavedConversions, photo: Data, held: Bool) {
        self.init(store: store, savedPrices: saved)
        _prices = State(initialValue: held ? [RecognizedPrice(value: 500), RecognizedPrice(value: 400), RecognizedPrice(value: 650)] : [])
        _pricesHeld = State(initialValue: held)
        _referencePhoto = State(initialValue: held ? photo : nil)
    }
}
extension TripTranslateView {
    init(tutorialPhoto: Data?, completed: Bool) {
        self.init()
        _image = State(initialValue: tutorialPhoto)
        _input = State(initialValue: "出口\n切符売り場")
        _output = State(initialValue: completed ? "Exit\nTicket office" : "")
        _note = State(initialValue: completed ? "Station directions · example" : "")
        _showingNote = State(initialValue: completed)
    }
}
#endif
