import Foundation

enum Meal: String, Codable, CaseIterable, Identifiable {
    case breakfast = "Breakfast", lunch = "Lunch", dinner = "Dinner", snack = "Snacks"
    var id: String { rawValue }
}
enum MedicationKind: String, Codable, CaseIterable, Identifiable {
    case regular = "General medication", glp1 = "GLP-1"
    var id: String { rawValue }
}
enum DoseStatus: String, Codable, CaseIterable, Identifiable {
    case taken = "Taken", skipped = "Skipped", missed = "Missed"
    var id: String { rawValue }
}
enum Nutrient: String, Codable, CaseIterable, Identifiable {
    case calories, protein, carbs, fat, fiber
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var unit: String { self == .calories ? "kcal" : "g" }
    var key: WritableKeyPath<Nutrition, Double> {
        switch self {
        case .calories: return \.calories
        case .protein: return \.protein
        case .carbs: return \.carbs
        case .fat: return \.fat
        case .fiber: return \.fiber
        }
    }
}
struct Nutrition: Codable {
    var calories = 0.0
    var protein = 0.0
    var carbs = 0.0
    var fat = 0.0
    var fiber = 0.0
    // Optional for v0.1 JSON migration. Old totals are preserved as recorded.
    var unknown: Set<Nutrient>?
    static var blank: Self { .init(unknown: Set(Nutrient.allCases)) }

    func known(_ nutrient: Nutrient) -> Bool { !(unknown ?? []).contains(nutrient) }
    mutating func set(_ nutrient: Nutrient, _ value: Double?) {
        var missing = unknown ?? []
        if let value, value.isFinite, value >= 0 {
            self[keyPath: nutrient.key] = value
            missing.remove(nutrient)
        } else {
            self[keyPath: nutrient.key] = 0
            missing.insert(nutrient)
        }
        unknown = missing
    }
    func text(_ nutrient: Nutrient) -> String {
        let value = self[keyPath: nutrient.key]
        if !known(nutrient) {
            return value > 0 ? value.display + " " + nutrient.unit + " (partial)" : "Unknown"
        }
        return value.display + " " + nutrient.unit
    }
    func scaled(by multiplier: Double) -> Self {
        var result = self
        for nutrient in Nutrient.allCases { result[keyPath: nutrient.key] *= multiplier }
        return result
    }

    var valid: Bool {
        [calories, protein, carbs, fat, fiber].allSatisfy { $0.isFinite && $0 >= 0 }
    }
    static func + (lhs: Self, rhs: Self) -> Self {
        .init(calories: lhs.calories + rhs.calories, protein: lhs.protein + rhs.protein,
              carbs: lhs.carbs + rhs.carbs, fat: lhs.fat + rhs.fat, fiber: lhs.fiber + rhs.fiber, unknown: (lhs.unknown ?? []).union(rhs.unknown ?? []))
    }
}
struct FoodEntry: Codable, Identifiable {
    var id = UUID()
    var name = ""
    var serving = ""
    var meal = Meal.breakfast
    var date = Date()
    var nutrition = Nutrition()
    var catalogID: String?
}
struct WaterEntry: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var ounces = 0.0
}
struct Medication: Codable, Identifiable {
    var id = UUID()
    var name = ""
    var kind = MedicationKind.regular
    var prescribedDose = ""
    var notes = ""
    // Manually entered event; not a recurring schedule or medical recommendation.
    var nextPlannedDate: Date?
}
struct DoseEntry: Codable, Identifiable {
    var id = UUID()
    var medicationID: UUID
    var medicationName: String
    var kind: MedicationKind
    var date = Date()
    var status = DoseStatus.taken
    var recordedDose = ""
    var site = ""
    var notes = ""
}
struct WeightEntry: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var pounds = 0.0
}
struct Journal: Codable {
    var foods: [FoodEntry] = []
    var water: [WaterEntry] = []
    var medications: [Medication] = []
    var doses: [DoseEntry] = []
    var weights: [WeightEntry] = []
    var catalog: [CatalogFood]?
    var rejectedBarcodes: [String: [String]]?
    var showFood = true
    var showWater = true
    var showMedications = true
    var showWeight = true
    // Optional fields preserve decoding of all earlier journals.
    var showFasting: Bool?
    var fastingRecords: [FastingRecord]?
    var fastingFoodBehavior: FastingFoodBehavior?
}
extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
extension Double {
    var display: String { formatted(.number.precision(.fractionLength(0...1))) }
}
