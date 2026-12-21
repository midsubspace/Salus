import SwiftUI
import VisionKit
import AVFoundation

struct FoodPickerView: View {
    @EnvironmentObject private var store: JournalStore
    @Environment(\.dismiss) private var dismiss
    let onSelect: (CatalogFood) -> Void
    @State private var term = ""
    @State private var barcode = ""
    @State private var busy = false
    @State private var status: String?
    @State private var results: [CatalogFood] = []
    @State private var scanner = false
    @State private var task: Task<Void, Never>?
    @AppStorage("source.off") private var off = true
    @AppStorage("source.usda") private var usda = true
    @AppStorage("source.upc") private var upc = true
    @AppStorage("source.mode") private var mode = SourceMode.automatic.rawValue
    @AppStorage("source.preferred") private var preferred = FoodSource.off.rawValue
    @AppStorage("source.images") private var images = true
    @State private var chosen = FoodSource.off
    @State private var format = BarcodeFormat.automatic
    @State private var activeCode: String?
    @State private var correctionEditor = false

    private var enabled: [FoodSource] {
        FoodSource.allCases.filter { source in
            switch source {
            case .off: return off
            case .usda: return usda
            case .upc: return upc
            }
        }
    }
    private func sources(barcode: Bool) -> [FoodSource] {
        let available = enabled.filter { barcode || $0 != .upc }
        if mode == SourceMode.manual.rawValue { return available.contains(chosen) ? [chosen] : [] }
        if mode == SourceMode.preferred.rawValue,
           let source = FoodSource(rawValue: preferred), available.contains(source) {
            return [source] + available.filter { $0 != source }
        }
        return available
    }


