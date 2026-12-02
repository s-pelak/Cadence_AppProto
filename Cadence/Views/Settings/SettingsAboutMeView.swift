// SettingsAboutMeView.swift
//
// "About me" — model inputs about the body only. Name, age (date of
// birth), sex, height, weight, max HR and resting HR if known (optional —
// the model derives them if left blank). No equipment, goals, schedule, or
// health conditions here.
//
// One Save per form: edits go into a local draft and commit on Save.
// Status is Set / Estimated / Missing, in plain text.

import SwiftUI
import SwiftData

struct SettingsAboutMeView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var name = ""
    @State private var dateOfBirth = Calendar.current.date(byAdding: .year, value: -30, to: Date()) ?? Date()
    @State private var hasDateOfBirth = false
    @State private var sex = ""
    @State private var heightText = ""
    @State private var weightText = ""
    @State private var maxHRText = ""
    @State private var restingHRText = ""
    @State private var insulinToCarbRatio = ""

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name)
                    .textContentType(.name)
                DatePicker("Date of birth", selection: $dateOfBirth, in: ...Date(), displayedComponents: .date)
                Picker("Sex", selection: $sex) {
                    Text("Prefer not to say").tag("")
                    Text("Female").tag("Female")
                    Text("Male").tag("Male")
                    Text("Another identity").tag("Another identity")
                }
            } header: {
                Text("About you")
            }

            Section {
                HStack(spacing: 4) {
                    TextField("Height", text: $heightText)
                        .keyboardType(.decimalPad)
                    Text(store.unitsImperial ? "in" : "cm")
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 4) {
                    TextField("Weight", text: $weightText)
                        .keyboardType(.decimalPad)
                    Text(store.unitsImperial ? "lb" : "kg")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Body")
            } footer: {
                Text("Height and weight convert live when you switch units in Units.")
            }

            Section {
                HStack(spacing: 4) {
                    TextField("Max heart rate", text: $maxHRText)
                        .keyboardType(.numberPad)
                    Text("bpm").foregroundStyle(.secondary)
                }
                HStack(spacing: 4) {
                    TextField("Resting heart rate", text: $restingHRText)
                        .keyboardType(.numberPad)
                    Text("bpm").foregroundStyle(.secondary)
                }
                TextField("Insulin-to-carb ratio (e.g. 1:8)", text: $insulinToCarbRatio)
            } header: {
                Text("Optional — the model derives these if left blank")
            } footer: {
                Text("The insulin-to-carb ratio is stored as data only. It is never used to suggest a dose.")
            }
        }
        .navigationTitle("About me")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        name = store.displayName
        if let profile = store.fetchProfile() {
            if let dob = profile.dateOfBirth {
                dateOfBirth = dob
                hasDateOfBirth = true
            }
            switch profile.sex {
            case .female: sex = "Female"
            case .male: sex = "Male"
            case .other: sex = "Another identity"
            case .preferNotToSay: sex = "Prefer not to say"
            case nil: sex = ""
            }
            // Height and weight are stored metric; display in the
            // selected units.
            if let heightCm = profile.heightCm, heightCm > 0 {
                heightText = formatted(store.unitsImperial ? heightCm / 2.54 : heightCm)
            }
            if let weightKg = profile.bodyWeightKg, weightKg > 0 {
                weightText = formatted(store.unitsImperial ? weightKg * 2.20462 : weightKg)
            }
            maxHRText = profile.maxHRBpm.map(String.init) ?? ""
            restingHRText = profile.restingHRBpm.map(String.init) ?? ""
            insulinToCarbRatio = profile.insulinToCarbRatio ?? ""
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        store.settings.displayName = trimmedName.isEmpty ? nil : trimmedName
        let profile: AthleteProfile
        if let existing = store.fetchProfile() {
            profile = existing
        } else {
            profile = AthleteProfile()
            modelContext.insert(profile)
        }
        profile.displayName = trimmedName.isEmpty ? nil : trimmedName
        profile.dateOfBirth = hasDateOfBirth ? dateOfBirth : nil
        profile.sex = AppStore.mapSex(sex)
        if let height = Double(heightText), height > 0 {
            profile.heightCm = store.unitsImperial ? height * 2.54 : height
        }
        if let weight = Double(weightText), weight > 0 {
            profile.bodyWeightKg = store.unitsImperial ? weight / 2.20462 : weight
        }
        profile.maxHRBpm = Int(maxHRText)
        profile.restingHRBpm = Int(restingHRText)
        profile.insulinToCarbRatio = insulinToCarbRatio.isEmpty ? nil : insulinToCarbRatio
        try? modelContext.save()
        dismiss()
    }

    private func formatted(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        if rounded.truncatingRemainder(dividingBy: 1) == 0 { return "\(Int(rounded))" }
        return "\(rounded)"
    }
}
