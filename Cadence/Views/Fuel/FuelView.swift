// FuelView.swift
//
// Fuel tab root: sub-tabs Food | Meal Plan | Glucose — one visible at a
// time, as toggles, never stacked scrolling.
//
// Data wiring: the coordinator passes the user's meals, supplements, alcohol
// logs, glucose readings and targets in, and receives drafts/callbacks back.
// Views take plain data so this tab compiles before the store's published
// API lands.
//
// Field seams (one accessor each if the model names differ — see the spec
// data model §4.11): Meal.timestamp, Meal.title, Meal.proteinGrams,
// Meal.fatGrams, Meal.caloriesKcal, Meal.aiCarbEstimateGrams,
// Meal.userCarbEstimateGrams, Meal.insulinDoseUnits, Meal.glucoseBeforeMgDl,
// Meal.glucoseAfterMgDl, Meal.notes, Meal.starRating, Meal.mealType.
// Glucose is OPT-IN and observational only: trends, not treatment; never
// dosing advice, never a suggested dose or basal change.

import SwiftUI

// MARK: - Shared Fuel types

enum FuelMealType: String, CaseIterable {
    case breakfast = "Breakfast"
    case lunch = "Lunch"
    case dinner = "Dinner"
    case snack = "Snack"
}

/// Macro targets: dynamic by goals + load + weight, user-adjustable. The
/// coordinator computes them (goals + load + weight together) and respects a
/// lower-carb preference. Nil targets mean "not set yet" — shown honestly,
/// never invented.
struct FuelMacroTargets {
    var proteinGrams: Double
    var carbsGrams: Double
    var fatGrams: Double
    var caloriesKcal: Double
    /// True when the user asked for fewer carbs (e.g. type 1 diabetes) —
    /// the coach respects their split.
    var prefersLowerCarbs: Bool = false
}

/// A meal as entered/logged, before the store turns it into a Meal.
struct FuelMealDraft: Identifiable {
    let id = UUID()
    var title: String
    var mealType: FuelMealType
    var timestamp: Date
    var proteinGrams: Double?
    var fatGrams: Double?
    var caloriesKcal: Double?
    /// The app's carb estimate (photo/text estimator).
    var appCarbEstimateGrams: Double?
    /// The user's own carb estimate, stored side by side — they will differ,
    /// and that is expected and useful.
    var userCarbEstimateGrams: Double?
    /// Insulin the user says they took. Recorded only, NEVER advised.
    var insulinUnits: Double?
    var glucoseBeforeMgDl: Double?
    var glucoseAfterMgDl: Double?
    var notes: String
    var starRating: Int?
    var photoData: Data?
}

/// One food-log row's display data, from a Meal or a just-saved draft.
struct FuelMealRowData: Identifiable {
    let id: UUID
    let meal: Meal?
    let title: String
    let mealType: FuelMealType?
    let timestamp: Date
    let proteinGrams: Double?
    let fatGrams: Double?
    let caloriesKcal: Double?
    let appCarbEstimateGrams: Double?
    let userCarbEstimateGrams: Double?
    let insulinUnits: Double?
    let starRating: Int?

    init(meal: Meal) {
        self.id = meal.id
        self.meal = meal
        self.title = meal.title
        self.mealType = FuelMealType(rawValue: meal.mealType.rawValue)
        self.timestamp = meal.timestamp
        self.proteinGrams = meal.proteinGrams
        self.fatGrams = meal.fatGrams
        self.caloriesKcal = meal.caloriesKcal
        self.appCarbEstimateGrams = meal.aiCarbEstimateGrams
        self.userCarbEstimateGrams = meal.userCarbEstimateGrams
        self.insulinUnits = meal.insulinDoseUnits
        self.starRating = meal.starRating
    }

    init(draft: FuelMealDraft) {
        self.id = draft.id
        self.meal = nil
        self.title = draft.title
        self.mealType = draft.mealType
        self.timestamp = draft.timestamp
        self.proteinGrams = draft.proteinGrams
        self.fatGrams = draft.fatGrams
        self.caloriesKcal = draft.caloriesKcal
        self.appCarbEstimateGrams = draft.appCarbEstimateGrams
        self.userCarbEstimateGrams = draft.userCarbEstimateGrams
        self.insulinUnits = draft.insulinUnits
        self.starRating = draft.starRating
    }
}