    private var localMatches: [CatalogFood] {
        let query = term.trimmed
        guard !query.isEmpty else { return [] }
        return store.catalog.filter {
            ($0.name + " " + $0.brand + " " + ($0.barcode ?? "")).localizedCaseInsensitiveContains(query)
        }.sorted { ($0.lastUsed ?? $0.cachedAt) > ($1.lastUsed ?? $1.cachedAt) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if mode == SourceMode.manual.rawValue {
                        Picker("Database", selection: $chosen) {
                            ForEach(enabled) { source in Text(source.rawValue).tag(source) }
                        }
                    }
                    TextField("Food or brand", text: $term)
                        .submitLabel(.search)
                        .onSubmit { search() }
                    Button { search() } label: { Label("Search food databases", systemImage: "magnifyingglass") }
                        .disabled(busy || term.trimmed.count < 2)
                    TextField("Enter barcode", text: $barcode)
                        .keyboardType(.numberPad)
                    if barcode.trimmed.count == 8 {
                        Picker("Barcode format", selection: $format) {
                            ForEach(BarcodeFormat.allCases) { Text($0.rawValue).tag($0) }
                        }
                    }
                    Button { lookup(barcode.trimmed, format: format) } label: { Label("Look up barcode", systemImage: "barcode") }
                        .disabled(busy || barcode.trimmed.isEmpty)
                    Button { camera() } label: { Label("Scan with camera", systemImage: "barcode.viewfinder") }
                        .disabled(busy)
                } header: { Text("Find food") }
                footer: { Text("Search sends only the entered term/barcode to the selected providers. Change enabled databases in Salus Settings. Cached foods and corrections remain available offline.") }
                if busy {
                    Section { ProgressView("Looking up food…") }
                }
                if let status {
                    Section { Text(status).foregroundStyle(.secondary) }
                }
                if let code = activeCode {
                    Section("Barcode " + code) {
                        Button("Create personal barcode correction") { correctionEditor = true }
                        if store.barcodeCorrection(code) != nil {
                            Button("Remove personal correction", role: .destructive) {
                                store.removeCorrection(code)
                                results = []
                                lookup(code)
                            }
                        }
                        Button("Clear rejected matches") {
                            store.clearRejections(code)
                            lookup(code)
                        }
                    }
                }
                if !results.isEmpty {
                    Section("Matches — check the product label") {
                        ForEach(results) { food in foodRow(food) }
                    }
                }
                if !localMatches.isEmpty {
                    Section("Saved and cached matches") {
                        ForEach(localMatches.prefix(50)) { food in foodRow(food) }
                    }
                }
                let favorites = store.catalog.filter(\.favorite).sorted { $0.name < $1.name }
                if !favorites.isEmpty {
                    Section("Favorites") { ForEach(favorites) { food in foodRow(food) } }
                }
                let recent = store.catalog.filter { $0.lastUsed != nil }
                    .sorted { ($0.lastUsed ?? .distantPast) > ($1.lastUsed ?? .distantPast) }
                if !recent.isEmpty {
                    Section("Recently logged") { ForEach(recent.prefix(30)) { food in foodRow(food) } }
                }
                let custom = store.catalog.filter { !$0.isOnline }.sorted { $0.name < $1.name }
                if !custom.isEmpty {
                    Section("Custom foods") { ForEach(custom) { food in foodRow(food) } }
                }
                Section {
                    Button("Enter food manually") { dismiss() }
                    Link("Food data: Open Food Facts (ODbL)", destination: URL(string: "https://world.openfoodfacts.org/data")!)
                } footer: { Text("Crowdsourced nutrition may be incomplete or incorrect. Always check the package label.") }
            }
            .navigationTitle("Food library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .sheet(isPresented: $scanner) {
                NavigationStack {
                    BarcodeScannerView(onCode: { code, detectedFormat in
                        barcode = code
                        format = detectedFormat
                        scanner = false
                        lookup(code, format: detectedFormat)
                    }, onError: { message in
                        scanner = false
                        status = message
                    })
                    .ignoresSafeArea(edges: .bottom)
                    .navigationTitle("Scan barcode")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { scanner = false } } }
                }
            }
            .sheet(isPresented: $correctionEditor) {
                if let code = activeCode {
                    BarcodeCorrectionEditor(code: code) { food in
                        store.saveCorrection(food, code: code)
                        if let local = store.barcodeCorrection(code) { results = [local] }
                        status = "Personal correction saved on this device."
                    }.environmentObject(store)
                }
            }
            .onAppear { if !enabled.contains(chosen) { chosen = enabled.first ?? .off } }
            .onDisappear { if !scanner && !correctionEditor { task?.cancel() } }
        }
    }

    private func foodRow(_ food: CatalogFood) -> some View {
        HStack {
            Button { onSelect(food) } label: {
                HStack(alignment: .top, spacing: 10) {
                    if images, let url = food.secureImageURL {
                        AsyncImage(url: url) { image in
                            image.resizable().scaledToFit()
                        } placeholder: { Image(systemName: "photo").foregroundStyle(.secondary) }
                        .frame(width: 52, height: 52)
                        .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                    Text(food.name).foregroundStyle(.primary)
                    if !food.brand.isEmpty { Text(food.brand).font(.caption).foregroundStyle(.secondary) }
                    Text(food.nutrition.text(.calories) + " · " + food.reference)
                        .font(.caption).foregroundStyle(.secondary)
                    Text(food.sourceName).font(.caption.weight(.semibold)).foregroundStyle(.tint)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.borderless)
            Button { store.toggleFavorite(food) } label: {
                let favorite = store.catalog.first(where: { $0.id == food.id })?.favorite ?? false
                Image(systemName: favorite ? "star.fill" : "star")
                    .foregroundStyle(favorite ? Color.orange : Color.secondary)
                    .padding(7)
                    .accessibilityLabel(favorite ? "Remove favorite" : "Add favorite")
            }.buttonStyle(.borderless)
            if let code = activeCode, food.barcode.map({ BarcodeNormalizer.equivalent($0, code) }) == true,
               !food.id.hasPrefix("corrected:") {
                Menu {
                    Button("Use as permanent barcode match") {
                        store.saveCorrection(food, code: code)
                        if let correction = store.barcodeCorrection(code) { results = [correction] }
                        status = "Personal correction saved."
                    }
                    Button("Report incorrect match (local)", role: .destructive) {
                        store.rejectMatch(food, code: code)
                        results.removeAll { $0.id == food.id }
                        status = "Match hidden for this barcode on this device. No report was sent externally."
                    }
                } label: { Image(systemName: "ellipsis.circle").padding(6) }
                .buttonStyle(.borderless)
            }
        }
    }

    private func search() {
        let query = term.trimmed
        guard !busy, query.count >= 2 else { return }
        activeCode = nil
        results = []
        status = nil
        let selected = sources(barcode: false)
        guard !selected.isEmpty else { status = "No enabled nutrition source selected. Search your local library or change food database preferences."; return }
        runLookup(query: query, barcode: false, selected: selected, cached: [])
    }

    private func lookup(_ input: String, format: BarcodeFormat = .automatic) {
        guard !busy else { return }
        guard let code = BarcodeNormalizer.normalize(input, format: format) else {
            status = input.count == 8 ? "Choose UPC-E or EAN-8 if the typed barcode is ambiguous; check the digits." : "Invalid barcode. Check the digits and checksum."
            return
        }
        activeCode = code
        results = []
        status = input != code ? "Normalized " + input + " to " + code + "." : nil
        if let correction = store.barcodeCorrection(code) {
            results = [correction]
            status = "Using your permanent personal correction."
            return
        }
        let cached = store.catalog.filter {
            !$0.id.hasPrefix("corrected:") &&
            ($0.barcode.map { BarcodeNormalizer.equivalent($0, code) } ?? false) &&
            !store.isRejected($0, code: code)
        }
        let selected = sources(barcode: true)
        results = cached
        if selected.isEmpty {
            status = cached.isEmpty ? "No enabled database or cached match." : "Cached matches only."
            return
        }
        runLookup(query: code, barcode: true, selected: selected, cached: cached)
    }

    private func runLookup(query: String, barcode: Bool, selected: [FoodSource], cached: [CatalogFood]) {
        busy = true
        task = Task { @MainActor in
            defer { busy = false }
            var combined: [CatalogFood] = []
            var issues: [String] = []
            for source in selected {
                if Task.isCancelled { return }
                do {
                    let found: [CatalogFood]
                    switch source {
                    case .off:
                        if barcode { found = try await OpenFoodFacts.barcode(query).map { [$0] } ?? [] }
                        else { found = try await OpenFoodFacts.search(query) }
                    case .usda:
                        found = try await AdditionalFoodSources.usda(query, barcode: barcode, key: USDAKeyStore.read())
                    case .upc:
                        found = barcode ? try await AdditionalFoodSources.upc(query) : []
                    }
                    try Task.checkCancellation()
                    store.cache(found)
                    combined.append(contentsOf: found.filter {
                        !barcode || !store.isRejected($0, code: query)
                    })
                    var seen = Set<String>()
                    results = (combined + cached).filter { seen.insert($0.id).inserted }
                } catch is CancellationError { return }
                  catch {
                    // Do not show URLSession errors that could contain the USDA API key.
                    issues.append(source.rawValue + ": " + (error is FoodLookupError ? error.localizedDescription : "Network request failed."))
                }
            }
            if results.isEmpty { status = "No match. Enter food manually or create a personal barcode correction." }
            else { status = "Check the source and product label before selecting a match." }
            if !issues.isEmpty { status = (status ?? "") + "\n" + issues.joined(separator: "\n") }
        }
    }
    private func camera() {
        Task { @MainActor in
            guard DataScannerViewController.isSupported else {
                status = "Barcode camera scanning is unsupported on this device. Enter the barcode manually."
                return
            }
            let permission = AVCaptureDevice.authorizationStatus(for: .video)
            let allowed: Bool
            if permission == .notDetermined { allowed = await AVCaptureDevice.requestAccess(for: .video) }
            else { allowed = permission == .authorized }
            guard allowed, DataScannerViewController.isAvailable else {
                status = "Camera unavailable. Check camera permission in Settings or enter the barcode manually."
                return
            }
            scanner = true
        }
    }
}

struct BarcodeScannerView: UIViewControllerRepresentable {
    let onCode: (String, BarcodeFormat) -> Void
    let onError: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean8, .ean13, .upce, .itf14, .code128])],
            qualityLevel: .balanced, recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: true, isPinchToZoomEnabled: true,
            isGuidanceEnabled: true, isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        DispatchQueue.main.async {
            do { try controller.startScanning() }
            catch { onError("Camera scanning could not start. Enter the barcode manually.") }
        }
        return controller
    }
    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {}
    static func dismantleUIViewController(_ uiViewController: DataScannerViewController, coordinator: Coordinator) {
        uiViewController.stopScanning()
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var parent: BarcodeScannerView
        private var completed = false
        init(_ parent: BarcodeScannerView) { self.parent = parent }
        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !completed else { return }
            for item in addedItems {
                if case .barcode(let code) = item, let value = code.payloadStringValue,
                   OpenFoodFacts.validBarcode(value) {
                    completed = true
                    dataScanner.stopScanning()
                    let format: BarcodeFormat
                    if code.observation.symbology == .upce { format = .upce }
                    else if code.observation.symbology == .ean8 { format = .ean8 }
                    else { format = .automatic }
                    parent.onCode(value, format)
                    return
                }
            }
        }
        func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            guard !completed else { return }
            completed = true
            parent.onError("Camera scanning became unavailable. Enter the barcode manually.")
        }
    }
}
