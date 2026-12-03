// TrainView.swift
//
// Train tab root: sub-tabs Cycling | Strength (other sports appear only if
// enabled — the coordinator passes them in; nothing here invents a sport
// section). Train only reads back the plan and logs results — it never
// regenerates or adjusts the plan; that lives on Coach.
//
// Data wiring: the coordinator passes the user's rides, strength sessions,
// equipment and library in, and receives drafts/callbacks back (save, delete,
// sync-to-intervals). Views take plain data so this tab compiles before the
// store's published API lands; AppStore wiring is the coordinator's job.

import SwiftUI

/// One ride row's display data, built from a Ride or from a just-logged
/// manual draft. The .fit file is the source of truth for ride analysis —
/// power, HR and cadence come from the stored .fit stream, never from
/// aggregates. A ride with no stored .fit says so plainly.
///
/// Field seams (one accessor each if the model names differ — spec data
/// model §4.4): Ride.startDate, Ride.sport (the CSV `Type` column on
/// import), Ride.fitData, Ride.source (.fitFile for manually added .fit rides).
struct TrainRideRowData: Identifiable {
    let id: UUID
    /// The underlying Ride, when this row comes from the store. Nil for a
    /// manual draft not yet persisted.
    let ride: Ride?
    /// The underlying strength session, when this row is a strength
    /// session. Nil for rides.
    let session: StrengthSession?
    let kind: TrainHistoryKind
    /// Ride type (the CSV `Type` column on import), read from the model's
    /// `sport` field. Used for the type chips.
    let typeLabel: String
    let date: Date
    let title: String
    let sportLabel: String
    let durationSec: Int?
    let distanceKm: Double?
    let normalizedPowerW: Int?
    let avgPowerW: Int?
    let avgHRBpm: Int?
    let loadTSS: Double?
    /// "Synced", "Not synced", "Manual .fit — not synced", or "No .fit file".
    let syncStatus: String
    /// True only for rides the user manually added via a .fit file — the
    /// ONLY rides that ever show "Sync to intervals".
    let isManualFitRide: Bool
    /// True when the Zwift 2094 local_timestamp fix was applied on import.
    let timestampFixed: Bool
    let hasFitFile: Bool

    init(ride: Ride) {
        self.id = ride.id
        self.ride = ride
        self.session = nil
        self.kind = .ride
        self.typeLabel = ride.sport.rawValue.capitalized
        self.date = ride.startDate
        self.title = ride.title
        self.sportLabel = "Ride"
        self.durationSec = ride.durationSec
        self.distanceKm = ride.distanceKm
        self.normalizedPowerW = ride.normalizedPowerW
        self.avgPowerW = ride.avgPowerW
        self.avgHRBpm = ride.avgHRBpm
        self.loadTSS = ride.loadTSS
        self.hasFitFile = ride.fitData != nil
        self.timestampFixed = ride.timestampFixed
        // Source drives the sync pill and the push rule. Only a manually
        // added .fit ride can ever be pushed, and only by an explicit tap.
        switch ride.source {
        case .fitFile:
            self.isManualFitRide = true
            self.syncStatus = ride.externalActivityId == nil ? "Not synced" : "Synced"
        default:
            self.isManualFitRide = false
            self.syncStatus = ride.externalActivityId == nil ? "Not synced" : "Synced"
        }
    }

    init(draft: TrainManualRideDraft) {
        self.id = draft.id
        self.ride = nil
        self.session = nil
        self.kind = .ride
        self.typeLabel = "Ride"
        self.date = draft.startDate
        self.title = draft.title
        self.sportLabel = "Ride"
        self.durationSec = draft.durationSec
        self.distanceKm = draft.distanceKm
        self.normalizedPowerW = nil
        self.avgPowerW = nil
        self.avgHRBpm = nil
        self.loadTSS = nil
        self.hasFitFile = false
        self.timestampFixed = false
        self.isManualFitRide = false
        self.syncStatus = "Manual entry"
    }

    init(session: StrengthSession) {
        self.id = session.id
        self.ride = nil
        self.session = session
        self.kind = .strength
        self.typeLabel = "Strength"
        self.date = session.date
        self.title = session.title
        self.sportLabel = "Strength"
        self.durationSec = nil
        self.distanceKm = nil
        self.normalizedPowerW = nil
        self.avgPowerW = nil
        self.avgHRBpm = nil
        self.loadTSS = nil
        self.hasFitFile = false
        self.timestampFixed = false
        self.isManualFitRide = false
        self.syncStatus = session.rpe == nil ? "Logged" : "Logged · RPE \(session.rpe!)"
    }
}

/// A manually logged ride, before the store turns it into a Ride.
struct TrainManualRideDraft: Identifiable {
    let id = UUID()
    var title: String
    var startDate: Date
    var durationSec: Int
    var distanceKm: Double?
    var rpe: Int?
    var readinessNote: String
    var fuelingDescription: String
    var fuelingCarbsGrams: Double?
}

enum TrainSubTab: String, CaseIterable {
    case cycling = "Cycling"
    case strength = "Strength"
}

struct TrainView: View {
    var rides: [Ride] = []
    var strengthSessions: [StrengthSession] = []
    var profile: AthleteProfile? = nil
    var equipment: [EquipmentItem] = []
    /// Extra sport sub-tabs, only when the user enabled the sport.
    var extraSports: [String] = []

    var onSaveManualRide: (TrainManualRideDraft) -> Void = { _ in }
    var onSaveFit: (TrainImportedFit) -> Void = { _ in }
    var onDeleteRide: (Ride) -> Void = { _ in }
    var onSyncRideToIntervals: (Ride) -> Void = { _ in }
    var onSaveStrengthSession: (TrainLoggedStrengthDraft) -> Void = { _ in }
    var onDeleteStrengthSession: (StrengthSession) -> Void = { _ in }

    @State private var subTab: TrainSubTab = .cycling
    @State private var manualRideDrafts: [TrainManualRideDraft] = []
    @State private var loggedStrengthDrafts: [TrainLoggedStrengthDraft] = []

    private var rideRows: [TrainRideRowData] {
        rides.map(TrainRideRowData.init) + manualRideDrafts.map(TrainRideRowData.init)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Train", selection: $subTab) {
                    ForEach(TrainSubTab.allCases, id: \.self) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                    // Other sports appear here only when enabled; the
                    // coordinator adds their cases to this picker.
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                switch subTab {
                case .cycling:
                    CyclingHistoryView(
                        rideRows: rideRows,
                        strengthSessions: strengthSessions,
                        profile: profile,
                        onDeleteRide: { row in
                            if let ride = row.ride { onDeleteRide(ride) }
                            else { manualRideDrafts.removeAll { $0.id == row.id } }
                        },
                        onSyncRideToIntervals: { row in
                            if let ride = row.ride { onSyncRideToIntervals(ride) }
                        },
                        onSaveManualRide: { draft in
                            manualRideDrafts.append(draft)
                            onSaveManualRide(draft)
                        },
                        onSaveFit: onSaveFit)
                case .strength:
                    StrengthView(
                        sessions: strengthSessions,
                        loggedDrafts: loggedStrengthDrafts,
                        equipment: equipment,
                        profile: profile,
                        onSaveSession: { draft in
                            loggedStrengthDrafts.append(draft)
                            onSaveStrengthSession(draft)
                        },
                        onDeleteSession: onDeleteStrengthSession)
                }
            }
            .navigationTitle("Train")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}
