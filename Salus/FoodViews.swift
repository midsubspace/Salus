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
                    LabeledContent("Calories", value: total.calories.display + " kcal")
                    LabeledContent("Protein", value: total.protein.display + " g")
                    LabeledContent("Carbs", value: total.carbs.display + " g")
                    LabeledContent("Fat", value: total.fat.display + " g")
                    LabeledContent("Fiber", value: total.fiber.display + " g")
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
                                    Text(entry.nutrition.calories.display + " kcal").foregroundStyle(.secondary)
                                }
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    store.change { $0.foods.removeAll { $0.id == entry.id } }
                                } label: { Label("Delete", systemImage: "trash") }
                            }
                        }
                        Button { food = FoodEntry(meal: meal, date: date) } label: {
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

    var body: some View {
        NavigationStack {
            Form {
                Section("Food") {
                    TextField("Food name", text: $entry.name)
                    TextField("Serving (e.g. 1 cup)", text: $entry.serving)
                    Picker("Meal", selection: $entry.meal) {
                        ForEach(Meal.allCases) { Text($0.rawValue).tag($0) }
                    }
                    DatePicker("Date and time", selection: $entry.date)
                }
                Section {
                    NutrientField(label: "Calories", unit: "kcal", value: $entry.nutrition.calories)
                    NutrientField(label: "Protein", unit: "g", value: $entry.nutrition.protein)
                    NutrientField(label: "Carbs", unit: "g", value: $entry.nutrition.carbs)
                    NutrientField(label: "Fat", unit: "g", value: $entry.nutrition.fat)
                    NutrientField(label: "Fiber", unit: "g", value: $entry.nutrition.fiber)
                } header: { Text("Nutrition for recorded serving") }
                footer: { Text("Enter the nutrition for the full portion you recorded. Unknown values are currently counted as zero.") }
            }
            .navigationTitle("Food entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        entry.name = entry.name.trimmed
                        if store.upsertFood(entry) { dismiss() }
                    }
                    .disabled(entry.name.trimmed.isEmpty || !entry.nutrition.valid)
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
