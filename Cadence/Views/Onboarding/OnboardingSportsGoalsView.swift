// OnboardingSportsGoalsView.swift
//
// Sports & experience ("What are your key sports") + Goals & your week.
//
// Sports: multi-select, priority order (rank 1-2-3, reorder with up/down),
// discipline one tap per sport with "General fitness" as the default,
// experience level per sport. Discipline is a weighting, never a filter:
// multiple disciplines blend on their shared engine, the goal outranks
// the discipline, and a general-work floor stays in every week.
//
// Goals & your week: the goal (short list), ranked cycling + strength
// goals (ranking is emphasis only, not a hard cap — both can progress),
// training load as RANGES with min/max steppers (not a slider), hours per
// week, rest days desired, days the user can / cannot train, preferred
// days per sport, Aggressiveness 1-5, optional events. Gentle one-line
// warnings fire here and re-fire on change.

import SwiftUI

// MARK: - Sports & experience

struct OnboardingSportsView: View {
    @Binding var draft: OnboardingDraft
    @State private var ftpText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("What are your key sports?")
                .font(.cadenceDisplay(size: 28))
            Text("Tap to select, then rank them in priority order.")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)

            // Multi-select.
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

            // Priority order (rank 1 first). Reorder with up/down — no drag.
            if draft.sports.count > 1 {
                Text("Priority order")
                    .font(.system(size: 17, weight: .semibold))
                VStack(spacing: 8) {
                    ForEach(Array(draft.sports.enumerated()), id: \.element) { index, sport in
                        HStack {
                            Text("\(index + 1)")
                                .font(.cadenceNumber(size: 18))
                                .frame(width: 28)
                            Label(sport.title, systemImage: sport.iconName)
                                .font(.system(size: 15, weight: .medium))
                            Spacer()
                            Button(action: { moveSport(sport, by: -1) }) {
                                Image(systemName: "chevron.up")
                                    .frame(width: 44, height: 44)
                            }
                            .disabled(index == 0)
                            .accessibilityLabel("Move \(sport.title) up")
                            Button(action: { moveSport(sport, by: 1) }) {
                                Image(systemName: "chevron.down")
                                    .frame(width: 44, height: 44)
                            }
                            .disabled(index == draft.sports.count - 1)
                            .accessibilityLabel("Move \(sport.title) down")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(Color.cadenceCardBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }

            // Discipline + experience, one sport at a time.
            ForEach(draft.sports) { sport in
                CadenceCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(sport.title, systemImage: sport.iconName)
                            .font(.system(size: 17, weight: .semibold))
                        Text("Discipline")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        FlowLayout(spacing: 6) {
                            ForEach(sport.disciplines, id: \.self) { discipline in
                                let selected = (draft.disciplines[sport] ?? "General fitness") == discipline
                                Button(discipline) {
                                    draft.disciplines[sport] = discipline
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
                        Text("Experience")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        Picker("Experience", selection: Binding(
                            get: { draft.experience[sport] ?? .newbie },
                            set: { draft.experience[sport] = $0 }
                        )) {
                            ForEach(OnboardingExperience.allCases, id: \.self) { level in
                                Text(level.title).tag(level)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }
            }

            // Optional FTP estimate — a starting estimate, never a test.
            // Entering it earns zero awards.
            CadenceCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("FTP, if you know it (optional)")
                        .font(.system(size: 15, weight: .semibold))
                    Text("A starting estimate for your zones — not a test. You can test later in the app.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        TextField("Watts", text: $ftpText)
                            .keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 110)
                            .onChange(of: ftpText) { _, new in
                                draft.ftpEstimateWatts = Int(new)
                            }
                        Text("W").foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func toggleSport(_ sport: OnboardingSport) {
        if draft.sports.contains(sport) {
            draft.sports.removeAll { $0 == sport }
            draft.disciplines.removeValue(forKey: sport)
            draft.experience.removeValue(forKey: sport)
        } else {
            draft.sports.append(sport)
        }
        if draft.sports.isEmpty { draft.sports = [sport] }
    }

    private func moveSport(_ sport: OnboardingSport, by offset: Int) {
        guard let index = draft.sports.firstIndex(of: sport) else { return }
        let newIndex = index + offset
        guard draft.sports.indices.contains(newIndex) else { return }
        draft.sports.move(fromOffsets: IndexSet(integer: index), toOffset: newIndex > index ? newIndex + 1 : newIndex)
    }
}

// MARK: - Goals & your week

struct OnboardingGoalsWeekView: View {
    @Binding var draft: OnboardingDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Goals & your week")
                .font(.cadenceDisplay(size: 28))

            // Goal (short list).
            Text("Your goal")
                .font(.system(size: 17, weight: .semibold))
            Picker("Goal", selection: $draft.primaryGoal) {
                ForEach(OnboardingGoal.allCases, id: \.self) { goal in
                    Text(goal.title).tag(goal)
                }
            }
            .pickerStyle(.segmented)

            // Ranked goals across cycling + strength together. Ranking is
            // emphasis/ordering only — both can progress at the same time.
            if draft.sports.contains(.cycling) {
                Text("Cycling goals — pick all that apply")
                    .font(.system(size: 15, weight: .semibold))
                FlowLayout(spacing: 6) {
                    ForEach(OnboardingCyclingGoal.allCases, id: \.self) { goal in
                        goalChip(title: goal.rawValue, selected: draft.cyclingGoals.contains(goal.rawValue)) {
                            toggle(&draft.cyclingGoals, goal.rawValue)
                        }
                    }
                }
            }
            if draft.sports.contains(.strength) {
                Text("Strength goals — pick all that apply")
                    .font(.system(size: 15, weight: .semibold))
                FlowLayout(spacing: 6) {
                    ForEach(OnboardingStrengthGoal.allCases, id: \.self) { goal in
                        goalChip(title: goal.rawValue, selected: draft.strengthGoals.contains(goal.rawValue)) {
                            toggle(&draft.strengthGoals, goal.rawValue)
                        }
                    }
                }
            }

            // Ranges as min/max steppers, not a slider.
            MinMaxStepperRow(title: "Sessions per week", unit: "sessions", minValue: $draft.sessionsPerWeekMin, maxValue: $draft.sessionsPerWeekMax, range: 1...7)
            MinMaxStepperRow(title: "Strength sessions per week", unit: "sessions", minValue: $draft.strengthSessionsMin, maxValue: $draft.strengthSessionsMax, range: 0...7)
            MinMaxStepperRow(title: "Hours per week", unit: "hours", minValue: $draft.hoursPerWeekMin, maxValue: $draft.hoursPerWeekMax, range: 1...20)

            CadenceStepperRow(title: "Rest days desired", unit: "days", value: $draft.restDaysDesired, range: 0...3)

            // Days I can't train (hard mandatory rest).
            Text("Days I can't train")
                .font(.system(size: 15, weight: .semibold))
            Text("Hard rest days — nothing is ever scheduled on them.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            WeekdayPicker(selected: $draft.cantTrainWeekdays, accent: .red)

            // Preferred days per sport (soft preference).
            ForEach(draft.sports) { sport in
                VStack(alignment: .leading, spacing: 6) {
                    Text("Preferred \(sport.title.lowercased()) days")
                        .font(.system(size: 15, weight: .semibold))
                    WeekdayPicker(selected: Binding(
                        get: { draft.preferredDaysBySport[sport] ?? [] },
                        set: { draft.preferredDaysBySport[sport] = $0 }
                    ))
                }
            }

            // Aggressiveness 1-5. Called "Aggressiveness" everywhere.
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Aggressiveness")
                        .font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Text("\(draft.aggressiveness) of 5")
                        .font(.cadenceNumber(size: 18))
                }
                Slider(value: Binding(
                    get: { Double(draft.aggressiveness) },
                    set: { draft.aggressiveness = Int($0.rounded()) }
                ), in: 1...5, step: 1)
                .tint(Color.cadenceAccent)
                HStack {
                    Text("Gentle").font(.system(size: 12)).foregroundStyle(.secondary)
                    Spacer()
                    Text("Experienced").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }

            // Gentle one-line warnings, re-fired on change.
            ForEach(draft.warnings, id: \.self) { warning in
                GentleWarning(text: warning)
            }
        }
    }

    private func toggle(_ set: inout Set<String>, _ value: String) {
        if set.contains(value) { set.remove(value) } else { set.insert(value) }
    }

    private func goalChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(selected ? Color.cadenceAccent : Color(.systemGray5))
            .foregroundStyle(selected ? .white : .primary)
            .clipShape(Capsule())
            .frame(minHeight: 36)
    }
}
