// OnboardingView.swift
//
// First-run onboarding. The app opens EMPTY — no user, no rides, no meals,
// no settings, no seeded history — and the user sets it up from scratch.
//
// Structure (the feature-picker waterfall):
// 1. Welcome ("Find your Cadence") — logo bars dissolving in left to right.
// 2. Feature picker FIRST: "What do you want to use?" — Training &
//    coaching, Meals & fuel, Glucose, plus sports. Only chosen features
//    ask follow-ups; skipped features can turn on later in Settings.
// 3. About you, Sports & experience, Goals & your week (training only).
// 4. Fuel & health, Equipment, Meals you love (meals / training only).
// 5. Glucose setup (glucose only).
// 6. Start date, Review ("Your starting point"), Building ("Building your
//    first week…").
//
// The step counter combines with the title in one header line, e.g.
// "About you · Step 2 of 6" — never on its own row. Steps are computed
// from the chosen features, so the total moves with the picker.

import SwiftUI

/// One onboarding step. The flow's step list is computed from the draft's
/// chosen features, so unpicked features never appear.
enum OnboardingStep: String, CaseIterable {
    case welcome
    case features
    case aboutYou
    case sports
    case goalsWeek
    case fuelHealth
    case equipment
    case mealsYouLove
    case glucoseSetup
    case startDate
    case review
    case building

    var title: String {
        switch self {
        case .welcome: return "Welcome"
        case .features: return "What do you want to use?"
        case .aboutYou: return "About you"
        case .sports: return "Your sports"
        case .goalsWeek: return "Goals & your week"
        case .fuelHealth: return "Fuel & health"
        case .equipment: return "Equipment"
        case .mealsYouLove: return "Meals you love"
        case .glucoseSetup: return "Glucose"
        case .startDate: return "When do you want to start?"
        case .review: return "Your starting point"
        case .building: return "Building your first week…"
        }
    }
}

struct OnboardingView: View {
    @EnvironmentObject private var store: AppStore

    @State private var draft = OnboardingDraft()
    @State private var stepIndex = 0
    @State private var isBuilding = false

    /// The steps for the current feature selection. Recomputed whenever the
    /// picker changes, so only chosen features ask follow-ups.
    private var steps: [OnboardingStep] {
        var list: [OnboardingStep] = [.welcome, .features, .aboutYou]
        if draft.wantsTraining {
            list += [.sports, .goalsWeek]
        }
        if draft.wantsMeals {
            list.append(.fuelHealth)
        }
        if draft.wantsTraining {
            list.append(.equipment)
        }
        if draft.wantsMeals {
            list.append(.mealsYouLove)
        }
        if draft.wantsGlucose {
            list.append(.glucoseSetup)
        }
        list += [.startDate, .review, .building]
        return list
    }

    private var step: OnboardingStep { steps[min(stepIndex, steps.count - 1)] }

    var body: some View {
        VStack(spacing: 0) {
            if step != .welcome && step != .building {
                // Step counter combined with the title in one header line.
                HStack {
                    Text("\(step.title) · Step \(stepIndex + 1) of \(steps.count - 1)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, CadenceLayout.screenPadding)
                .padding(.top, 16)
                .padding(.bottom, 4)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    stepContent
                }
                .padding(CadenceLayout.screenPadding)
                // Clear the sticky bottom bar.
                .padding(.bottom, 96)
            }

            if step != .building {
                bottomBar
            }
        }
        .background(Color.cadenceBackground)
    }

    // MARK: - Step content

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .welcome:
            OnboardingWelcomeView()
        case .features:
            OnboardingFeaturePickerView(draft: $draft)
        case .aboutYou:
            OnboardingAboutYouView(draft: $draft)
        case .sports:
            OnboardingSportsView(draft: $draft)
        case .goalsWeek:
            OnboardingGoalsWeekView(draft: $draft)
        case .fuelHealth:
            OnboardingFuelHealthView(draft: $draft)
        case .equipment:
            OnboardingEquipmentView(draft: $draft)
        case .mealsYouLove:
            OnboardingMealsYouLoveView(draft: $draft)
        case .glucoseSetup:
            OnboardingGlucoseSetupView(draft: $draft)
        case .startDate:
            OnboardingStartDateView(draft: $draft)
        case .review:
            OnboardingReviewView(draft: $draft)
        case .building:
            OnboardingBuildingView()
        }
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        HStack(spacing: 12) {
            if stepIndex > 0 {
                Button("Back") {
                    withAnimation { stepIndex = max(0, stepIndex - 1) }
                }
                .buttonStyle(.bordered)
                .frame(minHeight: CadenceLayout.minTouchTarget)
            }
            Spacer()
            Button(step == .review ? "Build my plan" : (step == .welcome ? "Get started" : "Continue")) {
                advance()
            }
            .buttonStyle(.borderedProminent)
            .frame(minHeight: CadenceLayout.minTouchTarget)
            .tint(Color.cadenceAccent)
        }
        .padding(.horizontal, CadenceLayout.screenPadding)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }

    private func advance() {
        if step == .review {
            // Building screen, then persist and enter the app.
            withAnimation { stepIndex = steps.firstIndex(of: .building) ?? stepIndex + 1 }
            isBuilding = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                store.completeOnboarding(draft: draft)
            }
            return
        }
        // Clamp the start date to today — the plan is never built in the past.
        if step == .startDate, draft.startDate < Calendar.current.startOfDay(for: Date()) {
            draft.startDate = Date()
        }
        withAnimation { stepIndex = min(stepIndex + 1, steps.count - 1) }
    }
}
