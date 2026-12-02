// SettingsWeekFoodGlucoseView.swift
//
// "My week", "My food", "My glucose" — three model-input groups.
//
// My week: tap-the-days per sport (soft preference); rest days desired
// (soft — the model can add rest, never removes a selected rest day);
// days I can't train (HARD mandatory rest — nothing ever scheduled on
// them).
//
// My food: dietary (restrictions, allergies, dislikes, cuisines);
// household (how many people, batch preference); prep day; equipment
// (air fryer, Dutch oven, etc.); targets (protein goal, carb rules such
// as work lunch under 40g); favourites (themes, not literal dishes). Plan
// rules (two themes/week, 2–3 batches, one protein/week default) stay the
// engine's job.
//
// My glucose: source (Dexcom Share / Apple Health / manual entry) with
// sync status — credentials live in Connected Apps; target range
// (personal — standard 70–180 is the default). NO "include glucose in
// readiness" toggle — glucose is never a readiness input.

import SwiftUI

// MARK: - My week

struct SettingsWeekView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var restDaysDesired = 1
    @State private var cantTrain: Set<Int> = []
    @State private var preferredDays: [String: Set<Int>] = [:]

    var body: some View {
        Form {
            Section {
                CadenceStepperRow(title: "Rest days desired", unit: "days", value: $restDaysDesired, range: 0...3)
            } footer: {
                Text("Soft — the model can add rest when the data says recovery is insufficient, but never removes a rest day you selected.")
            }

            Section {
                WeekdayPicker(selected: $cantTrain, accent: .red)
            } header: {
                Text("Days I can't train")
            } footer: {
                Text("Hard mandatory rest — nothing is ever scheduled on these days.")
            }

            ForEach(store.settings.selectedSports, id: \.self) { rawValue in
                Section {
                    WeekdayPicker(selected: Binding(
                        get: { preferredDays[rawValue] ?? [] },
                        set: { preferredDays[rawValue] = $0 }
                    ))
                } header: {
                    Text("Preferred \(OnboardingSport(rawValue: rawValue)?.title.lowercased() ?? rawValue) days")
                } footer: {
                    Text("Soft preference. If a preferred day conflicts with a can't-train day, the hard constraint wins.")
                }
            }
        }
        .navigationTitle("My week")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        restDaysDesired = store.settings.restDaysDesired
        cantTrain = Set(store.settings.cantTrainDays)
        preferredDays = Dictionary(
            uniqueKeysWithValues: AppStore.decodeIntArrayDict(store.settings.preferredDaysPerSportJSON).map { sport, days in
                (sport, Set(days))
            }
        )
    }

    private func save() {
        store.settings.restDaysDesired = restDaysDesired
        store.settings.cantTrainDays = Array(cantTrain)
        store.settings.preferredDaysPerSportJSON = AppStore.jsonIntArrayString(
            Dictionary(uniqueKeysWithValues: preferredDays.map { sport, days in
                (sport, Array(days))
            })
        )
        dismiss()
    }
}

// MARK: - My food

