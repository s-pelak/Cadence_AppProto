// FoodLogView.swift
//
// Food: "Log a meal" at the top, daily totals vs targets (protein first,
// then carbs / fat / calories), the food log with sort/filter + full edit,
// supplements (every row Edit/Delete, deduplicated), and the drinks tracker
// against the user's weekly limit.
//
// Calories are an estimate only and are labelled as such, everywhere they
// appear. Insulin is recorded, never advised — the food log shows what the
// user logged, and nothing here suggests a dose.

import SwiftUI

/// A supplement the user wants to add, before the store creates it.
struct FuelSupplementDraft {
    var name: String
    var doseNote: String
}

/// Normalises supplement names so duplicates collapse: e.g. Creatine /
// Creatine monohydrate, Omega-3 / Omega-3 fish oil, Magnesium / Mag
// Glycinate, Vitamin D / Vitamin D3 are the same supplement.
enum FuelSupplementDeduper {
    static func normalizedName(_ name: String) -> String {
        let lower = name.lowercased()
            .replacingOccurrences(of: "monohydrate", with: "")
            .replacingOccurrences(of: "fish oil", with: "")
            .replacingOccurrences(of: "glycinate", with: "")
            .replacingOccurrences(of: "mag ", with: "magnesium ")
            .replacingOccurrences(of: "vitamin d3", with: "vitamin d")
            .replacingOccurrences(of: "vitamin d", with: "vitamin d")
        return lower
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    static func isDuplicate(_ name: String, in supplements: [SupplementItem]) -> Bool {
        let normalized = normalizedName(name)
        return supplements.contains { normalizedName($0.name) == normalized }
    }
}

enum FuelFoodSort: String, CaseIterable {
    case newest = "Newest"
    case mealType = "Meal type"
    case mostCarbs = "Most carbs"
}

struct FoodLogView: View {
    var mealRows: [FuelMealRowData]
    var supplements: [SupplementItem]
    var alcoholLogs: [AlcoholLog]
    var targets: FuelMacroTargets?
    var weeklyDrinksLimit: Int?
    var onSaveMeal: (FuelMealDraft) -> Void = { _ in }
    var onDeleteMeal: (FuelMealRowData) -> Void = { _ in }
    var onSaveSupplement: (SupplementItem, String, String) -> Void = { _, _, _ in }
    var onAddSupplement: (FuelSupplementDraft) -> Void = { _ in }
    var onDeleteSupplement: (SupplementItem) -> Void = { _ in }
    var onLogDrink: (Bool) -> Void = { _ in }
    var onDeleteDrinkLog: (AlcoholLog) -> Void = { _ in }
    var onTargetsChanged: (FuelMacroTargets) -> Void = { _ in }
    /// Wired by the coordinator to the photo estimator. Nil = no
    /// estimator yet; MealEntryView says so plainly.
    var estimatePhoto: (Data) -> FuelPhotoEstimate? = { _ in nil }

    @State private var showingMealEntry = false
    @State private var editingMeal: FuelMealRowData? = nil
    @State private var searchText = ""
    @State private var typeFilter: FuelMealType? = nil
    @State private var sort: FuelFoodSort = .newest
    @State private var editingTargets = false
    @State private var draftTargets: FuelMacroTargets? = nil
    @State private var newSupplementName = ""
    @State private var newSupplementDose = ""
    @State private var editingSupplement: SupplementItem? = nil
    @State private var duplicateWarning: String? = nil

    private var todaysRows: [FuelMealRowData] {
        mealRows.filter { Calendar.current.isDateInToday($0.timestamp) }
    }

    private var todayProtein: Double { todaysRows.compactMap(\.proteinGrams).reduce(0, +) }
    private var todayCarbs: Double {
        todaysRows.map { $0.userCarbEstimateGrams ?? $0.appCarbEstimateGrams ?? 0 }.reduce(0, +)
    }
    private var todayFat: Double { todaysRows.compactMap(\.fatGrams).reduce(0, +) }
    private var todayCalories: Double { todaysRows.compactMap(\.caloriesKcal).reduce(0, +) }

