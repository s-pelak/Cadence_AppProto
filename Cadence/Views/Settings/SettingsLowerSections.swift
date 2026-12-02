// SettingsLowerSections.swift
//
// Lower non-input section of Settings: Features, Connected Apps, Units,
// Notifications. These are NOT model inputs, so they sit below the input
// groups, not interleaved.
//
// Connected Apps is the ONLY place syncing lives. Big buttons: Sync from
// Apple Health, Sync from/to intervals.icu, Sync from Wahoo (disabled
// until API access — coming soon, never presented as a live connection).
// Dexcom Share credentials are per-user and live here, nothing hardcoded:
// the login is entered once, verified against Dexcom Share on save, and
// stored in the Keychain — never the Secure Vault. Syncing runs through
// the SyncCoordinator; the buttons below call the real clients.

import SwiftUI
import HealthKit

// MARK: - Features

/// Turn picked/skipped features on/off.
struct SettingsFeaturesView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        @Bindable var settings = store.settings
        Form {
            Section {
                Toggle("Training & coaching", isOn: $settings.featureTrainingEnabled)
                Toggle("Meals & fuel", isOn: $settings.featureMealsEnabled)
                Toggle("Glucose", isOn: $settings.featureGlucoseEnabled)
            } footer: {
                Text("Skipped features can be turned on later. Turning Glucose off hides glucose cards and mentions.")
            }
            Section {
                Toggle("Ask Cade chat bubble", isOn: $settings.coachChatEnabled)
            } header: {
                Text("Coach chat")
            }
        }
        .navigationTitle("Features")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Connected Apps

