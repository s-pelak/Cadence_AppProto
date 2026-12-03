// StrengthLoggerView.swift
//
// The strength session logger: per-exercise set rows with a clean ✓
// checkmark, an auto-starting workout clock, a stopwatch, and a sticky rest
// timer that ALWAYS resets and auto-starts when a set is marked Done.
//
// Rules enforced here:
// - Weights are pre-filled and snapped to owned equipment only. At the
//   heaviest owned weight the row shows "top of your rack — progress with
//   reps / tempo instead" — never a weight the user does not own.
// - Target vs actual reps: the coach sets the target, the user logs actuals
//   per set. An incomplete set is flagged and repeated rather than
//   progressed.
// - Pain flags are labelled "Pain & discomfort".
// - Session RPE + a readiness check sit near the end of the logger.
// - Stopping a workout never wipes elapsed time — Stop pauses, Resume keeps
//   the clock, and Save keeps everything logged so far.
// - TCX export via ShareLink, with set / rep / weight detail.
//
// The logger emits a TrainLoggedStrengthDraft; the coordinator turns it into
// a StrengthSession. It never mutates the plan — logging writes results.

import SwiftUI

// MARK: - Logged draft (view-local, until the store persists it)

struct TrainLoggedSet: Identifiable, Equatable {
    let id = UUID()
    let setNumber: Int
    let targetRepsLower: Int
    let targetRepsUpper: Int
    var actualReps: Int?
    var weightKg: Double?
    var isDone: Bool = false
    /// True when the weight/reps are per side — volume and cost double
    /// per-side sets. From the library entry for the exercise.
    var perSide: Bool = false
    /// True when the set is bodyweight (no added load): volume uses
    /// the athlete's body weight.
    var isBodyweight: Bool = false
    /// True when a Done set fell short of its target — flagged and repeated
    /// next time rather than progressed.
    var isIncomplete: Bool { isDone && (actualReps ?? 0) < targetRepsLower }
}

struct TrainLoggedExercise: Identifiable, Equatable {
    let id = UUID()
    let exerciseName: String
    let muscleGroup: TrainMuscleGroup
    let isTimed: Bool
    var sets: [TrainLoggedSet]
}

struct TrainLoggedStrengthDraft: Identifiable {
    let id = UUID()
    let title: String
    let kind: TrainSessionKind
    let date: Date
    var exercises: [TrainLoggedExercise]
    var rpe: Int?
    var readinessNote: String
    var painNote: String
    var elapsedSec: Int
}

// MARK: - TCX export
//
// Best-effort TCX for one session: one lap per exercise, with set / rep /
// weight detail in the notes so nothing is lost in the export.

