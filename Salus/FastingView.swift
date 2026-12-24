import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

enum FastingReminder {
    static let identifier = "salus.fasting.checkin"
    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [identifier])
    }
    static func schedule(_ date: Date, silent: Bool) async throws -> Bool {
        guard date > Date() else { return false }
        let center = UNUserNotificationCenter.current()
        let granted = try await center.requestAuthorization(options: [.alert, .sound])
        guard granted, date > Date() else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Salus check-in"
        content.body = "Check in with yourself. Eat or drink if needed and follow your care plan."
        if !silent { content.sound = .default }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        return true
    }
}

struct FastingExport: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }
    var data: Data
    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

enum FastingFilter: String, CaseIterable, Identifiable {
    case all = "All dates", day = "Calendar day", range = "Date range"
    var id: String { rawValue }
}

struct FastingView: View {
    @EnvironmentObject private var store: JournalStore
    @State private var editor: FastingRecord?
    @State private var deletion: FastingRecord?
    @State private var confirmDelete = false
    @State private var filter = FastingFilter.all
    @State private var day = Date()
    @State private var from = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
    @State private var to = Date()
    @State private var exportDocument = FastingExport()
    @State private var exportType = UTType.json
    @State private var exporting = false

    private var displayed: [FastingRecord] {
        let records = store.fastingRecords
        let selected: [FastingRecord]
        switch filter {
        case .all: selected = records
        case .day: selected = records.filter { FastingHistory.onDay($0, day: day) }
        case .range:
            let calendar = Calendar.current
            let lower = calendar.startOfDay(for: min(from, to))
            let upper = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: max(from, to))) ?? to
            selected = records.filter { $0.start < upper && ($0.end ?? Date()) >= lower }
        }
        return selected.sorted { $0.start > $1.start }
    }

    var body: some View {
        List {
            Section {
                if let open = store.activeFast {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Open record").font(.headline)
                        Text("Started " + open.start.formatted(date: .abbreviated, time: .shortened))
                            .foregroundStyle(.secondary)
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(FastingHistory.duration(open.elapsed(at: context.date)))
                                .font(.title2.monospacedDigit())
                                .accessibilityLabel("Elapsed time " + FastingHistory.duration(open.elapsed(at: context.date)))
                        }
                        Button("End record now") { store.closeFast() }
                            .buttonStyle(.borderedProminent)
                        Button("Edit start or notes") { editor = open }
                        Button("Cancel without saving", role: .destructive) { deletion = open; confirmDelete = true }
                    }.buttonStyle(.borderless)
                } else {
                    Text("No open record").foregroundStyle(.secondary)
                    Button("Record start now") { store.saveFast(FastingRecord()) }
                    Button("Record an earlier start") { editor = FastingRecord() }
                }
            } header: { Text("Current record") }
            footer: { Text("This is an optional time journal, not a fasting plan. You can end a record whenever you need to eat or drink. Follow prescribed medication and meal instructions.") }

            Section("Check-in reminder") {
                NavigationLink("Set or cancel reminder") { FastingReminderView() }
            }

            Section("History") {
                Picker("Show", selection: $filter) {
                    ForEach(FastingFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                if filter == .day {
                    DatePicker("Calendar day", selection: $day, in: ...Date(), displayedComponents: .date)
                        .datePickerStyle(.graphical)
                }
                if filter == .range {
                    DatePicker("From", selection: $from, in: ...Date(), displayedComponents: .date)
                    DatePicker("Through", selection: $to, in: ...Date(), displayedComponents: .date)
                }
                Text("\(displayed.count) records").font(.subheadline).foregroundStyle(.secondary)
                if displayed.isEmpty { Text("No records in this period").foregroundStyle(.secondary) }
                ForEach(displayed) { record in
                    Button { editor = record } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(record.start.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.primary)
                            if let end = record.end {
                                Text("Ended " + end.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(.secondary)
                                Text(FastingHistory.duration(record.elapsed())).font(.caption).foregroundStyle(.secondary)
                            } else { Text("Open").font(.caption).foregroundStyle(.secondary) }
                            if !record.notes.isEmpty { Text(record.notes).font(.caption).foregroundStyle(.secondary) }
                        }
                    }.swipeActions {
                        Button(role: .destructive) { deletion = record; confirmDelete = true } label: { Label("Delete", systemImage: "trash") }
                    }
                }
                Button("Add completed record") {
                    editor = FastingRecord(start: Date(), end: Date())
                }
            }

            Section("Export fasting records") {
                Button("Export all as JSON") {
                    do {
                        let encoder = JSONEncoder()
                        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                        encoder.dateEncodingStrategy = .iso8601
                        exportDocument = FastingExport(data: try encoder.encode(store.fastingRecords))
                        exportType = .json
                        exporting = true
                    } catch { store.errorMessage = "Export failed." }
                }
                Button("Export all as CSV") {
                    exportDocument = FastingExport(data: Data(FastingHistory.csv(store.fastingRecords).utf8))
                    exportType = .commaSeparatedText
                    exporting = true
                }
                Text("Exports include your notes and timestamps. Choose a private destination.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Fasting journal")
        .sheet(item: $editor) { record in
            FastingRecordEditor(record: record).environmentObject(store)
        }
        .confirmationDialog("Delete this record?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete record", role: .destructive) {
                if let deletion { store.removeFast(deletion.id) }
                deletion = nil
            }
            Button("Keep record", role: .cancel) { deletion = nil }
        }
        .fileExporter(isPresented: $exporting, document: exportDocument, contentType: exportType, defaultFilename: "Salus-fasting-records") { result in
            if case .failure = result { store.errorMessage = "Could not export records." }
        }
    }
}

