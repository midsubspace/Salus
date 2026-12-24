import SwiftUI

struct FoodView: View {
    @EnvironmentObject private var store: JournalStore
    @Binding var date: Date
    @State private var food: FoodEntry?
    @State private var water: WaterEntry?

    var body: some View {
        List {
            Section { DaySelector(date: $date) }
            if store.journal.showFood {
                Section("Daily totals") {
                    let total = store.total(on: date)
                    LabeledContent("Calories", value: total.text(.calories))
                    LabeledContent("Protein", value: total.text(.protein))
                    LabeledContent("Carbs", value: total.text(.carbs))
                    LabeledContent("Fat", value: total.text(.fat))
                    LabeledContent("Fiber", value: total.text(.fiber))
                }
                ForEach(Meal.allCases) { meal in
                    Section(meal.rawValue) {
                        ForEach(store.foods(on: date).filter { $0.meal == meal }) { entry in
                            Button { food = entry } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(entry.name).foregroundStyle(.primary)
                                        if !entry.serving.isEmpty {
                                            Text(entry.serving).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Text(entry.nutrition.text(.calories)).foregroundStyle(.secondary)
                                }
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    store.change { $0.foods.removeAll { $0.id == entry.id } }
                                } label: { Label("Delete", systemImage: "trash") }
                            }
                        }
                        Button { food = FoodEntry(meal: meal, date: date, nutrition: .blank) } label: {
                            Label("Add food", systemImage: "plus.circle")
                        }
                    }
                }
            }
            if store.journal.showWater {
                Section("Water") {
                    LabeledContent("Total", value: store.water(on: date).reduce(0) { $0 + $1.ounces }.display + " fl oz")
                    ForEach(store.water(on: date)) { entry in
                        Button { water = entry } label: {
                            HStack {
                                Text(entry.ounces.display + " fl oz").foregroundStyle(.primary)
                                Spacer()
                                Text(entry.date, style: .time).foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                store.change { $0.water.removeAll { $0.id == entry.id } }
                            } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                    Button { water = WaterEntry(date: date, ounces: 8) } label: {
                        Label("Log water", systemImage: "plus.circle")
                    }
                }
            }
        }
        .navigationTitle("Food diary")
        .sheet(item: $food) { FoodEditor(entry: $0).environmentObject(store) }
        .sheet(item: $water) { WaterEditor(entry: $0).environmentObject(store) }
    }
}

