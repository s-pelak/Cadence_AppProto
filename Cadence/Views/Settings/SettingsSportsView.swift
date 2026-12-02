// SettingsSportsView.swift
//
// "My sports": sports multi-select (cycling, running, swimming, strength,
// rowing); priority order (rank 1-2-3); discipline per sport (General
// fitness default); experience per sport (newbie / intermediate /
// experienced — sets beginner gates and warnings per sport); equipment
// per sport (smart trainer and power meter under cycling, kettlebell rack
// under strength).
//
// Equipment presets are checked before suggesting fallbacks — if the user
// has equipment in the app, the plan uses it.

import SwiftUI

struct SettingsSportsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var sports: [String] = []
    @State private var disciplines: [String: String] = [:]
    @State private var experience: [String: String] = [:]
    @State private var equipmentItems: [String] = []
    @State private var equipmentPreset = "Custom"
    @State private var hasSmartTrainer = false
    @State private var hasPowerMeter = false

    var body: some View {
        Form {
            Section {
                ForEach(OnboardingSport.allCases) { sport in
                    Toggle(isOn: Binding(
                        get: { sports.contains(sport.rawValue) },
                        set: { isOn in
                            if isOn { sports.append(sport.rawValue) }
                            else { sports.removeAll { $0 == sport.rawValue } }
                        }
                    )) {
                        Label(sport.title, systemImage: sport.iconName)
                    }
                }
            } header: {
                Text("Sports")
            } footer: {
                Text("Only selected sports influence the model.")
            }

            if sports.count > 1 {
                Section {
                    ForEach(Array(sports.enumerated()), id: \.element) { index, rawValue in
                        HStack {
                            Text("\(index + 1)").font(.cadenceNumber(size: 18)).frame(width: 28)
                            Text(OnboardingSport(rawValue: rawValue)?.title ?? rawValue)
                            Spacer()
                            Button(action: { moveSport(rawValue, by: -1) }) {
                                Image(systemName: "chevron.up").frame(width: 44, height: 44)
                            }.disabled(index == 0)
                            Button(action: { moveSport(rawValue, by: 1) }) {
                                Image(systemName: "chevron.down").frame(width: 44, height: 44)
                            }.disabled(index == sports.count - 1)
                        }
                    }
                } header: {
                    Text("Priority order")
                }
            }

            ForEach(sports, id: \.self) { rawValue in
                if let sport = OnboardingSport(rawValue: rawValue) {
                    Section {
                        Picker("Discipline", selection: Binding(
                            get: { disciplines[rawValue] ?? "General fitness" },
                            set: { disciplines[rawValue] = $0 }
                        )) {
                            ForEach(sport.disciplines, id: \.self) { Text($0).tag($0) }
                        }
                        Picker("Experience", selection: Binding(
                            get: { experience[rawValue] ?? "newbie" },
                            set: { experience[rawValue] = $0 }
                        )) {
                            Text("Newbie").tag("newbie")
                            Text("Intermediate").tag("intermediate")
                            Text("Experienced").tag("experienced")
                        }
                    } header: {
                        Text(sport.title)
                    }
                }
            }

            Section {
                if sports.contains("cycling") {
                    Toggle("Smart trainer", isOn: $hasSmartTrainer)
                    Toggle("Power meter", isOn: $hasPowerMeter)
                }
                if sports.contains("strength") {
                    Text("Kettlebell rack")
                        .font(.system(size: 15, weight: .semibold))
                    FlowLayout(spacing: 6) {
                        ForEach(OnboardingEquipmentCatalogue.kettlebellWeightsKg, id: \.self) { kg in
                            let label = "Kettlebell \(kg) kg"
                            let selected = equipmentItems.contains(label)
                            Button(label) {
                                if selected { equipmentItems.removeAll { $0 == label } }
                                else { equipmentItems.append(label) }
                            }
                            .font(.system(size: 13, weight: .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(selected ? Color.cadenceAccent : Color(.systemGray5))
                            .foregroundStyle(selected ? .white : .primary)
                            .clipShape(Capsule())
                        }
                    }
                }
                Picker("Preset", selection: $equipmentPreset) {
                    ForEach(OnboardingEquipmentPreset.allCases, id: \.self) { Text($0.rawValue).tag($0.rawValue) }
                }
                .onChange(of: equipmentPreset) { _, preset in
                    if let preset = OnboardingEquipmentPreset(rawValue: preset) {
                        equipmentItems = preset.items
                    }
                }
            } header: {
                Text("Equipment per sport")
            } footer: {
                Text("Weight suggestions snap to weights you own.")
            }
        }
        .navigationTitle("My sports")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        sports = store.settings.selectedSports
        disciplines = AppStore.decodeStringDict(store.settings.disciplinePerSportJSON)
        experience = AppStore.decodeStringDict(store.settings.experiencePerSportJSON)
        let equipment = store.equipmentPresetAndItems()
        equipmentItems = equipment.labels
        equipmentPreset = equipment.preset
        hasSmartTrainer = equipmentItems.contains("Smart trainer")
        hasPowerMeter = equipmentItems.contains("Power meter")
    }

    private func save() {
        store.settings.selectedSports = sports
        store.settings.sportPriorityOrder = sports
        store.settings.disciplinePerSportJSON = AppStore.jsonString(disciplines)
        store.settings.experiencePerSportJSON = AppStore.jsonString(experience)
        var items = equipmentItems
        if hasSmartTrainer && !items.contains("Smart trainer") { items.append("Smart trainer") }
        if !hasSmartTrainer { items.removeAll { $0 == "Smart trainer" } }
        if hasPowerMeter && !items.contains("Power meter") { items.append("Power meter") }
        if !hasPowerMeter { items.removeAll { $0 == "Power meter" } }
        store.saveEquipment(preset: equipmentPreset, labels: items)
        dismiss()
    }

    private func moveSport(_ rawValue: String, by offset: Int) {
        guard let index = sports.firstIndex(of: rawValue) else { return }
        let newIndex = index + offset
        guard sports.indices.contains(newIndex) else { return }
        sports.move(fromOffsets: IndexSet(integer: index), toOffset: newIndex > index ? newIndex + 1 : newIndex)
    }
}
