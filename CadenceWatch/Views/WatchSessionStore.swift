// WatchSessionStore.swift
//
// Watch-side store: the single ObservableObject the watch UI reads and
// writes. It holds:
//  - the current session snapshot (from the phone),
//  - the set log being built (draft reps / weight / RPE for the selected
//    exercise),
//  - the rest-timer state.
//
// It handles incoming phone messages (session snapshot, timer state,
// session ended) and sends outgoing logs (set logged, rest started /
// finished) through WatchSessionManager as they happen.
//
// REST TIMER DESIGN (the decision that matters most in this file):
// The timer is driven by an ABSOLUTE END DATE (`RestTimerState.endsAt`),
// never by a ticking counter. A 1-second tick only recomputes
// `remaining = endsAt - now` for display. That is what makes the timer
// survive the watch going to sleep: when the watch wakes, the remaining
// time is recomputed from the same end date instead of having lost ticks.
// The end date, the set state, and the snapshot are persisted to
// UserDefaults on the watch on every change and restored on launch and on
// foreground, so a killed or slept app resumes the same rest instead of
// silently dropping it or restarting it.
// A new rest ALWAYS resets: starting a rest unconditionally overwrites
// any existing end date (a rest timer must always reset — a stale
// countdown from a previous set is never carried over).

import Combine
import Foundation
import WatchKit

@MainActor
final class WatchSessionStore: ObservableObject {

    // MARK: - Published state (read by the views)

    /// Current session snapshot from the phone. `nil` = no active session.
    @Published private(set) var snapshot: WatchMessage.SessionSnapshot?
    /// Id of the exercise the set-logging view is showing.
    @Published var selectedExerciseId: String?
    /// Draft reps for the set being built. Defaults to the target minimum.
    @Published var draftReps: Int = 0
    /// Draft weight for the set being built, already snapped to owned
    /// equipment. `nil` for bodyweight exercises.
    @Published var draftWeightKg: Double?
    /// Draft RPE (1...10) for the set being built. `nil` = not entered.
    @Published var draftRPE: Int?
    /// Current rest state. `nil` = no rest running.
    @Published private(set) var restState: WatchMessage.RestTimerState?
    /// Seconds remaining on the rest timer, recomputed from `endsAt`.
    /// 0 when no rest is running.
    @Published private(set) var restRemainingSeconds: Int = 0
    /// Last transport / sync problem, for honest UI. `nil` when clear.
    @Published private(set) var lastSyncError: String?

    // MARK: - Private state

    let manager: WatchSessionManager
    private var timerCancellable: AnyCancellable?

    private let snapshotDefaultsKey = "cadence.watch.snapshot.v1"
    private let restStateDefaultsKey = "cadence.watch.restState.v1"
    private let selectedExerciseDefaultsKey = "cadence.watch.selectedExerciseId.v1"

    // MARK: - Lifecycle

    init(manager: WatchSessionManager = WatchSessionManager()) {
        self.manager = manager
        manager.delegate = self
        restorePersistedState()
        manager.activate()
        // Do not send `requestSession` here: the session is not active yet,
        // and a transfer sent before activation goes nowhere. The request
        // goes out on the reachability callback (which fires on activation)
        // and again on every foreground via `restoreOnForeground()`.
        startTicker()
    }

    // MARK: - Session handling

    /// Ask the phone for the current session snapshot.
    func requestSession() {
        manager.send(.requestSession)
    }

    /// The exercise the UI should treat as current: the selected one if the
    /// user picked one, otherwise the snapshot's current exercise.
    var currentExercise: WatchMessage.WatchExercise? {
        guard let snapshot else { return nil }
        if let selectedExerciseId,
           let exercise = snapshot.exercises.first(where: { $0.id == selectedExerciseId }) {
            return exercise
        }
        guard snapshot.exercises.indices.contains(snapshot.currentExerciseIndex) else {
            return snapshot.exercises.first
        }
        return snapshot.exercises[snapshot.currentExerciseIndex]
    }

    /// Select an exercise for logging and reset the draft to its targets.
    func selectExercise(id: String) {
        selectedExerciseId = id
        UserDefaults.standard.set(id, forKey: selectedExerciseDefaultsKey)
        resetDraft(for: id)
    }

    /// Reset the draft values for an exercise: reps to the target minimum,
    /// weight to the target weight snapped to owned equipment, RPE unset.
    func resetDraft(for exerciseId: String) {
        guard let exercise = snapshot?.exercises.first(where: { $0.id == exerciseId }) else {
            draftReps = 0
            draftWeightKg = nil
            draftRPE = nil
            return
        }
        draftReps = exercise.targetRepsMin
        draftWeightKg = snappedWeight(exercise.targetWeightKg, ownedWeights: ownedWeights(for: exercise))
        draftRPE = nil
    }

    // MARK: - Weight snapping (owned equipment only)