    private var filteredRows: [FuelMealRowData] {
        var rows = mealRows
        if let typeFilter { rows = rows.filter { $0.mealType == typeFilter } }
        if !searchText.isEmpty {
            rows = rows.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
        }
        switch sort {
        case .newest: rows.sort { $0.timestamp > $1.timestamp }
        case .mealType: rows.sort { ($0.mealType?.rawValue ?? "") < ($1.mealType?.rawValue ?? "") }
        case .mostCarbs: rows.sort { ($0.userCarbEstimateGrams ?? $0.appCarbEstimateGrams ?? 0) > ($1.userCarbEstimateGrams ?? $1.appCarbEstimateGrams ?? 0) }
        }
        return rows
    }

    private var drinksThisWeek: Int {
        let startOfWeek = Calendar.current.date(from: Calendar.current.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())) ?? Date()
        return alcoholLogs
            .filter { $0.date >= startOfWeek && !$0.isNonAlcoholic }
            .map(\.count).reduce(0, +)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // "Log a meal" at the top.
                Button("Log a meal") { showingMealEntry = true }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal)

                // Daily totals vs targets — protein first.
                FuelTotalsCard(
                    protein: todayProtein, carbs: todayCarbs, fat: todayFat, calories: todayCalories,
                    targets: targets,
                    onEditTargets: {
                        draftTargets = targets
                        editingTargets = true
                    })

                // Food log: sort / filter + full edit.
                VStack(alignment: .leading, spacing: 8) {
                    Text("Food log").font(.headline).padding(.horizontal)
                    TextField("Search meals", text: $searchText)
                        .textFieldStyle(.roundedBorder)
                        .padding(.horizontal)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(FuelMealType.allCases, id: \.self) { type in
                                Button(type.rawValue) {
                                    typeFilter = (typeFilter == type) ? nil : type
                                }
                                .buttonStyle(.bordered)
                                .tint(typeFilter == type ? TrainFuelStyle.accent : nil)
                            }
                            Menu {
                                Picker("Sort", selection: $sort) {
                                    ForEach(FuelFoodSort.allCases, id: \.self) { option in
                                        Text(option.rawValue).tag(option)
                                    }
                                }
                            } label: {
                                Label("Sort: \(sort.rawValue)", systemImage: "arrow.up.arrow.down")
                                    .font(.subheadline)
                            }
                        }
                        .padding(.horizontal)
                    }
                    if filteredRows.isEmpty {
                        TrainFuelEmptyState(
                            title: mealRows.isEmpty ? "No meals logged yet" : "No meals match",
                            message: mealRows.isEmpty
                                ? "Log your first meal above — by photo, by text, or both."
                                : "Try a different search or meal type.")
                    } else {
                        LazyVStack(spacing: 8) {
                            ForEach(filteredRows) { row in
                                FuelMealCard(
                                    row: row,
                                    onEdit: { editingMeal = row },
                                    onDelete: { onDeleteMeal(row) })
                            }
                        }
                        .padding(.horizontal)
                    }
                }

                // Supplements — every row Edit/Delete, deduplicated.
                FuelSupplementsCard(
                    supplements: supplements,
                    newName: $newSupplementName,
                    newDose: $newSupplementDose,
                    duplicateWarning: duplicateWarning,
                    onAdd: {
                        let name = newSupplementName.trimmingCharacters(in: .whitespaces)
                        guard !name.isEmpty else { return }
                        if FuelSupplementDeduper.isDuplicate(name, in: supplements) {
                            duplicateWarning = "“\(name)” looks like a supplement you already track."
                            return
                        }
                        duplicateWarning = nil
                        onAddSupplement(FuelSupplementDraft(name: name, doseNote: newSupplementDose))
                        newSupplementName = ""
                        newSupplementDose = ""
                    },
                    onEdit: { editingSupplement = $0 },
                    onDelete: onDeleteSupplement)

                // Drinks tracker against the user's weekly limit.
                FuelDrinksCard(
                    drinksThisWeek: drinksThisWeek,
                    weeklyLimit: weeklyDrinksLimit,
                    onLogDrink: onLogDrink)
            }
            .padding(.vertical)
        }
        .sheet(isPresented: $showingMealEntry) {
            MealEntryView(estimatePhoto: estimatePhoto, onSave: { draft in
                onSaveMeal(draft)
                showingMealEntry = false
            })
        }
        .sheet(item: $editingMeal) { row in
            MealEntryView(existingRow: row, estimatePhoto: estimatePhoto, onSave: { draft in
                onSaveMeal(draft)
                editingMeal = nil
            })
        }
        .sheet(isPresented: $editingTargets) {
            if let draftTargets {
                FuelTargetsEditor(targets: draftTargets) { updated in
                    onTargetsChanged(updated)
                    editingTargets = false
                }
            }
        }
        .sheet(item: $editingSupplement) { supplement in
            FuelSupplementEditor(supplement: supplement) { updatedName, updatedDose in
                onSaveSupplement(supplement, updatedName, updatedDose)
                editingSupplement = nil
            }
        }
    }
}

