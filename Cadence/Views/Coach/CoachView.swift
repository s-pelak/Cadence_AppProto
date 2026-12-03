// CoachView.swift
//
// The Coach tab — the main tab and home. "This week is the main thing;
// the coach telling the user what is going on this week because of last
// week is the most important thing." The most important information is
// visible without scrolling.
//
// Order, top to bottom:
// 1. Phase pill + week navigation buttons (above the week card).
// 2. ONE merged Today card (readiness, the take, Sleep / HRV / Form /
//    Glucose today / Protein, session analysis, "For the week").
// 3. Swipeable 3-panel week card (Last week / This week / Next week).
// 4. Fitness / Fatigue / Form chart.
// 5. Four recommendation cards, 2×2.
// 6. This week's controls (Easier / keep / harder; Keep / Lower / Raise).
// 7. Adaptation rows with undo.
// 8. "Missed a session?" (today only, current week).
// 9. "Ask Cade to rebuild the plan" (Coach only, never in Settings).
//
// Coach is the single source of truth / main arbiter: Coach generates the
// plan and can modify it. Train only reads back the same data.
//
// Coach keeps only the decision + the one-line why. All model-calculation
// detail lives in Settings → Debug, never here.

import SwiftUI
import SwiftData

struct CoachView: View {
    @EnvironmentObject private var store: AppStore

    @Query(sort: \Ride.startDate, order: .reverse) private var rides: [Ride]
    @Query(sort: \StrengthSession.date, order: .reverse) private var strengthSessions: [StrengthSession]
    @Query(sort: \SleepLog.morningDate, order: .reverse) private var sleepLogs: [SleepLog]
    @Query(sort: \GlucoseReading.timestamp, order: .reverse) private var glucoseReadings: [GlucoseReading]
    @Query(sort: \Meal.timestamp, order: .reverse) private var meals: [Meal]
    @Query(sort: \WeeklyPlan.weekStartDate, order: .reverse) private var weeklyPlans: [WeeklyPlan]

