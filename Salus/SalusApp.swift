import SwiftUI

@main
@MainActor
struct SalusApp: App {
    @StateObject private var store = JournalStore()

    var body: some Scene {
        WindowGroup {
            Group {
                if store.ready {
                    RootView()
                        .environmentObject(store)
                } else {
                    VStack(spacing: 16) {
                        Image(systemName: "lock.shield").font(.largeTitle)
                        Text("Journal unavailable").font(.title2.bold())
                        Text("Existing records are protected from being overwritten.")
                            .multilineTextAlignment(.center).foregroundStyle(.secondary)
                        Button("Try again") { store.load() }.buttonStyle(.borderedProminent)
                    }
                    .padding()
                }
            }
            .tint(Color(red: 0.13, green: 0.48, blue: 0.38))
            .alert("Salus", isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { store.errorMessage = nil }
            } message: { Text(store.errorMessage ?? "") }
        }
    }
}

enum MainTab: Hashable { case today, food, medication, fasting, health, settings }
struct RootView: View {
    @State private var tab = MainTab.today
    @State private var date = Date()
    @EnvironmentObject private var store: JournalStore

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { TodayView(date: $date, tab: $tab) }
                .tabItem { Label("Today", systemImage: "sun.max") }.tag(MainTab.today)
            if store.journal.showFood || store.journal.showWater {
                NavigationStack { FoodView(date: $date) }
                    .tabItem { Label("Food", systemImage: "fork.knife") }.tag(MainTab.food)
            }
            if store.journal.showMedications {
                NavigationStack { MedicationsView() }
                    .tabItem { Label("Medication", systemImage: "pills") }.tag(MainTab.medication)
            }
            if store.fastingEnabled {
                NavigationStack { FastingView() }
                    .tabItem { Label("Fasting", systemImage: "clock") }.tag(MainTab.fasting)
            }
            if store.journal.showWeight {
                NavigationStack { WeightView() }
                    .tabItem { Label("Health", systemImage: "heart.text.square") }.tag(MainTab.health)
            }
            NavigationStack { SettingsView() }
                .tabItem { Label("Settings", systemImage: "gearshape") }.tag(MainTab.settings)
        }
    }
}

struct DaySelector: View {
    @Binding var date: Date
    var body: some View {
        HStack {
            Button {
                date = Calendar.current.date(byAdding: .day, value: -1, to: date) ?? date
            } label: { Image(systemName: "chevron.left").frame(width: 40, height: 40) }
                .accessibilityLabel("Previous day")
            Spacer()
            DatePicker("Diary date", selection: $date, displayedComponents: .date)
                .labelsHidden()
            Spacer()
            Button {
                date = Calendar.current.date(byAdding: .day, value: 1, to: date) ?? date
            } label: { Image(systemName: "chevron.right").frame(width: 40, height: 40) }
                .accessibilityLabel("Next day")
        }
        .buttonStyle(.borderless)
    }
}

