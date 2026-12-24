import Foundation
import SwiftUI

@MainActor
final class JournalStore: ObservableObject {
    @Published private(set) var journal = Journal()
    @Published private(set) var ready = false
    @Published var errorMessage: String?
    private var file: URL?

    init() { load() }

    func load() {
        do {
            let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
            let folder = root.appendingPathComponent("Salus", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let location = folder.appendingPathComponent("journal-v1.json")
            if FileManager.default.fileExists(atPath: location.path) {
                journal = try JSONDecoder().decode(Journal.self, from: Data(contentsOf: location))
            } else {
                journal = Journal()
            }
            // Upgrade the library in memory only; the next successful save writes the same journal file atomically.
            if journal.catalog == nil {
                var library: [CatalogFood] = []
                for i in journal.foods.indices {
                    let entry = journal.foods[i]
                    let id = "manual:" + entry.id.uuidString
                    library.append(CatalogFood(id: id, name: entry.name, nutrition: entry.nutrition,
                                               reference: entry.serving.isEmpty ? "1 recorded portion" : entry.serving,
                                               lastUsed: entry.date))
                    journal.foods[i].catalogID = id
                }
                journal.catalog = library
            }
            file = location
            ready = true
            errorMessage = nil
        } catch {
            // Never treat unreadable existing data as an empty journal or overwrite it.
            ready = false
            errorMessage = "Your records could not be opened. Existing data has not been overwritten. Try again after unlocking your device."
        }
    }

    @discardableResult
    func change(_ operation: (inout Journal) -> Void) -> Bool {
        guard ready, let file else { return false }
        var draft = journal
        operation(&draft)
        do {
            let data = try JSONEncoder().encode(draft)
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            journal = draft
            return true
        } catch {
            errorMessage = "The journal could not be saved. Your last saved records were kept. Please try again."
            return false
        }
    }

    func foods(on date: Date) -> [FoodEntry] {
        journal.foods.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            .sorted { $0.date < $1.date }
    }
    func water(on date: Date) -> [WaterEntry] {
        journal.water.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            .sorted { $0.date > $1.date }
    }
    func doses(on date: Date) -> [DoseEntry] {
        journal.doses.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            .sorted { $0.date > $1.date }
    }
    func total(on date: Date) -> Nutrition {
        foods(on: date).reduce(Nutrition()) { $0 + $1.nutrition }
    }
    func upsertFood(_ entry: FoodEntry) -> Bool {
        guard !entry.name.trimmed.isEmpty, entry.nutrition.valid else { return false }
        return change { journal in
            var record = entry
            var catalog = journal.catalog ?? []
            if let id = record.catalogID, let index = catalog.firstIndex(where: { $0.id == id }) {
                catalog[index].lastUsed = Date()
            } else {
                let id = "manual:" + record.id.uuidString
                record.catalogID = id
                let custom = CatalogFood(id: id, name: record.name, nutrition: record.nutrition,
                                         reference: record.serving.isEmpty ? "1 recorded portion" : record.serving,
                                         lastUsed: Date())
                if let index = catalog.firstIndex(where: { $0.id == id }) { catalog[index] = custom }
                else { catalog.append(custom) }
            }
            journal.catalog = catalog
            if let index = journal.foods.firstIndex(where: { $0.id == record.id }) {
                journal.foods[index] = record
            } else { journal.foods.append(record) }
        }
    }
    var catalog: [CatalogFood] { journal.catalog ?? [] }

    func cache(_ results: [CatalogFood]) {
        guard !results.isEmpty else { return }
        change { journal in
            var items = journal.catalog ?? []
            for item in results {
                if let index = items.firstIndex(where: { $0.id == item.id }) {
                    var updated = item
                    updated.favorite = items[index].favorite
                    updated.lastUsed = items[index].lastUsed
                    items[index] = updated
                } else { items.append(item) }
            }
            let retained = items.filter { $0.favorite || $0.lastUsed != nil || !$0.isOnline || $0.id.hasPrefix("corrected:") }
            let unused = items.filter { !$0.favorite && $0.lastUsed == nil && $0.isOnline && !$0.id.hasPrefix("corrected:") }
                .sorted { $0.cachedAt > $1.cachedAt }
            journal.catalog = retained + Array(unused.prefix(400))
        }
    }
    func toggleFavorite(_ food: CatalogFood) {
        change { journal in
            var items = journal.catalog ?? []
            if let index = items.firstIndex(where: { $0.id == food.id }) { items[index].favorite.toggle() }
            else { var item = food; item.favorite = true; items.append(item) }
            journal.catalog = items
        }
    }


    func barcodeCorrection(_ code: String) -> CatalogFood? {
        catalog.first { $0.id == "corrected:" + BarcodeNormalizer.canonical(code) }
    }
    func saveCorrection(_ original: CatalogFood, code: String) {
        var snapshot = original
        snapshot.originalSource = original.sourceName
        snapshot.id = "corrected:" + BarcodeNormalizer.canonical(code)
        snapshot.barcode = code
        snapshot.favorite = true
        change { journal in
            var items = journal.catalog ?? []
            items.removeAll { $0.id == snapshot.id }
            items.append(snapshot)
            journal.catalog = items
            journal.rejectedBarcodes?[BarcodeNormalizer.canonical(code)] = nil
        }
    }
    func removeCorrection(_ code: String) {
        change { $0.catalog?.removeAll { $0.id == "corrected:" + BarcodeNormalizer.canonical(code) } }
    }
    func rejectMatch(_ food: CatalogFood, code: String) {
        change { journal in
            var rejected = journal.rejectedBarcodes ?? [:]
            let key = BarcodeNormalizer.canonical(code)
            var ids = rejected[key] ?? []
            if !ids.contains(food.id) { ids.append(food.id) }
            rejected[key] = ids
            journal.rejectedBarcodes = rejected
        }
    }
    func isRejected(_ food: CatalogFood, code: String) -> Bool {
        journal.rejectedBarcodes?[BarcodeNormalizer.canonical(code)]?.contains(food.id) == true
    }
    func clearRejections(_ code: String) {
        change { $0.rejectedBarcodes?[BarcodeNormalizer.canonical(code)] = nil }
    }

    var fastingEnabled: Bool { journal.showFasting ?? false }
    var fastingRecords: [FastingRecord] { journal.fastingRecords ?? [] }
    var activeFast: FastingRecord? { fastingRecords.first { $0.end == nil } }
    var fastingFoodBehavior: FastingFoodBehavior { journal.fastingFoodBehavior ?? .ask }

    @discardableResult
    func saveFast(_ record: FastingRecord) -> Bool {
        if let message = FastingHistory.validation(record, in: fastingRecords) {
            errorMessage = message
            return false
        }
        return change { journal in
            var records = journal.fastingRecords ?? []
            if let index = records.firstIndex(where: { $0.id == record.id }) {
                records[index] = record
            } else { records.append(record) }
            journal.fastingRecords = records
        }
    }
    @discardableResult
    func closeFast(at date: Date = Date()) -> Bool {
        guard var record = activeFast else { return false }
        record.end = date
        return saveFast(record)
    }
    @discardableResult
    func removeFast(_ id: UUID) -> Bool {
        change { $0.fastingRecords?.removeAll { $0.id == id } }
    }

    func upsertMedication(_ entry: Medication) -> Bool {
        guard !entry.name.trimmed.isEmpty else { return false }
        return change { journal in
            if let index = journal.medications.firstIndex(where: { $0.id == entry.id }) {
                journal.medications[index] = entry
            } else { journal.medications.append(entry) }
        }
    }
    func upsertDose(_ entry: DoseEntry) -> Bool {
        change { journal in
            if let index = journal.doses.firstIndex(where: { $0.id == entry.id }) {
                journal.doses[index] = entry
            } else { journal.doses.append(entry) }
        }
    }
}