    @State private var pushMessage: String?
    @State private var pushInProgress = false
    @State private var pushAutoEnabled = IntervalsPushService().isAutoPushEnabled

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: CadenceLayout.cardSpacing) {
                    Color.clear.frame(height: 0).id("top")

                    phaseRow
                    CoachTodayCard(
                        data: todayData,
                        readiness: store.readiness,
                        glucoseEnabled: store.featureGlucoseEnabled,
                        onShowFullNumbers: { store.selectedTab = .train }
                    )
                    weekNavigationRow
                    CoachWeekCard(panels: weekPanels)
                    CoachFormChart(points: pmcPoints)
                    CoachRecommendationsGrid(recommendations: recommendations)
                    weekControls
                    CoachAdaptationsSection()
                    CoachMissedSessionSection(todaySessions: todayData.plannedSessions)
                    CoachRebuildSection()
                    intervalsPushSection

                    // Clear the chat bubble and the tab bar.
                    Color.clear.frame(height: 120)
                }
                .padding(.horizontal, CadenceLayout.screenPadding)
                .padding(.top, 12)
            }
            .onAppear {
                proxy.scrollTo("top", anchor: .top)
                refreshReadiness()
                store.buildFirstWeekIfNeeded()
            }
            .onChange(of: store.selectedTab) { _, _ in
                proxy.scrollTo("top", anchor: .top)
            }
        }
    }

    // MARK: - Derived data

    private var calendar: Calendar { Calendar.current }

    private var todayRides: [Ride] {
        rides.filter { calendar.isDateInToday($0.startDate) }
    }

    private var todayStrength: [StrengthSession] {
        strengthSessions.filter { calendar.isDateInToday($0.date) }
    }

    private var todayGlucose: [GlucoseReading] {
        glucoseReadings.filter { calendar.isDateInToday($0.timestamp) }
    }

    private var todayMeals: [Meal] {
        meals.filter { calendar.isDateInToday($0.timestamp) }
    }

    private var latestSleep: SleepLog? { sleepLogs.first }

    private var pmcPoints: [FormCalculator.DailyForm] {
        coachBuildPMCSeries(rides: rides, strengthSessions: strengthSessions)
    }

    private var formTSB: Double? {
        pmcPoints.last.map(\.tsb)
    }

    private var currentWeeklyPlan: WeeklyPlan? {
        weeklyPlans.first {
            calendar.isDate($0.weekStartDate, equalTo: store.currentWeekStart, toGranularity: .weekOfYear)
        } ?? weeklyPlans.first
    }

    private var isRestDayToday: Bool {
        let weekday = calendar.component(.weekday, from: Date())
        return store.cantTrainDays.contains(weekday)
    }

    private var todayData: CoachTodayData {
        let weekStart = store.monday(of: Date())
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? Date()
        let weekRides = rides.filter { $0.startDate >= weekStart && $0.startDate < weekEnd }
        let weekStrength = strengthSessions.filter { $0.date >= weekStart && $0.date < weekEnd }
        let ftp = store.fetchProfile()?.ftpWatts
        let hardDays = weekRides.filter { ride in
            if let np = ride.normalizedPowerW, let ftp, np >= Int(Double(ftp) * 0.85) { return true }
            if let rpe = ride.rpe, rpe >= 7 { return true }
            return false
        }.count + weekStrength.filter { ($0.rpe ?? 0) >= 7 }.count
        let loadSoFar = weekRides.reduce(0) { $0 + ($1.loadTSS ?? 0) }
            + weekStrength.reduce(0) { $0 + $1.sessionLoad }

        let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        let tomorrowTitle = rides.first { calendar.isDate($0.startDate, inSameDayAs: tomorrow) }?.title
            ?? strengthSessions.first { calendar.isDate($0.date, inSameDayAs: tomorrow) }?.title

        return coachBuildTodayData(
            ridesToday: todayRides,
            strengthToday: todayStrength,
            isRestDay: isRestDayToday,
            latestSleep: latestSleep,
            glucoseToday: todayGlucose,
            mealsToday: todayMeals,
            proteinTargetGrams: store.proteinTargetGrams,
            formTSB: formTSB,
            readiness: store.readiness,
            hardDaysBanked: hardDays,
            loadSoFar: loadSoFar,
            tomorrowTitle: tomorrowTitle
        )
    }

    private var weekPanels: [CoachWeekPanelData] {
        coachBuildWeekPanels(
            rides: rides,
            strengthSessions: strengthSessions,
            weekStart: store.currentWeekStart,
            weeklyPlan: currentWeeklyPlan,
            readiness: store.readiness,
            formTSB: formTSB
        )
    }

    private var recommendations: [CoachRecommendation] {
        let proteinToday = todayMeals.compactMap(\.proteinGrams).reduce(0, +)
        return coachBuildRecommendations(
            mealsEnabled: store.featureMealsEnabled,
            glucoseEnabled: store.featureGlucoseEnabled,
            readiness: store.readiness,
            formTSB: formTSB,
            proteinTodayGrams: proteinToday,
            proteinTargetGrams: store.proteinTargetGrams,
            glucoseTodayCount: todayGlucose.count
        )
    }

    // MARK: - Phase + week navigation

    private var phaseRow: some View {
        let phase = coachCurrentPhase(startDate: store.startDate)
        return HStack(spacing: 8) {
            CadencePill(data: CadencePillData(
                "\(phase.phase) · Week \(phase.weekInPhase) of \(phase.totalWeeks)",
                color: .cadenceAccent
            ))
            Spacer()
            if store.needsFirstWeekBuild {
                Text("First week building…")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var weekNavigationRow: some View {
        HStack {
            Button(action: { store.currentWeekStart = calendar.date(byAdding: .day, value: -7, to: store.currentWeekStart) ?? store.currentWeekStart }) {
                Image(systemName: "chevron.left")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Previous week")
            Spacer()
            Text("Week of \(store.currentWeekStart.formatted(date: .abbreviated, time: .omitted))")
                .font(.system(size: 15, weight: .semibold))
            Button("This week") {
                store.currentWeekStart = store.monday(of: Date())
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.cadenceAccent)
            Spacer()
            Button(action: { store.currentWeekStart = calendar.date(byAdding: .day, value: 7, to: store.currentWeekStart) ?? store.currentWeekStart }) {
                Image(systemName: "chevron.right")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Next week")
        }
    }

    // MARK: - This week's controls

    /// Easier / keep / harder (cycling) and Keep / Lower / Raise (strength)
    /// mutate the Upcoming Week prescriptions in place; they do not
    /// navigate away. Each change is recorded as an adaptation with its
    /// one-line numeric why and an undo.
    private var weekControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("This week's controls")
                .font(.system(size: 17, weight: .bold))
            CadenceCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Cycling")
                        .font(.system(size: 15, weight: .semibold))
                    Picker("Cycling", selection: Binding(
                        get: { currentWeeklyPlan?.cyclingDecision ?? .keep },
                        set: { decision in
                            store.applyCyclingDecision(
                                decision,
                                whyLine: AppStore.whyLine(readiness: store.readiness, formTSB: formTSB, acwr: coachACWR(points: pmcPoints)),
                                inputs: currentInputs
                            )
                        }
                    )) {
                        Text("Easier").tag(WeeklyCyclingDecision.easier)
                        Text("Keep").tag(WeeklyCyclingDecision.keep)
                        Text("Harder").tag(WeeklyCyclingDecision.harder)
                    }
                    .pickerStyle(.segmented)
                    Text("Strength")
                        .font(.system(size: 15, weight: .semibold))
                    Picker("Strength", selection: Binding(
                        get: { currentWeeklyPlan?.strengthDecision ?? .keep },
                        set: { decision in
                            store.applyStrengthDecision(
                                decision,
                                whyLine: AppStore.whyLine(readiness: store.readiness, formTSB: formTSB, acwr: coachACWR(points: pmcPoints)),
                                inputs: currentInputs
                            )
                        }
                    )) {
                        Text("Keep").tag(WeeklyStrengthDecision.keep)
                        Text("Lower").tag(WeeklyStrengthDecision.lower)
                        Text("Raise").tag(WeeklyStrengthDecision.raise)
                    }
                    .pickerStyle(.segmented)
                    Text("One owned-weight step per exercise for Lower / Raise. Changes apply to this week's sessions.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    if let readback = store.lastReadback {
                        Text(readback)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    /// The full inputs behind a Coach control decision, for the
    /// AdaptationRecord and Debug.
    private var currentInputs: AdaptationInputs {
        AdaptationInputs(
            readinessScore: store.readiness?.score,
            readinessBand: store.readiness?.band?.rawValue,
            formTSB: formTSB,
            atl: pmcPoints.last?.atl,
            ctl: pmcPoints.last?.ctl,
            acwr: coachACWR(points: pmcPoints),
            sleepHours: latestSleep.map { Double($0.totalMinutes) / 60 },
            hrvMs: latestSleep?.hrvMs
        )
    }

    // MARK: - Push to intervals.icu (v59)

    /// Push-to-intervals card: pushes this week's planned sessions to
    /// intervals.icu as calendar events (cycling with .zwo content
    /// when the session has one, strength as plain entries), upsert by
    /// external_id so re-pushes update in place and never duplicate.
    /// Auto-push (toggle) re-pushes when the week changes. This pushes
    /// PLANNED workouts only — never .fit files.
    private var intervalsPushSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Push to intervals.icu")
                .font(.system(size: 17, weight: .bold))
            CadenceCard {
                VStack(alignment: .leading, spacing: 10) {
                    let monday = store.currentWeekStart
                    let sessions = pushWeekSessions(monday: monday)
                    if sessions.isEmpty {
                        Text("No sessions are planned for this week yet — nothing to push.")
                            .font(.system(size: 15))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(sessions.count) planned session\(sessions.count == 1 ? "" : "s") this week. intervals syncs the rides on to Zwift and your Wahoo in its rolling 7-day window, if the Zwift connection is enabled on intervals.icu.")
                            .font(.system(size: 15))
                            .foregroundStyle(.secondary)
                        Button {
                            pushInProgress = true
                            Task {
                                let service = IntervalsPushService()
                                let result = await service.pushWeek(monday: monday, sessions: sessions)
                                pushMessage = result.message
                                pushInProgress = false
                            }
                        } label: {
                            Text(pushInProgress ? "Pushing…" : "Push this week to intervals.icu")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(pushInProgress)
                        Toggle("Auto-push when the week changes", isOn: $pushAutoEnabled)
                            .onChange(of: pushAutoEnabled) { _, value in
                                IntervalsPushService().isAutoPushEnabled = value
                            }
                        if let message = pushMessage {
                            Text(message)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .onChange(of: store.currentWeekStart) { _, monday in
            guard pushAutoEnabled else { return }
            let sessions = pushWeekSessions(monday: monday)
            guard !sessions.isEmpty else { return }
            Task {
                let service = IntervalsPushService()
                let result = await service.pushWeek(monday: monday, sessions: sessions)
                pushMessage = result.message
            }
        }
    }

    /// This week's planned sessions as push items. Rides carry their
    /// .zwo content only when one exists for the session; otherwise
    /// they push as plain Ride events.
    private func pushWeekSessions(monday: Date) -> [IntervalsPushService.PlannedWeekSession] {
        guard let plan = currentWeeklyPlan else { return [] }
        return plan.plannedSessions.map { session in
            IntervalsPushService.PlannedWeekSession(
                date: session.date,
                kind: session.sport == .strength ? "strength" : "ride",
                title: session.title,
                zwoText: nil,
                strengthLines: [])
        }
    }

    // MARK: - Readiness

    /// Refreshes the Coach-facing readiness from the stored inputs,
    /// through the engine-owned ReadinessCalculator. Missing factors drop
    /// out and the survivors re-weight; nil means "Not enough data yet".
    /// Feel (the check-in sliders) is not wired here yet — until the
    /// check-in lands, that factor is absent rather than guessed.
    private func refreshReadiness() {
        let now = Date()
        let sleepHours = latestSleep.map { Double($0.totalMinutes) / 60 }
        let sleepAgeDays = latestSleep.map { now.timeIntervalSince($0.morningDate) / 86_400 } ?? .infinity
        let sleepHistory = sleepLogs.prefix(3).map { Double($0.totalMinutes) / 60 }
        let sleepBaseline = median(sleepLogs.prefix(28).map { Double($0.totalMinutes) / 60 })
        let hrv = latestSleep?.hrvMs
        let hrvBaseline = median(sleepLogs.prefix(28).compactMap(\.hrvMs))
        let hrvAgeDays = sleepLogs.first(where: { $0.hrvMs != nil })
            .map { now.timeIntervalSince($0.morningDate) / 86_400 } ?? .infinity
        let rhr = latestSleep?.restingHRBpm
        let rhrBaseline = median(sleepLogs.prefix(28).compactMap(\.restingHRBpm).map(Double.init)).map(Int.init)
        let rhrAgeDays = sleepLogs.first(where: { $0.restingHRBpm != nil })
            .map { now.timeIntervalSince($0.morningDate) / 86_400 } ?? .infinity
        let lastPoint = pmcPoints.last

        // Stacking: what yesterday was, against what today plans.
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        let ftp = store.fetchProfile()?.ftpWatts
        func isHardRide(_ ride: Ride) -> Bool {
            if let np = ride.normalizedPowerW, let ftp, np >= Int(Double(ftp) * 0.85) { return true }
            if let rpe = ride.rpe, rpe >= 7 { return true }
            return false
        }
        let yesterdayRides = rides.filter { calendar.isDate($0.startDate, inSameDayAs: yesterday) }
        let yesterdayStrength = strengthSessions.filter { calendar.isDate($0.date, inSameDayAs: yesterday) }
        let yesterdayHardRide = yesterdayRides.contains(where: isHardRide)
        let yesterdayHardLegs = yesterdayStrength.contains { $0.sessionKind == .aLegs && ($0.rpe ?? 0) >= 7 }
        let yesterdayHardDay = yesterdayHardRide || yesterdayHardLegs || yesterdayStrength.contains { ($0.rpe ?? 0) >= 7 }
        let hardDaysBanked = (yesterdayHardRide ? 1 : 0) + (yesterdayHardLegs ? 1 : 0)
        let todayPlannedHard = todayData.plannedSessions.contains { $0.kind == "cycling" }
        let stacking: StackingState
        if hardDaysBanked >= 2 {
            stacking = .twoHardDays
        } else if yesterdayHardRide {
            stacking = .hardRideYesterday(plannedHardToday: todayPlannedHard)
        } else if yesterdayHardLegs {
            stacking = .hardLegsYesterday(plannedHardRideToday: todayPlannedHard)
        } else if yesterdayHardDay {
            stacking = .hardDayYesterday
        } else {
            stacking = .none
        }

        // Days since the last hard session (rides + strength, newest first).
        let allSessions: [(date: Date, hard: Bool)] =
            rides.map { ($0.startDate, isHardRide($0)) } +
            strengthSessions.map { ($0.date, ($0.rpe ?? 0) >= 7) }
        let lastHard = allSessions.filter(\.hard).map(\.date).max()
        let daysSinceLastHard = lastHard.map { calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: calendar.startOfDay(for: now)).day ?? 0 }

        store.readiness = ReadinessCalculator.calculate(ReadinessInput(
            sleepHours: sleepHours,
            sleepGoalHours: nil, // No sleep-goal setting yet — the calculator falls back to max(7h, 28-night median).
            sleepBaselineMedianHours: sleepBaseline,
            sleepAgeDays: sleepAgeDays,
            sleepHistoryHours: sleepHistory,
            hrvMs: hrv,
            hrvBaselineMs: hrvBaseline,
            hrvAgeDays: hrvAgeDays,
            restingHRBpm: rhr,
            restingHRBaselineBpm: rhrBaseline,
            restingHRAgeDays: rhrAgeDays,
            formTSB: formTSB,
            atl: lastPoint?.atl,
            ctl: lastPoint?.ctl,
            acwr: coachACWR(points: pmcPoints),
            daysSinceLastHard: daysSinceLastHard,
            stacking: stacking,
            inputDates: [
                "sleep": latestSleep?.morningDate as Any,
                "hrv": sleepLogs.first(where: { $0.hrvMs != nil })?.morningDate as Any,
            ].compactMapValues { $0 as? Date }
        ))
    }

    /// Median of a sorted sample, or nil when empty.
    private func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[mid - 1] + sorted[mid]) / 2
        }
        return sorted[mid]
    }

}
