// PhoneWatchBridge.swift
//
// Phone-side bridge between the Cadence iOS app and the watchOS companion
// (prototype). The iOS app's AppStore (or equivalent app-level store) owns
// one `PhoneWatchBridge` and adopts `WatchSetLogReceiver`.
//
// How it fits together:
// - The bridge owns a `WatchSessionManager` and acts as its delegate.
// - Set logs arriving from the watch are handed to `setLogReceiver`, which
//   writes them into the phone's strength store. The bridge never touches
//   the store directly and never redefines the phone's model types: it
//   refers to them only by name in these docs (`StrengthSession`,
//   `SessionExercise`, `SetEntry`). The phone implements
//   `WatchSetLogReceiver` by mapping a decoded `WatchMessage.SetLog` onto a
//   `SetEntry` in the matching `SessionExercise` of the matching
//   `StrengthSession`, deduped on `SetLog.logId` (the bridge also dedupes
//   on receipt, so a set is never double-logged even if it arrives twice).
// - When a strength session starts or changes on the phone, the app calls
//   `pushSessionSnapshot(_:)` (or `pushCurrentSessionSnapshot()`); the
//   bridge sends the snapshot interactively and also as application
//   context, so the watch has the latest snapshot even if it was asleep.
// - Rest-timer state is mirrored both ways through `latestRestTimerState`:
//   the watch starts/finishes the timer, the phone observes it here and
//   can show the same countdown; the phone can also push its own timer
//   state with `pushRestTimerState(_:)`.
// - When the watch asks for the current session (`requestSession`), the
//   bridge answers from `currentSnapshotProvider` if one is set and a
//   session is active. If no session is active it answers with nothing —
//   the watch then keeps its honest empty state ("No active session —
//   start one on your phone") instead of receiving invented data.
//
// Prototype limits: the bridge does not resolve conflicts (see
// WatchSessionManager — UUID dedupe only), does not start a session from
// the watch, and does not sync history. The watch is a logger for the
// session the phone started.

import Combine
import Foundation

/// Implemented by the phone app's store (e.g. the AppStore). Receives one
/// decoded set log at a time and writes it into the phone's strength store.
///
/// The implementer maps the log onto its own types:
/// - `log.sessionId` -> the `StrengthSession` being logged,
/// - `log.exerciseId` -> the matching `SessionExercise`,
/// - `log` itself -> a `SetEntry` (`setNumber`, `weightKg`, `reps`,
///   `durationSeconds`, `isDone`).
/// The implementer must dedupe on `log.logId` (ignore a log whose id it has
/// already applied) as a second line of defence behind the manager's
/// receive-side dedupe. RPE (`log.rpe`) is recorded on the set where the
/// phone's model supports it; a missing RPE is stored as missing, never
/// as a guessed value.
protocol WatchSetLogReceiver: AnyObject {
    func receiveWatchSetLog(_ log: WatchMessage.SetLog)
}

final class PhoneWatchBridge: ObservableObject {

    // MARK: - Published state (for phone UI)

    /// The most recent rest-timer state received from the watch (or pushed
    /// by the phone). `nil` when no rest is running or known.
    @Published private(set) var latestRestTimerState: WatchMessage.RestTimerState?
    /// The most recent set log received from the watch, for UI feedback.
    @Published private(set) var lastReceivedSetLog: WatchMessage.SetLog?
    /// True when the watch is currently reachable.
    @Published private(set) var isWatchReachable: Bool = false

    // MARK: - Dependencies

    /// The transport. Owned here so the app only has to hold the bridge.
    let manager: WatchSessionManager

    /// The phone store that applies incoming set logs. Weak: the store owns
    /// the bridge, never the other way around.
    weak var setLogReceiver: WatchSetLogReceiver?

    /// Supplies the current session snapshot on demand (called when the
    /// watch sends `requestSession`). Returns `nil` when no strength
    /// session is active. The app sets this to a closure that builds a
    /// `WatchMessage.SessionSnapshot` from the active `StrengthSession`
    /// (title, exercises with target sets/reps/weight snapped to owned
    /// equipment, current set index, default rest duration).
    ///
    /// Main-actor closure: the phone store reads its model context on
    /// the main actor, so the bridge hops there before calling it.
    var currentSnapshotProvider: (@MainActor () -> WatchMessage.SessionSnapshot?)?

