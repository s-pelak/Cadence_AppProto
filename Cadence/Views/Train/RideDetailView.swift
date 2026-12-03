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
    /// FTP in watts, for the forensic TSS. Nil → TSS shows as
    /// unavailable, never computed from a guessed FTP.
    var ftpWatts: Int? = nil
    /// Per-exercise progression records by exercise name, for the
    /// strength forensic section. Empty → the section shows the
    /// logged sets without a record direction.
    var strengthRecords: [String: ExerciseProgression] = [:]
    /// The intervals.icu activity ID returned after a successful manual push,
    /// e.g. "i209544481". Nil until the user taps Sync and it confirms back.
    var syncConfirmation: String? = nil
    var onDelete: () -> Void = {}
    var onSyncToIntervals: () -> Void = {}

    @State private var showingDeleteConfirm = false
    @State private var showingSyncConfirm = false
    @State private var forensic: ForensicRideAnalysis? = nil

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
                    // Chain read (v58): inferred from the .fit power
                    // stream, never the title. Unstructured rides show
                    // the reason, not a chain.
                    if let zone = ride.chainZone, let rung = ride.chainRung {
                        TrainDetailRow(label: "Chain", value: "\(zone) \(rung)\(ride.chainSource.map { " · \($0)" } ?? "")")
                    } else if let note = ride.chainNote, !note.isEmpty {
                        TrainDetailRow(label: "Chain", value: note)
                    }
                }

                // Forensic session analysis (Montis (c)): mean-max
                // powers, decoupling, efficiency factor, work + TSS —
                // all from this ride's stored .fit record stream.
                forensicSection

                // Strength forensic detail: the logged workout as
                // logged — sets/reps/weights per exercise (per-side
                // where logged), volume, RPE, and the record
                // direction/next for each exercise.
                strengthForensicSection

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
        .task {
            guard let fitData = row.ride?.fitData else { return }
            if let parsed = try? FitParser.parse(data: fitData) {
                forensic = ForensicAnalysis.analyzeRide(parsed, ftpWatts: ftpWatts)
            }
        }
    }

    /// Forensic section. Only when a .fit was parsed: mean-max 5 s /
    /// 1 min / 5 min / 10 min / 20 min / 60 min, decoupling (Pw:HR
    /// first vs second half, steady rides only), efficiency factor
    /// (NP ÷ avg HR), work (kJ) and TSS. A ride with no stored .fit
    /// shows nothing here — the "No .fit file stored" note above
    /// already says so.
    private var forensicSection: some View {
        Group {
            if let forensic, forensic.hasPowerStream {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Session analysis")
                        .font(.system(size: 17, weight: .semibold))
                    Text("Mean-max power")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                    ForEach(forensic.meanMax, id: \.durationSec) { mm in
                        TrainDetailRow(
                            label: ForensicAnalysis.durationLabel(mm.durationSec),
                            value: mm.watts.map { "\($0) W" } ?? "—")
                    }
                    Text("Decoupling (Pw:HR)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                    if forensic.decoupling.qualifies {
                        TrainDetailRow(
                            label: "First half",
                            value: forensic.decoupling.firstPwHr.map { String(format: "%.2f", $0) } ?? "—")
                        TrainDetailRow(
                            label: "Second half",
                            value: forensic.decoupling.secondPwHr.map { String(format: "%.2f", $0) } ?? "—")
                        TrainDetailRow(
                            label: "Change",
                            value: forensic.decoupling.changePct.map { String(format: "%+.1f%%", $0) } ?? "—")
                    } else {
                        Text(forensic.decoupling.reason)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    TrainDetailRow(
                        label: "Efficiency factor",
                        value: forensic.efficiencyFactor.map { String(format: "%.2f", $0) } ?? "—")
                    TrainDetailRow(
                        label: "Work",
                        value: forensic.workKj.map { "\($0) kJ" } ?? "—")
                    TrainDetailRow(
                        label: "TSS",
                        value: forensic.tss.map { "\($0)" } ?? "—")
                }
            }
        }
    }

    /// Strength forensic section: logged sets as logged, volume,
    /// RPE, and each exercise's record direction + next weight or
    /// next exercise. A record whose lastSessionId is not this
    /// session is labelled as from an earlier session.
    private var strengthForensicSection: some View {
        Group {
            if let session = row.session {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Session detail")
                        .font(.system(size: 17, weight: .semibold))
                    ForEach(session.exercises.sorted { $0.order < $1.order }) { ex in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ex.exerciseName)
                                .font(.system(size: 15, weight: .semibold))
                            ForEach(ex.sets.sorted { $0.setNumber < $1.setNumber }) { set in
                                let wText: String = {
                                    guard let w = set.weightKg else { return set.isBodyweight ? "bodyweight" : "—" }
                                    return w.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(w)) kg" : String(format: "%.1f kg", w)
                                }()
                                Text("Set \(set.setNumber): \(set.reps.map { "\($0) reps" } ?? (set.durationSec.map { "\($0) s" } ?? "—")) @ \(wText)\(set.perSide ? " per side" : "")\(set.isDone ? "" : " · not done")")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                            }
                            if let record = strengthRecords[ex.exerciseName] {
                                let fromThis = record.lastSessionId == session.id
                                Text("\(record.direction.capitalized)\(record.nextWeightKg.map { " → \(String(format: "%.0f", $0)) kg" } ?? "")\(record.nextExercise.map { " → \($0)" } ?? "")\(fromThis ? "" : " (record from an earlier session)")")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                if !record.note.isEmpty {
                                    Text(record.note).font(.system(size: 13)).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    TrainDetailRow(label: "Volume", value: String(format: "%.0f kg", session.tonnageKg))
                    TrainDetailRow(label: "Load", value: String(format: "%.0f", session.sessionLoad) + (session.loadEstimated ? " (estimated)" : ""))
                    if let rpe = session.rpe {
                        TrainDetailRow(label: "RPE", value: "\(rpe) / 10")
                    } else {
                        TrainDetailRow(label: "RPE", value: "Not logged")
                    }
                }
            }
        }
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
