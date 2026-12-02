// WatchMessage.swift
//
// Shared message contract between the Cadence iPhone app and the Cadence
// watchOS companion (prototype). This file is compiled into BOTH targets, so
// it must not import SwiftUI, WatchKit, or any phone-only / watch-only API.
// Only Foundation types are used here.
//
// Scope (prototype): recording strength sets and mirroring rest-timer state.
// Nothing else travels over WatchConnectivity in this prototype: no coaching,
// no charts, no plan editing, no full-app sync.
//
// Versioning:
// - Every encoded message carries `version` (currently 1). Receivers reject
//   (and ignore) messages whose version is newer than the one they
//   understand, instead of crashing or misreading them.
// - To evolve the contract, bump `currentVersion`, add a new case or an
//   optional field, and keep every existing case decodable. Never remove or
//   renumber an existing case without bumping the version, and never reuse a
//   `Kind` raw value for a different payload.
// - Payloads are kept small on purpose: identifiers, counts, and the values
//   of one set. No history, no full plans, no media.

import Foundation

/// The single message type exchanged over WatchConnectivity.
///
/// Encoded as `{ "version": Int, "kind": String, "payload": ... }`.
/// `requestSession` carries no payload.
enum WatchMessage: Codable, Equatable {

    // MARK: - Version

    /// Current contract version. Bump when the shape of any case changes.
    static let currentVersion = 1

    // MARK: - Cases

    /// Phone -> watch. The current strength session, as the phone sees it.
    /// Sent when a session starts or changes, and in reply to `requestSession`.
    case sessionSnapshot(SessionSnapshot)

    /// Watch -> phone. One set the user logged on the watch.
    /// `SetLog.logId` is the dedupe key: the phone must never apply the same
    /// `logId` twice, even if the message arrives twice (see
    /// WatchSessionManager).
    case setLogged(SetLog)

    /// Watch -> phone. A rest timer started on the watch (a set was marked Done).
    case restStarted(RestTimerState)

    /// Watch -> phone. A rest timer finished on the watch (counted down to
    /// zero, or the user tapped Skip / End rest).
    case restFinished(RestTimerState)

    /// Watch -> phone. The watch has no usable snapshot and asks the phone
    /// for the current session. The phone answers with `sessionSnapshot` if
    /// a session is active; if none is active it answers with nothing, and
    /// the watch keeps its honest empty state.
    case requestSession

    /// Phone -> watch (and watch -> phone). The current rest-timer state, so
    /// either side can mirror what the other is showing.
    case restTimerState(RestTimerState)

    /// Phone -> watch. The session ended on the phone; the watch clears its
    /// snapshot and any running rest timer for that session.
    case sessionEnded(SessionEnded)

    // MARK: - Payload types

    /// One exercise inside a session snapshot.
    struct WatchExercise: Codable, Equatable {
        /// Matches the phone's exercise identifier (see `SessionExercise`).
        var id: String
        var name: String
        var targetSets: Int
        /// Target rep range the coach set for this exercise.
        var targetRepsMin: Int
        var targetRepsMax: Int
        /// Suggested weight for the next set, already snapped to equipment
        /// the user owns. `nil` for bodyweight exercises.
        var targetWeightKg: Double?
        /// Sets already completed in this session (drives the highlight and
        /// the next set number).
        var completedSets: Int
        /// True when no weight applies (e.g. planks, dead bugs).
        var isBodyweight: Bool
        /// Weights the user owns that apply to this exercise, ascending.
        /// Empty for bodyweight exercises. The watch snaps every logged
        /// weight to this list; it never invents a weight.
        var ownedWeightsKg: [Double]
    }

    /// The current strength session, as sent by the phone.
    struct SessionSnapshot: Codable, Equatable {
        /// Matches the phone's session identifier (see `StrengthSession`).
        var sessionId: UUID
        var title: String
        var startedAt: Date
        var exercises: [WatchExercise]
        /// The user's full owned-weight rack, ascending. Used as the
        /// fallback snap list when an exercise has no per-exercise list.
        var ownedWeightsKg: [Double]
        /// Rest duration in seconds the phone configured for this session
        /// (default rest between sets is 90 seconds to 2 minutes).
        var defaultRestSeconds: Int
        /// Index of the exercise the user is currently on.
        var currentExerciseIndex: Int
        /// Set number (1-based) the user is currently on within that exercise.
        var currentSetIndex: Int
    }

