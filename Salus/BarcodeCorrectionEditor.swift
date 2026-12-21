import SwiftUI

struct BarcodeCorrectionEditor: View {
    @Environment(\.dismiss) private var dismiss
    let code: String
    let onSave: (CatalogFood) -> Void
    @State private var name = ""
    @State private var brand = ""
    @State private var serving = ""
    @State private var nutrition = Nutrition.blank
    var body: some View {
        NavigationStack {
            Form {
                Section("Correct product") {
                    LabeledContent("Barcode", value: code)
                    TextField("Product name", text: $name)
                    TextField("Brand (optional)", text: $brand)
                    TextField("Label serving (e.g. 12 fl oz)", text: $serving)
                }
                Section {
                    ForEach(Nutrient.allCases) { nutrient in
                        let known = Binding(get: { nutrition.known(nutrient) },
                                            set: { nutrition.set(nutrient, $0 ? 0 : nil) })
                        Toggle(nutrient.title + " known", isOn: known)
                        if known.wrappedValue {
                            NutrientField(label: nutrient.title, unit: nutrient.unit,
                                          value: Binding(get: { nutrition[keyPath: nutrient.key] },
                                                         set: { nutrition[keyPath: nutrient.key] = $0 }))
                        }
                    }
                } header: { Text("Nutrition per label serving") }
                footer: { Text("Enter values from the label. Unknown nutrients stay unknown. This correction is stored locally and takes precedence when you scan this barcode.") }
            }
            .navigationTitle("Barcode correction")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let food = CatalogFood(id: "manual:" + UUID().uuidString, name: name.trimmed,
                                               brand: brand.trimmed, barcode: code, nutrition: nutrition,
                                               reference: serving.trimmed)
                        onSave(food)
                        dismiss()
                    }
                    .disabled(name.trimmed.isEmpty || serving.trimmed.isEmpty || !nutrition.valid)
                }
            }
        }
    }
}
