import Foundation

@main
struct CatalogTests {
    static func main() throws {
        let old = """
        {"foods":[{"id":"12345678-1234-1234-1234-123456789ABC","name":"Original","serving":"1 bowl","meal":"Lunch","date":0,"nutrition":{"calories":200,"protein":8,"carbs":30,"fat":3,"fiber":2}}],"water":[],"medications":[],"doses":[],"weights":[],"showFood":true,"showWater":true,"showMedications":true,"showWeight":true}
        """
        let decoded = try JSONDecoder().decode(Journal.self, from: Data(old.utf8))
        precondition(decoded.foods.count == 1)
        precondition(decoded.foods[0].nutrition.calories == 200)
        precondition(decoded.foods[0].nutrition.known(.fiber))
        precondition(decoded.catalog == nil)
        let product: [String: Any] = [
            "code": "0123456789012", "product_name": "Test product",
            "nutriments": ["energy-kcal_100g": 250, "proteins_100g": "10", "fat_100g": 0],
            "serving_quantity": "40", "serving_quantity_unit": "g"
        ]
        guard let food = OpenFoodFacts.parse(product) else { fatalError("Parsing failed") }
        precondition(food.nutrition.calories == 250)
        precondition(food.nutrition.known(.fat))
        precondition(!food.nutrition.known(.carbs))
        precondition(food.servingQuantity == 40)
        let portion = food.nutrition.scaled(by: 0.4)
        precondition(portion.calories == 100)
        precondition(portion.protein == 4)
        precondition(!portion.known(.fiber))
        let total = decoded.foods[0].nutrition + portion
        precondition(total.calories == 300)
        precondition(!total.known(.carbs))
        precondition(total.carbs == 30)
        precondition(OpenFoodFacts.validBarcode("0123456789012"))
        precondition(!OpenFoodFacts.validBarcode("1234"))
        precondition(!OpenFoodFacts.validBarcode("abcdefghijkl"))
        let persisted = try JSONEncoder().encode(food)
        let restored = try JSONDecoder().decode(CatalogFood.self, from: persisted)
        precondition(restored.id == food.id && !restored.nutrition.known(.carbs))
        precondition(BarcodeNormalizer.expandUPCE("01274600") == "012000007460")
        precondition(BarcodeNormalizer.normalize("01274600") == "012000007460")
        precondition(BarcodeNormalizer.normalize("01274600", format: .ean8) == nil)
        precondition(BarcodeNormalizer.normalize("96385074", format: .ean8) == "96385074")
        precondition(BarcodeNormalizer.normalize("0012000007460") == "012000007460")
        precondition(BarcodeNormalizer.equivalent("012000007460", "0012000007460"))
        precondition(!BarcodeNormalizer.equivalent("01274600", "012000007460"))
        precondition(BarcodeNormalizer.normalize("012000007461") == nil)
        let usda = AdditionalFoodSources.parseUSDA([
            "fdcId": 42, "description": "Test food", "gtinUpc": "012000007460",
            "servingSize": 30, "servingSizeUnit": "g",
            "foodNutrients": [
                ["nutrientId": 1008, "unitName": "KCAL", "value": 200],
                ["nutrientId": 1003, "unitName": "G", "value": 5]
            ]
        ])
        precondition(usda?.nutrition.calories == 200)
        precondition(usda?.nutrition.known(.fiber) == false)
        precondition(usda?.servingQuantity == 30)
        let now = Date(timeIntervalSince1970: 100000)
        let start = now.addingTimeInterval(-3600)
        let open = FastingRecord(start: start)
        precondition(open.elapsed(at: now) == 3600)
        precondition(FastingHistory.validation(open, in: [], now: now) == nil)
        precondition(FastingHistory.validation(FastingRecord(start: now), in: [open], now: now) != nil)
        let invalid = FastingRecord(start: start, end: start.addingTimeInterval(-1))
        precondition(FastingHistory.validation(invalid, in: [], now: now) != nil)
        let finished = FastingRecord(start: start, end: now)
        precondition(FastingHistory.validation(finished, in: [], now: now) == nil)
        let overlapping = FastingRecord(start: start.addingTimeInterval(20), end: now)
        precondition(FastingHistory.validation(overlapping, in: [finished], now: now) != nil)
        var journal = Journal()
        journal.fastingRecords = [finished]
        let roundTrip = try JSONDecoder().decode(Journal.self, from: JSONEncoder().encode(journal))
        precondition(roundTrip.fastingRecords?.first?.id == finished.id)
        print("Catalog, migration, nutrition, UPC-E, USDA and fasting journal tests passed.")
    }
}
