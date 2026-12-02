// OnboardingStartDateReviewView.swift
//
// Start date, Review ("Your starting point"), and the Building screen.
//
// Start date: "When do you want to start?" — Today / Next Monday / Pick a
// date. The plan is built FROM that date, never in the past, and the
// calendar opens on the start week.
//
// Review: a summary card of everything set up (name, features used, start
// date, sports, focus, week ranges, equipment, meals, glucose range if
// applicable). Then "Build my plan".
//
// Building: the looping logo-bars animation with "Building your first
// week…" so the app visibly stays alive and never looks frozen. Respect
// Reduce Motion (bars show static).

import SwiftUI

// MARK: - Start date

struct OnboardingStartDateView: View {
    @Binding var draft: OnboardingDraft

    private enum Choice: String, CaseIterable {
        case today, nextMonday, pickDate
        var title: String {
            switch self {
            case .today: return "Today"
            case .nextMonday: return "Next Monday"
            case .pickDate: return "Pick a date"
            }
        }
    }

    @State private var choice: Choice = .today

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("When do you want to start?")
                .font(.cadenceDisplay(size: 28))

            Picker("Start", selection: $choice) {
                ForEach(Choice.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: choice) { _, newChoice in
                applyChoice(newChoice)
            }

            if choice == .pickDate {
                DatePicker(
                    "Start date",
                    selection: $draft.startDate,
                    in: Calendar.current.startOfDay(for: Date())...,
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
            } else {
                CadenceCard {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Starting")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        Text(draft.startDate, format: .dateTime.weekday(.wide).month().day().year())
                            .font(.system(size: 17, weight: .semibold))
                    }
                }
            }

            Text("Your plan is built from this date — never in the past — and the calendar opens on your start week.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .onAppear { applyChoice(choice) }
    }

    private func applyChoice(_ choice: Choice) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        switch choice {
        case .today:
            draft.startDate = today
        case .nextMonday:
            var mondayCalendar = calendar
            mondayCalendar.firstWeekday = 2
            let weekday = calendar.component(.weekday, from: today)
            let daysUntilMonday = (9 - weekday) % 7
            draft.startDate = calendar.date(byAdding: .day, value: daysUntilMonday == 0 ? 7 : daysUntilMonday, to: today) ?? today
        case .pickDate:
            if draft.startDate < today { draft.startDate = today }
        }
    }
}

// MARK: - Review

struct OnboardingReviewView: View {
    @Binding var draft: OnboardingDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Your starting point")
                .font(.cadenceDisplay(size: 28))

            CadenceCard {
                VStack(alignment: .leading, spacing: 10) {
                    reviewRow(label: "Name", value: draft.name.isEmpty ? "Not set" : draft.name)
                    reviewRow(label: "Features", value: featuresSummary)
                    reviewRow(label: "Start date", value: draft.startDate.formatted(date: .abbreviated, time: .omitted))
                    if draft.wantsTraining {
                        reviewRow(label: "Sports", value: draft.sports.map(\.title).joined(separator: ", "))
                        reviewRow(label: "Focus", value: draft.primaryGoal.title)
                        reviewRow(
                            label: "Your week",
                            value: "\(draft.sessionsPerWeekMin)–\(draft.sessionsPerWeekMax) sessions, \(draft.hoursPerWeekMin)–\(draft.hoursPerWeekMax) hours, \(draft.restDaysDesired) rest day\(draft.restDaysDesired == 1 ? "" : "s")"
                        )
                        reviewRow(label: "Aggressiveness", value: "\(draft.aggressiveness) of 5")
                        reviewRow(label: "Equipment", value: draft.equipmentItems.isEmpty ? "Not set" : draft.equipmentItems.joined(separator: ", "))
                    }
                    if draft.wantsMeals {
                        reviewRow(label: "Cooking for", value: "\(draft.cookingForCount) \(draft.cookingForCount == 1 ? "person" : "people")")
                        reviewRow(
                            label: "Favourite themes",
                            value: draft.favouriteMealThemes.isEmpty ? "Not set" : draft.favouriteMealThemes.joined(separator: ", ")
                        )
                    }
                    if draft.wantsGlucose {
                        reviewRow(
                            label: "Glucose range",
                            value: "\(Int(draft.glucoseTargetLowMgDl))–\(Int(draft.glucoseTargetHighMgDl)) mg/dL"
                        )
                    }
                }
            }

            Text("After setup, your first week is preloaded: training lands on the calendar from your start date, and the first meals wait in Fuel → Meal Plan.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }

    private var featuresSummary: String {
        var parts: [String] = []
        if draft.wantsTraining { parts.append("Training & coaching") }
        if draft.wantsMeals { parts.append("Meals & fuel") }
        if draft.wantsGlucose { parts.append("Glucose") }
        return parts.isEmpty ? "None" : parts.joined(separator: ", ")
    }

    private func reviewRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .frame(width: 110, alignment: .leading)
            Text(value)
                .font(.system(size: 15))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Building

/// While the first week is building: the logo bars looping their dissolve
/// animation full-screen with "Building your first week…".
struct OnboardingBuildingView: View {
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            LogoBarsView(looping: true, height: 120)
            Text("Building your first week…")
                .font(.system(size: 17, weight: .semibold))
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}
