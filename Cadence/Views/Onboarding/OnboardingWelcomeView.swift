// OnboardingWelcomeView.swift
//
// Onboarding welcome card. Locked copy, reproduced exactly:
// Headline: "Find your Cadence"
// Body: "Training, fueling, and coaching — all in one place and at your pace."
// Sub-line: "A few quick questions to set up your plan, fuel, training and goals."
// Glucose tracking is NOT mentioned on the welcome screen — not everyone
// needs it. The logo bars dissolve in from left to right.

import SwiftUI

struct OnboardingWelcomeView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer(minLength: 24)
            LogoBarsView(height: 120)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 12)

            // Headline exactly: "Find your Cadence"
            Text("Find your Cadence")
                .font(.cadenceDisplay(size: 34))
                .frame(maxWidth: .infinity, alignment: .leading)

            // Body exactly: "Training, fueling, and coaching — all in one
            // place and at your pace." (em dash after "coaching").
            Text("Training, fueling, and coaching — all in one place and at your pace.")
                .font(.system(size: 17))
                .foregroundStyle(.secondary)

            Text("A few quick questions to set up your plan, fuel, training and goals.")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)

            Spacer(minLength: 24)
        }
    }
}

// MARK: - Feature picker

/// "What do you want to use?" — asked FIRST, before any detail questions.
/// The user picks only what they want; skipped features can be turned on
/// later in Settings → Features.
struct OnboardingFeaturePickerView: View {
    @Binding var draft: OnboardingDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("What do you want to use?")
                .font(.cadenceDisplay(size: 28))
            Text("Pick what you want. Only chosen features ask follow-ups — anything skipped can be turned on later in Settings.")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)

            featureRow(
                title: "Training & coaching",
                detail: "A plan, a coach, and workouts that adapt to you.",
                icon: "bicycle",
                isOn: $draft.wantsTraining
            )
            featureRow(
                title: "Meals & fuel",
                detail: "Meal logging, a weekly meal plan, and fueling targets.",
                icon: "fork.knife",
                isOn: $draft.wantsMeals
            )
            featureRow(
                title: "Glucose",
                detail: "CGM trends and workout glucose — observational only.",
                icon: "waveform.path.ecg",
                isOn: $draft.wantsGlucose
            )

            Text("Sports")
                .font(.system(size: 17, weight: .semibold))
                .padding(.top, 8)
            Text("Choose the sports the app will track, plan, and use in the model.")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)

            FlowLayout(spacing: 8) {
                ForEach(OnboardingSport.allCases) { sport in
                    let isSelected = draft.sports.contains(sport)
                    Button(action: { toggleSport(sport) }) {
                        Label(sport.title, systemImage: sport.iconName)
                            .font(.system(size: 15, weight: .medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(isSelected ? Color.cadenceAccent : Color(.systemGray5))
                            .foregroundStyle(isSelected ? .white : .primary)
                            .clipShape(Capsule())
                    }
                    .frame(minHeight: CadenceLayout.minTouchTarget)
                }
            }
        }
    }

    private func toggleSport(_ sport: OnboardingSport) {
        if draft.sports.contains(sport) {
            draft.sports.removeAll { $0 == sport }
        } else {
            draft.sports.append(sport)
        }
        // At least one sport stays selected.
        if draft.sports.isEmpty { draft.sports = [sport] }
    }

    private func featureRow(title: String, detail: String, icon: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(Color.cadenceAccent)
                .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
        }
        .padding()
        .background(Color.cadenceCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: CadenceLayout.cardRadius, style: .continuous))
    }
}

#Preview {
    OnboardingWelcomeView()
        .padding()
}