    /// One set logged on the watch.
    struct SetLog: Codable, Equatable {
        /// Per-set UUID, generated on the watch when the set is completed.
        /// This is the dedupe key: a set with this id must be applied once.
        var logId: UUID
        var sessionId: UUID
        /// Matches the phone's exercise identifier (see `SessionExercise`).
        var exerciseId: String
        /// 1-based set number within the exercise.
        var setNumber: Int
        /// Logged weight, already snapped to owned equipment. `nil` for
        /// bodyweight exercises.
        var weightKg: Double?
        /// Logged reps. `nil` for timed holds (use `durationSeconds`).
        var reps: Int?
        /// Logged hold duration in seconds (e.g. planks). `nil` otherwise.
        var durationSeconds: Int?
        /// Logged session/set RPE, 1...10. `nil` when the user did not enter one.
        var rpe: Int?
        /// True when the set was completed (the checkmark). Incomplete sets
        /// are not sent as `setLogged`; the phone flags and repeats them
        /// instead of progressing them.
        var isDone: Bool
        var loggedAt: Date
    }

    /// Rest-timer state. The timer is driven by `endsAt` (an absolute date),
    /// never by a ticking counter — see RestTimerView / WatchSessionStore.
    struct RestTimerState: Codable, Equatable {
        var sessionId: UUID
        var exerciseId: String?
        /// 1-based set number that triggered this rest, if any.
        var setNumber: Int?
        var startedAt: Date
        var endsAt: Date
        var durationSeconds: Int
        var isActive: Bool
    }

    /// A session ended on the phone.
    struct SessionEnded: Codable, Equatable {
        var sessionId: UUID
        var endedAt: Date
    }

    // MARK: - Codable (discriminated by `kind`)

    private enum Kind: String, Codable {
        case sessionSnapshot
        case setLogged
        case restStarted
        case restFinished
        case requestSession
        case restTimerState
        case sessionEnded
    }

    private enum CodingKeys: String, CodingKey {
        case version
        case kind
        case payload
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decode(Int.self, forKey: .version)
        // Forward compatibility: a newer contract version is rejected here;
        // the receiver (WatchSessionManager) drops it instead of crashing.
        guard version <= Self.currentVersion else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Unsupported WatchMessage version \(version); this build understands up to \(Self.currentVersion)."
                )
            )
        }
        switch try container.decode(Kind.self, forKey: .kind) {
        case .sessionSnapshot:
            self = .sessionSnapshot(try container.decode(SessionSnapshot.self, forKey: .payload))
        case .setLogged:
            self = .setLogged(try container.decode(SetLog.self, forKey: .payload))
        case .restStarted:
            self = .restStarted(try container.decode(RestTimerState.self, forKey: .payload))
        case .restFinished:
            self = .restFinished(try container.decode(RestTimerState.self, forKey: .payload))
        case .requestSession:
            self = .requestSession
        case .restTimerState:
            self = .restTimerState(try container.decode(RestTimerState.self, forKey: .payload))
        case .sessionEnded:
            self = .sessionEnded(try container.decode(SessionEnded.self, forKey: .payload))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.currentVersion, forKey: .version)
        switch self {
        case .sessionSnapshot(let value):
            try container.encode(Kind.sessionSnapshot, forKey: .kind)
            try container.encode(value, forKey: .payload)
        case .setLogged(let value):
            try container.encode(Kind.setLogged, forKey: .kind)
            try container.encode(value, forKey: .payload)
        case .restStarted(let value):
            try container.encode(Kind.restStarted, forKey: .kind)
            try container.encode(value, forKey: .payload)
        case .restFinished(let value):
            try container.encode(Kind.restFinished, forKey: .kind)
            try container.encode(value, forKey: .payload)
        case .requestSession:
            try container.encode(Kind.requestSession, forKey: .kind)
        case .restTimerState(let value):
            try container.encode(Kind.restTimerState, forKey: .kind)
            try container.encode(value, forKey: .payload)
        case .sessionEnded(let value):
            try container.encode(Kind.sessionEnded, forKey: .kind)
            try container.encode(value, forKey: .payload)
        }
    }
}
