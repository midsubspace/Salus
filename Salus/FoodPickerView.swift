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
                    TextField("Food or brand", text: $term)
                        .submitLabel(.search)
                        .onSubmit { search() }
                    Button { search() } label: { Label("Search Open Food Facts", systemImage: "magnifyingglass") }
                        .disabled(busy || term.trimmed.count < 2)
                    TextField("Enter barcode", text: $barcode)
                        .keyboardType(.numberPad)
                    Button { lookup(barcode.trimmed) } label: { Label("Look up barcode", systemImage: "barcode") }
                        .disabled(busy || barcode.trimmed.isEmpty)
                    Button { camera() } label: { Label("Scan with camera", systemImage: "barcode.viewfinder") }
                        .disabled(busy)
                } header: { Text("Find food") }
                footer: { Text("Search sends the entered term or barcode to Open Food Facts. Previously loaded foods are available offline.") }
                if busy {
                    Section { ProgressView("Looking up food…") }
                }
                if let status {
                    Section { Text(status).foregroundStyle(.secondary) }
                }
                if !results.isEmpty {
                    Section("Online results") {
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
                    BarcodeScannerView(onCode: { code in
                        barcode = code
                        scanner = false
                        lookup(code)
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
            .onDisappear { if !scanner { task?.cancel() } }
        }
    }

    private func foodRow(_ food: CatalogFood) -> some View {
        HStack {
            Button { onSelect(food) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(food.name).foregroundStyle(.primary)
                    if !food.brand.isEmpty { Text(food.brand).font(.caption).foregroundStyle(.secondary) }
                    Text(food.nutrition.text(.calories) + " · " + food.reference)
                        .font(.caption).foregroundStyle(.secondary)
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
        }
    }

    private func search() {
        let query = term.trimmed
        guard !busy, query.count >= 2 else { return }
        results = []
        status = nil
        busy = true
        task = Task { @MainActor in
            defer { busy = false }
            do {
                let fetched = try await OpenFoodFacts.search(query)
                try Task.checkCancellation()
                store.cache(fetched)
                results = fetched
                if fetched.isEmpty { status = "No online matches. Try a different search or enter food manually." }
            } catch is CancellationError {} catch {
                status = error.localizedDescription
            }
        }
    }
    private func lookup(_ code: String) {
        guard !busy else { return }
        guard OpenFoodFacts.validBarcode(code) else { status = FoodLookupError.invalidBarcode.localizedDescription; return }
        results = []
        status = nil
        let normalized = code.count == 13 && code.hasPrefix("0") ? String(code.dropFirst()) : code
        if let match = store.catalog.first(where: { $0.barcode == code || $0.barcode == normalized }) {
            results = [match]
            status = "Found in your offline cache."
            return
        }
        busy = true
        task = Task { @MainActor in
            defer { busy = false }
            do {
                let food = try await OpenFoodFacts.barcode(code)
                try Task.checkCancellation()
                if let food { store.cache([food]); results = [food] }
                else { status = "Barcode not found. Enter the food manually using the package label." }
            } catch is CancellationError {} catch { status = error.localizedDescription }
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
    let onCode: (String) -> Void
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
                    parent.onCode(value)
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
