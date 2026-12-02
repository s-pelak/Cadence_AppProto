// OnboardingFuelEquipmentView.swift
//
// Fuel & health, Equipment, Meals you love, and Glucose setup.
//
// Fuel & health: diet style, exclusions (tap-to-add chips, never a
// comma-separated text field), drinks limit per week (user sets a limit),
// supplements (chip field).
//
// Equipment: presets — Full gym, Basics, Bodyweight only, Custom. Picking
// a preset fills the list in one tap; adding/removing an individual item
// flips the stored preset to Custom. Kettlebell weights are tap-to-add
// removable chips, never comma-separated text.
//
// Meals you love (only if Meals & fuel was picked): a few examples, one at
// a time (type one, tap Add); three to five is plenty. "Cooking for how
// many people?" (stepper, default 1). Favourites are used to extract
// favourite THEMES — they are NOT all cooked literally in the first week.
//
// Glucose setup (only if Glucose was picked): source + target range.
// Glucose never feeds readiness and never produces dosing advice.

import SwiftUI

// MARK: - Fuel & health

struct OnboardingFuelHealthView: View {
    @Binding var draft: OnboardingDraft

    private let dietStyles = [
        "No specific diet", "Vegetarian", "Vegan", "Pescatarian", "Low carb", "Other",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Fuel & health")
                .font(.cadenceDisplay(size: 28))

            Text("Diet style")
                .font(.system(size: 15, weight: .semibold))
            Picker("Diet style", selection: $draft.dietStyle) {
                ForEach(dietStyles, id: \.self) { style in
                    Text(style).tag(style)
                }
            }
            .pickerStyle(.menu)

            ChipField(
                title: "Exclusions",
                placeholder: "Add an exclusion",
                values: $draft.exclusions,
                suggestions: ["Gluten", "Dairy", "Nuts", "Eggs", "Fish", "Soy"]
            )

            CadenceStepperRow(title: "Drinks limit per week", unit: "drinks", value: $draft.drinksLimitPerWeek, range: 0...14)

            ChipField(
                title: "Supplements",
                placeholder: "Add a supplement",
                values: $draft.supplements,
                suggestions: ["Creatine", "Omega-3", "Vitamin D", "Magnesium"]
            )
        }
    }
}

// MARK: - Equipment

struct OnboardingEquipmentView: View {
    @Binding var draft: OnboardingDraft
    @State private var kettlebellWeights: [Int] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Equipment")
                .font(.cadenceDisplay(size: 28))
            Text("What do you have to train with? The plan only suggests exercises your equipment supports.")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)

            // Presets — one tap fills the list.
            Picker("Preset", selection: $draft.equipmentPreset) {
                ForEach(OnboardingEquipmentPreset.allCases, id: \.self) { preset in
                    Text(preset.rawValue).tag(preset)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: draft.equipmentPreset) { _, preset in
                draft.equipmentItems = preset.items
            }

            // Item-by-item list. Changing an item flips the preset to Custom.
            Text("Your equipment")
                .font(.system(size: 15, weight: .semibold))
            FlowLayout(spacing: 6) {
                ForEach(OnboardingEquipmentCatalogue.items, id: \.self) { item in
                    let selected = draft.equipmentItems.contains(item)
                    Button(item) { toggleItem(item) }
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(selected ? Color.cadenceAccent : Color(.systemGray5))
                        .foregroundStyle(selected ? .white : .primary)
                        .clipShape(Capsule())
                        .frame(minHeight: 36)
                }
            }

            // Kettlebell weights as tap-to-add chips.
            Text("Kettlebell weights you own")
                .font(.system(size: 15, weight: .semibold))
            FlowLayout(spacing: 6) {
                ForEach(OnboardingEquipmentCatalogue.kettlebellWeightsKg, id: \.self) { kg in
                    let label = "\(kg) kg"
                    let selected = kettlebellWeights.contains(kg)
                    Button(label) {
                        if selected {
                            kettlebellWeights.removeAll { $0 == kg }
                        } else {
                            kettlebellWeights.append(kg)
                        }
                        syncKettlebellItems()
                    }
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(selected ? Color.cadenceAccent : Color(.systemGray5))
                    .foregroundStyle(selected ? .white : .primary)
                    .clipShape(Capsule())
                    .frame(minHeight: 36)
                }
            }
            Text("Weight suggestions always snap to weights you own.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }

    private func toggleItem(_ item: String) {
        if draft.equipmentItems.contains(item) {
            draft.equipmentItems.removeAll { $0 == item }
        } else {
            draft.equipmentItems.append(item)
        }
        draft.equipmentPreset = .custom
    }

    private func syncKettlebellItems() {
        draft.equipmentItems.removeAll { $0.hasPrefix("Kettlebell ") && $0.hasSuffix(" kg") }
        for kg in kettlebellWeights.sorted() {
            draft.equipmentItems.append("Kettlebell \(kg) kg")
        }
        if !draft.equipmentItems.contains("Kettlebells") {
            draft.equipmentItems.append("Kettlebells")
        }
        draft.equipmentPreset = .custom
    }
}

// MARK: - Meals you love

struct OnboardingMealsYouLoveView: View {
    @Binding var draft: OnboardingDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Meals you love")
                .font(.cadenceDisplay(size: 28))
            Text("A few examples of meals you like — three to five is plenty. We use them to find your favourite themes, not to cook every one in the first week.")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)

            ChipField(
                title: "Your favourites",
                placeholder: "Type a meal, tap Add",
                values: $draft.favouriteMeals
            )

            CadenceStepperRow(title: "Cooking for how many people?", unit: "people", value: $draft.cookingForCount, range: 1...8)

            if !draft.favouriteMealThemes.isEmpty {
                Text("Your themes")
                    .font(.system(size: 15, weight: .semibold))
                Text("Your first week is built from two of these themes, with batch cooking from one protein.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                PillRow(pills: draft.favouriteMealThemes.map { CadencePillData($0) })
            }
        }
    }
}

// MARK: - Glucose setup

struct OnboardingGlucoseSetupView: View {
    @Binding var draft: OnboardingDraft

    private let sources = [
        ("none", "Not connected yet"),
        ("dexcom-share", "Dexcom Share"),
        ("apple-health", "Apple Health"),
        ("manual", "Manual entry"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Glucose")
                .font(.cadenceDisplay(size: 28))
            Text("Glucose is observational only. It never feeds readiness or any training decision, and the app never suggests insulin doses.")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)

            Text("Source")
                .font(.system(size: 15, weight: .semibold))
            Picker("Source", selection: $draft.glucoseSource) {
                ForEach(sources, id: \.0) { source in
                    Text(source.1).tag(source.0)
                }
            }
            .pickerStyle(.menu)

            Text("Target range")
                .font(.system(size: 15, weight: .semibold))
            Text("Your personal range — the model needs it to know what \"stable\" means for you.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Low").font(.system(size: 13)).foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        TextField("Low", value: $draft.glucoseTargetLowMgDl, format: .number)
                            .keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 90)
                        Text("mg/dL").font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("High").font(.system(size: 13)).foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        TextField("High", value: $draft.glucoseTargetHighMgDl, format: .number)
                            .keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 90)
                        Text("mg/dL").font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                }
            }
            Text("Standard range is 70–180 mg/dL. Change it only if your own target differs.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }
}
