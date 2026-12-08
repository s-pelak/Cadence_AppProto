// SettingsView.swift
//
// Settings — the Apple Settings model. A profile card (avatar + name) at
// the very top, then grouped rows with icon, label, value, and chevron;
// tap a row to drill into that section. NOT one long scrolling form, and
// NOT the onboarding flow mirrored as collapsible sections. Sticky header
// with Done always visible. One save per form. Status is Set / Estimated /
// Missing, in plain text — no red "Missing" shaming badges.
//
// Organising principle: Settings is the weights, constants, and inputs
// into the coach engine and model. Model-input groups sit up top; things
// that are NOT model inputs sit in a separate lower section, not
// interleaved. No verbose AI explanations anywhere in Settings — labels
// and controls only. Explanations live ONLY in Coach and Learn.

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    /// Debug is for the app OWNER only. It appears only after five taps
    /// on the profile card — never in normal Settings use.
    @AppStorage("cadence.debugUnlocked") private var debugUnlocked = false
    @State private var profileTaps = 0

    var body: some View {
        NavigationStack {
            List {
                profileCard

                Section("Model inputs") {
                    settingsRow(icon: "person", label: "About me", value: aboutMeStatus) {
                        SettingsAboutMeView()
                    }
                    settingsRow(icon: "bicycle", label: "My sports", value: sportsStatus) {
                        SettingsSportsView()
                    }
                    settingsRow(icon: "target", label: "My plan", value: planStatus) {
                        SettingsPlanView()
                    }
                    settingsRow(icon: "calendar", label: "My week", value: weekStatus) {
                        SettingsWeekView()
                    }
                    settingsRow(icon: "fork.knife", label: "My food", value: foodStatus) {
                        SettingsFoodView()
                    }
                    if store.featureGlucoseEnabled {
                        settingsRow(icon: "drop", label: "My glucose", value: glucoseStatus) {
                            SettingsGlucoseView()
                        }
                    }
                }

                Section("App") {
                    settingsRow(icon: "square.grid.2x2", label: "Features", value: featuresStatus) {
                        SettingsFeaturesView()
                    }
                    settingsRow(icon: "link", label: "Connected Apps", value: connectionsStatus) {
                        SettingsConnectionsView()
                    }
                    settingsRow(icon: "ruler", label: "Units", value: store.unitsImperial ? "Imperial" : "Metric") {
                        SettingsUnitsView()
                    }
                    settingsRow(icon: "bell", label: "Notifications", value: notificationStatus) {
                        SettingsNotificationsView()
                    }
                    settingsRow(icon: "tray.and.arrow.down", label: "Data & export", value: "Export, setup, erase") {
                        SettingsDataView()
                    }
                    settingsRow(icon: "list.bullet.clipboard", label: "Activity log", value: "Edit & delete everything") {
                        SettingsActivityLogView()
                    }
                    settingsRow(icon: "graduationcap", label: "Learn", value: "Science library") {
                        LearnView()
                    }
                    if debugUnlocked {
                        settingsRow(icon: "ant", label: "Debug", value: "Developer only") {
                            DebugView()
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // MARK: - Profile card

    private var profileCard: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.cadenceAccent)
                    .frame(width: 56, height: 56)
                if let initials = PinnedHeaderView.initials(for: store.displayName) {
                    Text(initials)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                } else {
                    Image(systemName: "person.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.white)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(store.displayName.isEmpty ? "Set your name" : store.displayName)
                    .font(.system(size: 20, weight: .bold))
                Text("Cade, your coach")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.clear)
        .onTapGesture {
            profileTaps += 1
            if profileTaps >= 5 { debugUnlocked = true }
        }
    }

    // MARK: - Rows

    private func settingsRow<Destination: View>(
        icon: String,
        label: String,
        value: String,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundStyle(Color.cadenceAccent)
                    .frame(width: 28)
                Text(label)
                    .font(.system(size: 16))
                Spacer()
                Text(value)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    // MARK: - Statuses (plain text: Set / Estimated / Missing)

    private var aboutMeStatus: String {
        store.displayName.isEmpty ? "Missing" : "Set"
    }

    private var sportsStatus: String {
        store.settings.selectedSports.isEmpty ? "Missing" : "\(store.settings.selectedSports.count) sports"
    }

    private var planStatus: String {
        "\(store.settings.goal?.rawValue ?? "General fitness"), \(Int(store.settings.maxHoursPerWeek)) h/week"
    }

    private var weekStatus: String {
        "\(store.settings.restDaysDesired) rest day\(store.settings.restDaysDesired == 1 ? "" : "s")"
    }

    private var foodStatus: String {
        store.featureMealsEnabled ? "Set" : "Off"
    }

    private var glucoseStatus: String {
        store.settings.glucoseSource == nil ? "Not connected" : "Connected"
    }

    private var featuresStatus: String {
        var parts: [String] = []
        if store.featureTrainingEnabled { parts.append("Training") }
        if store.featureMealsEnabled { parts.append("Meals") }
        if store.featureGlucoseEnabled { parts.append("Glucose") }
        return parts.isEmpty ? "None" : parts.joined(separator: ", ")
    }

    private var connectionsStatus: String {
        store.settings.glucoseSource == "dexcom-share" ? "Dexcom Share" : "Set up"
    }

    private var notificationStatus: String {
        switch store.settings.notificationFrequency ?? "off" {
        case "daily": return "Daily"
        case "chosen-days": return "Chosen days"
        case "weekly": return "Weekly"
        default: return "Off"
        }
    }
}
