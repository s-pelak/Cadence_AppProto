// MealEntryView.swift
//
// Meal entry / edit: meal-type selector (Breakfast / Lunch / Dinner / Snack,
// editable after logging), title, photo upload for macro estimates, the
// app's carb estimate next to the user's own carb estimate, insulin taken
// recorded alongside, notes and a star rating.
//
// Insulin is the user's decision: the app provides carb estimates, never
// dosing advice. Nothing here suggests a dose, a basal change, or any
// treatment decision. Calories are labelled as an estimate only.

import SwiftUI
import PhotosUI
import UIKit

/// A photo estimator's result, as produced by the coordinator's estimator.
/// The estimate shows its confidence and its assumptions, and the user can
/// correct it — the correction is stored as their own estimate, not as a
/// silent overwrite.
public struct FuelPhotoEstimate {
    var proteinGrams: Double?
    var carbsGrams: Double?
    var fatGrams: Double?
    var caloriesKcal: Double?
    /// e.g. "High", "Medium", "Low".
    var confidence: String?
    var assumptions: String?
}

struct MealEntryView: View {
    var existingRow: FuelMealRowData? = nil
    /// Wired by the coordinator to the photo estimator. Returns nil when the
    /// estimate fails — the user can still log by text.
    var estimatePhoto: (Data) -> FuelPhotoEstimate? = { _ in nil }
    var onSave: (FuelMealDraft) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var mealType: FuelMealType
    @State private var timestamp: Date
    @State private var appCarbs: Double?
    @State private var userCarbs: Double?
    @State private var protein: Double?
    @State private var fat: Double?
    @State private var calories: Double?
    @State private var insulinUnits: Double?
    @State private var notes: String
    @State private var starRating: Int?
    @State private var photoItem: PhotosPickerItem? = nil
    @State private var photoData: Data? = nil
    @State private var photoEstimate: FuelPhotoEstimate? = nil
    @State private var estimateFailed = false

    init(existingRow: FuelMealRowData? = nil,
         estimatePhoto: @escaping (Data) -> FuelPhotoEstimate? = { _ in nil },
         onSave: @escaping (FuelMealDraft) -> Void = { _ in }) {
        self.existingRow = existingRow
        self.estimatePhoto = estimatePhoto
        self.onSave = onSave
        self._title = State(initialValue: existingRow?.title ?? "")
        self._mealType = State(initialValue: existingRow?.mealType ?? .breakfast)
        self._timestamp = State(initialValue: existingRow?.timestamp ?? Date())
        self._appCarbs = State(initialValue: existingRow?.appCarbEstimateGrams)
        self._userCarbs = State(initialValue: existingRow?.userCarbEstimateGrams)
        self._protein = State(initialValue: existingRow?.proteinGrams)
        self._fat = State(initialValue: existingRow?.fatGrams)
        self._calories = State(initialValue: existingRow?.caloriesKcal)
        self._insulinUnits = State(initialValue: existingRow?.insulinUnits)
        self._notes = State(initialValue: "")
        self._starRating = State(initialValue: existingRow?.starRating)
    }

    private var canSave: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section("Meal") {
                    Picker("Meal type", selection: $mealType) {
                        ForEach(FuelMealType.allCases, id: \.self) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                    TextField("Title — what did you eat?", text: $title)
                    DatePicker("When", selection: $timestamp)
                }

                Section("Photo estimate") {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(photoData == nil ? "Add a photo" : "Change photo", systemImage: "photo")
                    }
                    .onChange(of: photoItem) { _, item in
                        guard let item else { return }
                        Task {
                            if let data = try? await item.loadTransferable(type: Data.self) {
                                photoData = data
                                if let estimate = estimatePhoto(data) {
                                    photoEstimate = estimate
                                    estimateFailed = false
                                    appCarbs = estimate.carbsGrams
                                    protein = estimate.proteinGrams
                                    fat = estimate.fatGrams
                                    calories = estimate.caloriesKcal
                                } else {
                                    estimateFailed = true
                                }
                            }
                        }
                    }
                    if let photoData, let image = UIImage(data: photoData) {
                        Image(uiImage: image)
                            .resizable().scaledToFit().frame(maxHeight: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    if estimateFailed {
                        Text("The photo estimate failed — you can still log this meal by text. Your photo and your own estimate are kept.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if let photoEstimate {
                        if let confidence = photoEstimate.confidence {
                            Text("Estimate confidence: \(confidence)").font(.caption).foregroundStyle(.secondary)
                        }
                        if let assumptions = photoEstimate.assumptions {
                            Text("Assumptions: \(assumptions)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Carbs — app estimate and yours, side by side") {
                    // Quick-tap chips for the user's own carb estimate.
                    Text("Your carb estimate").font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        ForEach([0, 15, 30, 45, 60, 75], id: \.self) { grams in
                            Button("\(grams)g") { userCarbs = Double(grams) }
                                .buttonStyle(.bordered)
                                .tint(userCarbs == Double(grams) ? TrainFuelStyle.accent : nil)
                        }
                    }
                    HStack {
                        Text("App estimate")
                        Spacer()
                        TextField("g", value: $appCarbs, format: .number)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        Text("g").foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Your estimate")
                        Spacer()
                        TextField("g", value: $userCarbs, format: .number)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        Text("g").foregroundStyle(.secondary)
                    }
                    Text("The two will differ — that is expected and useful.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("Macros") {
                    HStack {
                        Text("Protein")
                        Spacer()
                        TextField("g", value: $protein, format: .number)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        Text("g").foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Fat")
                        Spacer()
                        TextField("g", value: $fat, format: .number)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        Text("g").foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Calories (estimate only)")
                        Spacer()
                        TextField("kcal", value: $calories, format: .number)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        Text("kcal").foregroundStyle(.secondary)
                    }
                }

                Section("Insulin taken (recorded only)") {
                    HStack {
                        Text("Insulin taken")
                        Spacer()
                        TextField("units", value: $insulinUnits, format: .number)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        Text("u").foregroundStyle(.secondary)
                    }
                    Text("Insulin dosing is your decision. This field only records what you say you took — the app never suggests a dose.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("Notes & rating") {
                    TextField("Notes", text: $notes, axis: .vertical)
                    Picker("Liked it?", selection: $starRating) {
                        Text("No rating").tag(nil as Int?)
                        ForEach(1...5, id: \.self) { value in
                            Text(String(repeating: "★", count: value)).tag(value as Int?)
                        }
                    }
                }
            }
            .navigationTitle(existingRow == nil ? "Log a meal" : "Edit meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(FuelMealDraft(
                            title: title.trimmingCharacters(in: .whitespaces),
                            mealType: mealType, timestamp: timestamp,
                            proteinGrams: protein, fatGrams: fat, caloriesKcal: calories,
                            appCarbEstimateGrams: appCarbs, userCarbEstimateGrams: userCarbs,
                            insulinUnits: insulinUnits,
                            glucoseBeforeMgDl: nil, glucoseAfterMgDl: nil,
                            notes: notes, starRating: starRating, photoData: photoData))
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}