enum FuelSubTab: String, CaseIterable {
    case food = "Food"
    case mealPlan = "Meal Plan"
    case glucose = "Glucose"
}

struct FuelView: View {
    var meals: [Meal] = []
    var supplements: [SupplementItem] = []
    var alcoholLogs: [AlcoholLog] = []
    var glucoseReadings: [GlucoseReading] = []
    var targets: FuelMacroTargets? = nil
    var weeklyDrinksLimit: Int? = nil
    /// Glucose is opt-in. False hides glucose onboarding, cards and mentions.
    var glucoseEnabled: Bool = false
    var glucoseGranularity: FuelGlucoseGranularity = .hourly

    var onSaveMeal: (FuelMealDraft) -> Void = { _ in }
    var onDeleteMeal: (Meal) -> Void = { _ in }
    var onSaveSupplement: (SupplementItem, String, String) -> Void = { _, _, _ in }
    var onAddSupplement: (FuelSupplementDraft) -> Void = { _ in }
    var onDeleteSupplement: (SupplementItem) -> Void = { _ in }
    var onLogDrink: (Bool) -> Void = { _ in } // true = non-alcoholic
    var onTargetsChanged: (FuelMacroTargets) -> Void = { _ in }
    var onEnableGlucose: () -> Void = {}
    var onActivateGlucoseBatch: (FuelGlucosePendingBatch) -> Void = { _ in }
    /// Wired by the coordinator: the photo estimator (nil = none yet),
    /// and the two glucose import parsers.
    var estimatePhoto: (Data) -> FuelPhotoEstimate? = { _ in nil }
    var parseHealthExport: (Data, String) -> FuelGlucosePendingBatch? = { _, _ in nil }
    var parseClarityCSV: (Data, String) -> FuelGlucosePendingBatch? = { _, _ in nil }

    @State private var subTab: FuelSubTab = .food
    @State private var mealDrafts: [FuelMealDraft] = []

    private var mealRows: [FuelMealRowData] {
        meals.map(FuelMealRowData.init) + mealDrafts.map(FuelMealRowData.init)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Fuel", selection: $subTab) {
                    ForEach(FuelSubTab.allCases, id: \.self) { tab in
                        // Glucose only appears when the user opted in.
                        if tab != .glucose || glucoseEnabled {
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .onAppear { if !glucoseEnabled && subTab == .glucose { subTab = .food } }
                .onChange(of: glucoseEnabled) { _, enabled in
                    if !enabled && subTab == .glucose { subTab = .food }
                }

                switch subTab {
                case .food:
                    FoodLogView(
                        mealRows: mealRows,
                        supplements: supplements,
                        alcoholLogs: alcoholLogs,
                        targets: targets,
                        weeklyDrinksLimit: weeklyDrinksLimit,
                        onSaveMeal: { draft in
                            mealDrafts.append(draft)
                            onSaveMeal(draft)
                        },
                        onDeleteMeal: { row in
                            if let meal = row.meal { onDeleteMeal(meal) }
                            else { mealDrafts.removeAll { $0.id == row.id } }
                        },
                        onSaveSupplement: onSaveSupplement,
                        onAddSupplement: onAddSupplement,
                        onDeleteSupplement: onDeleteSupplement,
                        onLogDrink: onLogDrink,
                        onTargetsChanged: onTargetsChanged,
                        estimatePhoto: estimatePhoto)
                case .mealPlan:
                    MealPlanView()
                case .glucose:
                    GlucoseView(
                        readings: glucoseReadings,
                        meals: meals,
                        granularity: glucoseGranularity,
                        glucoseEnabled: glucoseEnabled,
                        onEnableGlucose: onEnableGlucose,
                        onActivateBatch: onActivateGlucoseBatch,
                        parseHealthExport: parseHealthExport,
                        parseClarityCSV: parseClarityCSV)
                }
            }
            .navigationTitle("Fuel")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}