    // MARK: - Lifecycle

    init(manager: WatchSessionManager = WatchSessionManager(), setLogReceiver: WatchSetLogReceiver? = nil) {
        self.manager = manager
        self.setLogReceiver = setLogReceiver
        manager.delegate = self
    }

    /// Activate WatchConnectivity. Call once, on app launch.
    func activate() {
        manager.activate()
    }

    // MARK: - Phone -> watch

    /// Push a session snapshot to the watch: interactively when reachable,
    /// and as application context so the watch picks it up even if asleep.
    /// Call when a strength session starts, when its exercises / targets /
    /// current set change, and when the session ends (follow with
    /// `endSession(sessionId:)` instead for the ended case).
    func pushSessionSnapshot(_ snapshot: WatchMessage.SessionSnapshot) {
        manager.send(.sessionSnapshot(snapshot))
        manager.updateSessionSnapshot(snapshot)
    }

    /// Build the current snapshot via `currentSnapshotProvider` and push it.
    /// Fire-and-forget: the provider reads the phone store on the main
    /// actor, so this hops there first. Nothing is pushed when there is
    /// no active session — the watch keeps its honest empty state.
    func pushCurrentSessionSnapshot() {
        Task { @MainActor [weak self] in
            guard let self, let snapshot = self.currentSnapshotProvider?() else { return }
            self.pushSessionSnapshot(snapshot)
        }
    }

    /// Tell the watch the session ended so it clears its snapshot and any
    /// running rest timer for that session.
    func endSession(sessionId: UUID) {
        manager.send(.sessionEnded(WatchMessage.SessionEnded(sessionId: sessionId, endedAt: Date())))
        latestRestTimerState = nil
    }

    /// Mirror the phone's rest-timer state to the watch (e.g. a set marked
    /// Done on the phone should show the same countdown on the watch).
    func pushRestTimerState(_ state: WatchMessage.RestTimerState) {
        latestRestTimerState = state
        manager.send(.restTimerState(state))
    }

    /// Clear the mirrored rest-timer state on both sides (rest finished or
    /// skipped on the phone).
    func clearRestTimerState(_ state: WatchMessage.RestTimerState) {
        latestRestTimerState = nil
        manager.send(.restFinished(state))
    }
}

// MARK: - WatchSessionManagerDelegate (watch -> phone)

extension PhoneWatchBridge: WatchSessionManagerDelegate {

    func watchSessionManager(_ manager: WatchSessionManager, didReceive message: WatchMessage) {
        switch message {
        case .setLogged(let log):
            // Dedupe already applied by the manager; the receiver dedupes
            // again on logId as a second line of defence. The receiver is
            // the phone store (main actor), so hop there to apply it.
            lastReceivedSetLog = log
            Task { @MainActor [weak self] in
                self?.setLogReceiver?.receiveWatchSetLog(log)
            }

        case .restStarted(let state), .restTimerState(let state):
            latestRestTimerState = state

        case .restFinished:
            latestRestTimerState = nil

        case .requestSession:
            // Answer only if a session is actually active. Silence is the
            // honest answer when there is none: the watch keeps its empty
            // state instead of receiving invented data.
            pushCurrentSessionSnapshot()

        case .sessionSnapshot, .sessionEnded:
            // The phone does not take session snapshots from the watch in
            // this prototype: the phone is the source of truth for sessions.
            // Ignored deliberately, not an error.
            break
        }
    }

    func watchSessionManagerReachabilityDidChange(_ manager: WatchSessionManager, isReachable: Bool) {
        isWatchReachable = isReachable
        if isReachable {
            // The watch may have come back with no snapshot (e.g. it
            // relaunched). Re-push the current session if one is active.
            _ = pushCurrentSessionSnapshot()
        }
    }
}