struct FoodEditor: View {
    @EnvironmentObject private var store: JournalStore
    @Environment(\.dismiss) private var dismiss
    @State var entry: FoodEntry
    @State private var showCatalog = false
    @State private var askCloseFast = false
    @State private var picked: CatalogFood?
    @State private var amount = 100.0
    @State private var portionUnit = "g"
    private var canSave: Bool {
        !entry.name.trimmed.isEmpty && entry.nutrition.valid &&
        (picked == nil || (amount.isFinite && amount > 0))
    }
    private func applyPortion() {
        guard let food = picked, amount.isFinite, amount > 0 else { return }
        let multiplier: Double
        if food.isOnline {
            if portionUnit == "servings", let size = food.servingQuantity {
                multiplier = amount * size / 100
                entry.serving = amount.display + " × " + size.display + " " + (food.servingUnit ?? "")
            } else {
                multiplier = amount / 100
                entry.serving = amount.display + " " + portionUnit
            }
        } else {
            multiplier = amount
            entry.serving = amount.display + " × " + food.reference
        }
        entry.nutrition = food.nutrition.scaled(by: multiplier)
    }
    private func select(_ food: CatalogFood) {
        picked = food.identificationOnly ? nil : food
        entry.catalogID = food.id
        entry.name = food.name + (food.brand.isEmpty ? "" : " · " + food.brand)
        if food.identificationOnly {
            entry.serving = ""
            entry.nutrition = .blank
            showCatalog = false
            return
        }
        if food.isOnline {
            if food.servingQuantity != nil { portionUnit = "servings"; amount = 1 }
            else { portionUnit = "g"; amount = 100 }
        } else { portionUnit = "portions"; amount = 1 }
        applyPortion()
        showCatalog = false
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { showCatalog = true } label: { Label("Search, scan or choose saved food", systemImage: "barcode.viewfinder") }
                }
                if let picked {
                    Section {
                        if picked.isOnline {
                            Picker("Amount unit", selection: $portionUnit) {
                                Text("Grams").tag("g")
                                if !picked.id.hasPrefix("usda:") && picked.originalSource != FoodSource.usda.rawValue { Text("Milliliters").tag("mL") }
                                if picked.servingQuantity != nil { Text("Label servings").tag("servings") }
                            }
                        }
                        NutrientField(label: "Quantity", unit: portionUnit, value: $amount)
                        LabeledContent("Reference", value: picked.reference)
                        Button("Switch to manual entry") {
                            self.picked = nil
                            entry.catalogID = nil
                        }
                    } header: { Text("Portion") }
                    footer: {
                        Text(picked.isOnline ? "Choose the same weight or volume basis shown on the package. Grams and milliliters are not converted. Changing the quantity recalculates the nutrition below." : "Adjust the number of saved portions. Changing the quantity recalculates the nutrition below.")
                    }
                }
                Section("Food") {
                    TextField("Food name", text: $entry.name)
                    TextField("Serving (e.g. 1 cup)", text: $entry.serving)
                    Picker("Meal", selection: $entry.meal) {
                        ForEach(Meal.allCases) { Text($0.rawValue).tag($0) }
                    }
                    DatePicker("Date and time", selection: $entry.date)
                }
                Section {
                    ForEach(Nutrient.allCases) { nutrient in
                        let known = Binding(
                            get: { entry.nutrition.known(nutrient) },
                            set: { enabled in entry.nutrition.set(nutrient, enabled ? 0 : nil) }
                        )
                        VStack(alignment: .leading, spacing: 5) {
                            Toggle(nutrient.title + " known", isOn: known)
                                .font(.subheadline)
                            if known.wrappedValue {
                                NutrientField(label: nutrient.title, unit: nutrient.unit,
                                              value: Binding(get: { entry.nutrition[keyPath: nutrient.key] },
                                                             set: { entry.nutrition[keyPath: nutrient.key] = $0 }))
                            }
                        }
                    }
                } header: { Text("Nutrition for recorded serving") }
                footer: { Text("Enter the nutrition for the full portion recorded. Unknown nutrients remain unknown; daily totals may be partial. Verify database values against the product label.") }
            }
            .onChange(of: amount) { _, _ in applyPortion() }
            .onChange(of: portionUnit) { _, _ in applyPortion() }
            .sheet(isPresented: $showCatalog) {
                FoodPickerView(onSelect: select).environmentObject(store)
            }
            .alert("Update fasting record?", isPresented: $askCloseFast) {
                Button("End record at food time") { store.closeFast(at: entry.date); dismiss() }
                Button("Leave record unchanged", role: .cancel) { dismiss() }
            } message: { Text("Your food entry is already saved. Record the end if appropriate; eating is never restricted by this journal.") }
            .navigationTitle("Food entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        entry.name = entry.name.trimmed
                        let newEntry = !store.journal.foods.contains { $0.id == entry.id }
                        if store.upsertFood(entry) {
                            if newEntry, store.fastingEnabled, let active = store.activeFast,
                               entry.date >= active.start, entry.date <= Date() {
                                switch store.fastingFoodBehavior {
                                case .ask: askCloseFast = true
                                case .end: store.closeFast(at: entry.date); dismiss()
                                case .independent: dismiss()
                                }
                            } else { dismiss() }
                        }
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}

struct NutrientField: View {
    var label: String
    var unit: String
    @Binding var value: Double
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            TextField(label, value: $value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel(label + " in " + unit)
            Text(unit).foregroundStyle(.secondary)
        }
    }
}

struct WaterEditor: View {
    @EnvironmentObject private var store: JournalStore
    @Environment(\.dismiss) private var dismiss
    @State var entry: WaterEntry

    var body: some View {
        NavigationStack {
            Form {
                NutrientField(label: "Amount", unit: "fl oz", value: $entry.ounces)
                DatePicker("Date and time", selection: $entry.date)
            }
            .navigationTitle("Water entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if store.change({ journal in
                            if let i = journal.water.firstIndex(where: { $0.id == entry.id }) {
                                journal.water[i] = entry
                            } else { journal.water.append(entry) }
                        }) { dismiss() }
                    }.disabled(!entry.ounces.isFinite || entry.ounces <= 0)
                }
            }
        }
    }
}
