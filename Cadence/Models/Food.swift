import Foundation
import SwiftData

// MARK: - Meal
//
// One logged meal. The app stores the AI carb estimate AND the user's
// own carb estimate side by side (they will differ — that is expected
// and useful), the insulin dose the user says they took, and glucose
// before / after if provided.
//
// SAFETY: the app provides food/carb estimates only. It NEVER suggests
// an insulin dose, a dose change, or a basal change. Insulin dosing is
// the user's own decision. insulinDoseUnits is recorded only, never
// computed, never suggested.

@Model
final class Meal {
    var id: UUID
    var timestamp: Date
    var mealType: MealType
    var title: String
    var descriptionText: String
    /// Photo entry, when logged by photo. External storage.
    @Attribute(.externalStorage)
    var photoData: Data?
    /// App's estimate (from photo / text).
    var aiCarbEstimateGrams: Double?
    /// The user's own estimate, stored side by side.
    var userCarbEstimateGrams: Double?
    var proteinGrams: Double?
    var fatGrams: Double?
    /// Calories are an estimate only and must be labelled as such in UI.
    var caloriesKcal: Double?
    /// Micronutrient estimates, JSON-encoded dictionary.
    var micronutrientsJSON: String?
    var estimateConfidence: Double?
    /// Assumptions stated with the estimate (portion, ingredients, method).
    var estimateAssumptions: String?
    /// Only as stated by the user. Never computed, never suggested.
    var insulinDoseUnits: Double?
    var glucoseBeforeMgDl: Double?
    var glucoseAfterMgDl: Double?
    var notes: String?
    /// Star rating (liked / didn't like). Feeds the Meal Plan so
    /// disliked meals rotate out.
    var starRating: Int?

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        mealType: MealType = .breakfast,
        title: String = "",
        descriptionText: String = "",
        photoData: Data? = nil,
        aiCarbEstimateGrams: Double? = nil,
        userCarbEstimateGrams: Double? = nil,
        proteinGrams: Double? = nil,
        fatGrams: Double? = nil,
        caloriesKcal: Double? = nil,
        micronutrientsJSON: String? = nil,
        estimateConfidence: Double? = nil,
        estimateAssumptions: String? = nil,
        insulinDoseUnits: Double? = nil,
        glucoseBeforeMgDl: Double? = nil,
        glucoseAfterMgDl: Double? = nil,
        notes: String? = nil,
        starRating: Int? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.mealType = mealType
        self.title = title
        self.descriptionText = descriptionText
        self.photoData = photoData
        self.aiCarbEstimateGrams = aiCarbEstimateGrams
        self.userCarbEstimateGrams = userCarbEstimateGrams
        self.proteinGrams = proteinGrams
        self.fatGrams = fatGrams
        self.caloriesKcal = caloriesKcal
        self.micronutrientsJSON = micronutrientsJSON
        self.estimateConfidence = estimateConfidence
        self.estimateAssumptions = estimateAssumptions
        self.insulinDoseUnits = insulinDoseUnits
        self.glucoseBeforeMgDl = glucoseBeforeMgDl
        self.glucoseAfterMgDl = glucoseAfterMgDl
        self.notes = notes
        self.starRating = starRating
    }

    /// The carb figure the user stands behind, when they gave one;
    /// otherwise the app estimate. Displayed as an estimate either way.
    var preferredCarbGrams: Double? {
        userCarbEstimateGrams ?? aiCarbEstimateGrams
    }
}

// MARK: - SupplementItem and SupplementLog
//
// Checklist with tick boxes. Fully editable; edits persist. The core
// five are seeded on first use ONLY as generic supplement names —
// the user edits, renames, dedupes and deletes them. Every row has
// Edit and Delete. Duplicates of the same supplement are the same row.

@Model
final class SupplementItem {
    var id: UUID
    var name: String
    var doseNote: String
    var isActive: Bool

    init(id: UUID = UUID(), name: String = "", doseNote: String = "", isActive: Bool = true) {
        self.id = id
        self.name = name
        self.doseNote = doseNote
        self.isActive = isActive
    }

    /// The core five, seeded on first use. Generic names only — the
    /// user may rename, dedupe or delete any of them.
    static func coreFive() -> [SupplementItem] {
        [
            SupplementItem(name: "Omega-3", doseNote: "1 per day"),
            SupplementItem(name: "Vitamin D3 + K2", doseNote: "5000 IU + 175 mcg, winter"),
            SupplementItem(name: "Magnesium glycinate", doseNote: "Nightly"),
            SupplementItem(name: "Ubiquinol", doseNote: "100 mg, with dinner"),
            SupplementItem(name: "Creatine monohydrate", doseNote: "3–5 g per day"),
        ]
    }
}

@Model
final class SupplementLog {
    var id: UUID
    var date: Date
    var supplementId: UUID
    var taken: Bool

    init(id: UUID = UUID(), date: Date = Date(), supplementId: UUID, taken: Bool = false) {
        self.id = id
        self.date = date
        self.supplementId = supplementId
        self.taken = taken
    }
}

// MARK: - AlcoholLog
//
// Simple counter against a weekly limit the user sets in onboarding /
// Settings. Non-alcoholic (NA) drinks are the default note and are
// tracked separately so they never count against the limit.

@Model
final class AlcoholLog {
    var id: UUID
    var date: Date
    var count: Int
    var isNonAlcoholic: Bool

    init(id: UUID = UUID(), date: Date = Date(), count: Int = 0, isNonAlcoholic: Bool = false) {
        self.id = id
        self.date = date
        self.count = count
        self.isNonAlcoholic = isNonAlcoholic
    }
}