    /// Weights the watch may offer for an exercise: the exercise's own
    /// owned-weight list, falling back to the session rack. Ascending.
    func ownedWeights(for exercise: WatchMessage.WatchExercise) -> [Double] {
        if !exercise.ownedWeightsKg.isEmpty { return exercise.ownedWeightsKg.sorted() }
        return (snapshot?.ownedWeightsKg ?? []).sorted()
    }

    /// Snap a weight to the nearest owned weight. Returns `nil` when there
    /// is no owned-weight list (bodyweight) or the input is `nil`. The watch
    /// never suggests or logs a weight the user does not own.
    func snappedWeight(_ weight: Double?, ownedWeights: [Double]) -> Double? {
        guard let weight, !ownedWeights.isEmpty else { return nil }
        return ownedWeights.min(by: { abs($0 - weight) < abs($1 - weight) })
    }

    /// Step the draft weight up or down through the owned-weight list.
    /// At the top of the rack the weight stays put: the phone's rule is
    /// "top of your rack — progress with reps / tempo instead".
    func stepWeight(up: Bool) {
        guard let exercise = currentExercise else { return }
        let owned = ownedWeights(for: exercise)
        guard !owned.isEmpty else { return }
        let current = draftWeightKg ?? owned.first!
        if up {
            draftWeightKg = owned.first(where: { $0 > current }) ?? owned.last
        } else {
            draftWeightKg = owned.last(where: { $0 < current }) ?? owned.first
        }
    }

    func stepReps(by delta: Int) {
        draftReps = max(0, draftReps + delta)
    }

    func stepRPE(by delta: Int) {
        let current = draftRPE ?? 7
        draftRPE = min(10, max(1, current + delta))
    }

    // MARK: - Completing a set

    /// Complete the current set: build the log, send it to the phone, update
    /// the local snapshot (completed count + current position), then start
    /// the rest timer. The rest timer ALWAYS resets here — any previous
    /// rest is overwritten unconditionally.
    func completeCurrentSet() {
        guard var snapshot, let exercise = currentExercise else { return }
        let setNumber = exercise.completedSets + 1
        let log = WatchMessage.SetLog(
            logId: UUID(),
            sessionId: snapshot.sessionId,
            exerciseId: exercise.id,
            setNumber: setNumber,
            weightKg: exercise.isBodyweight ? nil : snappedWeight(draftWeightKg, ownedWeights: ownedWeights(for: exercise)),
            reps: exercise.isBodyweight && draftReps == 0 ? nil : draftReps,
            durationSeconds: nil,
            rpe: draftRPE,
            isDone: true,
            loggedAt: Date()
        )
        manager.send(.setLogged(log))

        // Advance the local snapshot so the UI moves on immediately, even
        // before the phone confirms. The phone remains the source of truth
        // and will re-push its own snapshot on the next change.
        if let index = snapshot.exercises.firstIndex(where: { $0.id == exercise.id }) {
            snapshot.exercises[index].completedSets = setNumber
            if setNumber >= exercise.targetSets, index + 1 < snapshot.exercises.count {
                snapshot.currentExerciseIndex = index + 1
                snapshot.currentSetIndex = 1
            } else {
                snapshot.currentExerciseIndex = index
                snapshot.currentSetIndex = setNumber + 1
            }
        }
        self.snapshot = snapshot
        persistSnapshot()

        // Reset the draft for the next set of the (possibly next) exercise.
        if let next = currentExercise {
            selectedExerciseId = next.id
            resetDraft(for: next.id)
        }

        startRest(sessionId: snapshot.sessionId, exerciseId: exercise.id, setNumber: setNumber)
    }

    // MARK: - Rest timer

    /// Start (or restart) the rest timer. ALWAYS resets: any existing rest
    /// state is overwritten, never extended or carried over.
    func startRest(sessionId: UUID, exerciseId: String?, setNumber: Int?) {
        let duration = snapshot?.defaultRestSeconds ?? 90
        let now = Date()
        let state = WatchMessage.RestTimerState(
            sessionId: sessionId,
            exerciseId: exerciseId,
            setNumber: setNumber,
            startedAt: now,
            endsAt: now.addingTimeInterval(TimeInterval(duration)),
            durationSeconds: duration,
            isActive: true
        )
        restState = state
        restRemainingSeconds = duration
        persistRestState()
        manager.send(.restStarted(state))
        manager.send(.restTimerState(state))
    }

    /// End the rest early (Skip / End rest button). Sends `restFinished`
    /// so the phone mirrors the same state.
    func skipRest() {
        guard var state = restState else { return }
        state.isActive = false
        manager.send(.restFinished(state))
        clearRest()
    }

    /// Called when the countdown reaches zero: haptic, notify the phone,
    /// clear the state. Never restarts itself.
    private func finishRestNaturally() {
        guard var state = restState else { return }
        state.isActive = false
        WKInterfaceDevice.current().play(.success)
        manager.send(.restFinished(state))
        clearRest()
    }

