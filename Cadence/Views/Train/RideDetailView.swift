// RideDetailView.swift
//
// Tap-to-detail for one ride: stats, the ride's own RPE / readiness /
// fueling notes, and — only for manually-added .fit rides — the
// "Sync to intervals" button.
//
// Rules enforced here:
// - The .fit file is the source of truth. Power, HR and cadence come from
//   the stored .fit record stream only. A ride with no stored .fit says so
//   plainly and substitutes nothing; a file with no power stream is never
//   read off HR.
// - "Sync to intervals" appears ONLY on manually-added .fit rides, never
//   auto-pushes, and the timestamp is fixed first (Zwift 2094 bug). The
//   coordinator confirms back with the resulting activity ID; this view
//   shows that confirmation when it arrives via `syncConfirmation`.

import SwiftUI

struct RideDetailView: View {
    let row: TrainRideRowData
    /// The intervals.icu activity ID returned after a successful manual push,
    /// e.g. "i209544481". Nil until the user taps Sync and it confirms back.
    var syncConfirmation: String? = nil
    var onDelete: () -> Void = {}
    var onSyncToIntervals: () -> Void = {}

    @State private var showingDeleteConfirm = false
    @State private var showingSyncConfirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.title).font(.title2).bold()
                    Text(TrainFuelFormat.shortDateTime(row.date))
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text(row.syncStatus)
                        .font(.caption)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.gray.opacity(0.2))
                        .clipShape(Capsule())
                }

                if row.timestampFixed {
                    Label("Zwift timestamp fixed on import — the file's local timestamp decoded to a future year and was corrected to the ride's real end time.",
                          systemImage: "wrench.and.screwdriver")
                        .font(.caption).foregroundStyle(.secondary)
                }

                // Stats. Missing power is shown as missing, never zero-filled.
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    TrainDetailStat(label: "Duration", value: row.durationSec.map(TrainFuelFormat.duration(seconds:)) ?? "—")
                    TrainDetailStat(label: "Distance", value: row.distanceKm.map { TrainFuelFormat.distance(kilometres: $0, useMetric: false) } ?? "—")
                    TrainDetailStat(label: "Normalized power", value: row.normalizedPowerW.map { "\($0) W" } ?? "No power data")
                    TrainDetailStat(label: "Average power", value: row.avgPowerW.map { "\($0) W" } ?? "No power data")
                    TrainDetailStat(label: "Average HR", value: row.avgHRBpm.map { "\($0) bpm" } ?? "—")
                    TrainDetailStat(label: "Load", value: row.loadTSS.map { String(format: "%.0f", $0) } ?? "—")
                }

                if !row.hasFitFile {
                    Text("No .fit file stored for this ride, so power, HR and cadence are not available from a file stream.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }

                // The ride's own logged context, when the underlying Ride has it.
                if let ride = row.ride {
                    if let rpe = ride.rpe {
                        TrainDetailRow(label: "RPE", value: "\(rpe) / 10")
                    }
                    if let note = ride.readinessNote, !note.isEmpty {
                        TrainDetailRow(label: "Pre-ride readiness", value: note)
                    }
                }

                // Manual push — ONLY on manually-added .fit rides.
                if row.isManualFitRide {
                    VStack(alignment: .leading, spacing: 8) {
                        Button("Sync to intervals") { showingSyncConfirm = true }
                            .buttonStyle(.borderedProminent)
                        Text("Pushes this .fit file to intervals.icu only when you tap here. The timestamp is fixed first if needed.")
                            .font(.caption).foregroundStyle(.secondary)
                        if let syncConfirmation {
                            Label("Synced — activity \(syncConfirmation)", systemImage: "checkmark.circle")
                                .font(.subheadline).foregroundStyle(.green)
                        }
                    }
                    .alert("Sync this ride to intervals.icu?", isPresented: $showingSyncConfirm) {
                        Button("Cancel", role: .cancel) {}
                        Button("Sync") { onSyncToIntervals() }
                    } message: {
                        Text("This uploads the .fit file for this ride only. Nothing else is pushed.")
                    }
                }

                Button("Delete ride", role: .destructive) { showingDeleteConfirm = true }
                    .frame(maxWidth: .infinity)
                    .alert("Delete this ride?", isPresented: $showingDeleteConfirm) {
                        Button("Cancel", role: .cancel) {}
                        Button("Delete", role: .destructive) { onDelete() }
                    } message: {
                        Text("This removes the ride and its stored .fit data from the app.")
                    }
            }
            .padding()
        }
        .navigationTitle("Ride")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct TrainDetailStat: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct TrainDetailRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value)
        }
        .font(.subheadline)
    }
}
