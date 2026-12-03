// ContentView.swift
//
// The app shell: one pinned header (title + profile badge + sub-tabs) that
// never scrolls away, and a TabView with exactly five tabs in the locked
// order — Fuel · Train · Coach · Calendar · Athlete — with Coach in the
// middle as home. Settings is NOT a tab; it is reached from the profile
// badge in the pinned header.
//
// TAB OWNERSHIP: CoachView is this piece's tab. Fuel, Train, Calendar and
// Athlete are wired here from @Query data, with the store callbacks that
// persist what those tabs log (meals, rides, strength sessions, events).
// The header sub-tabs are the shell's navigation state; each real tab
// also owns its own sub-tab picker inside the tab. Keeping the two in
// sync is a known follow-up — the header tap does not yet drive the
// tab's internal picker.
//
// SCROLL RULE: selecting a new section snaps back to the top. Each real tab
// view owns a ScrollViewReader and scrolls to its top anchor when its
// sub-tab (or the tab selection) changes.

import SwiftUI
import SwiftData

struct ContentView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Ride.startDate, order: .reverse) private var rides: [Ride]
    @Query(sort: \StrengthSession.date, order: .reverse) private var strengthSessions: [StrengthSession]
    @Query(sort: \Meal.timestamp, order: .reverse) private var meals: [Meal]
    @Query(sort: \SupplementItem.name) private var supplements: [SupplementItem]
    @Query(sort: \AlcoholLog.date, order: .reverse) private var alcoholLogs: [AlcoholLog]
    @Query(sort: \GlucoseReading.timestamp, order: .reverse) private var glucoseReadings: [GlucoseReading]
    @Query(sort: \SleepLog.morningDate, order: .reverse) private var sleepLogs: [SleepLog]
    @Query private var equipment: [EquipmentItem]
    @Query private var exerciseDefinitions: [ExerciseDefinition]
    @Query(sort: \RaceEvent.date) private var events: [RaceEvent]
    @Query(sort: \WeeklyPlan.weekStartDate, order: .reverse) private var weeklyPlans: [WeeklyPlan]
    @Query(sort: \WeighIn.date, order: .reverse) private var weighIns: [WeighIn]
    @Query(sort: \FTPTest.date, order: .reverse) private var ftpTests: [FTPTest]

    // Sub-tab state lives here so the pinned header can render it.
    @State private var fuelSubTab: String? = "food"
    @State private var trainSubTab: String? = "cycling"
    @State private var calendarSubTab: String? = "training"
    @State private var athleteSubTab: String? = "history"

    @State private var showingSettings = false
    @State private var isChatOpen = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            VStack(spacing: 0) {
                PinnedHeaderView(
                    title: store.selectedTab.title,
                    displayName: store.displayName,
                    subTabs: subTabs(for: store.selectedTab),
                    selectedSubTab: subTabBinding(for: store.selectedTab),
                    onProfileTap: { showingSettings = true }
                )

                TabView(selection: $store.selectedTab) {
                    FuelView(
                        meals: meals,
                        supplements: supplements,
                        alcoholLogs: alcoholLogs,
                        glucoseReadings: glucoseReadings,
                        targets: macroTargets,
                        weeklyDrinksLimit: store.settings.drinksLimitPerWeek,
                        glucoseEnabled: store.featureGlucoseEnabled,
                        glucoseGranularity: glucoseGranularity,
                        onSaveMeal: saveMeal,
                        onDeleteMeal: deleteMeal,
                        onSaveSupplement: saveSupplement,
                        onAddSupplement: addSupplement,
                        onDeleteSupplement: deleteSupplement,
                        onLogDrink: logDrink,
                        onTargetsChanged: saveMacroTargets,
                        onEnableGlucose: { store.settings.featureGlucoseEnabled = true },
                        onActivateGlucoseBatch: activateGlucoseBatch,
                        estimatePhoto: NoPhotoEstimator().estimatePhoto,
                        parseHealthExport: { GlucoseImportParsers.parseHealthExport($0, fileName: $1) },
                        parseClarityCSV: { GlucoseImportParsers.parseClarityCSV($0, fileName: $1) }
                    )
                    .tabItem { Label("Fuel", systemImage: "fork.knife") }
                    .tag(CoachTab.fuel)
                    TrainView(
                        rides: rides,
                        strengthSessions: strengthSessions,
                        profile: store.fetchProfile(),
                        equipment: equipment,
                        extraSports: extraSports,
                        onSaveManualRide: saveManualRide,
                        onSaveFit: saveFitRide,
                        onDeleteRide: deleteRide,
                        onSyncRideToIntervals: syncRideToIntervals,
                        onSaveStrengthSession: saveStrengthSession,
                        onDeleteStrengthSession: deleteStrengthSession
                    )
                    .tabItem { Label("Train", systemImage: "bicycle") }
                    .tag(CoachTab.train)
                    CoachView()
                        .tabItem {
                            Label {
                                Text("Coach")
                            } icon: {
                                Image(uiImage: CadenceLogoImages.coachTabIcon())
                            }
                        }
                        .tag(CoachTab.coach)
                    CalendarTabView(
                        rides: rides,
                        strengthSessions: strengthSessions,
                        events: events,
                        plannedItems: calendarPlannedItems,
                        planSummary: calendarPlanSummary,
                        startDate: store.startDate,
                        onSaveEvent: saveEvent,
                        onDeleteEvent: deleteEvent,
                        onEditPlanInSettings: { showingSettings = true }
                    )
                    .tabItem { Label("Calendar", systemImage: "calendar") }
                    .tag(CoachTab.calendar)
                    AthleteTabView(
                        inputs: athleteInputs,
                        events: events
                    )
                    .tabItem { Label("Athlete", systemImage: "chart.bar") }
                    .tag(CoachTab.athlete)
                }
            }

            // Ask Cade bubble: bottom-right, above the tab bar, with proper
            // clearance, never overlapping the tabs.
            AskCadeBubble(isChatOpen: $isChatOpen)
                .padding(.trailing, 16)
                .padding(.bottom, 96)

            // Tapping outside the panel closes it.
            if isChatOpen {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture { isChatOpen = false }
                    .zIndex(1)
                AskCadeChatPanel(
                    context: chatContext(),
                    isOpen: $isChatOpen
                )
                .zIndex(2)
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.25), value: isChatOpen)
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
    }

    // MARK: - Derived tab inputs

    private var macroTargets: FuelMacroTargets? {
        let settings = store.settings
        guard settings.proteinTargetGrams != nil || settings.carbTargetGrams != nil
                || settings.fatTargetGrams != nil || settings.caloriesTargetKcal != nil else {
            return nil
        }
        return FuelMacroTargets(
            proteinGrams: settings.proteinTargetGrams ?? 0,
            carbsGrams: settings.carbTargetGrams ?? 0,
            fatGrams: settings.fatTargetGrams ?? 0,
            caloriesKcal: settings.caloriesTargetKcal ?? 0
        )
    }

    private var glucoseGranularity: FuelGlucoseGranularity {
        guard !glucoseReadings.isEmpty else { return .hourly }
        let fiveMinute = glucoseReadings.contains { $0.granularity == .fiveMinute }
        let hourly = glucoseReadings.contains { $0.granularity == .hourly }
        if fiveMinute && hourly { return .mixed }
        return fiveMinute ? .fiveMinute : .hourly
    }

    private var extraSports: [String] {
        store.settings.selectedSports.filter { $0 != "cycling" && $0 != "strength" }
    }

    private var currentWeeklyPlan: WeeklyPlan? {
        weeklyPlans.first {
            Calendar.current.isDate($0.weekStartDate, equalTo: store.currentWeekStart, toGranularity: .weekOfYear)
        } ?? weeklyPlans.first
    }

    private var calendarPlannedItems: [CalendarPlannedItem] {
        guard let plan = currentWeeklyPlan else { return [] }
        return plan.plannedSessions.map { session in
            CalendarPlannedItem(
                id: session.id,
                date: session.date,
                kind: session.sport == .strength ? .strength : .ride,
                title: session.title,
                expectedLoad: session.actualLoad
            )
        }
    }

    private var calendarPlanSummary: CalendarPlanSummary {
        let planSettings = store.fetchOrCreateTrainingPlanSettings()
        return CalendarPlanSummary(
            goal: store.settings.goal?.rawValue,
            rideDaysPerWeek: planSettings.rideDaysPerWeek,
            strengthDaysPerWeek: planSettings.strengthDaysPerWeek,
            restDaysPerWeek: planSettings.restDaysPerWeek,
            hoursPerWeek: store.settings.maxHoursPerWeek,
            aggressiveness: store.settings.aggressiveness
        )
    }

    private var athleteInputs: AthleteProgressInputs {
        AthleteProgressInputs(
            rides: rides,
            strengthSessions: strengthSessions,
            sleepLogs: sleepLogs,
            glucoseReadings: glucoseReadings,
            meals: meals,
            weighIns: weighIns,
            ftpTests: ftpTests,
            profile: store.fetchProfile(),
            proteinTargetGrams: store.proteinTargetGrams,
            lthrBpm: store.settings.lthrBpm
        )
    }

    // MARK: - Fuel callbacks

    private func saveMeal(_ draft: FuelMealDraft) {
        let meal = Meal(
            timestamp: draft.timestamp,
            mealType: MealType(rawValue: draft.mealType.rawValue) ?? .breakfast,
            title: draft.title,
            descriptionText: draft.title,
            aiCarbEstimateGrams: draft.appCarbEstimateGrams,
            userCarbEstimateGrams: draft.userCarbEstimateGrams,
            proteinGrams: draft.proteinGrams,
            fatGrams: draft.fatGrams,
            caloriesKcal: draft.caloriesKcal
        )
        modelContext.insert(meal)
        try? modelContext.save()
    }

    private func deleteMeal(_ meal: Meal) {
        modelContext.delete(meal)
        try? modelContext.save()
    }

    private func saveSupplement(_ item: SupplementItem, _ name: String, _ doseNote: String) {
        item.name = name
        item.doseNote = doseNote
        try? modelContext.save()
    }

    private func addSupplement(_ draft: FuelSupplementDraft) {
        modelContext.insert(SupplementItem(name: draft.name, doseNote: draft.doseNote))
        try? modelContext.save()
    }

    private func deleteSupplement(_ item: SupplementItem) {
        modelContext.delete(item)
        try? modelContext.save()
    }

    private func logDrink(_ isNonAlcoholic: Bool) {
        modelContext.insert(AlcoholLog(date: Date(), count: 1, isNonAlcoholic: isNonAlcoholic))
        try? modelContext.save()
    }

    private func saveMacroTargets(_ targets: FuelMacroTargets) {
        store.settings.proteinTargetGrams = targets.proteinGrams > 0 ? targets.proteinGrams : nil
        store.settings.carbTargetGrams = targets.carbsGrams > 0 ? targets.carbsGrams : nil
        store.settings.fatTargetGrams = targets.fatGrams > 0 ? targets.fatGrams : nil
        store.settings.caloriesTargetKcal = targets.caloriesKcal > 0 ? targets.caloriesKcal : nil
    }

    /// Activates a pending glucose import batch: decodes its readings
    /// and inserts them as GlucoseReading rows. The batch was parsed on
    /// import; activation is the user's explicit "make this visible" tap.
    private func activateGlucoseBatch(_ batch: FuelGlucosePendingBatch) {
        let source: GlucoseSource = batch.isFiveMinute ? .clarityCSV : .healthKit
        for reading in GlucoseImportParsers.readings(from: batch) {
            modelContext.insert(GlucoseReading(
                timestamp: reading.timestamp,
                valueMgDl: reading.valueMgDl,
                source: source,
                granularity: reading.granularity
            ))
        }
        try? modelContext.save()
    }

    // MARK: - Train callbacks

    private func saveManualRide(_ draft: TrainManualRideDraft) {
        let ride = Ride(
            startDate: draft.startDate,
            title: draft.title,
            durationSec: draft.durationSec,
            distanceKm: draft.distanceKm,
            rpe: draft.rpe,
            readinessNote: draft.readinessNote.isEmpty ? nil : draft.readinessNote,
            source: .manual
        )
        if !draft.fuelingDescription.isEmpty || draft.fuelingCarbsGrams != nil {
            ride.fueling.append(FuelingEntry(
                descriptionText: draft.fuelingDescription,
                carbsGrams: draft.fuelingCarbsGrams ?? 0
            ))
        }
        modelContext.insert(ride)
        try? modelContext.save()
    }

    /// Saves an imported .fit file as a Ride (source .fitFile, so the
    /// push-to-intervals button appears on it). The stored .fit bytes
    /// are the timestamp-fixed file when a fix was applied. TSS is
    /// computed from NP and the tested FTP when both exist; without
    /// them the load stays nil rather than guessed.
    private func saveFitRide(_ imported: TrainImportedFit) {
        let ftp = store.fetchProfile()?.ftpWatts
        let loadTSS: Double?
        if let np = imported.normalizedPowerWatts, let ftp, let duration = imported.durationSec {
            loadTSS = FormCalculator.tss(durationSec: Double(duration), normalizedPowerW: Double(np), ftpWatts: Double(ftp))
        } else {
            loadTSS = nil
        }
        let title = (imported.fileName as NSString).deletingPathExtension
        let ride = Ride(
            startDate: imported.startDate ?? Date(),
            endDate: imported.endDate,
            title: title.isEmpty ? "Imported ride" : title,
            durationSec: imported.durationSec ?? 0,
            distanceKm: imported.distanceKm,
            avgPowerW: imported.avgPowerWatts,
            normalizedPowerW: imported.normalizedPowerWatts,
            avgHRBpm: imported.avgHeartRateBpm,
            loadTSS: loadTSS,
            source: .fitFile,
            timestampFixed: imported.timestampWasFixed,
            fitData: imported.fixedData ?? imported.originalData
        )
        modelContext.insert(ride)
        try? modelContext.save()
    }

    private func deleteRide(_ ride: Ride) {
        modelContext.delete(ride)
        try? modelContext.save()
    }

    /// Push to intervals.icu — only for rides manually added via a .fit
    /// file (the button appears only there). Uses the user's own API key;
    /// the athlete ID is detected from the key. Failures are silent here:
    /// the ride stays local and the user can retry from the detail view.
    private func syncRideToIntervals(_ ride: Ride) {
        guard ride.source == .fitFile, let fitData = ride.fitData else { return }
        Task { @MainActor in
            let client = IntervalsClient()
            do {
                let athlete = try await client.detectAthlete()
                _ = try await client.uploadFitFile(
                    athleteId: athlete.id,
                    fitData: fitData,
                    fileName: "\(ride.title).fit"
                )
                ride.syncStatus = .synced
                try? modelContext.save()
            } catch {
                // Stays local, stays unsynced — retry from the detail view.
            }
        }
    }

    /// Saves a logged strength session, mapping each logged exercise
    /// onto a stored ExerciseDefinition (TrainExerciseMapper) so
    /// exerciseDefinitionId always points at a real row.
    private func saveStrengthSession(_ draft: TrainLoggedStrengthDraft) {
        let session = StrengthSession(
            date: draft.date,
            title: draft.title,
            sessionKind: TrainExerciseMapper.sessionKind(for: draft.kind),
            rpe: draft.rpe,
            readinessNote: draft.readinessNote.isEmpty ? nil : draft.readinessNote,
            painInjuryNote: draft.painNote.isEmpty ? nil : draft.painNote,
            elapsedSec: draft.elapsedSec
        )
        for (index, logged) in draft.exercises.enumerated() {
            let trainExercise = TrainExerciseLibrary.all.first {
                $0.name.lowercased() == logged.exerciseName.lowercased()
            } ?? TrainExercise(
                logged.exerciseName, logged.muscleGroup, "Bodyweight",
                draft.kind, isBodyweight: false, isTimed: logged.isTimed
            )
            let definition = TrainExerciseMapper.definition(
                for: trainExercise, stored: exerciseDefinitions, in: modelContext
            )
            let exercise = SessionExercise(
                exerciseDefinitionId: definition.id,
                exerciseName: logged.exerciseName,
                order: index,
                targetReps: logged.sets.first.map { $0.targetRepsUpper }
            )
            for set in logged.sets {
                exercise.sets.append(SetEntry(
                    setNumber: set.setNumber,
                    weightKg: set.weightKg,
                    reps: set.actualReps,
                    isDone: set.isDone,
                    perSide: set.perSide,
                    isBodyweight: set.isBodyweight
                ))
            }
            session.exercises.append(exercise)
        }
        modelContext.insert(session)
        try? modelContext.save()
        // If this session was live on the watch, end it there too.
        if store.activeStrengthSessionId == session.id {
            store.endWatchSession(sessionId: session.id)
        }
    }

    private func deleteStrengthSession(_ session: StrengthSession) {
        modelContext.delete(session)
        try? modelContext.save()
    }

    // MARK: - Calendar callbacks

    private func saveEvent(_ draft: CalendarEventDraft, _ existing: RaceEvent?, _ stageDates: [Date]) {
        let event = existing ?? RaceEvent()
        event.name = draft.name
        event.date = draft.date
        event.type = RaceType(rawValue: draft.type) ?? .gravel
        event.distanceKm = draft.distanceKm
        event.priority = RacePriority(rawValue: draft.priority) ?? .c
        event.isFunEvent = draft.isFunEvent
        event.isStaged = draft.isStaged
        event.stageDates = stageDates
        event.fuelingCarbsPerHour = draft.fuelingCarbsPerHour
        event.pacingCapWatts = draft.pacingCapWatts
        event.racePlanNotes = draft.racePlanNotes.isEmpty ? nil : draft.racePlanNotes
        if existing == nil {
            modelContext.insert(event)
        }
        try? modelContext.save()
    }

    private func deleteEvent(_ event: RaceEvent) {
        modelContext.delete(event)
        try? modelContext.save()
    }

    // MARK: - Sub-tabs

    private func subTabs(for tab: CoachTab) -> [HeaderSubTab]? {
        switch tab {
        case .fuel:
            return [
                HeaderSubTab(id: "food", title: "Food"),
                HeaderSubTab(id: "meal-plan", title: "Meal Plan"),
                HeaderSubTab(id: "glucose", title: "Glucose"),
            ]
        case .train:
            var tabs = [
                HeaderSubTab(id: "cycling", title: "Cycling"),
                HeaderSubTab(id: "strength", title: "Strength"),
            ]
            if store.settings.selectedSports.contains("running") {
                tabs.append(HeaderSubTab(id: "running", title: "Running"))
            }
            if store.settings.selectedSports.contains("swimming") {
                tabs.append(HeaderSubTab(id: "swimming", title: "Swimming"))
            }
            return tabs
        case .coach:
            return nil
        case .calendar:
            return [
                HeaderSubTab(id: "training", title: "Training"),
                HeaderSubTab(id: "events", title: "Events"),
            ]
        case .athlete:
            return [
                HeaderSubTab(id: "history", title: "Activity History"),
                HeaderSubTab(id: "progress", title: "Progress"),
                HeaderSubTab(id: "awards", title: "Awards"),
            ]
        }
    }

    private func subTabBinding(for tab: CoachTab) -> Binding<String?> {
        switch tab {
        case .fuel: return $fuelSubTab
        case .train: return $trainSubTab
        case .coach: return .constant(nil)
        case .calendar: return $calendarSubTab
        case .athlete: return $athleteSubTab
        }
    }

    // MARK: - Chat context

    /// Page context for Ask Cade: today's plan, yesterday's load, goals,
    /// and the page the user is on.
    private func chatContext() -> AskCadeContext {
        let goal = store.settings.goal?.rawValue ?? ""
        let goalSummary = goal.isEmpty
            ? ""
            : "Your goal is \(goal), training about \(Int(store.settings.maxHoursPerWeek)) hours a week."
        let readinessSummary: String
        if let readiness = store.readiness, let score = readiness.score {
            readinessSummary = "Readiness \(score) · \(readiness.band?.rawValue ?? "")."
        } else {
            readinessSummary = "Not enough data yet for a readiness score."
        }
        return AskCadeContext(
            pageName: store.selectedTab.title,
            displayName: store.displayName,
            todayPlanSummary: "Today's plan is on the Coach tab.",
            yesterdayLoadSummary: "",
            goalSummary: goalSummary,
            readinessSummary: readinessSummary
        )
    }
}