struct SettingsConnectionsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var notice: String? = nil
    @State private var healthStatus = "Not connected"
    @State private var intervalsStatus = "Not connected"
    @State private var dexcomStatus = "Not connected"
    @State private var showingIntervalsSheet = false
    @State private var showingDexcomSheet = false
    @State private var intervalsAPIKey = ""
    @State private var dexcomUsername = ""
    @State private var dexcomPassword = ""
    @State private var isWorking = false

    var body: some View {
        Form {
            Section {
                connectionRow(
                    title: "Apple Health",
                    status: healthStatus,
                    buttonTitle: "Authorize Apple Health",
                    enabled: !isWorking
                ) {
                    isWorking = true
                    Task {
                        do {
                            try await HealthKitManager().requestAuthorization()
                            notice = "Apple Health authorized. Read-only: blood glucose, sleep, resting HR, HRV, heart rate, workouts, body mass."
                        } catch {
                            notice = "Apple Health authorization failed: \(error.localizedDescription)"
                        }
                        refreshStatuses()
                        isWorking = false
                    }
                }
                connectionRow(
                    title: "intervals.icu",
                    status: intervalsStatus,
                    buttonTitle: IntervalsClient().isConnected ? "Reconnect intervals.icu" : "Connect intervals.icu",
                    enabled: !isWorking
                ) {
                    intervalsAPIKey = ""
                    showingIntervalsSheet = true
                }
                connectionRow(
                    title: "Dexcom Share",
                    status: dexcomStatus,
                    buttonTitle: DexcomShareClient().isConnected ? "Reconnect Dexcom Share" : "Connect Dexcom Share",
                    enabled: !isWorking
                ) {
                    dexcomUsername = ""
                    dexcomPassword = ""
                    showingDexcomSheet = true
                }
                connectionRow(
                    title: "Wahoo",
                    status: "Coming soon",
                    buttonTitle: "Sync from Wahoo",
                    enabled: false
                ) {}
            } header: {
                Text("Connected Apps")
            } footer: {
                Text("Syncing lives only here. No sync buttons exist anywhere else in the app. Dexcom and intervals.icu credentials are yours alone, stored in the Keychain on this device.")
            }

            if let notice {
                Section {
                    Text(notice)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Connected Apps")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: refreshStatuses)
        .sheet(isPresented: $showingIntervalsSheet) {
            NavigationStack {
                Form {
                    SecureField("API key", text: $intervalsAPIKey)
                        .textContentType(.password)
                        .autocapitalization(.none)
                    Text("Your own intervals.icu API key, from intervals.icu → Settings → API. Stored in the Keychain on this device; the athlete ID is detected from the key.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .navigationTitle("Connect intervals.icu")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingIntervalsSheet = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Connect") { connectIntervals() }
                            .disabled(intervalsAPIKey.trimmingCharacters(in: .whitespaces).isEmpty || isWorking)
                    }
                }
            }
        }
        .sheet(isPresented: $showingDexcomSheet) {
            NavigationStack {
                Form {
                    TextField("Dexcom username", text: $dexcomUsername)
                        .textContentType(.username)
                        .autocapitalization(.none)
                    SecureField("Dexcom password", text: $dexcomPassword)
                        .textContentType(.password)
                    Text("Entered once, verified against Dexcom Share on save — a rejected sign-in saves nothing. Stored in the Keychain on this device; the nightly puller signs in with this copy. Never the Secure Vault.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .navigationTitle("Connect Dexcom Share")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingDexcomSheet = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Connect") { connectDexcom() }
                            .disabled(dexcomUsername.trimmingCharacters(in: .whitespaces).isEmpty || dexcomPassword.isEmpty || isWorking)
                    }
                }
            }
        }
    }

    private func refreshStatuses() {
        let health = HealthKitManager()
        if let heartRateType = HKObjectType.quantityType(forIdentifier: .heartRate),
           health.authorizationStatus(for: heartRateType) == .sharingAuthorized {
            healthStatus = "Connected"
        } else {
            healthStatus = "Not connected"
        }
        let intervals = IntervalsClient()
        if intervals.isConnected {
            intervalsStatus = "Connected" + (intervals.keyLast4().map { " ••••\($0)" } ?? "")
        } else {
            intervalsStatus = "Not connected"
        }
        dexcomStatus = DexcomShareClient().isConnected ? "Connected" : "Not connected"
    }

    private func connectIntervals() {
        isWorking = true
        let key = intervalsAPIKey.trimmingCharacters(in: .whitespaces)
        Task {
            let client = IntervalsClient()
            do {
                try client.connect(apiKey: key)
                let athlete = try await client.detectAthlete()
                notice = "intervals.icu connected — athlete \(athlete.id)\(athlete.name.map { " (\($0))" } ?? "")."
            } catch {
                client.disconnect()
                notice = "intervals.icu connection failed — key not saved: \(error.localizedDescription)"
            }
            refreshStatuses()
            isWorking = false
            showingIntervalsSheet = false
        }
    }

    private func connectDexcom() {
        isWorking = true
        let username = dexcomUsername.trimmingCharacters(in: .whitespaces)
        let password = dexcomPassword
        Task {
            let client = DexcomShareClient()
            do {
                // Verify first: a rejected sign-in saves nothing.
                try await client.verifyCredentials(username: username, password: password)
                try client.storeCredentials(username: username, password: password)
                store.settings.glucoseSource = "dexcom-share"
                notice = "Dexcom Share connected for \(username). Last 24h of 5-minute readings, pulled nightly and on open."
            } catch {
                notice = "Dexcom sign-in rejected — nothing saved. Check the username and password and try again."
            }
            refreshStatuses()
            isWorking = false
            showingDexcomSheet = false
        }
    }

    private func connectionRow(title: String, status: String, buttonTitle: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Text(status)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }
            Button(buttonTitle, action: action)
                .buttonStyle(.bordered)
                .disabled(!enabled)
                .frame(minHeight: CadenceLayout.minTouchTarget)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Units

struct SettingsUnitsView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        @Bindable var settings = store.settings
        Form {
            Section {
                Picker("Units", selection: Binding(
                    get: { settings.unitsPreference == .imperial },
                    set: { settings.unitsPreference = $0 ? .imperial : .metric }
                )) {
                    Text("Imperial (lb, mi)").tag(true)
                    Text("Metric (kg, km)").tag(false)
                }
                .pickerStyle(.inline)
            } footer: {
                Text("Units are stored metric underneath. Switching converts a typed value live — it never clears it.")
            }
        }
        .navigationTitle("Units")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Notifications

struct SettingsNotificationsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var frequency = "off"
    @State private var days: Set<Int> = []

    var body: some View {
        Form {
            Section {
                Picker("Summary / check-in pings", selection: $frequency) {
                    Text("Off").tag("off")
                    Text("Daily").tag("daily")
                    Text("On chosen days").tag("chosen-days")
                    Text("Weekly").tag("weekly")
                }
                .pickerStyle(.inline)
                if frequency == "chosen-days" {
                    WeekdayPicker(selected: $days)
                }
            }
        }
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    store.settings.notificationFrequency = frequency
                    store.notificationDays = Array(days)
                    dismiss()
                }
            }
        }
        .onAppear {
            frequency = store.settings.notificationFrequency ?? "off"
            days = Set(store.notificationDays)
        }
    }
}
