// DebugView.swift
//
// Debug — developer-only model internals. Clearly labelled developer-only.
// It is NOT a user feature, is not promoted in onboarding, and is not
// linked from Coach, Train, Fuel, Calendar, or Athlete. It only appears
// after the hidden unlock gesture in Settings (five taps on the profile
// card). Debug is for the app OWNER only.
//
// What it shows (live computed values, not placeholders):
// - Readiness factor breakdown: value, weight, contribution, staleness
//   (stale inputs are flagged, never down-weighted).
// - CTL / ATL / TSB and ACWR, with the values the daily decision used.
// - The form floor and the weekly load swing caps set by Aggressiveness.
// - Per-zone capability levels (ratio-based, from 42-day bests).
// - Per-muscle-group budgets — load used vs budget.
// - Weekly load budget + week shape.
// - The full inputs behind each adaptation decision.
// - The current phase / trajectory numbers.
// - The model charts with raw data.
// - A weekly synced-workout stats panel (counts / loads per source:
//   intervals.icu, Apple Health, .fit upload — plainly showing 0 when a
//   source produced nothing) plus nightly-sync status per source.
//
// OWNER WORKBENCH (editable — the only place the model is tuned):
// readiness weights, Banister taus, form floors, ACWR trigger, each with
// a per-control reset, plus one-tap Reset to defaults. Tuning is stored
// under one UserDefaults key and recomputes readiness, form and
// adaptation decisions everywhere at once.
//
// WHAT-IF: edit real plan inputs (push, hours, ride/strength/rest days)
// and events through the same settings the app uses, and see the plan
// re-derive before applying.
//
// MODEL EXPORT: the adaptation-model workbook (.xlsx) with Constants
// (every weight + shipped default) and live formulas.
//
// COACH / DEBUG SPLIT (locked): Coach keeps only the decision and the
// one-line why. All calculation detail lives here, never on Coach.

import SwiftUI
import SwiftData