// MARK: - Totals card

struct FuelTotalsCard: View {
    var protein: Double
    var carbs: Double
    var fat: Double
    var calories: Double
    var targets: FuelMacroTargets?
    var onEditTargets: () -> Void = {}

    private func row(label: String, value: Double, unit: String, target: Double?) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text("\(Int(value))").font(.headline)
            Text(unit).font(.caption).foregroundStyle(.secondary)
            if let target {
                Text("/ \(Int(target)) \(unit)").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Today").font(.headline)
                Spacer()
                Button("Edit targets", action: onEditTargets).font(.subheadline)
            }
            if let targets {
                row(label: "Protein", value: protein, unit: "g", target: targets.proteinGrams)
                row(label: "Carbs", value: carbs, unit: "g", target: targets.carbsGrams)
                row(label: "Fat", value: fat, unit: "g", target: targets.fatGrams)
                row(label: "Calories (estimate only)", value: calories, unit: "kcal", target: targets.caloriesKcal)
                if targets.prefersLowerCarbs {
                    Text("Lower-carb preference on — targets respect your split.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                row(label: "Protein", value: protein, unit: "g", target: nil)
                row(label: "Carbs", value: carbs, unit: "g", target: nil)
                row(label: "Fat", value: fat, unit: "g", target: nil)
                row(label: "Calories (estimate only)", value: calories, unit: "kcal", target: nil)
                Text("No targets set yet — set them in Settings or tap Edit targets.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }
}

// MARK: - Meal card: content stacked over a full-width action row.

struct FuelMealCard: View {
    let row: FuelMealRowData
    var onEdit: () -> Void = {}
    var onDelete: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if let type = row.mealType {
                    Text(type.rawValue).font(.caption).foregroundStyle(.secondary)
                }
                Text(TrainFuelFormat.shortDateTime(row.timestamp)).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let stars = row.starRating {
                    Text(String(repeating: "★", count: stars)).font(.caption).foregroundStyle(.yellow)
                }
            }
            Text(row.title).font(.headline).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                if let carbs = row.userCarbEstimateGrams ?? row.appCarbEstimateGrams {
                    Text("Carbs \(Int(carbs)) g").font(.caption)
                }
                if let protein = row.proteinGrams {
                    Text("Protein \(Int(protein)) g").font(.caption)
                }
                if let calories = row.caloriesKcal {
                    Text("\(Int(calories)) kcal (est.)").font(.caption)
                }
                if let insulin = row.insulinUnits {
                    Text("Insulin \(insulin, specifier: "%.1f") u (logged)").font(.caption)
                }
            }
            .foregroundStyle(.secondary)
            // Full-width action row — Edit/Delete are never clipped.
            HStack(spacing: 12) {
                Button("Edit", action: onEdit).buttonStyle(.bordered)
                Button("Delete", role: .destructive, action: onDelete).buttonStyle(.bordered)
                Spacer()
            }
        }
        .padding()
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Supplements card

struct FuelSupplementsCard: View {
    var supplements: [SupplementItem]
    @Binding var newName: String
    @Binding var newDose: String
    var duplicateWarning: String?
    var onAdd: () -> Void = {}
    var onEdit: (SupplementItem) -> Void = { _ in }
    var onDelete: (SupplementItem) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Supplements").font(.headline)
            if supplements.isEmpty {
                Text("No supplements tracked yet.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(supplements) { item in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.subheadline)
                        Text(item.doseNote).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Edit") { onEdit(item) }.buttonStyle(.bordered)
                    Button("Delete", role: .destructive) { onDelete(item) }.buttonStyle(.bordered)
                }
            }
            if let duplicateWarning {
                Text(duplicateWarning).font(.caption).foregroundStyle(.orange)
            }
            HStack {
                TextField("Supplement name", text: $newName)
                TextField("Dose", text: $newDose)
                Button("Add", action: onAdd).buttonStyle(.bordered)
            }
            .textFieldStyle(.roundedBorder)
        }
        .padding()
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }
}

