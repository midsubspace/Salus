import SwiftUI

struct MedicationsView: View {
    @EnvironmentObject private var store: JournalStore
    @State private var profile: Medication?
    @State private var dose: DoseEntry?
    @State private var deleting: Medication?

    var body: some View {
        List {
            ForEach(MedicationKind.allCases) { kind in
                Section(kind.rawValue) {
                    ForEach(store.journal.medications.filter { $0.kind == kind }) { med in
                        VStack(alignment: .leading, spacing: 9) {
                            Button { profile = med } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(med.name).font(.headline).foregroundStyle(.primary)
                                        if !med.prescribedDose.isEmpty {
                                            Text(med.prescribedDose).font(.subheadline).foregroundStyle(.secondary)
                                        }
                                        if let next = med.nextPlannedDate {
                                            Text("Planned: " + next.formatted(date: .abbreviated, time: .shortened))
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Button {
                                dose = DoseEntry(medicationID: med.id, medicationName: med.name,
                                                 kind: med.kind, recordedDose: med.prescribedDose)
                            } label: { Label("Record dose", systemImage: "plus.circle") }
                        }
                        .buttonStyle(.borderless)
                        .swipeActions {
                            Button(role: .destructive) { deleting = med } label: {
                                Label("Remove profile", systemImage: "trash")
                            }
                        }
                    }
                    Button { profile = Medication(kind: kind) } label: {
                        Label(kind == .glp1 ? "Add GLP-1 medication" : "Add medication", systemImage: "plus.circle")
                    }
                }
            }
            Section("Dose history") {
                if store.journal.doses.isEmpty {
                    Text("No doses recorded").foregroundStyle(.secondary)
                }
                ForEach(store.journal.doses.sorted { $0.date > $1.date }) { item in
                    Button { dose = item } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.medicationName).font(.headline)
                                Spacer()
                                Text(item.status.rawValue).font(.subheadline).foregroundStyle(.secondary)
                            }.foregroundStyle(.primary)
                            Text(item.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(.secondary)
                            if !item.recordedDose.isEmpty { Text("Dose: " + item.recordedDose).font(.subheadline) }
                            if !item.site.isEmpty { Text("Site: " + item.site).font(.subheadline) }
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            store.change { $0.doses.removeAll { $0.id == item.id } }
                        } label: { Label("Delete log", systemImage: "trash") }
                    }
                }
            }
        }
        .navigationTitle("Medication")
        .sheet(item: $profile) { MedicationEditor(entry: $0).environmentObject(store) }
        .sheet(item: $dose) { DoseEditor(entry: $0).environmentObject(store) }
        .confirmationDialog("Remove medication profile?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible) {
            Button("Remove profile", role: .destructive) {
                if let med = deleting {
                    store.change { $0.medications.removeAll { $0.id == med.id } }
                }
                deleting = nil
            }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: { Text("Previously recorded doses will remain in your history.") }
    }
}

struct MedicationEditor: View {
    @EnvironmentObject private var store: JournalStore
    @Environment(\.dismiss) private var dismiss
    @State var entry: Medication

    var body: some View {
        NavigationStack {
            Form {
                Section("Medication profile") {
                    TextField("Name", text: $entry.name)
                    Picker("Type", selection: $entry.kind) {
                        ForEach(MedicationKind.allCases) { Text($0.rawValue).tag($0) }
                    }
                    TextField("Prescribed dose and unit", text: $entry.prescribedDose)
                    TextField("Instructions or notes", text: $entry.notes, axis: .vertical)
                }
                Section {
                    Toggle("Set next planned date", isOn: Binding(
                        get: { entry.nextPlannedDate != nil },
                        set: { entry.nextPlannedDate = $0 ? Date() : nil }
                    ))
                    if entry.nextPlannedDate != nil {
                        DatePicker("Planned date", selection: Binding(
                            get: { entry.nextPlannedDate ?? Date() },
                            set: { entry.nextPlannedDate = $0 }
                        ))
                    }
                } header: { Text("Planning") }
                footer: { Text("The date is entered manually. It does not advance automatically or schedule a reminder in this version.") }
            }
            .navigationTitle("Medication profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        entry.name = entry.name.trimmed
                        if store.upsertMedication(entry) { dismiss() }
                    }.disabled(entry.name.trimmed.isEmpty)
                }
            }
        }
    }
}

struct DoseEditor: View {
    @EnvironmentObject private var store: JournalStore
    @Environment(\.dismiss) private var dismiss
    @State var entry: DoseEntry

    var body: some View {
        NavigationStack {
            Form {
                Section(entry.medicationName) {
                    DatePicker("Date and time", selection: $entry.date)
                    Picker("Status", selection: $entry.status) {
                        ForEach(DoseStatus.allCases) { Text($0.rawValue).tag($0) }
                    }
                    TextField(entry.status == .taken ? "Dose taken and unit" : "Planned dose and unit (optional)", text: $entry.recordedDose)
                    if entry.kind == .glp1 {
                        TextField("Injection site (optional)", text: $entry.site)
                        let prior = store.journal.doses.filter {
                            $0.medicationID == entry.medicationID && $0.id != entry.id &&
                            $0.status == .taken && !$0.site.trimmed.isEmpty && $0.date <= entry.date
                        }.max { $0.date < $1.date }
                        if let prior {
                            LabeledContent("Last recorded site", value: prior.site)
                        }
                    }
                    TextField("Notes or side effects", text: $entry.notes, axis: .vertical)
                }
            }
            .navigationTitle("Record dose")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if store.upsertDose(entry) { dismiss() }
                    }
                }
            }
        }
    }
}
