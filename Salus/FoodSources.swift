import Foundation

enum BarcodeFormat: String, CaseIterable, Identifiable {
    case automatic = "Automatic", upce = "UPC-E", ean8 = "EAN-8"
    var id: String { rawValue }
}

enum BarcodeNormalizer {
    static func checksumValid(_ code: String) -> Bool {
        guard OpenFoodFacts.validBarcode(code), let check = code.last?.wholeNumberValue else { return false }
        let sum = code.dropLast().reversed().enumerated().reduce(0) {
            $0 + ($1.element.wholeNumberValue ?? 0) * ($1.offset.isMultiple(of: 2) ? 3 : 1)
        }
        return (10 - sum % 10) % 10 == check
    }

    static func expandUPCE(_ code: String) -> String? {
        guard code.count == 8, OpenFoodFacts.validBarcode(code) else { return nil }
        let d = Array(code)
        guard d[0] == "0" || d[0] == "1" else { return nil }
        let manufacturer: String
        let product: String
        switch d[6] {
        case "0", "1", "2":
            manufacturer = String([d[1], d[2], d[6]]) + "00"
            product = "00" + String([d[3], d[4], d[5]])
        case "3":
            manufacturer = String([d[1], d[2], d[3]]) + "00"
            product = "000" + String([d[4], d[5]])
        case "4":
            manufacturer = String([d[1], d[2], d[3], d[4]]) + "0"
            product = "0000" + String(d[5])
        default:
            manufacturer = String(d[1...5])
            product = "0000" + String(d[6])
        }
        let expanded = String(d[0]) + manufacturer + product + String(d[7])
        return checksumValid(expanded) ? expanded : nil
    }

    static func normalize(_ code: String, format: BarcodeFormat = .automatic) -> String? {
        guard OpenFoodFacts.validBarcode(code) else { return nil }
        if code.count == 8 {
            if format == .upce { return expandUPCE(code) }
            if format == .ean8 { return checksumValid(code) ? code : nil }
            let expanded = expandUPCE(code)
            let ean = checksumValid(code)
            // Ambiguous typed eight-digit codes must be explicitly disambiguated.
            if expanded != nil && ean { return nil }
            if let expanded { return expanded }
            return ean ? code : nil
        }
        guard checksumValid(code) else { return nil }
        // Strip only packaging-neutral leading zeros, preserve a true EAN-13 or GTIN-14.
        var normalized = code
        while normalized.count > 12 && normalized.hasPrefix("0") { normalized.removeFirst() }
        return normalized
    }

    static func canonical(_ code: String) -> String {
        String(repeating: "0", count: max(0, 14 - code.count)) + code
    }

    static func equivalent(_ left: String, _ right: String) -> Bool {
        canonical(left) == canonical(right)
    }
}

enum FoodSource: String, CaseIterable, Identifiable {
    case off = "Open Food Facts", usda = "USDA FoodData Central", upc = "UPCitemdb"
    var id: String { rawValue }
}

enum SourceMode: String, CaseIterable, Identifiable {
    case automatic = "Automatic", preferred = "Preferred first", manual = "Choose each search"
    var id: String { rawValue }
}

actor UPCThrottle {
    static let shared = UPCThrottle()
    private var last: Date?
    func allow() -> Bool {
        if let last, Date().timeIntervalSince(last) < 11 { return false }
        last = Date()
        return true
    }
}

enum AdditionalFoodSources {
    static func json(host: String, path: String, query: [URLQueryItem]) async throws -> [String: Any] {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        components.queryItems = query
        guard let url = components.url else { throw FoodLookupError.invalidResponse }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Salus/0.3.0 (https://github.com/midsubspace/Salus)", forHTTPHeaderField: "User-Agent")
        // Ephemeral configuration avoids storing an API key in URL caches.
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw FoodLookupError.unavailable }
        if response.statusCode == 404 { return [:] }
        if response.statusCode == 429 { throw FoodLookupError.throttled }
        guard (200..<300).contains(response.statusCode) else { throw FoodLookupError.unavailable }
        guard let result = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw FoodLookupError.invalidResponse }
        return result
    }

    static func usda(_ query: String, barcode: Bool, key: String) async throws -> [CatalogFood] {
        var params: [URLQueryItem] = [.init(name: "api_key", value: key.isEmpty ? "DEMO_KEY" : key),
                                      .init(name: "query", value: query), .init(name: "pageSize", value: "25")]
        if barcode { params.append(.init(name: "dataType", value: "Branded")) }
        let data = try await json(host: "api.nal.usda.gov", path: "/fdc/v1/foods/search", query: params)
        let foods = data["foods"] as? [[String: Any]] ?? []
        return foods.compactMap(parseUSDA).filter {
            !barcode || ($0.barcode.map { BarcodeNormalizer.equivalent($0, query) } ?? false)
        }
    }

    static func parseUSDA(_ item: [String: Any]) -> CatalogFood? {
        guard let id = item["fdcId"] as? NSNumber,
              let name = item["description"] as? String, !name.trimmed.isEmpty else { return nil }
        let nutrients = item["foodNutrients"] as? [[String: Any]] ?? []
        func nutrient(_ id: Int, unit: String) -> Double? {
            guard let row = nutrients.first(where: {
                ($0["nutrientId"] as? NSNumber)?.intValue == id &&
                ($0["unitName"] as? String)?.uppercased() == unit
            }) else { return nil }
            return OpenFoodFacts.number(row["value"])
        }
        var n = Nutrition.blank
        n.set(.calories, nutrient(1008, unit: "KCAL") ?? nutrient(1062, unit: "KJ").map { $0 / 4.184 })
        n.set(.protein, nutrient(1003, unit: "G"))
        n.set(.carbs, nutrient(1005, unit: "G"))
        n.set(.fat, nutrient(1004, unit: "G"))
        n.set(.fiber, nutrient(1079, unit: "G"))
        let unit = (item["servingSizeUnit"] as? String)?.lowercased()
        let quantity = OpenFoodFacts.number(item["servingSize"])
        let valid = unit == "g" && (quantity ?? 0) > 0
        return CatalogFood(id: "usda:" + id.stringValue, name: name,
                           brand: item["brandOwner"] as? String ?? item["brandName"] as? String ?? "",
                           barcode: item["gtinUpc"] as? String, nutrition: n,
                           reference: "100 g (USDA)", servingQuantity: valid ? quantity : nil,
                           servingUnit: valid ? unit : nil, isOnline: true)
    }

    static func upc(_ code: String) async throws -> [CatalogFood] {
        guard await UPCThrottle.shared.allow() else { throw FoodLookupError.throttled }
        let data = try await json(host: "api.upcitemdb.com", path: "/prod/trial/lookup",
                                  query: [.init(name: "upc", value: code)])
        return (data["items"] as? [[String: Any]] ?? []).compactMap { item in
            guard let title = item["title"] as? String, !title.trimmed.isEmpty else { return nil }
            let supplied = item["upc"] as? String ?? item["ean"] as? String ?? code
            guard BarcodeNormalizer.equivalent(supplied, code) else { return nil }
            let image = (item["images"] as? [String])?.first(where: { $0.hasPrefix("https://") })
            return CatalogFood(id: "upc:" + BarcodeNormalizer.canonical(code) + ":" + title,
                               name: title, brand: item["brand"] as? String ?? "",
                               barcode: supplied, nutrition: .blank, reference: "No nutrition data — enter label",
                               isOnline: true, imageURL: image)
        }
    }
}