    private func clearRest() {
        restState = nil
        restRemainingSeconds = 0
        persistRestState()
    }

    /// Recompute the countdown from the persisted end date. Called on
    /// launch and on foreground: this is what makes the timer survive
    /// sleep — the remaining time is derived, not counted down from memory.
    /// If the end date already passed while asleep, the rest finishes now
    /// (haptic + notify) instead of showing a stale countdown.
    func restoreOnForeground() {
        guard let state = restState else { return }
        let remaining = Int(ceil(state.endsAt.timeIntervalSinceNow))
        if remaining <= 0 {
            finishRestNaturally()
        } else {
            restRemainingSeconds = remaining
        }
        requestSession()
    }

    // MARK: - Ticker (display only)

    /// Ticks once a second to recompute `restRemainingSeconds` from the end
    /// date. The tick never owns the timer: the end date does.
    private func startTicker() {
        timerCancellable = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.tick()
                }
            }
    }

    /// One display tick: recompute remaining from the end date, and finish
    /// the rest (haptic + notify) the moment the end date passes.
    private func tick() {
        guard let state = restState else { return }
        let remaining = Int(ceil(state.endsAt.timeIntervalSinceNow))
        if remaining <= 0 {
            finishRestNaturally()
        } else {
            restRemainingSeconds = remaining
        }
    }

    // MARK: - Persistence (watch UserDefaults)

    private func persistSnapshot() {
        guard let snapshot else {
            UserDefaults.standard.removeObject(forKey: snapshotDefaultsKey)
            return
        }
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: snapshotDefaultsKey)
        }
    }

    private func persistRestState() {
        guard let restState else {
            UserDefaults.standard.removeObject(forKey: restStateDefaultsKey)
            return
        }
        if let data = try? JSONEncoder().encode(restState) {
            UserDefaults.standard.set(data, forKey: restStateDefaultsKey)
        }
    }

    private func restorePersistedState() {
        let decoder = JSONDecoder()
        if let data = UserDefaults.standard.data(forKey: snapshotDefaultsKey),
           let snapshot = try? decoder.decode(WatchMessage.SessionSnapshot.self, from: data) {
            self.snapshot = snapshot
        }
        if let data = UserDefaults.standard.data(forKey: restStateDefaultsKey),
           let state = try? decoder.decode(WatchMessage.RestTimerState.self, from: data),
           state.isActive {
            // Restore the end date, not a counter: the remaining time is
            // recomputed from `endsAt` on the next tick / foreground.
            restState = state
            restRemainingSeconds = max(0, Int(ceil(state.endsAt.timeIntervalSinceNow)))
        }
        selectedExerciseId = UserDefaults.standard.string(forKey: selectedExerciseDefaultsKey)
        if let id = selectedExerciseId {
            resetDraft(for: id)
        } else if let exercise = currentExercise {
            selectedExerciseId = exercise.id
            resetDraft(for: exercise.id)
        }
    }
}

// MARK: - WatchSessionManagerDelegate (phone -> watch)

extension WatchSessionStore: WatchSessionManagerDelegate {

    func watchSessionManager(_ manager: WatchSessionManager, didReceive message: WatchMessage) {
        switch message {
        case .sessionSnapshot(let snapshot):
            self.snapshot = snapshot
            persistSnapshot()
            // Follow the phone's current position; keep the user's manual
            // selection only if that exercise is still in the session.
            if let selectedExerciseId,
               !snapshot.exercises.contains(where: { $0.id == selectedExerciseId }) {
                self.selectedExerciseId = nil
            }
            if selectedExerciseId == nil, let exercise = currentExercise {
                selectedExerciseId = exercise.id
                resetDraft(for: exercise.id)
            }

        case .restTimerState(let state), .restStarted(let state):
            // Adopt the phone's timer state when it is newer than ours
            // (later end date wins); never let a stale state overwrite a
            // live rest the user just started on the watch.
            if let current = restState, current.endsAt > state.endsAt, current.isActive {
                break
            }
            restState = state.isActive ? state : nil
            restRemainingSeconds = state.isActive ? max(0, Int(ceil(state.endsAt.timeIntervalSinceNow))) : 0
            persistRestState()

        case .restFinished(let state):
            if restState?.sessionId == state.sessionId {
                clearRest()
            }

        case .sessionEnded(let ended):
            if snapshot?.sessionId == ended.sessionId {
                snapshot = nil
                persistSnapshot()
                clearRest()
                selectedExerciseId = nil
            }

        case .setLogged, .requestSession:
            // The watch never takes set logs from the phone in this
            // prototype, and it never answers a session request.
            // Ignored deliberately, not an error.
            break
        }
    }

    func watchSessionManagerReachabilityDidChange(_ manager: WatchSessionManager, isReachable: Bool) {
        lastSyncError = nil
        if isReachable {
            requestSession()
        }
    }
}
