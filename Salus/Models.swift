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
struct Nutrition: Codable {
    var calories = 0.0
    var protein = 0.0
    var carbs = 0.0
    var fat = 0.0
    var fiber = 0.0

    var valid: Bool {
        [calories, protein, carbs, fat, fiber].allSatisfy { $0.isFinite && $0 >= 0 }
    }
    static func + (lhs: Self, rhs: Self) -> Self {
        .init(calories: lhs.calories + rhs.calories, protein: lhs.protein + rhs.protein,
              carbs: lhs.carbs + rhs.carbs, fat: lhs.fat + rhs.fat, fiber: lhs.fiber + rhs.fiber)
    }
}
struct FoodEntry: Codable, Identifiable {
    var id = UUID()
    var name = ""
    var serving = ""
    var meal = Meal.breakfast
    var date = Date()
    var nutrition = Nutrition()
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
    var showFood = true
    var showWater = true
    var showMedications = true
    var showWeight = true
}
extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
extension Double {
    var display: String { formatted(.number.precision(.fractionLength(0...1))) }
}
