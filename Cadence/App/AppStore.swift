// AppStore.swift
//
// Central app state, owned by CadenceApp and shared with every view via
// @EnvironmentObject. Holds the ModelContext, the single AppSettings row,
// onboarding state, selected tab, current week, the live-workout flag for
// the Ask Cade bubble, and the Coach-facing readiness result.
//
// MODEL CONTRACT — types owned by the model builder (do not redefine
// here): AthleteProfile, AppSettings, TrainingPlanSettings, Ride,
// StrengthSession, Meal, GlucoseReading, SleepLog, RaceEvent, WeeklyPlan,
// PlannedSession, AdaptationRecord, ReadinessCheck, FTPTest, WeighIn,
// EquipmentItem. Settings live in AppSettings (the §11 model); plan-setup
// overlaps (hours, priorities, rest/ride/strength days) also live in
// TrainingPlanSettings, and completeOnboarding / SettingsPlanView write
// both so the two never diverge.
//
// ENGINE — types owned by the engine builder (do not redefine here):
// ReadinessCalculator / ReadinessResult, FormCalculator, ZoneCalculator,
// AdaptationEngine / AdaptationInputs / DailyDecision, MuscleBudget,
// CapabilityTracker. AppStore holds their *results* (readiness is a
// ReadinessResult?; adaptations are AdaptationRecord rows). Nothing in
// this file re-implements engine maths.

import SwiftUI
import SwiftData

// MARK: - Tabs

/// The five tabs, in the locked order. Coach is the middle tab and home.
enum CoachTab: String, CaseIterable, Identifiable {
    case fuel, train, coach, calendar, athlete

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fuel: return "Fuel"
        case .train: return "Train"
        case .coach: return "Coach"
        case .calendar: return "Calendar"
        case .athlete: return "Athlete"
        }
    }
}

// MARK: - Store

@MainActor
final class AppStore: ObservableObject {
    let modelContext: ModelContext

    /// The single AppSettings row. Views that edit settings take it as
    /// `@Bindable var settings: AppSettings` from here.
    var settings: AppSettings

    // MARK: Navigation / session state

    @Published var selectedTab: CoachTab = .coach
    @Published var currentWeekStart: Date
    @Published var isLiveWorkout: Bool = false

    /// Coach-facing readiness result from the engine-owned
    /// ReadinessCalculator. Nil means "Not enough data yet" — never a
    /// default score.
    @Published var readiness: ReadinessResult? = nil

    /// True until the coaching engine has generated the first WeeklyPlan.
    /// The engine plugs in at `buildFirstWeekIfNeeded()`.
    @Published var needsFirstWeekBuild: Bool = false

    // MARK: Onboarding

    @Published var onboardingCompleted: Bool {
        didSet { defaults.set(onboardingCompleted, forKey: Keys.onboardingCompleted) }
    }

    /// Weekday numbers (1 = Sunday ... 7 = Saturday) for summary /
    /// check-in pings on chosen days. AppSettings stores the frequency
    /// only; the days live here.
    @Published var notificationDays: [Int] {
        didSet { defaults.set(notificationDays, forKey: Keys.notificationDays) }
    }

    /// Missed-session keys ("<weekStartISO>|<sessionKey>"), UserDefaults-
    /// backed. A missed session stays visible in Coach as missed until
    /// unmarked — the plan never silently drops it.
    @Published var missedSessionKeys: Set<String> {
        didSet { defaults.set(Array(missedSessionKeys), forKey: Keys.missedSessions) }
    }

    func markSessionMissed(key: String) {
        missedSessionKeys.insert(key)
    }

    func unmarkSessionMissed(key: String) {
        missedSessionKeys.remove(key)
    }

    // MARK: Watch bridge

    /// The phone-side WatchConnectivity bridge. Owned here; the watch is
    /// a logger for the session the phone started. Activated once from
    /// the app entry point.
    let watchBridge: PhoneWatchBridge

    /// The strength session currently live on the watch, if any.
    /// In-memory only: a session that ends (or the app restarts) is no
    /// longer live, and the watch keeps its honest empty state.
    @Published var activeStrengthSessionId: UUID? = nil
    /// Last Easier/Harder/Clear readback, shown under the week's
    /// controls ("You picked the easier version — that's on the plan
    /// now."). Nil until a control is used.
    @Published var lastReadback: String? = nil

