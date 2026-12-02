// SettingsDataView.swift
//
// Data & export + Activity log.
//
// Data: Export everything as CSV, Run setup again, Erase all data — typing
// ERASE is required; erasing returns the app to the onboarding welcome
// screen and deletes EVERYTHING including meals (verify meals = 0 after a
// wipe).
//
// Activity log: one overall log where the user can edit/delete everything
// — rides, sessions, meals, sleep, weigh-ins, FTP tests — from one place.
// Every log type must be deletable (a known defect in the reference build
// left test sleep/readiness rows with no delete button).

import SwiftUI
import SwiftData

// MARK: - Data & export

struct SettingsDataView: View {
    @EnvironmentObject private var store: AppStore

    @State private var exportURL: URL? = nil
    @State private var showingExporter = false
    @State private var eraseText = ""
    @State private var showingEraseConfirm = false
    @State private var showingRunSetupConfirm = false

    var body: some View {
        Form {
            Section {
                Button("Export everything as CSV") {
                    exportURL = store.exportAllDataCSV()
                    showingExporter = exportURL != nil
                }
                .frame(minHeight: CadenceLayout.minTouchTarget)
                Button("Run setup again") {
                    showingRunSetupConfirm = true
                }
                .frame(minHeight: CadenceLayout.minTouchTarget)
            } header: {
                Text("Data")
            } footer: {
                Text("Export covers rides, sessions, meals, glucose, and sleep. Run setup again returns to onboarding without deleting data.")
            }

            Section {
                Button(role: .destructive) {
                    showingEraseConfirm = true
                } label: {
                    Text("Erase all data")
                }
                .frame(minHeight: CadenceLayout.minTouchTarget)
            } footer: {
                Text("Deletes everything — including meals — and returns the app to onboarding.")
            }
        }
        .navigationTitle("Data & export")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Run setup again?", isPresented: $showingRunSetupConfirm) {
            Button("Run setup", role: .destructive) { store.runSetupAgain() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This returns the app to onboarding. Your data stays until you erase it.")
        }
        .alert("Erase all data?", isPresented: $showingEraseConfirm) {
            TextField("Type ERASE", text: $eraseText)
            Button("Erase everything", role: .destructive) {
                guard eraseText == "ERASE" else { return }
                store.eraseAllData()
            }
            Button("Cancel", role: .cancel) { eraseText = "" }
        } message: {
            Text("Type ERASE to confirm. This deletes rides, sessions, meals, glucose, sleep, and settings — everything.")
        }
        .sheet(isPresented: $showingExporter) {
            if let url = exportURL {
                ShareLink(item: url) {
                    Label("Share cadence-export.csv", systemImage: "square.and.arrow.up")
                }
                .padding()
            }
        }
    }
}

// MARK: - Activity log

/// One overall log where the user can edit/delete everything from one place.
struct SettingsActivityLogView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Ride.startDate, order: .reverse) private var rides: [Ride]
    @Query(sort: \StrengthSession.date, order: .reverse) private var strengthSessions: [StrengthSession]
    @Query(sort: \Meal.timestamp, order: .reverse) private var meals: [Meal]
    @Query(sort: \SleepLog.morningDate, order: .reverse) private var sleepLogs: [SleepLog]
    @Query(sort: \GlucoseReading.timestamp, order: .reverse) private var glucoseReadings: [GlucoseReading]

    var body: some View {
        List {
            if rides.isEmpty && strengthSessions.isEmpty && meals.isEmpty && sleepLogs.isEmpty && glucoseReadings.isEmpty {
                Text("Nothing logged yet.")
                    .foregroundStyle(.secondary)
            }
            if !rides.isEmpty {
                Section("Rides") {
                    ForEach(rides.prefix(50)) { ride in
                        logRow(title: ride.title, detail: ride.startDate.formatted(date: .abbreviated, time: .shortened)) {
                            modelContext.delete(ride)
                        }
                    }
                }
            }
            if !strengthSessions.isEmpty {
                Section("Strength sessions") {
                    ForEach(strengthSessions.prefix(50)) { session in
                        logRow(title: session.title, detail: session.date.formatted(date: .abbreviated, time: .shortened)) {
                            modelContext.delete(session)
                        }
                    }
                }
            }
            if !meals.isEmpty {
                Section("Meals") {
                    ForEach(meals.prefix(50)) { meal in
                        logRow(title: meal.title, detail: meal.timestamp.formatted(date: .abbreviated, time: .shortened)) {
                            modelContext.delete(meal)
                        }
                    }
                }
            }
            if !sleepLogs.isEmpty {
                Section("Sleep") {
                    ForEach(sleepLogs.prefix(50)) { sleep in
                        logRow(title: "Sleep — \(sleep.totalMinutes / 60)h \(sleep.totalMinutes % 60)m", detail: sleep.morningDate.formatted(date: .abbreviated, time: .omitted)) {
                            modelContext.delete(sleep)
                        }
                    }
                }
            }
            if !glucoseReadings.isEmpty {
                Section("Glucose readings") {
                    ForEach(glucoseReadings.prefix(50)) { reading in
                        logRow(title: "\(Int(reading.valueMgDl)) mg/dL", detail: reading.timestamp.formatted(date: .abbreviated, time: .shortened)) {
                            modelContext.delete(reading)
                        }
                    }
                }
            }
        }
        .navigationTitle("Activity log")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func logRow(title: String, detail: String, onDelete: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .medium))
                Text(detail).font(.system(size: 13)).foregroundStyle(.secondary)
            }
            Spacer()
            Button(role: .destructive, action: {
                onDelete()
                try? modelContext.save()
            }) {
                Image(systemName: "trash")
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Delete \(title)")
        }
    }
}