struct DebugView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Ride.startDate, order: .reverse) private var rides: [Ride]
    @Query(sort: \StrengthSession.date, order: .reverse) private var strengthSessions: [StrengthSession]
    @Query(sort: \SleepLog.morningDate, order: .reverse) private var sleepLogs: [SleepLog]
    @Query(sort: \PowerCurvePoint.durationSec) private var powerCurvePoints: [PowerCurvePoint]
    @Query private var exerciseDefinitions: [ExerciseDefinition]
    @Query(sort: \AdaptationRecord.date, order: .reverse) private var adaptationRecords: [AdaptationRecord]
    @Query(sort: \RaceEvent.date) private var events: [RaceEvent]

    @State private var tuning = ModelTuning.load()
    @State private var exportURL: URL? = nil
    @State private var exportError: String? = nil

    // What-if draft (applied to the real settings only on Apply).
    @State private var whatIfPush = 4
    @State private var whatIfHours = 8.0
    @State private var whatIfRideDays = 3
    @State private var whatIfStrengthDays = 2
    @State private var whatIfRestDays = 1
    @State private var newEventName = ""
    @State private var newEventDate = Date()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                developerBanner
                workbenchSection
                whatIfSection
                exportSection
                readinessSection
                rpeModelSection
                pmcSection
                capsSection
                capabilitySection
                muscleBudgetSection
                weeklyBudgetSection
                adaptationsSection
                phaseSection
                rawDataSection
                syncStatsSection
                Color.clear.frame(height: 40)
            }
            .padding(CadenceLayout.screenPadding)
        }
        .navigationTitle("Debug")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            tuning = ModelTuning.load()
            whatIfPush = store.aggressiveness
            whatIfHours = store.settings.maxHoursPerWeek
            let planSettings = store.fetchOrCreateTrainingPlanSettings()
            whatIfRideDays = planSettings.rideDaysPerWeek
            whatIfStrengthDays = planSettings.strengthDaysPerWeek
            whatIfRestDays = planSettings.restDaysPerWeek
        }
    }

    // MARK: - Banner

    private var developerBanner: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "ant")
                .foregroundStyle(.orange)
            Text("Developer only — owner workbench. Tuning below changes the live model everywhere at once. Regular users never see this screen.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Owner workbench (tuning)

    private var workbenchSection: some View {
        debugSection(title: "Owner workbench — model tuning") {
            Text("Shipped defaults are the verified live model. An override recomputes readiness, form and adaptation decisions everywhere. Reset one control, or all of them.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            Text("Readiness weights")
                .font(.system(size: 15, weight: .semibold))
            ForEach(ModelTuning.defaultReadinessWeights.keys.sorted(), id: \.self) { key in
                tuningRow(
                    label: "Weight: \(key)",
                    value: tuning.effectiveReadinessWeight(key),
                    range: 0...60, step: 1,
                    isOverridden: tuning.readinessWeights?[key] != nil,
                    onChange: { value in
                        var weights = tuning.readinessWeights ?? [:]
                        weights[key] = value
                        tuning.readinessWeights = weights
                        tuning.save()
                    },
                    onReset: {
                        tuning.reset("readinessWeights.\(key)")
                        tuning.save()
                    }
                )
            }

            Text("Banister taus & ACWR")
                .font(.system(size: 15, weight: .semibold))
            tuningRow(
                label: "CTL tau (days)", value: tuning.effectiveCtlTauDays,
                range: 7...120, step: 1,
                isOverridden: tuning.ctlTauDays != nil,
                onChange: { tuning.ctlTauDays = $0; tuning.save() },
                onReset: { tuning.reset("ctlTau"); tuning.save() }
            )
            tuningRow(
                label: "ATL tau (days)", value: tuning.effectiveAtlTauDays,
                range: 2...30, step: 1,
                isOverridden: tuning.atlTauDays != nil,
                onChange: { tuning.atlTauDays = $0; tuning.save() },
                onReset: { tuning.reset("atlTau"); tuning.save() }
            )
            tuningRow(
                label: "ACWR trigger", value: tuning.effectiveAcwrTrigger,
                range: 1.0...2.0, step: 0.05,
                isOverridden: tuning.acwrTrigger != nil,
                onChange: { tuning.acwrTrigger = $0; tuning.save() },
                onReset: { tuning.reset("acwrTrigger"); tuning.save() }
            )
            tuningRow(
                label: "Strength cost divisor", value: tuning.effectiveStrengthCostDivisor,
                range: 40...120, step: 0.1,
                isOverridden: tuning.strengthCostDivisor != nil,
                onChange: { tuning.strengthCostDivisor = $0; tuning.save() },
                onReset: { tuning.reset("strengthCostDivisor"); tuning.save() }
            )
            Text("Strength load = cost ÷ divisor. Cost = sets × reps × weight, per-side doubled. Calibrated on the Dec 2 legs session: 3,721 kg ÷ 45 load ≈ 82.7. Single anchor — flagged in Learn.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            Text("Form floors")
                .font(.system(size: 15, weight: .semibold))
            ForEach(1...5, id: \.self) { push in
                tuningRow(
                    label: "Form floor, push \(push)", value: tuning.effectiveFormFloor(push),
                    range: -60...0, step: 5,
                    isOverridden: tuning.formFloors?["\(push)"] != nil,
                    onChange: { value in
                        var floors = tuning.formFloors ?? [:]
                        floors["\(push)"] = value
                        tuning.formFloors = floors
                        tuning.save()
                    },
                    onReset: {
                        tuning.reset("formFloors.\(push)")
                        tuning.save()
                    }
                )
            }

            Button("Reset all tuning to shipped defaults", role: .destructive) {
                ModelTuning.resetAll()
                tuning = ModelTuning()
            }
            .buttonStyle(.bordered)
            .frame(minHeight: CadenceLayout.minTouchTarget)
            .disabled(!tuning.hasOverrides)
        }
    }

    private func tuningRow(
        label: String, value: Double, range: ClosedRange<Double>, step: Double,
        isOverridden: Bool, onChange: @escaping (Double) -> Void, onReset: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label)
                    .font(.system(size: 15))
                if isOverridden {
                    Text("changed")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.orange)
                }
                Spacer()
                Text(step < 1 ? String(format: "%.2f", value) : "\(Int(value))")
                    .font(.system(size: 15, weight: .semibold))
                if isOverridden {
                    Button("Reset") { onReset() }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.cadenceAccent)
                }
            }
            Slider(value: Binding(
                get: { value },
                set: { onChange((($0 / step).rounded() * step)) }
            ), in: range, step: step)
            .tint(Color.cadenceAccent)
        }
        .padding(.vertical, 2)
    }

    // MARK: - What-if (plan inputs & events)

    private var whatIfSection: some View {
        debugSection(title: "What-if — plan inputs & events") {
            Text("Edit the real plan inputs and see the plan re-derive. Nothing applies until you tap Apply — the derived numbers below are from the draft values.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            CadenceStepperRow(title: "Push level", unit: "of 5", value: $whatIfPush, range: 1...5)
            HStack {
                Text("Hours per week")
                Spacer()
                Text("\(Int(whatIfHours)) h")
                    .font(.cadenceNumber(size: 18))
            }
            Slider(value: $whatIfHours, in: 1...20, step: 1)
                .tint(Color.cadenceAccent)
            CadenceStepperRow(title: "Ride days", unit: "days", value: $whatIfRideDays, range: 1...7)
            CadenceStepperRow(title: "Strength days", unit: "days", value: $whatIfStrengthDays, range: 0...4)
            CadenceStepperRow(title: "Rest days", unit: "days", value: $whatIfRestDays, range: 0...3)

            let shape = AdaptationEngine.weekShape(
                hoursPerWeek: whatIfHours, rideDays: whatIfRideDays,
                strengthDays: whatIfStrengthDays, push: whatIfPush, restDays: whatIfRestDays
            )
            let budget = AdaptationEngine.weeklyLoadBudget(hoursPerWeek: whatIfHours, push: whatIfPush)
            debugRow(label: "Derived weekly budget", value: "\(Int(budget))")
            debugRow(label: "Derived pool", value: "\(shape.poolMinutes) min")
            debugRow(label: "Derived quality", value: "\(shape.qualityMinutes) min × \(shape.qualityCount)")
            debugRow(label: "Derived long ride", value: "\(shape.longMinutes) min")

            Button("Apply these inputs to Settings") {
                store.settings.aggressiveness = whatIfPush
                store.settings.maxHoursPerWeek = whatIfHours
                if store.settings.minHoursPerWeek > whatIfHours {
                    store.settings.minHoursPerWeek = whatIfHours
                }
                let planSettings = store.fetchOrCreateTrainingPlanSettings()
                planSettings.rideDaysPerWeek = whatIfRideDays
                planSettings.strengthDaysPerWeek = whatIfStrengthDays
                planSettings.restDaysPerWeek = whatIfRestDays
                planSettings.maxHoursPerWeek = whatIfHours
                planSettings.aggressiveness = whatIfPush
                try? modelContext.save()
            }
            .buttonStyle(.bordered)
            .frame(minHeight: CadenceLayout.minTouchTarget)

            Divider()
            Text("Events")
                .font(.system(size: 15, weight: .semibold))
            if events.isEmpty {
                emptyText("No events yet — add one below or in Calendar.")
            } else {
                ForEach(events) { event in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.name).font(.system(size: 15, weight: .semibold))
                            Text("\(event.date.formatted(date: .abbreviated, time: .omitted)) · \(event.priority.rawValue) race\(event.isCompleted ? " · completed" : "")")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            modelContext.delete(event)
                            try? modelContext.save()
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
            HStack {
                TextField("New event name", text: $newEventName)
                    .textFieldStyle(.roundedBorder)
                DatePicker("", selection: $newEventDate, displayedComponents: .date)
                    .labelsHidden()
                Button("Add") {
                    let event = RaceEvent()
                    event.name = newEventName.trimmingCharacters(in: .whitespaces)
                    event.date = newEventDate
                    event.priority = .a
                    modelContext.insert(event)
                    try? modelContext.save()
                    newEventName = ""
                }
                .disabled(newEventName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: - Model export

    private var exportSection: some View {
        debugSection(title: "Model export") {
            Text("The adaptation-model workbook (.xlsx): Constants with every weight and its shipped default, plus live formulas for the PMC, readiness, weekly model, goals & events, and the three adaptation models.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Button("Export model workbook (.xlsx)") {
                exportWorkbook()
            }
            .buttonStyle(.bordered)
            .frame(minHeight: CadenceLayout.minTouchTarget)
            if let exportURL {
                ShareLink("Share model workbook", item: exportURL)
                    .font(.system(size: 15, weight: .semibold))
            }
            if let exportError {
                Text(exportError)
                    .font(.system(size: 13))
                    .foregroundStyle(.red)
            }
        }
    }

    private func exportWorkbook() {
        let points = coachBuildPMCSeries(rides: rides, strengthSessions: strengthSessions)
        let shape = AdaptationEngine.weekShape(
            hoursPerWeek: store.settings.maxHoursPerWeek,
            rideDays: store.fetchOrCreateTrainingPlanSettings().rideDaysPerWeek,
            strengthDays: store.fetchOrCreateTrainingPlanSettings().strengthDaysPerWeek,
            push: store.aggressiveness,
            restDays: store.fetchOrCreateTrainingPlanSettings().restDaysPerWeek
        )
        let profile = store.fetchProfile()
        let input = ModelWorkbookExporter.Input(
            tuning: tuning,
            readiness: store.readiness,
            pmc: points,
            capabilityLevels: capabilityLevels(),
            weeklyBudget: AdaptationEngine.weeklyLoadBudget(
                hoursPerWeek: store.settings.maxHoursPerWeek, push: store.aggressiveness
            ),
            weekShape: shape,
            goals: ModelWorkbookExporter.GoalsInput(
                ftpWatts: profile?.ftpWatts,
                bodyWeightKg: profile?.bodyWeightKg,
                sleepGoalHours: nil,
                weeklyHours: store.settings.maxHoursPerWeek,
                pushLevel: store.aggressiveness,
                strengthDaysPerWeek: store.fetchOrCreateTrainingPlanSettings().strengthDaysPerWeek,
                timeInRangeTarget: nil
            ),
            events: events,
            formFloor: AdaptationEngine.formFloor(aggressiveness: store.aggressiveness),
            acwr: coachACWR(points: points)
        )
        let data = ModelWorkbookExporter.export(input)
        if let url = TrainFuelFileWriter.tempFileURL(fileName: "cadence-model-workbook.xlsx", data: data) {
            exportURL = url
            exportError = nil
        } else {
            exportError = "Could not write the workbook file."
        }
    }

    // MARK: - Readiness

    private var readinessSection: some View {
        debugSection(title: "Readiness factor breakdown") {
            if let readiness = store.readiness {
                HStack {
                    Text("Score")
                    Spacer()
                    Text("\(readiness.score.map(String.init) ?? "—") · \(readiness.band?.rawValue ?? "—")")
                        .font(.system(size: 15, weight: .bold))
                }
                Text("Confidence: \(readiness.confidence.rawValue) · \(readiness.recommendationText)")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                // "Rule that fired" (Montis (a)): the band with the
                // live numbers behind the call.
                let points = coachBuildPMCSeries(rides: rides, strengthSessions: strengthSessions)
                let tsb = points.last?.tsb
                let acwr = coachACWR(points: points)
                Text(ReadinessCalculator.ruleFired(
                    band: readiness.band, score: readiness.score,
                    formTSB: tsb, formFloor: ModelTuning.formFloor(store.aggressiveness),
                    acwr: acwr, acwrTrigger: tuning.effectiveAcwrTrigger))
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(.secondary)
                ForEach(readiness.factors) { factor in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(factor.name).font(.system(size: 15, weight: .semibold))
                            Spacer()
                            Text(factor.valueText).font(.system(size: 15))
                        }
                        Text("Weight \(String(format: "%.0f", factor.weight)) · contribution \(String(format: "%.1f", factor.contribution))")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        Text(factor.stalenessText)
                            .font(.system(size: 13))
                            .foregroundStyle(factor.stale ? .orange : .secondary)
                        if !factor.detail.isEmpty {
                            Text(factor.detail)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                    Divider()
                }
                Text("Glucose is never a readiness input.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            } else {
                emptyText("No readiness inputs yet — no sleep, HRV, form, or load to break down. Readiness shows \"Not enough data yet\" on Coach.")
            }
        }
    }

    // MARK: - RPE model (v57 — the ONE engine)

    /// Per-zone RPE decision, derivatives, signal source, hold reasons
    /// and which input triggered adaptation — from the rides' stored
    /// chain fields (power-inferred, never the title). Zones with no
    /// mapped rides show their seed rung, honestly.
    private var rpeModelSection: some View {
        debugSection(title: "RPE model — per-zone decision") {
            let points = coachBuildPMCSeries(rides: rides, strengthSessions: strengthSessions)
            let tsb = points.last?.tsb ?? 0
            let acwr = coachACWR(points: points)
            let formOk = tsb >= ModelTuning.formFloor(store.aggressiveness) && (acwr ?? 0) <= tuning.effectiveAcwrTrigger
            let mapped = rides.compactMap(\.chainSignal)
            if mapped.isEmpty {
                emptyText("No rides mapped to a chain yet — chain matching reads the .fit power stream, never the title. The seed rung applies until a ride is mapped.")
            } else {
                let states = RpeProgressionEngine.cyclingChainState(rides: mapped, formOk: formOk, seeds: [:])
                ForEach(CyclingZone.allCases, id: \.self) { zone in
                    if let z = states[zone], z.demonstratedRung >= 0 {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(zone.label) — demonstrated \(z.demonstratedLabel ?? "seed")\(z.currentPct.map { " @ \(Int($0 * 100))% FTP" } ?? "")")
                                .font(.system(size: 15, weight: .semibold))
                            Text("Decision: \(z.decision.rawValue)\(z.nextLabel != z.demonstratedLabel ? " → \(z.nextLabel)" : "")\(z.nextPct.map { " @ \(Int($0 * 100))% FTP" } ?? "")\(z.holdCode.map { " · hold: \($0)" } ?? "")")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                            if let reason = z.holdReason, !reason.isEmpty {
                                Text(reason).font(.system(size: 13)).foregroundStyle(.secondary)
                            }
                            if let unlock = z.holdUnlock, !unlock.isEmpty {
                                Text("Unlock: \(unlock)").font(.system(size: 13)).foregroundStyle(.secondary)
                            }
                            Text("Signal source: \(z.signalSource) · last RPEs: \(z.lastRpes.map(String.init).joined(separator: ", ")) · form gate \(formOk ? "open" : "closed") · \(z.rule)")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                        Divider()
                    }
                }
            }
            Text("Engine: last two RPEs in the same rung, power on target. ≤2 once → up; two ≤5 → up; 7→5 hold %FTP +2; 5→7 hold %FTP −2; 5→8+ down; two 8s hold; three 8s → %FTP −4 or down at floor; ≥9 once → down. No RPE → hold, never up. Up-moves form-gated (TSB ≥ floor, ACWR ≤ 1.3); down-moves never blocked.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Text("Audit trail — sub-budget / cost: weekly budget 484 = 8 h × 55 → base 440 · × 1.1 (push 4); a session's sub-budget is its planned-load share; strength load = cost ÷ 82.7 (single anchor, flagged). Chain graduation: prescribe only at/below the demonstrated rung; graduate only on an OWNED rung (topped + low RPE, twice in a row).")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - PMC / ACWR

    private var pmcSection: some View {
        debugSection(title: "CTL / ATL / TSB · ACWR") {
            let points = coachBuildPMCSeries(rides: rides, strengthSessions: strengthSessions)
            if let last = points.last, points.contains(where: { $0.dailyLoad > 0 }) {
                debugRow(label: "CTL (fitness)", value: "\(Int(last.ctl))")
                debugRow(label: "ATL (fatigue)", value: "\(Int(last.atl))")
                debugRow(label: "TSB (form)", value: "\(Int(last.tsb)) TSS · \(coachFormBandLabel(last.tsb))")
                debugRow(label: "ACWR", value: coachACWR(points: points).map { String(format: "%.2f", $0) } ?? "Not enough history")
                debugRow(label: "kCTL / kATL", value: String(format: "%.3f / %.3f", 1 - exp(-1 / tuning.effectiveCtlTauDays), 1 - exp(-1 / tuning.effectiveAtlTauDays)))
                Text("Sweet spot 0.8–1.3. Values are the ones the daily decision used. Taus are the tuned values above.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            } else {
                emptyText("No load yet — CTL, ATL, TSB and ACWR need logged workouts.")
            }
        }
    }

    // MARK: - Caps

    private var capsSection: some View {
        debugSection(title: "Form floor & load caps") {
            let agg = store.aggressiveness
            debugRow(label: "Aggressiveness", value: "\(agg) of 5")
            debugRow(label: "Form floor", value: "\(Int(AdaptationEngine.formFloor(aggressiveness: agg))) TSS")
            let caps = AdaptationEngine.weeklyLoadSwingCaps(aggressiveness: agg)
            debugRow(label: "Weekly load swing cap — down", value: "\(Int(caps.down * 100))%")
            debugRow(label: "Weekly load swing cap — up", value: "\(Int(caps.up * 100))%")
            Text("The floor and caps come from the engine, using the tuned values above.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Capability levels

    private var capabilitySection: some View {
        debugSection(title: "Per-zone capability levels") {
            let levels = capabilityLevels()
            let ftp = store.fetchProfile()?.ftpWatts
            if ftp == nil || ftp == 0 {
                emptyText("No tested FTP yet — capability levels need an FTP and 42-day best efforts.")
            } else {
                ForEach(levels, id: \.zone) { entry in
                    debugRow(label: entry.zone, value: entry.level.map { "L\($0)" } ?? "—")
                }
                Text("Ratio bands: ≥1.05 L5, ≥1.00 L4, ≥0.95 L3, ≥0.88 L2, else L1. Best mean-max power in the last 42 days ÷ (FTP × zone fraction). No best effort in the window shows —, never a made-up level.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            // All four sports, even when off: off = zero influence, with
            // the would-be behaviour shown.
            ForEach(Sport.allCases.filter { $0 != .cycling && $0 != .other }, id: \.rawValue) { sport in
                let selected = store.settings.selectedSports.contains(sport.rawValue)
                debugRow(
                    label: "\(sport.rawValue.capitalized)",
                    value: selected ? "On — contributes to the model" : "Off — zero influence"
                )
            }
        }
    }

    /// Ratio-based capability levels from 42-day bests (power-curve
    /// points linked to rides in the last 42 days). Undated points
    /// (aggregated, no ride link) are excluded — the window cannot be
    /// verified for them.
    private func capabilityLevels() -> [(zone: String, level: Int?)] {
        let ftp = store.fetchProfile()?.ftpWatts ?? 0
        let cutoff = Calendar.current.date(byAdding: .day, value: -42, to: Date()) ?? Date()
        return CapabilityTracker.cyclingZoneSpecs.map { spec in
            let best = powerCurvePoints
                .filter { $0.durationSec == spec.durationSec && ($0.ride?.startDate ?? .distantPast) >= cutoff }
                .map(\.watts).max()
            return (spec.zone, CapabilityTracker.level(zone: spec, bestWatts: best, ftpWatts: ftp))
        }
    }

    // MARK: - Muscle-group budgets

    private var muscleBudgetSection: some View {
        debugSection(title: "Per-muscle-group budgets (last 7 days)") {
            let budgets = muscleBudgets()
            ForEach(budgets, id: \.group.rawValue) { budget in
                HStack {
                    Text(budget.group.displayName)
                    Spacer()
                    Text("\(Int(budget.usedLoad)) used")
                    Text("·")
                        .foregroundStyle(.secondary)
                    Text("\(Int(budget.budgetLoad)) budget")
                        .foregroundStyle(budget.isOverBudget ? .red : .secondary)
                }
                .font(.system(size: 15))
            }
            Text("Used load is session load attributed by sport (cycling legs 70% / core 20% / arms 10%; strength +3 per set to the primary group, +1.5 to each secondary). Splits sum to 1.27 by design — groups overlap, so the split is not a partition.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private func muscleBudgets() -> [MuscleGroupBudget] {
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        var sessions: [(sport: Sport, sessionKind: String, load: Double)] = []
        for ride in rides where ride.startDate >= weekAgo {
            sessions.append((sport: ride.sport, sessionKind: "ride", load: ride.loadTSS ?? 0))
        }
        for session in strengthSessions where session.date >= weekAgo {
            sessions.append((sport: .strength, sessionKind: session.sessionKind.rawValue, load: session.sessionLoad))
        }
        let selected = Set(store.settings.selectedSports.compactMap(Sport.init(rawValue:)))
        let experienceBySport = AppStore.decodeStringDict(store.settings.experiencePerSportJSON)
        let experience = ExperienceLevel(rawValue: experienceBySport["cycling"] ?? experienceBySport.values.first ?? "newbie") ?? .newbie
        return MuscleBudget.budgets(
            sessionsLast7Days: sessions,
            selectedSports: selected,
            hoursPerWeek: store.settings.maxHoursPerWeek,
            experience: experience
        )
    }

    // MARK: - Weekly load budget allocation

    private var weeklyBudgetSection: some View {
        debugSection(title: "Weekly load budget & week shape") {
            let weekStart = store.monday(of: Date())
            let calendar = Calendar.current
            let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? Date()
            let weekLoad = rides.filter { $0.startDate >= weekStart && $0.startDate < weekEnd }
                .reduce(0) { $0 + ($1.loadTSS ?? 0) }
                + strengthSessions.filter { $0.date >= weekStart && $0.date < weekEnd }
                .reduce(0) { $0 + $1.sessionLoad }
            let budget = AdaptationEngine.weeklyLoadBudget(hoursPerWeek: store.settings.maxHoursPerWeek, push: store.aggressiveness)
            let planSettings = store.fetchOrCreateTrainingPlanSettings()
            let shape = AdaptationEngine.weekShape(
                hoursPerWeek: store.settings.maxHoursPerWeek,
                rideDays: planSettings.rideDaysPerWeek,
                strengthDays: planSettings.strengthDaysPerWeek,
                push: store.aggressiveness,
                restDays: planSettings.restDaysPerWeek
            )
            debugRow(label: "Load so far this week", value: "\(Int(weekLoad))")
            debugRow(label: "Weekly load budget", value: "\(Int(budget))")
            Text("\(Int(store.settings.maxHoursPerWeek)) h × 55 → base \(Int(max(160, store.settings.maxHoursPerWeek * 55))) · × \(String(format: "%.1f", ModelTuning.pushMultiplier(store.aggressiveness))) (push \(store.aggressiveness)) = \(Int(budget)) load")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            debugRow(label: "Pool", value: "\(shape.poolMinutes) min")
            debugRow(label: "Quality", value: "\(shape.qualityMinutes) min × \(shape.qualityCount)")
            debugRow(label: "Long ride", value: "\(shape.longMinutes) min")
            debugRow(label: "Ride / strength / rest days", value: "\(shape.rideDays) / \(shape.strengthDays) / \(shape.restDays)")
            Text("Budget = max(160, hours × 55) × push multiplier. Pool = hours × 60 − 45 × strength days, floored at 45 × ride days.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Adaptation inputs

    private var adaptationsSection: some View {
        debugSection(title: "Adaptation decisions — full inputs") {
            if adaptationRecords.isEmpty {
                emptyText("No adaptation decisions yet. When Cade eases or hardens a session, the complete record behind the decision shows here — not just the one-line why on Coach.")
            } else {
                ForEach(adaptationRecords) { record in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(record.decision.rawValue.capitalized).font(.system(size: 15, weight: .semibold))
                            Spacer()
                            Text(record.date.formatted(date: .abbreviated, time: .omitted))
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                        Text(record.whyLine)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        if let inputsJSON = record.inputsJSON, !inputsJSON.isEmpty {
                            Text(inputsJSON)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Text(record.undone ? "Undone" : "Applied")
                            .font(.system(size: 12))
                            .foregroundStyle(record.undone ? .orange : .secondary)
                    }
                    .padding(.vertical, 4)
                    Divider()
                }
            }
        }
    }

    // MARK: - Phase / trajectory

    private var phaseSection: some View {
        debugSection(title: "Phase / trajectory") {
            let phase = coachCurrentPhase(startDate: store.startDate)
            debugRow(label: "Phase", value: phase.phase)
            debugRow(label: "Week in phase", value: "\(phase.weekInPhase) of \(phase.totalWeeks)")
            debugRow(label: "Start date", value: store.startDate?.formatted(date: .abbreviated, time: .omitted) ?? "Not set")
            debugRow(label: "Hours per week", value: "\(Int(store.settings.maxHoursPerWeek))")
            debugRow(label: "Aggressiveness", value: "\(store.aggressiveness) of 5")
            debugRow(label: "Adaptation mode", value: store.settings.adaptationMode.rawValue)
        }
    }

    // MARK: - Model charts + raw data

    private var rawDataSection: some View {
        debugSection(title: "Model chart & raw data") {
            let points = coachBuildPMCSeries(rides: rides, strengthSessions: strengthSessions)
            CoachFormChart(points: points)
            if points.contains(where: { $0.dailyLoad > 0 }) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Raw data — last 14 days")
                        .font(.system(size: 13, weight: .semibold))
                    ForEach(points.suffix(14), id: \.date) { point in
                        HStack {
                            Text(point.date.formatted(date: .abbreviated, time: .omitted))
                            Spacer()
                            Text("Load \(Int(point.dailyLoad)) · CTL \(Int(point.ctl)) · ATL \(Int(point.atl)) · TSB \(Int(point.tsb))")
                        }
                        .font(.system(size: 12, weight: .regular, design: .monospaced))
                    }
                }
            }
        }
    }

    // MARK: - Synced-workout stats

    private var syncStatsSection: some View {
        debugSection(title: "Weekly synced-workout stats") {
            let weekStart = store.monday(of: Date())
            let calendar = Calendar.current
            let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? Date()
            let weekRides = rides.filter { $0.startDate >= weekStart && $0.startDate < weekEnd }
            syncRow(label: "intervals.icu", rides: weekRides.filter { $0.source == .intervalsImport })
            syncRow(label: "Apple Health", rides: weekRides.filter { $0.source == .healthKit })
            syncRow(label: ".fit upload", rides: weekRides.filter { $0.source == .fitFile })
            syncRow(label: "Manual", rides: weekRides.filter { $0.source == .manual })
            Text("Counts and loads per source for the current week. A source that produced nothing shows 0 — plainly.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Divider()
            Text("Nightly sync status")
                .font(.system(size: 15, weight: .semibold))
            let dexcomStatus = NightlySyncStatus.shared.status(for: "dexcom")
            debugRow(label: "Dexcom — last attempt", value: dexcomStatus.lastAttempt?.formatted(date: .abbreviated, time: .shortened) ?? "Never")
            debugRow(label: "Dexcom — last success", value: dexcomStatus.lastSuccess?.formatted(date: .abbreviated, time: .shortened) ?? "Never")
            debugRow(label: "Dexcom — readings on last success", value: "\(dexcomStatus.lastCount)")
            debugRow(label: "Dexcom — connected", value: DexcomShareClient().isConnected ? "Yes" : "No")
            let healthStatus = NightlySyncStatus.shared.status(for: "healthkit")
            debugRow(label: "Apple Health — last attempt", value: healthStatus.lastAttempt?.formatted(date: .abbreviated, time: .shortened) ?? "Never")
            debugRow(label: "Apple Health — last success", value: healthStatus.lastSuccess?.formatted(date: .abbreviated, time: .shortened) ?? "Never")
            Text("Nightly sync runs ~12:05am local time via BGAppRefreshTask; the system may defer or skip it, so the morning sync on open is the reliable one. A missed night is visible here rather than silent.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private func syncRow(label: String, rides: [Ride]) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text("\(rides.count) workout\(rides.count == 1 ? "" : "s") · load \(Int(rides.reduce(0) { $0 + ($1.loadTSS ?? 0) }))")
                .font(.system(size: 15, weight: .semibold))
        }
        .font(.system(size: 15))
    }

    // MARK: - Helpers

    private func debugSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        CadenceCard {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 17, weight: .bold))
                content()
            }
        }
    }

    private func debugRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .font(.system(size: 15, weight: .semibold))
        }
        .font(.system(size: 15))
    }

    private func emptyText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
    }
}