// MARK: - Drinks tracker

struct FuelDrinksCard: View {
    var drinksThisWeek: Int
    var weeklyLimit: Int?
    var onLogDrink: (Bool) -> Void = { _ in } // true = non-alcoholic

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Drinks this week").font(.headline)
            HStack {
                TrainFuelHeroValue(value: "\(drinksThisWeek)", unit: "drinks")
                Spacer()
                if let limit = weeklyLimit {
                    Text("Limit \(limit) per week").font(.subheadline).foregroundStyle(.secondary)
                    if drinksThisWeek >= limit {
                        Text("At your limit").font(.caption).foregroundStyle(.orange)
                    }
                } else {
                    Text("No weekly limit set").font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 12) {
                Button("Log a drink") { onLogDrink(false) }.buttonStyle(.bordered)
                Button("Log NA drink") { onLogDrink(true) }.buttonStyle(.bordered)
            }
            Text("Non-alcoholic beer is the default outside the weekly drinks.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding()
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }
}

// MARK: - Targets editor + supplement editor

struct FuelTargetsEditor: View {
    @State var targets: FuelMacroTargets
    var onSave: (FuelMacroTargets) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Daily targets") {
                    Stepper("Protein: \(Int(targets.proteinGrams)) g", value: $targets.proteinGrams, in: 0...400, step: 5)
                    Stepper("Carbs: \(Int(targets.carbsGrams)) g", value: $targets.carbsGrams, in: 0...800, step: 5)
                    Stepper("Fat: \(Int(targets.fatGrams)) g", value: $targets.fatGrams, in: 0...300, step: 5)
                    Stepper("Calories: \(Int(targets.caloriesKcal)) kcal (estimate only)", value: $targets.caloriesKcal, in: 0...6000, step: 50)
                    Toggle("I prefer fewer carbs", isOn: $targets.prefersLowerCarbs)
                }
            }
            .navigationTitle("Targets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(targets) }
                }
            }
        }
    }
}

struct FuelSupplementEditor: View {
    let supplement: SupplementItem
    @State private var name: String
    @State private var dose: String
    var onSave: (String, String) -> Void = { _, _ in }
    @Environment(\.dismiss) private var dismiss

    init(supplement: SupplementItem, onSave: @escaping (String, String) -> Void = { _, _ in }) {
        self.supplement = supplement
        self._name = State(initialValue: supplement.name)
        self._dose = State(initialValue: supplement.doseNote)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                TextField("Dose", text: $dose)
            }
            .navigationTitle("Edit supplement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(name, dose) }
                }
            }
        }
    }
}