    /// Log ids already applied from the watch (second line of defence
    /// behind the manager's receive-side dedupe — a set is never
    /// double-logged even if it arrives twice).
    private var appliedWatchLogIds: Set<String> {
        get { Set(defaults.array(forKey: Keys.appliedWatchLogIds) as? [String] ?? []) }
        set { defaults.set(Array(newValue), forKey: Keys.appliedWatchLogIds) }
    }

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let onboardingCompleted = "cadence.onboardingCompleted"
        static let notificationDays = "cadence.notificationDays"
        static let missedSessions = "cadence.missedSessions"
        static let appliedWatchLogIds = "cadence.appliedWatchLogIds"
    }

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
        self.settings = AppStore.fetchOrCreateSettings(in: modelContext)
        self.onboardingCompleted = defaults.bool(forKey: Keys.onboardingCompleted)
        self.notificationDays = defaults.array(forKey: Keys.notificationDays) as? [Int] ?? []
        self.missedSessionKeys = Set(defaults.array(forKey: Keys.missedSessions) as? [String] ?? [])
        // Weeks start on Monday.
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let today = Date()
        let weekday = calendar.component(.weekday, from: today)
        let daysFromMonday = (weekday + 5) % 7
        self.currentWeekStart = calendar.date(
            byAdding: .day, value: -daysFromMonday,
            to: calendar.startOfDay(for: today)
        ) ?? calendar.startOfDay(for: today)
        let bridge = PhoneWatchBridge()
        self.watchBridge = bridge
        bridge.setLogReceiver = self
        bridge.currentSnapshotProvider = { [weak self] in self?.currentSessionSnapshot() }
    }

    // MARK: - Read-only conveniences (display only; edits go through
    // @Bindable settings in the Settings views)

    /// Display name: Settings first, then the athlete record.
    var displayName: String {
        settings.displayName ?? fetchProfile()?.displayName ?? ""
    }

    var coachChatEnabled: Bool { settings.coachChatEnabled }
    var unitsImperial: Bool { settings.unitsPreference == .imperial }
    var featureTrainingEnabled: Bool { settings.featureTrainingEnabled }
    var featureMealsEnabled: Bool { settings.featureMealsEnabled }
    var featureGlucoseEnabled: Bool { settings.featureGlucoseEnabled }
    var glucoseTargetLowMgDl: Double { settings.glucoseTargetLowMgDl }
    var glucoseTargetHighMgDl: Double { settings.glucoseTargetHighMgDl }
    var proteinTargetGrams: Double? { settings.proteinTargetGrams }
    var cantTrainDays: [Int] { settings.cantTrainDays }
    var aggressiveness: Int { settings.aggressiveness }

    /// The start date chosen in onboarding. The plan is built FROM this
    /// date, never in the past; the calendar opens on the start week.
    var startDate: Date? {
        settings.planStartDate ?? fetchProfile()?.planStartDate
    }

    // MARK: - Model access (types owned by the model builder)

    func fetchProfile() -> AthleteProfile? {
        let descriptor = FetchDescriptor<AthleteProfile>()
        return try? modelContext.fetch(descriptor).first
    }

    static func fetchOrCreateSettings(in context: ModelContext) -> AppSettings {
        let descriptor = FetchDescriptor<AppSettings>()
        if let existing = try? context.fetch(descriptor).first {
            return existing
        }
        let settings = AppSettings()
        context.insert(settings)
        try? context.save()
        return settings
    }

    func fetchOrCreateSettings() -> AppSettings {
        Self.fetchOrCreateSettings(in: modelContext)
    }

    func fetchOrCreateTrainingPlanSettings() -> TrainingPlanSettings {
        let descriptor = FetchDescriptor<TrainingPlanSettings>()
        if let existing = try? modelContext.fetch(descriptor).first {
            return existing
        }
        let planSettings = TrainingPlanSettings()
        modelContext.insert(planSettings)
        try? modelContext.save()
        return planSettings
    }

    /// The WeeklyPlan covering the current week, if the engine has built one.
    func fetchCurrentWeeklyPlan() -> WeeklyPlan? {
        let descriptor = FetchDescriptor<WeeklyPlan>(
            sortBy: [SortDescriptor(\.weekStartDate, order: .reverse)]
        )
        guard let plans = try? modelContext.fetch(descriptor) else { return nil }
        let calendar = Calendar.current
        return plans.first {
            calendar.isDate($0.weekStartDate, equalTo: currentWeekStart, toGranularity: .weekOfYear)
        } ?? plans.first
    }

    // MARK: - Onboarding completion

    /// Persists the onboarding draft into AthleteProfile, AppSettings and
    /// TrainingPlanSettings, then marks onboarding complete. A typed FTP
    /// is stored as an FTPTest with isOnboardingEstimate = true — a
    /// starting estimate, never a test, and it earns zero awards. The
    /// first WeeklyPlan is generated by the coaching engine; see
    /// `buildFirstWeekIfNeeded()`.
    func completeOnboarding(draft: OnboardingDraft) {
        let profile: AthleteProfile
        if let existing = fetchProfile() {
            profile = existing
        } else {
            profile = AthleteProfile()
            modelContext.insert(profile)
        }
        if !draft.name.trimmingCharacters(in: .whitespaces).isEmpty {
            profile.displayName = draft.name
        }
        profile.dateOfBirth = draft.dateOfBirth
        profile.sex = Self.mapSex(draft.sex)
        profile.heightCm = draft.heightCm
        profile.bodyWeightKg = draft.weightKg
        if let ftp = draft.ftpEstimateWatts {
            profile.ftpWatts = ftp
            profile.ftpTestDate = nil
            // The estimate is recorded as an estimate, never as a test.
            let estimate = FTPTest(
                date: draft.startDate,
                ftpWatts: ftp,
                isOnboardingEstimate: true
            )
            modelContext.insert(estimate)
            profile.ftpTests.append(estimate)
        }
        profile.maxHRBpm = draft.maxHRBpm
        profile.restingHRBpm = draft.restingHRBpm
        profile.insulinToCarbRatio = draft.insulinToCarbRatio
        profile.unitsPreference = draft.unitsImperial ? .imperial : .metric
        profile.onboardingCompleted = true
        profile.planStartDate = draft.startDate

        // AppSettings — the §11 model.
        settings.displayName = profile.displayName
        settings.dateOfBirth = draft.dateOfBirth
        settings.sex = profile.sex
        settings.heightCm = draft.heightCm
        settings.weightKg = draft.weightKg
        settings.maxHRBpm = draft.maxHRBpm
        settings.restingHRBpm = draft.restingHRBpm
        settings.selectedSports = draft.sports.map(\.rawValue)
        settings.sportPriorityOrder = draft.sports.map(\.rawValue)
        settings.disciplinePerSportJSON = Self.jsonString(
            Dictionary(uniqueKeysWithValues: draft.sports.map { sport in
                (sport.rawValue, draft.disciplines[sport] ?? "General fitness")
            })
        )
        settings.experiencePerSportJSON = Self.jsonString(
            Dictionary(uniqueKeysWithValues: draft.sports.map { sport in
                (sport.rawValue, draft.experience[sport]?.rawValue ?? "newbie")
            })
        )
        settings.goal = GoalKind(rawValue: draft.primaryGoal.title)
        settings.minHoursPerWeek = Double(draft.hoursPerWeekMin)
        settings.maxHoursPerWeek = Double(draft.hoursPerWeekMax)
        settings.aggressiveness = draft.aggressiveness
        settings.adaptationMode = Self.mapAdaptationMode(draft.adaptationModeString)
        settings.planStartDate = draft.startDate
        settings.preferredDaysPerSportJSON = Self.jsonIntArrayString(
            Dictionary(uniqueKeysWithValues: draft.preferredDaysBySport.map { sport, days in
                (sport.rawValue, Array(days))
            })
        )
        settings.restDaysDesired = draft.restDaysDesired
        settings.cantTrainDays = Array(draft.cantTrainWeekdays)
        settings.dietStyle = draft.dietStyle
        settings.dietaryExclusions = draft.exclusions
        settings.cookingForCount = draft.cookingForCount
        settings.workLunchCarbCapGrams = 40
        settings.favouriteMealThemes = draft.favouriteMealThemes
        settings.drinksLimitPerWeek = draft.drinksLimitPerWeek
        settings.glucoseEnabled = draft.wantsGlucose
        settings.glucoseSource = draft.wantsGlucose && draft.glucoseSource != "none" ? draft.glucoseSource : nil
        settings.glucoseTargetLowMgDl = draft.glucoseTargetLowMgDl
        settings.glucoseTargetHighMgDl = draft.glucoseTargetHighMgDl
        settings.featureTrainingEnabled = draft.wantsTraining
        settings.featureMealsEnabled = draft.wantsMeals
        settings.featureGlucoseEnabled = draft.wantsGlucose
        settings.coachChatEnabled = true
        settings.unitsPreference = draft.unitsImperial ? .imperial : .metric

        // TrainingPlanSettings — the plan-setup overlap. Written here so
        // the two models never diverge on the shared fields.
        let planSettings = fetchOrCreateTrainingPlanSettings()
        planSettings.restDaysPerWeek = draft.restDaysDesired
        planSettings.strengthDaysPerWeek = draft.strengthSessionsMax
        planSettings.rideDaysPerWeek = draft.sessionsPerWeekMax
        planSettings.minHoursPerWeek = Double(draft.hoursPerWeekMin)
        planSettings.maxHoursPerWeek = Double(draft.hoursPerWeekMax)
        planSettings.aggressiveness = draft.aggressiveness
        planSettings.targetedVsOverall = "overall"
        planSettings.cyclingPriorities = Array(draft.cyclingGoals)
        planSettings.strengthPriorities = Array(draft.strengthGoals)
        planSettings.rankedGoals = Array(draft.cyclingGoals) + Array(draft.strengthGoals)

        try? modelContext.save()
        needsFirstWeekBuild = true
        onboardingCompleted = true
    }

    /// ENGINE SEAM: generate the preloaded first week (training on the
    /// calendar from the start date; first meals in Fuel → Meal Plan).
    /// Owned by the coaching engine (CoachingModel / WeeklyPlan
    /// generation). Until it lands, Coach shows the honest "first week
    /// is building" state rather than fake sessions.
    func buildFirstWeekIfNeeded() {
        // No-op seam. The coaching engine replaces this with WeeklyPlan
        // generation from `startDate` and `settings`, then clears
        // `needsFirstWeekBuild`.
    }

    /// ENGINE SEAM: "Ask Cade to rebuild the plan" (Coach only — never
    /// in Settings). Owned by the coaching engine.
    func requestPlanRebuild() {
        // No-op seam. The coaching engine replaces this with a rebuild
        // of the current WeeklyPlan. The Coach view tells the user
        // plainly that the rebuild is not wired up yet instead of
        // faking success.
    }

    // MARK: - Weekly decisions (Coach controls)

    /// Records a cycling Easier / keep / harder decision on the current
    /// WeeklyPlan and logs it as an AdaptationRecord with its one-line
    /// numeric why. The full inputs live on the record (and in Debug).
    func applyCyclingDecision(_ decision: WeeklyCyclingDecision, whyLine: String, inputs: AdaptationInputs) {
        guard let plan = fetchCurrentWeeklyPlan() else { return }
        plan.cyclingDecision = decision
        let kind: AdaptationDecisionKind
        let override: SessionOverride
        switch decision {
        case .easier: kind = .ease; override = .easier
        case .keep: kind = .keep; override = .none
        case .harder: kind = .harden; override = .harder
        }
        recordAdaptation(kind: kind, whyLine: whyLine, inputs: inputs, override: override)
        lastReadback = {
            switch decision {
            case .easier: return CadeReadbacks.easier
            case .keep: return CadeReadbacks.cleared
            case .harder: return CadeReadbacks.harder
            }
        }()
        try? modelContext.save()
    }

    /// Records a strength Keep / Lower / Raise decision on the current
    /// WeeklyPlan and logs it as an AdaptationRecord. Lower / Raise move
    /// one owned-weight step per exercise.
    func applyStrengthDecision(_ decision: WeeklyStrengthDecision, whyLine: String, inputs: AdaptationInputs) {
        guard let plan = fetchCurrentWeeklyPlan() else { return }
        plan.strengthDecision = decision
        let kind: AdaptationDecisionKind
        let override: SessionOverride
        switch decision {
        case .lower: kind = .ease; override = .easier
        case .keep: kind = .keep; override = .none
        case .raise: kind = .harden; override = .harder
        }
        recordAdaptation(kind: kind, whyLine: whyLine, inputs: inputs, override: override)
        lastReadback = {
            switch decision {
            case .lower: return CadeReadbacks.easier
            case .keep: return CadeReadbacks.cleared
            case .raise: return CadeReadbacks.harder
            }
        }()
        try? modelContext.save()
    }

    private func recordAdaptation(kind: AdaptationDecisionKind, whyLine: String, inputs: AdaptationInputs, override: SessionOverride) {
        let record = AdaptationRecord(
            decision: kind,
            whyLine: whyLine,
            inputsJSON: (try? JSONEncoder().encode(inputs)).flatMap { String(data: $0, encoding: .utf8) },
            undone: false,
            userOverride: override
        )
        modelContext.insert(record)
    }

    /// Undo on an adaptation row. Restores the prior prescription's
    /// intent by marking the record undone; the engine re-applies the
    /// plan from the remaining records.
    func undoAdaptation(_ record: AdaptationRecord) {
        record.undone = true
        try? modelContext.save()
    }

    /// One short line of actual numbers — never "you asked" without
    /// numbers. Shared by the Coach controls.
    static func whyLine(readiness: ReadinessResult?, formTSB: Double?, acwr: Double?) -> String {
        var parts: [String] = []
        if let score = readiness?.score {
            parts.append("readiness \(score) · \(readiness?.band?.rawValue ?? "")")
        }
        if let tsb = formTSB {
            parts.append("form \(Int(tsb))")
        }
        if let acwr {
            parts.append("ACWR \(String(format: "%.2f", acwr))")
        }
        return parts.isEmpty ? "No inputs yet — set from your call." : parts.joined(separator: ", ")
    }

    static func adaptationInputs(readiness: ReadinessResult?, formTSB: Double?, atl: Double?, ctl: Double?, acwr: Double?) -> AdaptationInputs {
        AdaptationInputs(
            readinessScore: readiness?.score,
            readinessBand: readiness?.band?.rawValue,
            formTSB: formTSB,
            atl: atl,
            ctl: ctl,
            acwr: acwr
        )
    }

    // MARK: - Mapping helpers

    static func mapSex(_ value: String) -> Sex? {
        switch value {
        case "Female": return .female
        case "Male": return .male
        case "Another identity": return .other
        case "Prefer not to say": return .preferNotToSay
        default: return nil
        }
    }

    static func mapAdaptationMode(_ value: String) -> AdaptationMode {
        switch value {
        case "auto": return .automatic
        case "off": return .off
        default: return .suggest
        }
    }

    static func jsonString(_ dict: [String: String]) -> String? {
        guard !dict.isEmpty else { return nil }
        return (try? JSONEncoder().encode(dict)).flatMap { String(data: $0, encoding: .utf8) }
    }

    static func jsonIntArrayString(_ dict: [String: [Int]]) -> String? {
        guard !dict.isEmpty else { return nil }
        return (try? JSONEncoder().encode(dict)).flatMap { String(data: $0, encoding: .utf8) }
    }

    static func decodeStringDict(_ json: String?) -> [String: String] {
        guard let json, let data = json.data(using: .utf8) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    static func decodeIntArrayDict(_ json: String?) -> [String: [Int]] {
        guard let json, let data = json.data(using: .utf8) else { return [:] }
        return (try? JSONDecoder().decode([String: [Int]].self, from: data)) ?? [:]
    }

    // MARK: - Data & export

    /// Exports all app data as one CSV file and returns its URL for a
    /// ShareLink. Returns nil when the write fails.
    func exportAllDataCSV() -> URL? {
        var lines: [String] = []
        lines.append("Cadence export — all data is the user's own logged data.")
        lines.append("")
        let formatter = ISO8601DateFormatter()

        func fetchAll<T: PersistentModel>(_ type: T.Type) -> [T] {
            (try? modelContext.fetch(FetchDescriptor<T>())) ?? []
        }

        let rides = fetchAll(Ride.self)
        lines.append("RIDES")
        lines.append("startDate,title,durationSec,distanceKm,avgPowerW,normalizedPowerW,loadTSS,source")
        for ride in rides {
            lines.append([
                formatter.string(from: ride.startDate),
                csvEscaped(ride.title),
                "\(ride.durationSec)",
                ride.distanceKm.map { "\($0)" } ?? "",
                ride.avgPowerW.map(String.init) ?? "",
                ride.normalizedPowerW.map(String.init) ?? "",
                ride.loadTSS.map { "\($0)" } ?? "",
                "\(ride.source.rawValue)",
            ].joined(separator: ","))
        }
        lines.append("")

        let sessions = fetchAll(StrengthSession.self)
        lines.append("STRENGTH SESSIONS")
        lines.append("date,title,rpe,source")
        for session in sessions {
            lines.append([
                formatter.string(from: session.date),
                csvEscaped(session.title),
                session.rpe.map(String.init) ?? "",
                "\(session.source.rawValue)",
            ].joined(separator: ","))
        }
        lines.append("")

        let meals = fetchAll(Meal.self)
        lines.append("MEALS")
        lines.append("timestamp,title,proteinGrams,carbsGrams,insulinDoseUnits")
        for meal in meals {
            lines.append([
                formatter.string(from: meal.timestamp),
                csvEscaped(meal.title),
                meal.proteinGrams.map { "\($0)" } ?? "",
                meal.userCarbEstimateGrams.map { "\($0)" } ?? "",
                meal.insulinDoseUnits.map { "\($0)" } ?? "",
            ].joined(separator: ","))
        }
        lines.append("")

        let readings = fetchAll(GlucoseReading.self)
        lines.append("GLUCOSE READINGS")
        lines.append("timestamp,valueMgDl,context,source,isPending")
        for reading in readings {
            lines.append([
                formatter.string(from: reading.timestamp),
                "\(reading.valueMgDl)",
                "\(reading.context.rawValue)",
                "\(reading.source.rawValue)",
                "\(reading.isPending)",
            ].joined(separator: ","))
        }
        lines.append("")

        let sleeps = fetchAll(SleepLog.self)
        lines.append("SLEEP")
        lines.append("morningDate,totalMinutes,restingHRBpm,hrvMs,source")
        for sleep in sleeps {
            lines.append([
                formatter.string(from: sleep.morningDate),
                "\(sleep.totalMinutes)",
                sleep.restingHRBpm.map(String.init) ?? "",
                sleep.hrvMs.map { "\($0)" } ?? "",
                "\(sleep.source.rawValue)",
            ].joined(separator: ","))
        }
        lines.append("")

        let tests = fetchAll(FTPTest.self)
        lines.append("FTP TESTS")
        lines.append("date,ftpWatts,method,isOnboardingEstimate")
        for test in tests {
            lines.append([
                formatter.string(from: test.date),
                "\(test.ftpWatts)",
                csvEscaped(test.method ?? ""),
                "\(test.isOnboardingEstimate)",
            ].joined(separator: ","))
        }
        lines.append("")

        let weighIns = fetchAll(WeighIn.self)
        lines.append("WEIGH-INS")
        lines.append("date,weightKg,source")
        for weighIn in weighIns {
            lines.append([
                formatter.string(from: weighIn.date),
                "\(weighIn.weightKg)",
                "\(weighIn.source.rawValue)",
            ].joined(separator: ","))
        }

        let csv = lines.joined(separator: "\n")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("cadence-export.csv")
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    private func csvEscaped(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    /// Erases ALL data and returns the app to onboarding. Deletes every
    /// user table — including meals — and clears stored preferences. The
    /// caller must have confirmed by typing ERASE. Reference data (the
    /// exercise library) is kept, and earned badge dates are reset so a
    /// wiped app shows zero earned awards.
    func eraseAllData() {
        func deleteAll<T: PersistentModel>(_ type: T.Type) {
            guard let objects = try? modelContext.fetch(FetchDescriptor<T>()) else { return }
            for object in objects { modelContext.delete(object) }
        }
        // Every user entity, including meals. A wipe that misses the
        // meals table is a known reference-build bug — do not repeat it.
        deleteAll(AthleteProfile.self)
        deleteAll(FTPTest.self)
        deleteAll(WeighIn.self)
        deleteAll(Ride.self)
        deleteAll(PowerCurvePoint.self)
        deleteAll(FuelingEntry.self)
        deleteAll(StrengthSession.self)
        deleteAll(SessionExercise.self)
        deleteAll(SetEntry.self)
        deleteAll(EquipmentItem.self)
        deleteAll(Meal.self)
        deleteAll(SupplementItem.self)
        deleteAll(SupplementLog.self)
        deleteAll(AlcoholLog.self)
        deleteAll(GlucoseReading.self)
        deleteAll(SleepLog.self)
        deleteAll(RaceEvent.self)
        deleteAll(WeeklyPlan.self)
        deleteAll(PlannedSession.self)
        deleteAll(TrainingPlanSettings.self)
        deleteAll(AppSettings.self)
        deleteAll(AdaptationRecord.self)
        deleteAll(ReadinessCheck.self)
        // Awards: keep the definitions, reset earned state to zero.
        if let badges = try? modelContext.fetch(FetchDescriptor<BadgeDefinition>()) {
            for badge in badges { badge.earnedDate = nil }
        }
        try? modelContext.save()

        defaults.removeObject(forKey: Keys.notificationDays)
        notificationDays = []
        readiness = nil
        needsFirstWeekBuild = false
        // Fresh empty settings row for the next onboarding.
        settings = Self.fetchOrCreateSettings(in: modelContext)
        onboardingCompleted = false
    }

    /// "Run setup again": returns to onboarding without deleting data.
    func runSetupAgain() {
        onboardingCompleted = false
    }
}

// MARK: - Week helpers

extension AppStore {
    /// Monday of the week containing `date`.
    func monday(of date: Date) -> Date {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let weekday = calendar.component(.weekday, from: date)
        let daysFromMonday = (weekday + 5) % 7
        return calendar.date(
            byAdding: .day, value: -daysFromMonday,
            to: calendar.startOfDay(for: date)
        ) ?? calendar.startOfDay(for: date)
    }

    /// The seven dates of the week starting at `weekStart`.
    func days(ofWeekStarting weekStart: Date) -> [Date] {
        (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: weekStart) }
    }
}

// MARK: - Watch: phone-side set-log receiver

extension AppStore: WatchSetLogReceiver {

    /// Applies one set logged on the watch to the matching
    /// StrengthSession / SessionExercise, deduped on `log.logId` — a set
    /// that arrives twice is applied once. An existing set with the same
    /// number is updated in place (idempotent); otherwise a new SetEntry
    /// is appended. Per-set RPE has no home in the phone model (only the
    /// session has an RPE), so it is not stored — never guessed into the
    /// session RPE. Logs for an unknown session or exercise are ignored:
    /// the watch only logs the session the phone started.
    func receiveWatchSetLog(_ log: WatchMessage.SetLog) {
        let key = log.logId.uuidString
        var applied = appliedWatchLogIds
        guard !applied.contains(key) else { return }
        let sessionId = log.sessionId
        let descriptor = FetchDescriptor<StrengthSession>(predicate: #Predicate { $0.id == sessionId })
        guard let session = try? modelContext.fetch(descriptor).first,
              let exercise = session.exercises.first(where: { "\($0.id)" == log.exerciseId }) else {
            return
        }
        if let existing = exercise.sets.first(where: { $0.setNumber == log.setNumber }) {
            existing.weightKg = log.weightKg
            existing.reps = log.reps
            existing.durationSec = log.durationSeconds
            existing.isDone = log.isDone
        } else {
            exercise.sets.append(SetEntry(
                setNumber: log.setNumber,
                weightKg: log.weightKg,
                reps: log.reps,
                durationSec: log.durationSeconds,
                isDone: log.isDone
            ))
        }
        applied.insert(key)
        appliedWatchLogIds = applied
        try? modelContext.save()
    }

    /// The snapshot the watch asked for (`requestSession`). Nil when no
    /// strength session is live — the watch keeps its honest empty state.
    /// Exercises with no sets yet are left out: there is nothing for the
    /// watch to log against until the phone has set rows.
    func currentSessionSnapshot() -> WatchMessage.SessionSnapshot? {
        guard let sessionId = activeStrengthSessionId else { return nil }
        let descriptor = FetchDescriptor<StrengthSession>(predicate: #Predicate { $0.id == sessionId })
        guard let session = try? modelContext.fetch(descriptor).first else { return nil }
        let equipment = (try? modelContext.fetch(FetchDescriptor<EquipmentItem>())) ?? []
        let ownedWeights = TrainRackSnapper.ownedWeights(from: equipment)
        let definitions = (try? modelContext.fetch(FetchDescriptor<ExerciseDefinition>())) ?? []
        let ordered = session.exercises.sorted { $0.order < $1.order }
        let exercises: [WatchMessage.WatchExercise] = ordered.compactMap { exercise in
            guard !exercise.sets.isEmpty else { return nil }
            let definition = exercise.exerciseDefinitionId.flatMap { id in definitions.first { $0.id == id } }
            let target = exercise.targetReps ?? 0
            return WatchMessage.WatchExercise(
                id: "\(exercise.id)",
                name: exercise.exerciseName,
                targetSets: exercise.sets.count,
                targetRepsMin: target,
                targetRepsMax: target,
                targetWeightKg: exercise.sets.compactMap(\.suggestedWeightKg).first,
                completedSets: exercise.sets.filter(\.isDone).count,
                isBodyweight: definition?.isBodyweight ?? exercise.sets.allSatisfy { $0.weightKg == nil },
                ownedWeightsKg: ownedWeights
            )
        }
        guard !exercises.isEmpty else { return nil }
        var currentExerciseIndex = 0
        var currentSetIndex = 1
        if let index = ordered.firstIndex(where: { $0.sets.contains { !$0.isDone } }) {
            currentExerciseIndex = index
            let current = ordered[index]
            currentSetIndex = current.sets.sorted { $0.setNumber < $1.setNumber }
                .first(where: { !$0.isDone })?.setNumber ?? (current.sets.count + 1)
        }
        return WatchMessage.SessionSnapshot(
            sessionId: session.id,
            title: session.title,
            startedAt: session.date,
            exercises: exercises,
            ownedWeightsKg: ownedWeights,
            defaultRestSeconds: 90,
            currentExerciseIndex: currentExerciseIndex,
            currentSetIndex: currentSetIndex
        )
    }

    /// Marks a saved strength session live on the watch and pushes its
    /// snapshot. Call when a live session begins on the phone.
    func startWatchSession(_ session: StrengthSession) {
        activeStrengthSessionId = session.id
        isLiveWorkout = true
        watchBridge.pushCurrentSessionSnapshot()
    }

    /// Ends the live watch session (session saved or discarded).
    func endWatchSession(sessionId: UUID) {
        if activeStrengthSessionId == sessionId { activeStrengthSessionId = nil }
        isLiveWorkout = false
        watchBridge.endSession(sessionId: sessionId)
    }
}

// MARK: - Equipment (Settings → Sports)

extension AppStore {

    /// The equipment preset (same preset for every selected sport) and
    /// the item labels, read from the EquipmentItem rows.
    func equipmentPresetAndItems() -> (preset: String, labels: [String]) {
        let presetPerSport = Self.decodeStringDict(settings.equipmentPresetPerSportJSON)
        let preset = presetPerSport.values.first ?? EquipmentPreset.custom.rawValue
        let items = (try? modelContext.fetch(FetchDescriptor<EquipmentItem>())) ?? []
        return (preset, items.map { Self.equipmentLabel(for: $0) })
    }

    /// Saves the preset (for every selected sport) and rebuilds the
    /// EquipmentItem rows from the labels. Labels are the source of
    /// truth in Settings; the rows are derived.
    func saveEquipment(preset: String, labels: [String]) {
        settings.equipmentPresetPerSportJSON = Self.jsonString(
            Dictionary(uniqueKeysWithValues: settings.selectedSports.map { ($0, preset) })
        )
        let existing = (try? modelContext.fetch(FetchDescriptor<EquipmentItem>())) ?? []
        for item in existing { modelContext.delete(item) }
        for label in labels { modelContext.insert(Self.equipmentItem(forLabel: label)) }
        try? modelContext.save()
    }

    static func equipmentLabel(for item: EquipmentItem) -> String {
        if let weight = item.weightKg, item.kind == .kettlebell { return "Kettlebell \(Int(weight)) kg" }
        if let weight = item.weightKg, item.kind == .dumbbell { return "Dumbbell \(Int(weight)) kg" }
        return item.name
    }

    static func equipmentItem(forLabel label: String) -> EquipmentItem {
        if label.hasPrefix("Kettlebell "),
           let kg = Double(label.dropFirst("Kettlebell ".count).replacingOccurrences(of: " kg", with: "")) {
            return EquipmentItem(name: label, kind: .kettlebell, weightKg: kg)
        }
        if label.hasPrefix("Dumbbell "),
           let kg = Double(label.dropFirst("Dumbbell ".count).replacingOccurrences(of: " kg", with: "")) {
            return EquipmentItem(name: label, kind: .dumbbell, weightKg: kg)
        }
        let kind: EquipmentKind
        switch label {
        case "Resistance bands": kind = .band
        case "Barbell + plates": kind = .barbell
        case "Bench": kind = .bench
        case "Pull-up bar": kind = .pullUpBar
        case "Jump rope": kind = .jumpRope
        case "Squat rack": kind = .squatRack
        case "Cable machine": kind = .cableMachine
        case "Leg press": kind = .legPress
        case "Rowing machine": kind = .rowingMachine
        case "Suspension trainer": kind = .suspensionTrainer
        case "Medicine ball": kind = .medicineBall
        case "Foam roller": kind = .foamRoller
        default: kind = .other
        }
        return EquipmentItem(name: label, kind: kind)
    }
}
