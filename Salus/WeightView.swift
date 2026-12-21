import SwiftUI

struct WeightView: View {
    @EnvironmentObject private var store: JournalStore
    @State private var entry: WeightEntry?
    var body: some View {
        List {
            if let latest = store.journal.weights.max(by: { $0.date < $1.date }) {
                Section("Latest measurement") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(latest.pounds.display + " lb").font(.largeTitle.bold())
                        Text(latest.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 8)
                }
            }
            Section("History") {
                if store.journal.weights.isEmpty {
                    Text("No weight measurements recorded.").foregroundStyle(.secondary)
                }
                ForEach(store.journal.weights.sorted(by: { $0.date > $1.date })) { item in
                    Button { entry = item } label: {
                        LabeledContent(item.date.formatted(date: .abbreviated, time: .shortened),
                                       value: item.pounds.display + " lb")
                            .foregroundStyle(.primary)
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            store.change { $0.weights.removeAll { $0.id == item.id } }
                        } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
        }
        .navigationTitle("Health")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { entry = WeightEntry() } label: { Label("Log weight", systemImage: "plus") }
            }
        }
        .sheet(item: $entry) { WeightEditor(entry: $0).environmentObject(store) }
    }
}

struct WeightEditor: View {
    @EnvironmentObject private var store: JournalStore
    @Environment(\.dismiss) private var dismiss
    @State var entry: WeightEntry
    var body: some View {
        NavigationStack {
            Form {
                NutrientField(label: "Weight", unit: "lb", value: $entry.pounds)
                DatePicker("Date and time", selection: $entry.date)
            }
            .navigationTitle("Weight entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if store.change({ journal in
                            if let i = journal.weights.firstIndex(where: { $0.id == entry.id }) {
                                journal.weights[i] = entry
                            } else { journal.weights.append(entry) }
                        }) { dismiss() }
                    }.disabled(!entry.pounds.isFinite || entry.pounds <= 0)
                }
            }
        }
    }
}
