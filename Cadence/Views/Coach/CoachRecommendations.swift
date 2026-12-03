// CoachRecommendations.swift
//
// Four recommendation cards in a 2×2 grid: Strength, Cycling, Nutrition,
// Glucose. All four cards the same height per row, same top alignment,
// same spacing and justification. No card is centred while the others are
// top-aligned.
//
// Each card carries the take only (one line) — the decision and the
// one-line why. All model-calculation detail lives in Debug.

import SwiftUI

/// One recommendation card's content.
struct CoachRecommendation: Identifiable {
    let id: String
    let title: String
    let iconName: String
    let color: Color
    let take: String
    let detail: String
}

struct CoachRecommendationsGrid: View {
    let recommendations: [CoachRecommendation] // Exactly four, in order.

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(recommendations) { recommendation in
                CoachRecommendationCard(recommendation: recommendation)
            }
        }
    }
}

private struct CoachRecommendationCard: View {
    let recommendation: CoachRecommendation

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: recommendation.iconName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(recommendation.color)
                Text(recommendation.title)
                    .font(.system(size: 15, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Text(recommendation.take)
                .font(.system(size: 15, weight: .semibold))
            Text(recommendation.detail)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
        .padding(CadenceLayout.cardPadding)
        .background(Color.cadenceCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: CadenceLayout.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(recommendation.title): \(recommendation.take). \(recommendation.detail)")
    }
}

/// Builds the four recommendation cards from the current state. Cards for
/// features the user did not pick say so honestly instead of inventing a
/// recommendation.
func coachBuildRecommendations(
    mealsEnabled: Bool,
    glucoseEnabled: Bool,
    readiness: ReadinessResult?,
    formTSB: Double?,
    proteinTodayGrams: Double,
    proteinTargetGrams: Double?,
    glucoseTodayCount: Int
) -> [CoachRecommendation] {
    let strengthTake: String
    let strengthDetail: String
    if let score = readiness?.score, score < 50 {
        strengthTake = "You can ease the weights"
        strengthDetail = "Readiness Low (\(score)) — one rack step down."
    } else {
        strengthTake = "You can lift as planned"
        strengthDetail = "Weights snap to what you own."
    }

    let cyclingTake: String
    let cyclingDetail: String
    if let tsb = formTSB, tsb <= -30 {
        cyclingTake = "You can swap the hard work for easy today"
        cyclingDetail = "Form \(Int(tsb)) TSS — quality becomes easy endurance."
    } else if let tsb = formTSB, tsb >= 30 {
        cyclingTake = "You can go as planned — today is a good day to add stress"
        cyclingDetail = "Form \(Int(tsb)) TSS — a good day for the hard session."
    } else {
        cyclingTake = "You can ride as planned"
        cyclingDetail = "No change from the plan today."
    }

    let nutritionTake: String
    let nutritionDetail: String
    if !mealsEnabled {
        nutritionTake = "Meals not enabled"
        nutritionDetail = "Turn on Meals & fuel in Settings to see fueling targets."
    } else if let target = proteinTargetGrams, target > 0 {
        nutritionTake = "\(Int(proteinTodayGrams)) of \(Int(target)) g protein"
        nutritionDetail = "Protein vs today's target."
    } else {
        nutritionTake = "Log a meal"
        nutritionDetail = "Protein vs target shows once targets are set."
    }

    let glucoseTake: String
    let glucoseDetail: String
    if !glucoseEnabled {
        glucoseTake = "Glucose not enabled"
        glucoseDetail = "Turn on Glucose in Settings to see trends."
    } else if glucoseTodayCount == 0 {
        glucoseTake = "Not yet flowing"
        glucoseDetail = "CGM readings appear here once they arrive."
    } else {
        glucoseTake = "\(glucoseTodayCount) readings today"
        glucoseDetail = "Trends, not treatment decisions."
    }

    return [
        CoachRecommendation(id: "strength", title: "Strength", iconName: "dumbbell", color: .sportStrength, take: strengthTake, detail: strengthDetail),
        CoachRecommendation(id: "cycling", title: "Cycling", iconName: "bicycle", color: .sportCycling, take: cyclingTake, detail: cyclingDetail),
        CoachRecommendation(id: "nutrition", title: "Nutrition", iconName: "fork.knife", color: .readinessHigh, take: nutritionTake, detail: nutritionDetail),
        CoachRecommendation(id: "glucose", title: "Glucose", iconName: "drop", color: .sportSwimming, take: glucoseTake, detail: glucoseDetail),
    ]
}
