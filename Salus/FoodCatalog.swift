import Foundation

struct CatalogFood: Codable, Identifiable {
    var id: String
    var name: String
    var brand: String = ""
    var barcode: String?
    var nutrition: Nutrition
    var reference: String // per 100 g/mL, or one manually recorded portion
    var servingQuantity: Double?
    var servingUnit: String?
    var isOnline: Bool = false
    var favorite: Bool = false
    var lastUsed: Date?
    var cachedAt = Date()
    var imageURL: String?
    var originalSource: String?
    var sourceName: String {
        if id.hasPrefix("corrected:") { return "Personal correction" + (originalSource.map { " · " + $0 } ?? "") }
        if id.hasPrefix("off:") { return "Open Food Facts" }
        if id.hasPrefix("usda:") { return "USDA FoodData Central" }
        if id.hasPrefix("upc:") { return "UPCitemdb · identification only" }
        return "Local food"
    }
    var identificationOnly: Bool { id.hasPrefix("upc:") || originalSource?.hasPrefix("UPCitemdb") == true }
    var secureImageURL: URL? {
        guard let imageURL, let url = URL(string: imageURL), url.scheme == "https" else { return nil }
        return url
    }
}

actor FoodSearchThrottle {
    static let shared = FoodSearchThrottle()
    private var last: Date?
    func allow() -> Bool {
        if let last, Date().timeIntervalSince(last) < 7 { return false }
        last = Date()
        return true
    }
}

enum FoodLookupError: LocalizedError {
    case invalidBarcode, throttled, unavailable, invalidResponse
    var errorDescription: String? {
        switch self {
        case .invalidBarcode: return "Enter a valid 8, 12, 13 or 14 digit barcode."
        case .throttled: return "Please wait a few seconds before searching again."
        case .unavailable: return "The requested food source is unavailable. Try cached foods or manual entry."
        case .invalidResponse: return "The food database returned an unexpected response. Try manual entry."
        }
    }
}

enum OpenFoodFacts {
    static let fields = "code,product_name,brands,nutriments,serving_size,serving_quantity,serving_quantity_unit,image_front_small_url"
    static func validBarcode(_ value: String) -> Bool {
        [8, 12, 13, 14].contains(value.count) && value.utf8.allSatisfy { (48...57).contains($0) }
    }
    private static func request(path: String, query: [URLQueryItem]) async throws -> [String: Any] {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "world.openfoodfacts.org"
        components.path = path
        components.queryItems = query
        guard let url = components.url else { throw FoodLookupError.invalidResponse }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("Salus/0.3.0 (https://github.com/midsubspace/Salus)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw FoodLookupError.unavailable }
        if http.statusCode == 404 { return [:] }
        guard (200..<300).contains(http.statusCode) else { throw FoodLookupError.unavailable }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw FoodLookupError.invalidResponse
        }
        return json
    }
    static func search(_ term: String) async throws -> [CatalogFood] {
        guard await FoodSearchThrottle.shared.allow() else { throw FoodLookupError.throttled }
        let json = try await request(path: "/cgi/search.pl", query: [
            .init(name: "search_terms", value: term), .init(name: "search_simple", value: "1"),
            .init(name: "action", value: "process"), .init(name: "json", value: "1"),
            .init(name: "page_size", value: "25"), .init(name: "fields", value: fields)
        ])
        guard let products = json["products"] as? [[String: Any]] else { throw FoodLookupError.invalidResponse }
        var seen = Set<String>()
        return products.compactMap(parse).filter { seen.insert($0.id).inserted }
    }
    static func barcode(_ value: String) async throws -> CatalogFood? {
        guard validBarcode(value) else { throw FoodLookupError.invalidBarcode }
        let json = try await request(path: "/api/v2/product/" + value, query: [.init(name: "fields", value: fields)])
        if let product = json["product"] as? [String: Any], let result = parse(product),
           BarcodeNormalizer.equivalent(result.barcode ?? "", value) { return result }
        // Try the equivalent UPC-A/EAN-13 representation, never the compressed UPC-E as EAN-8.
        let alternate: String? = value.count == 12 ? "0" + value :
            (value.count == 13 && value.hasPrefix("0") ? String(value.dropFirst()) : nil)
        if let alternate {
            let retry = try await request(path: "/api/v2/product/" + alternate, query: [.init(name: "fields", value: fields)])
            if let product = retry["product"] as? [String: Any], let result = parse(product),
               BarcodeNormalizer.equivalent(result.barcode ?? "", value) { return result }
        }
        return nil
    }
    static func number(_ any: Any?) -> Double? {
        let value: Double?
        if let number = any as? NSNumber { value = number.doubleValue }
        else if let string = any as? String { value = Double(string) }
        else { value = nil }
        guard let value, value.isFinite, value >= 0 else { return nil }
        return value
    }
    static func parse(_ product: [String: Any]) -> CatalogFood? {
        guard let code = product["code"] as? String, !code.isEmpty else { return nil }
        let name = (product["product_name"] as? String ?? "").trimmed
        guard !name.isEmpty else { return nil }
        let n = product["nutriments"] as? [String: Any] ?? [:]
        var nutrition = Nutrition.blank
        let kcal = number(n["energy-kcal_100g"]) ?? number(n["energy-kj_100g"]).map { $0 / 4.184 }
        nutrition.set(.calories, kcal)
        nutrition.set(.protein, number(n["proteins_100g"]))
        nutrition.set(.carbs, number(n["carbohydrates_100g"]))
        nutrition.set(.fat, number(n["fat_100g"]))
        nutrition.set(.fiber, number(n["fiber_100g"]))
        let unit = (product["serving_quantity_unit"] as? String)?.lowercased()
        let qty = number(product["serving_quantity"])
        let servingValid = (unit == "g" || unit == "ml") && (qty ?? 0) > 0
        return CatalogFood(id: "off:" + code, name: name, brand: product["brands"] as? String ?? "",
                           barcode: code, nutrition: nutrition, reference: "100 g/mL (check label)",
                           servingQuantity: servingValid ? qty : nil, servingUnit: servingValid ? unit : nil,
                           isOnline: true, imageURL: product["image_front_small_url"] as? String)
    }
}