struct SettingsFoodView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var dietStyle = "No specific diet"
    @State private var exclusions: [String] = []
    @State private var cookingForCount = 1
    @State private var organicProduce = false
    @State private var prepDayWeekday = 1
    @State private var kitchenEquipment: [String] = []
    @State private var proteinTarget = ""
    @State private var workLunchCarbCap = ""
    @State private var favouriteThemes: [String] = []

    // Only the two kitchen items the model knows: air fryer and Dutch oven.
    private let kitchenItems = ["Air fryer", "Dutch oven"]

    var body: some View {
        Form {
            Section {
                Picker("Diet style", selection: $dietStyle) {
                    ForEach(["No specific diet", "Vegetarian", "Vegan", "Pescatarian", "Low carb", "Other"], id: \.self) {
                        Text($0).tag($0)
                    }
                }
                ChipField(title: "Restrictions & dislikes", placeholder: "Add one", values: $exclusions)
            } header: {
                Text("Dietary")
            }

            Section {
                CadenceStepperRow(title: "Cooking for", unit: "people", value: $cookingForCount, range: 1...8)
                Toggle("Organic produce", isOn: $organicProduce)
                Picker("Prep day", selection: $prepDayWeekday) {
                    Text("Sunday").tag(1)
                    Text("Monday").tag(2)
                    Text("Tuesday").tag(3)
                    Text("Wednesday").tag(4)
                    Text("Thursday").tag(5)
                    Text("Friday").tag(6)
                    Text("Saturday").tag(7)
                }
            } header: {
                Text("Household")
            } footer: {
                Text("The batch-cooking day is called \"prep day\" — it is not assumed to be a Sunday.")
            }

            Section {
                FlowLayout(spacing: 6) {
                    ForEach(kitchenItems, id: \.self) { item in
                        let selected = kitchenEquipment.contains(item)
                        Button(item) {
                            if selected { kitchenEquipment.removeAll { $0 == item } }
                            else { kitchenEquipment.append(item) }
                        }
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(selected ? Color.cadenceAccent : Color(.systemGray5))
                        .foregroundStyle(selected ? .white : .primary)
                        .clipShape(Capsule())
                    }
                }
            } header: {
                Text("Kitchen equipment")
            }

            Section {
                HStack(spacing: 4) {
                    TextField("Protein goal", text: $proteinTarget)
                        .keyboardType(.decimalPad)
                    Text("g/day").foregroundStyle(.secondary)
                }
                HStack(spacing: 4) {
                    TextField("Work lunch carb cap", text: $workLunchCarbCap)
                        .keyboardType(.decimalPad)
                    Text("g").foregroundStyle(.secondary)
                }
            } header: {
                Text("Targets")
            }

            Section {
                ChipField(title: "Favourite themes", placeholder: "Add a theme", values: $favouriteThemes, suggestions: OnboardingMealTheme.all)
            } header: {
                Text("Favourites — themes, not literal dishes")
            }
        }
        .navigationTitle("My food")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        dietStyle = store.settings.dietStyle ?? "No specific diet"
        exclusions = store.settings.dietaryExclusions
        cookingForCount = store.settings.cookingForCount
        organicProduce = store.settings.organicProduce
        prepDayWeekday = store.settings.prepWeekday ?? 1
        kitchenEquipment = []
        if store.settings.hasAirFryer { kitchenEquipment.append("Air fryer") }
        if store.settings.hasDutchOven { kitchenEquipment.append("Dutch oven") }
        proteinTarget = store.settings.proteinTargetGrams.map { "\(Int($0))" } ?? ""
        workLunchCarbCap = store.settings.workLunchCarbCapGrams.map { "\(Int($0))" } ?? "40"
        favouriteThemes = store.settings.favouriteMealThemes
    }

    private func save() {
        store.settings.dietStyle = dietStyle
        store.settings.dietaryExclusions = exclusions
        store.settings.cookingForCount = cookingForCount
        store.settings.organicProduce = organicProduce
        store.settings.prepWeekday = prepDayWeekday
        store.settings.hasAirFryer = kitchenEquipment.contains("Air fryer")
        store.settings.hasDutchOven = kitchenEquipment.contains("Dutch oven")
        store.settings.proteinTargetGrams = Double(proteinTarget).flatMap { $0 > 0 ? $0 : nil }
        store.settings.workLunchCarbCapGrams = Double(workLunchCarbCap).flatMap { $0 > 0 ? $0 : nil }
        store.settings.favouriteMealThemes = favouriteThemes
        dismiss()
    }
}

// MARK: - My glucose

struct SettingsGlucoseView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var source = "none"
    @State private var lowText = "70"
    @State private var highText = "180"

    var body: some View {
        Form {
            Section {
                Picker("Source", selection: $source) {
                    Text("Not connected yet").tag("none")
                    Text("Dexcom Share").tag("dexcom-share")
                    Text("Apple Health").tag("apple-health")
                    Text("Manual entry").tag("manual")
                }
                HStack {
                    Text("Sync status")
                    Spacer()
                    Text(source == "none" ? "Not connected" : "Connected")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Source")
            } footer: {
                Text("Credentials live in Connected Apps. Dexcom Share is the live 5-minute source (last 24h only).")
            }

            Section {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Low").font(.system(size: 13)).foregroundStyle(.secondary)
                        HStack(spacing: 4) {
                            TextField("Low", text: $lowText)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 90)
                            Text("mg/dL").font(.system(size: 13)).foregroundStyle(.secondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("High").font(.system(size: 13)).foregroundStyle(.secondary)
                        HStack(spacing: 4) {
                            TextField("High", text: $highText)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 90)
                            Text("mg/dL").font(.system(size: 13)).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Target range")
            } footer: {
                Text("Standard range is 70–180 mg/dL. Glucose is observational only: it never feeds readiness or any training decision, and the app never suggests insulin doses.")
            }
        }
        .navigationTitle("My glucose")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        source = store.settings.glucoseSource ?? "none"
        lowText = "\(Int(store.settings.glucoseTargetLowMgDl))"
        highText = "\(Int(store.settings.glucoseTargetHighMgDl))"
    }

    private func save() {
        store.settings.glucoseSource = source == "none" ? nil : source
        if let low = Double(lowText), low > 0 {
            store.settings.glucoseTargetLowMgDl = low
        }
        if let high = Double(highText), high > 0 {
            store.settings.glucoseTargetHighMgDl = high
        }
        dismiss()
    }}
