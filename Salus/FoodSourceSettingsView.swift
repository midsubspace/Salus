import SwiftUI
import Security

enum USDAKeyStore {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.midsubspace.salus.fooddata",
        kSecAttrAccount as String: "usda"
    ]
    static func read() -> String {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var object: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &object) == errSecSuccess,
              let data = object as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
    static func save(_ value: String) -> Bool {
        if value.isEmpty {
            let result = SecItemDelete(query as CFDictionary)
            return result == errSecSuccess || result == errSecItemNotFound
        }
        let data = Data(value.utf8)
        let result = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if result == errSecSuccess { return true }
        guard result == errSecItemNotFound else { return false }
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}

struct FoodSourceSettingsView: View {
    @AppStorage("source.off") private var off = true
    @AppStorage("source.usda") private var usda = true
    @AppStorage("source.upc") private var upc = true
    @AppStorage("source.mode") private var mode = SourceMode.automatic.rawValue
    @AppStorage("source.preferred") private var preferred = FoodSource.off.rawValue
    @AppStorage("source.images") private var images = true
    @State private var key = ""
    @State private var message: String?
    var body: some View {
        Form {
            Section("Lookup preference") {
                Picker("Search mode", selection: $mode) {
                    ForEach(SourceMode.allCases) { Text($0.rawValue).tag($0.rawValue) }
                }
                if mode == SourceMode.preferred.rawValue {
                    Picker("Preferred source", selection: $preferred) {
                        ForEach(FoodSource.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                }
                Text("Automatic compares enabled sources. Preferred first changes their order. Choose each search lets you select one enabled source. Personal barcode corrections take precedence.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Data sources") {
                Toggle("Open Food Facts", isOn: $off)
                Toggle("USDA FoodData Central", isOn: $usda)
                Toggle("UPCitemdb (barcode only)", isOn: $upc)
                Toggle("Show remote product images", isOn: $images)
            }
            Section("USDA API key") {
                SecureField("Optional personal API key", text: $key)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Save API key") {
                    message = USDAKeyStore.save(key.trimmed) ? "Saved on this device." : "Could not save the API key."
                }
                Button("Remove API key", role: .destructive) {
                    if USDAKeyStore.save("") { key = ""; message = "Removed. Using USDA demo access." }
                    else { message = "Could not remove the key." }
                }
                if let message { Text(message).foregroundStyle(.secondary) }
                Link("Get a free USDA API key", destination: URL(string: "https://fdc.nal.usda.gov/api-guide/")!)
                Text("Without a key, Salus uses USDA's limited DEMO_KEY. A personal key is stored in the device Keychain, not in the journal or GitHub.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Sources") {
                Link("Open Food Facts (ODbL)", destination: URL(string: "https://world.openfoodfacts.org/data")!)
                Link("USDA FoodData Central (CC0)", destination: URL(string: "https://fdc.nal.usda.gov/")!)
                Link("UPCitemdb API (limited free tier)", destination: URL(string: "https://www.upcitemdb.com/api/explorer")!)
                Text("UPCitemdb can identify a product but does not provide dependable nutrition facts. Verify results against your package label.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Food databases")
        .onAppear { key = USDAKeyStore.read() }
    }
}