enum TrainTcxBuilder {
    static func tcxData(for draft: TrainLoggedStrengthDraft) -> Data? {
        var xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <TrainingCenterDatabase xmlns="http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2">
          <Activities><Activity Sport="Training">
            <Id>\(ISO8601DateFormatter().string(from: draft.date))</Id>
        """
        for exercise in draft.exercises {
            let detail = exercise.sets.map { set in
                "Set \(set.setNumber): \(set.actualReps.map(String.init) ?? "—") reps"
                    + (set.weightKg.map { " @ \($0) kg" } ?? "")
                    + (set.isDone ? " done" : " not done")
            }.joined(separator: "; ")
            xml += """
                <Lap><TotalTimeSeconds>\(draft.elapsedSec)</TotalTimeSeconds>
                <Notes>\(exercise.exerciseName) — \(detail)</Notes></Lap>
            """
        }
        xml += """
            </Activity></Activities>
        </TrainingCenterDatabase>
        """
        return xml.data(using: .utf8)
    }

    static func fileURL(for draft: TrainLoggedStrengthDraft) -> URL? {
        guard let data = tcxData(for: draft) else { return nil }
        let safeTitle = draft.title.replacingOccurrences(of: " ", with: "-").lowercased()
        return TrainFuelFileWriter.tempFileURL(fileName: "\(safeTitle).tcx", data: data)
    }
}

// MARK: - Logger

struct StrengthLoggerView: View {
    let builtSession: TrainBuiltSession
    var ownedWeightsKg: [Double] = []
    var isExpress: Bool = false
    var onSave: (TrainLoggedStrengthDraft) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    @State private var exercises: [TrainLoggedExercise] = []
    @State private var elapsedSec = 0
    @State private var clockRunning = true
    @State private var restDurationSec = 90
    @State private var restRemainingSec: Int? = nil
    @State private var sessionRPE: Int? = nil
    @State private var readiness = TrainReadinessCheck()
    @State private var painNote = ""
    @State private var savedDraft: TrainLoggedStrengthDraft? = nil
    /// True when Save was tapped with no RPE — the prompt explains
    /// the hold before the user confirms saving without one.
    @State private var showingRPEPrompt = false

    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var rows: [TrainBuiltExercise] { isExpress ? builtSession.express : builtSession.exercises }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Workout clock (auto-starting) + stopwatch.
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Elapsed").font(.caption).foregroundStyle(.secondary)
                            Text(TrainFuelFormat.duration(seconds: elapsedSec))
                                .font(.system(size: 34, weight: .bold, design: .monospaced))
                        }
                        Spacer()
                        Button(clockRunning ? "Stop" : "Resume") {
                            clockRunning.toggle()
                        }
                        .buttonStyle(.bordered)
                    }
                    if !clockRunning {
                        Text("Stopped — elapsed time is kept, nothing is wiped. Tap Resume to carry on.")
                            .font(.caption).foregroundStyle(.secondary)
                    }

                    Text(builtSession.why).font(.subheadline).foregroundStyle(.secondary)
                    if isExpress {
                        Text("Express variant — about 20 minutes. Same moves, fewer sets.")
                            .font(.caption).foregroundStyle(.secondary)
                    }

                    ForEach($exercises) { $exercise in
                        TrainLoggerExerciseBlock(
                            exercise: $exercise,
                            ownedWeightsKg: ownedWeightsKg,
                            onSetDone: { startRestTimer() })
                    }

                    // Session RPE + readiness check, near the end.
                    VStack(alignment: .leading, spacing: 8) {
                        Text("How was it?").font(.headline)
                        Stepper("Session RPE: \(sessionRPE.map(String.init) ?? "—") / 10",
                                value: Binding(get: { sessionRPE ?? 5 }, set: { sessionRPE = $0 }),
                                in: 1...10)
                        if sessionRPE == nil {
                            Text("Tap + or − to log a session RPE.").font(.caption).foregroundStyle(.secondary)
                        }
                        ReadinessCheckView(check: $readiness)
                        TextField("Pain & discomfort (optional — which move, what kind)", text: $painNote, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                    }

                    // TCX export (after a save, so the file has the final data).
                    if let savedDraft, let url = TrainTcxBuilder.fileURL(for: savedDraft) {
                        ShareLink(item: url) { Label("Export session as TCX", systemImage: "square.and.arrow.up") }
                            .buttonStyle(.bordered)
                    }

                    Button("Save session") {
                        // RPE prompt (P0): a session saved with no RPE
                        // never moves a rung up — it holds. The prompt
                        // says so plainly instead of silently saving null.
                        if sessionRPE == nil {
                            showingRPEPrompt = true
                        } else {
                            saveSession()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                    .alert("Save without a session RPE?", isPresented: $showingRPEPrompt) {
                        Button("Add RPE", role: .cancel) {}
                        Button("Save anyway") { saveSession() }
                    } message: {
                        Text("Without an RPE this session holds its rung — it can never move up. It still counts for load and volume.")
                    }

                    Button("Discard", role: .destructive) {
                        StrengthLoggerDraftStore.clear()
                        dismiss()
                    }
                        .frame(maxWidth: .infinity)
                }
                .padding()
                .padding(.bottom, 90) // clears the sticky rest timer
            }
            .navigationTitle(builtSession.title)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if exercises.isEmpty {
                    // Crash-restore: a draft from an interrupted
                    // session for this same workout comes back with
                    // its sets, RPE and elapsed time — RPE included.
                    if let snapshot = StrengthLoggerDraftStore.load(),
                       snapshot.title == builtSession.title {
                        exercises = snapshot.exercises.map { snap in
                            TrainLoggedExercise(
                                exerciseName: snap.name,
                                muscleGroup: snap.muscleGroup,
                                isTimed: snap.isTimed,
                                sets: snap.sets.map { s in
                                    TrainLoggedSet(
                                        setNumber: s.number,
                                        targetRepsLower: s.targetLower,
                                        targetRepsUpper: s.targetUpper,
                                        actualReps: s.actualReps,
                                        weightKg: s.weightKg,
                                        isDone: s.isDone,
                                        perSide: s.perSide,
                                        isBodyweight: s.isBodyweight)
                                })
                        }
                        elapsedSec = snapshot.elapsedSec
                        sessionRPE = snapshot.sessionRPE
                        painNote = snapshot.painNote
                    } else {
                        exercises = rows.map { row in
                            TrainLoggedExercise(
                                exerciseName: row.exercise.name,
                                muscleGroup: row.exercise.muscleGroup,
                                isTimed: row.exercise.isTimed,
                                sets: (1...row.sets).map { number in
                                    TrainLoggedSet(
                                        setNumber: number,
                                        targetRepsLower: row.targetReps.lowerBound,
                                        targetRepsUpper: row.targetReps.upperBound,
                                        actualReps: row.targetReps.lowerBound,
                                        weightKg: row.suggestedWeightKg,
                                        perSide: libraryExercise(named: row.exercise.name)?.perSide ?? false,
                                        isBodyweight: row.exercise.isBodyweight)
                                })
                        }
                    }
                }
            }
            .onChange(of: exercises) { _, _ in persistDraft() }
            .onChange(of: sessionRPE) { _, _ in persistDraft() }
            .onChange(of: elapsedSec) { _, _ in persistDraft() }
            .onChange(of: painNote) { _, _ in persistDraft() }
            .onReceive(clock) { _ in
                if clockRunning { elapsedSec += 1 }
                if let remaining = restRemainingSec, remaining > 0 {
                    restRemainingSec = remaining - 1
                } else if restRemainingSec == 0 {
                    restRemainingSec = nil
                }
            }
            // Sticky rest timer: always visible while logging.
            .safeAreaInset(edge: .bottom) {
                TrainRestTimerBar(
                    remainingSec: restRemainingSec,
                    selectedDurationSec: $restDurationSec,
                    onReset: { restRemainingSec = restDurationSec })
            }
        }
    }

    /// The rest timer ALWAYS resets to the selected duration and auto-starts
    /// when a set is marked Done — even if it was already running.
    private func startRestTimer() {
        restRemainingSec = restDurationSec
    }

    private func saveSession() {
        let draft = TrainLoggedStrengthDraft(
            title: builtSession.title + (isExpress ? " (Express)" : ""),
            kind: builtSession.kind, date: Date(), exercises: exercises,
            rpe: sessionRPE, readinessNote: readiness.summary, painNote: painNote,
            elapsedSec: elapsedSec)
        savedDraft = draft
        StrengthLoggerDraftStore.clear()
        onSave(draft)
    }

    /// Autosaves the in-progress draft (sets, RPE, elapsed, pain note)
    /// so a crash or a dismissed logger restores it. Cleared on save
    /// and on Discard.
    private func persistDraft() {
        guard !exercises.isEmpty, savedDraft == nil else { return }
        StrengthLoggerDraftStore.save(StrengthLoggerDraftSnapshot(
            title: builtSession.title,
            elapsedSec: elapsedSec,
            sessionRPE: sessionRPE,
            painNote: painNote,
            exercises: exercises.map { ex in
                StrengthLoggerDraftSnapshot.ExerciseSnapshot(
                    name: ex.exerciseName, muscleGroup: ex.muscleGroup,
                    isTimed: ex.isTimed,
                    sets: ex.sets.map { set in
                        StrengthLoggerDraftSnapshot.SetSnapshot(
                            number: set.setNumber,
                            targetLower: set.targetRepsLower,
                            targetUpper: set.targetRepsUpper,
                            actualReps: set.actualReps,
                            weightKg: set.weightKg,
                            isDone: set.isDone,
                            perSide: set.perSide,
                            isBodyweight: set.isBodyweight)
                    })
            }))
    }
}

/// Crash-restore draft for the strength logger (P0): the in-progress
/// session — sets, RPE, elapsed time — in one UserDefaults key, so an
/// interrupted session comes back whole. RPE survives the restore.
public enum StrengthLoggerDraftStore {
    private static let key = "cadence.strengthLoggerDraft"

    public static func save(_ snapshot: StrengthLoggerDraftSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    public static func load() -> StrengthLoggerDraftSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(StrengthLoggerDraftSnapshot.self, from: data) else { return nil }
        return snapshot
    }

    public static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

public struct StrengthLoggerDraftSnapshot: Codable, Sendable {
    public struct SetSnapshot: Codable, Sendable {
        public let number: Int
        public let targetLower: Int
        public let targetUpper: Int
        public let actualReps: Int?
        public let weightKg: Double?
        public let isDone: Bool
        public let perSide: Bool
        public let isBodyweight: Bool
    }

    public struct ExerciseSnapshot: Codable, Sendable {
        public let name: String
        public let muscleGroup: TrainMuscleGroup
        public let isTimed: Bool
        public let sets: [SetSnapshot]
    }

    public let title: String
    public let elapsedSec: Int
    public let sessionRPE: Int?
    public let painNote: String
    public let exercises: [ExerciseSnapshot]
}

/// One exercise block in the logger.
struct TrainLoggerExerciseBlock: View {
    @Binding var exercise: TrainLoggedExercise
    var ownedWeightsKg: [Double] = []
    var onSetDone: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(exercise.exerciseName).font(.headline)
            ForEach($exercise.sets) { $set in
                TrainLoggerSetRow(
                    set: $set, ownedWeightsKg: ownedWeightsKg,
                    isTimed: exercise.isTimed,
                    onSetDone: onSetDone)
            }
        }
        .padding()
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

/// One set row: weight stepper (rack-snapped), target vs actual reps, clean
/// ✓ Done checkmark. Incomplete Done sets are flagged, not progressed.
struct TrainLoggerSetRow: View {
    @Binding var set: TrainLoggedSet
    var ownedWeightsKg: [Double] = []
    var isTimed: Bool = false
    var onSetDone: () -> Void = {}

    private var weightIndex: Int? {
        guard let weight = set.weightKg else { return nil }
        return ownedWeightsKg.firstIndex(of: weight)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                // Clean ✓ set checkmark.
                Button {
                    set.isDone.toggle()
                    if set.isDone { onSetDone() }
                } label: {
                    Image(systemName: set.isDone ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(set.isDone ? TrainFuelStyle.accent : .secondary)
                }
                .buttonStyle(.plain)

                Text("Set \(set.setNumber)").font(.subheadline).bold()

                Spacer()

                // Weight, snapped to the rack. Stepper moves one owned weight.
                if !ownedWeightsKg.isEmpty {
                    HStack(spacing: 4) {
                        Button("−") {
                            if let index = weightIndex, index > 0 {
                                set.weightKg = ownedWeightsKg[index - 1]
                            }
                        }
                        .disabled(weightIndex == nil || weightIndex == 0)
                        Text(set.weightKg.map { String(format: "%.0f kg", $0) } ?? "—")
                            .font(.subheadline).frame(minWidth: 52)
                        Button("+") {
                            if let index = weightIndex, index < ownedWeightsKg.count - 1 {
                                set.weightKg = ownedWeightsKg[index + 1]
                            } else if weightIndex == nil {
                                set.weightKg = ownedWeightsKg.first
                            }
                        }
                        .disabled(weightIndex == ownedWeightsKg.count - 1)
                    }
                    .buttonStyle(.bordered)
                }

                // Actual reps vs the coach's target.
                HStack(spacing: 4) {
                    Button("−") { set.actualReps = max(0, (set.actualReps ?? 0) - 1) }
                    Text("\(set.actualReps ?? 0)").font(.subheadline).frame(minWidth: 24)
                    Button("+") { set.actualReps = (set.actualReps ?? 0) + 1 }
                }
                .buttonStyle(.bordered)
            }
            HStack {
                Text("Target \(set.targetRepsLower)–\(set.targetRepsUpper) reps")
                    .font(.caption).foregroundStyle(.secondary)
                if let weight = set.weightKg,
                   TrainRackSnapper.isTopOfRack(weight, owned: ownedWeightsKg) {
                    Text("Top of your rack — progress with reps / tempo instead")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if set.isIncomplete {
                    Text("Incomplete — repeats next time")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// Sticky rest-timer bar pinned to the bottom of the logger.
struct TrainRestTimerBar: View {
    let remainingSec: Int?
    @Binding var selectedDurationSec: Int
    var onReset: () -> Void = {}

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "timer")
            if let remaining = remainingSec {
                Text("Rest \(TrainFuelFormat.duration(seconds: remaining))")
                    .font(.headline.monospacedDigit())
            } else {
                Text("Rest timer").font(.headline)
            }
            Spacer()
            Picker("Rest", selection: $selectedDurationSec) {
                Text("60s").tag(60)
                Text("90s").tag(90)
                Text("2 min").tag(120)
            }
            .pickerStyle(.segmented)
            .frame(width: 170)
            Button("Reset", action: onReset).buttonStyle(.bordered)
        }
        .padding()
        .background(.ultraThinMaterial)
    }
}