struct TodayView: View {
    @EnvironmentObject private var store: JournalStore
    @Binding var date: Date
    @Binding var tab: MainTab

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                DaySelector(date: $date)
                if store.journal.showFood {
                    let total = store.total(on: date)
                    DashboardCard(title: "Nutrition", icon: "fork.knife") {
                        Text(total.text(.calories)).font(.largeTitle.bold()).monospacedDigit()
                        HStack(alignment: .top) {
                            Metric(label: "Protein", value: total.text(.protein))
                            Metric(label: "Carbs", value: total.text(.carbs))
                            Metric(label: "Fat", value: total.text(.fat))
                        }
                        Button("Open food diary") { tab = .food }.font(.subheadline.weight(.semibold))
                    }
                }
                if store.journal.showWater {
                    DashboardCard(title: "Water", icon: "drop.fill") {
                        Text(store.water(on: date).reduce(0) { $0 + $1.ounces }.display + " fl oz")
                            .font(.title.bold())
                        Button("Log water") { tab = .food }
                    }
                }
                if store.journal.showMedications {
                    DashboardCard(title: "Medication", icon: "pills") {
                        let logs = store.doses(on: date)
                        Text("\(logs.filter { $0.status == .taken }.count) taken · \(logs.count) recorded")
                            .font(.headline)
                        let upcoming = store.journal.medications.filter {
                            $0.kind == .glp1 && $0.nextPlannedDate != nil
                        }.sorted { ($0.nextPlannedDate ?? .distantFuture) < ($1.nextPlannedDate ?? .distantFuture) }
                        if let next = upcoming.first, let nextDate = next.nextPlannedDate {
                            Text(next.name + " · planned injection").font(.caption).foregroundStyle(.secondary)
                            Text(nextDate.formatted(date: .abbreviated, time: .shortened)).font(.headline)
                            Text(nextDate, style: .relative).font(.subheadline).foregroundStyle(.secondary)
                        } else { Text("No GLP-1 injection date set").font(.subheadline).foregroundStyle(.secondary) }
                        Button("Manage medication") { tab = .medication }
                    }
                }
                if store.fastingEnabled {
                    DashboardCard(title: "Fasting journal", icon: "clock") {
                        if let record = store.activeFast {
                            Text("Open record").font(.headline)
                            Text(record.start.formatted(date: .abbreviated, time: .shortened))
                                .foregroundStyle(.secondary)
                            Button("End record now") { store.closeFast() }
                                .buttonStyle(.borderedProminent)
                        } else { Text("No open record").foregroundStyle(.secondary) }
                        Button("View fasting journal") { tab = .fasting }
                    }
                }
                if store.journal.showWeight {
                    DashboardCard(title: "Weight", icon: "scalemass") {
                        if let last = store.journal.weights.max(by: { $0.date < $1.date }) {
                            Text(last.pounds.display + " lb").font(.title.bold())
                            Text(last.date.formatted(date: .abbreviated, time: .omitted))
                                .font(.caption).foregroundStyle(.secondary)
                        } else { Text("No measurements logged").foregroundStyle(.secondary) }
                        Button("View measurements") { tab = .health }
                    }
                }
            }
            .padding()
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Today")
    }
}

struct DashboardCard<Content: View>: View {
    var title: String
    var icon: String
    var content: Content
    init(title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }
}

struct Metric: View {
    var label: String
    var value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(value).font(.headline).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct SettingsView: View {
    @EnvironmentObject private var store: JournalStore
    private func binding(_ key: WritableKeyPath<Journal, Bool>) -> Binding<Bool> {
        Binding(get: { store.journal[keyPath: key] }, set: { value in
            store.change { $0[keyPath: key] = value }
        })
    }
    var body: some View {
        Form {
            Section {
                Toggle("Food", isOn: binding(\.showFood))
                Toggle("Water", isOn: binding(\.showWater))
                Toggle("Medication and GLP-1", isOn: binding(\.showMedications))
                Toggle("Weight", isOn: binding(\.showWeight))
                Toggle("Fasting journal", isOn: Binding(get: { store.fastingEnabled }, set: { value in
                    if store.change({ $0.showFasting = value }) && !value { FastingReminder.cancel() }
                }))
            } header: { Text("Tracking modules") } footer: { Text("Hiding a module does not delete its data.") }
            Section("Food") { NavigationLink("Food database preferences") { FoodSourceSettingsView() } }
            if store.fastingEnabled {
                Section("Fasting journal") {
                    Picker("When logging food", selection: Binding(get: { store.fastingFoodBehavior }, set: { behavior in
                        store.change { $0.fastingFoodBehavior = behavior }
                    })) {
                        ForEach(FastingFoodBehavior.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Text("Optional journal only. Eat when needed and follow your medication instructions. No fasting targets or diet recommendations.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("Privacy") {
                Text("Records are stored on this device. Food searches send only the requested search term or barcode to your enabled providers. Product images may load from external servers. Diary records are not uploaded.")
                Text("Salus records your choices and prescribed plans. It does not give dosing or diet advice.")
            }
            Section("About") {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.4.0")
                LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "com.midsubspace.salus")
                Link("Project and roadmap", destination: URL(string: "https://github.com/midsubspace/Salus")!)
            }
        }
        .navigationTitle("Settings")
    }
}
