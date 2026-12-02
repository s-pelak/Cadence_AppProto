// SettingsPlanView.swift
//
// "My plan": goal (short list); A events ONLY — one shared list with
// Calendar (add in either place, shows in the other; B and C events stay
// in the calendar only); phases (where you are now, what's next — mostly
// read-only, the model decides); hours per week; Aggressiveness;
// adaptation mode (suggest / auto / off). NO rebuild control here —
// rebuild lives on Coach only.
//
// A race = peak (whole plan built around it, full taper week before).
// B race = important but not the peak (short taper). C race = fun /
// training race (no taper, no plan change) — B and C live in Calendar.

import SwiftUI
import SwiftData

struct SettingsPlanView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \RaceEvent.date) private var events: [RaceEvent]

    @State private var primaryGoal = "general fitness"
    @State private var hoursPerWeek = 6.0
    @State private var aggressiveness = 3
    @State private var adaptationMode = "suggest"
    @State private var cyclingGoals: Set<String> = []
    @State private var strengthGoals: Set<String> = []
    @State private var newEventName = ""
    @State private var newEventDate = Date()
    @State private var showingAddEvent = false

    var body: some View {
        Form {
            Section {
                Picker("Goal", selection: $primaryGoal) {
                    ForEach(OnboardingGoal.allCases, id: \.self) { Text($0.title).tag($0.rawValue) }
                }
                HStack {
                    Text("Hours per week")
                    Spacer()
                    Text("\(Int(hoursPerWeek)) h")
                        .font(.cadenceNumber(size: 18))
                }
                Slider(value: $hoursPerWeek, in: 1...20, step: 1)
                    .tint(Color.cadenceAccent)
                HStack {
                    Text("Aggressiveness")
                    Spacer()
                    Text("\(aggressiveness) of 5")
                        .font(.cadenceNumber(size: 18))
                }
                Slider(value: Binding(
                    get: { Double(aggressiveness) },
                    set: { aggressiveness = Int($0.rounded()) }
                ), in: 1...5, step: 1)
                .tint(Color.cadenceAccent)
                Picker("Adaptation mode", selection: $adaptationMode) {
                    Text("Suggest").tag("suggest")
                    Text("Automatic").tag("auto")
                    Text("Off").tag("off")
                }
            } header: {
                Text("Goal & load")
            } footer: {
                // Gentle one-line warnings, never blocking.
                if aggressiveness >= 4 {
                    Text("High aggressiveness moves the plan faster — the model still respects recovery and beginner gates.")
                }
            }

            Section {
                FlowLayout(spacing: 6) {
                    ForEach(OnboardingCyclingGoal.allCases, id: \.self) { goal in
                        goalChip(title: goal.rawValue, selected: cyclingGoals.contains(goal.rawValue)) {
                            toggle(&cyclingGoals, goal.rawValue)
                        }
                    }
                }
                FlowLayout(spacing: 6) {
                    ForEach(OnboardingStrengthGoal.allCases, id: \.self) { goal in
                        goalChip(title: goal.rawValue, selected: strengthGoals.contains(goal.rawValue)) {
                            toggle(&strengthGoals, goal.rawValue)
                        }
                    }
                }
            } header: {
                Text("Training priorities")
            }

            Section {
                let phase = coachCurrentPhase(startDate: store.startDate)
                HStack {
                    Text("Current phase")
                    Spacer()
                    Text("\(phase.phase) · Week \(phase.weekInPhase) of \(phase.totalWeeks)")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Next phase")
                    Spacer()
                    Text(nextPhaseName(after: phase.phase))
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Phases — read-only, the model decides")
            }

            Section {
                if aEvents.isEmpty {
                    Text("No A events yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(aEvents) { event in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.name).font(.system(size: 15, weight: .semibold))
                                Text(event.date.formatted(date: .abbreviated, time: .omitted))
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            CadencePill(data: CadencePillData("A race", color: .red))
                        }
                        .swipeActions {
                            Button(role: .destructive) { modelContext.delete(event); try? modelContext.save() } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                Button(action: { showingAddEvent = true }) {
                    Label("Add A event", systemImage: "plus")
                }
            } header: {
                Text("A events — shared with Calendar")
            } footer: {
                Text("B and C events stay in Calendar → Events.")
            }
        }
        .navigationTitle("My plan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
            }
        }
        .sheet(isPresented: $showingAddEvent) {
            NavigationStack {
                Form {
                    TextField("Event name", text: $newEventName)
                    DatePicker("Date", selection: $newEventDate, displayedComponents: .date)
                }
                .navigationTitle("Add A event")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingAddEvent = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add") {
                            let event = RaceEvent()
                            event.name = newEventName
                            event.date = newEventDate
                            event.priority = .a
                            modelContext.insert(event)
                            try? modelContext.save()
                            newEventName = ""
                            showingAddEvent = false
                        }
                        .disabled(newEventName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
        }
        .onAppear(perform: load)
    }

    private var aEvents: [RaceEvent] {
        events.filter { $0.priority == .a }
    }

    private func nextPhaseName(after phase: String) -> String {
        switch phase {
        case "Pre-base": return "Base"
        case "Base": return "Build 1"
        case "Build 1": return "Build 2"
        case "Build 2": return "Build 3"
        default: return "Race prep"
        }
    }

    private func load() {
        // The picker holds OnboardingGoal raw values; the stored goal is
        // a GoalKind (raw value = the goal title).
        primaryGoal = OnboardingGoal.allCases.first {
            $0.title == (store.settings.goal?.rawValue ?? "General fitness")
        }?.rawValue ?? "general fitness"
        hoursPerWeek = store.settings.maxHoursPerWeek
        aggressiveness = store.settings.aggressiveness
        adaptationMode = store.settings.adaptationMode == .automatic ? "auto" : store.settings.adaptationMode.rawValue
        let planSettings = store.fetchOrCreateTrainingPlanSettings()
        cyclingGoals = Set(planSettings.cyclingPriorities)
        strengthGoals = Set(planSettings.strengthPriorities)
    }

    private func save() {
        store.settings.goal = GoalKind(rawValue: OnboardingGoal(rawValue: primaryGoal)?.title ?? primaryGoal)
        store.settings.maxHoursPerWeek = hoursPerWeek
        if store.settings.minHoursPerWeek > hoursPerWeek {
            store.settings.minHoursPerWeek = hoursPerWeek
        }
        store.settings.aggressiveness = aggressiveness
        store.settings.adaptationMode = AppStore.mapAdaptationMode(adaptationMode)
        // TrainingPlanSettings shares these fields — keep the two models
        // in agreement (see completeOnboarding).
        let planSettings = store.fetchOrCreateTrainingPlanSettings()
        planSettings.maxHoursPerWeek = hoursPerWeek
        if planSettings.minHoursPerWeek > hoursPerWeek {
            planSettings.minHoursPerWeek = hoursPerWeek
        }
        planSettings.aggressiveness = aggressiveness
        planSettings.cyclingPriorities = Array(cyclingGoals)
        planSettings.strengthPriorities = Array(strengthGoals)
        planSettings.rankedGoals = Array(cyclingGoals) + Array(strengthGoals)
        try? modelContext.save()
        dismiss()
    }

    private func toggle(_ set: inout Set<String>, _ value: String) {
        if set.contains(value) { set.remove(value) } else { set.insert(value) }
    }

    private func goalChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(selected ? Color.cadenceAccent : Color(.systemGray5))
            .foregroundStyle(selected ? .white : .primary)
            .clipShape(Capsule())
            .frame(minHeight: 36)
    }
}