struct FastingRecordEditor: View {
    @EnvironmentObject private var store: JournalStore
    @Environment(\.dismiss) private var dismiss
    @State var record: FastingRecord
    private var validation: String? { FastingHistory.validation(record, in: store.fastingRecords) }
    var body: some View {
        NavigationStack {
            Form {
                Section("Recorded times") {
                    DatePicker("Start", selection: $record.start, in: ...Date())
                    Toggle("Has ended", isOn: Binding(
                        get: { record.end != nil },
                        set: { record.end = $0 ? Date() : nil }
                    ))
                    if record.end != nil {
                        DatePicker("End", selection: Binding(get: { record.end ?? Date() }, set: { record.end = $0 }), in: ...Date())
                    }
                    if let validation { Text(validation).foregroundStyle(.red).font(.footnote) }
                }
                Section("Notes") { TextField("Optional notes", text: $record.notes, axis: .vertical).lineLimit(2...6) }
            }
            .navigationTitle("Fasting record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { if store.saveFast(record) { dismiss() } }.disabled(validation != nil)
                }
            }
        }
    }
}

struct FastingReminderView: View {
    @State private var date = Date().addingTimeInterval(3600)
    @State private var silent = true
    @State private var message: String?
    @State private var busy = false
    var body: some View {
        Form {
            Section {
                DatePicker("Remind me at", selection: $date, in: Date()...)
                Toggle("Silent", isOn: $silent)
                Button("Schedule reminder") {
                    busy = true
                    Task { @MainActor in
                        defer { busy = false }
                        do {
                            let success = try await FastingReminder.schedule(date, silent: silent)
                            message = success ? "Check-in reminder scheduled." : "No reminder was scheduled. Check the time and notification permission."
                        } catch { message = "Could not schedule the reminder." }
                    }
                }.disabled(busy || date <= Date())
                Button("Cancel reminder", role: .destructive) { FastingReminder.cancel(); message = "Reminder cancelled." }
                    .disabled(busy)
                if let message { Text(message).foregroundStyle(.secondary) }
            } header: { Text("Optional check-in") } footer: {
                Text("Off unless you schedule one. This one-time reminder is a neutral check-in and does not set a fasting duration or recommend delaying food.")
            }
        }
        .navigationTitle("Check-in reminder")
    }
}
