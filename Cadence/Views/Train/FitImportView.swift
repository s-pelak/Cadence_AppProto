// FitImportView.swift
//
// .fit import flow: file importer -> check/fix preview -> save.
//
// Checks performed on every import (reported in a checks list):
// - Zwift corrupted local_timestamp: Zwift-written files can decode to a
//   future year, which intervals.icu rejects. The fix corrects the timestamp
//   to the ride's real end time, recomputes the CRC, and the user is told it
//   was fixed. Wahoo files and rewritten files are clean and need no fix.
// - Missing durations are recovered from the record stream when possible.
// - Future dates are flagged, never silently accepted.
// - Dedupe (P0 — the ONE dedupe rule, RideDedupe): a file matching an
//   already-synced activity (activity ID, or same date + distance within
//   0.02 km with starts within 75 min when both carry a start time)
//   links to it instead of duplicating. Never merges distinct same-day
//   rides differing in distance.
//
// Parsing itself is owned by FitParser (another builder). This view takes a
// `parseFile` closure the coordinator wires to FitParser, and presents the
// checks the parser reports. It never invents parse results: an unparseable
// file errors by name and creates no partial ride.

import SwiftUI
import UniformTypeIdentifiers

/// One import check, shown in the preview's checks list.
struct TrainFitCheck: Identifiable {
    enum Status { case ok, fixed, flagged }
    let id = UUID()
    let title: String
    let detail: String
    let status: Status
}

/// The parsed result of one .fit file, as produced by FitParser.
/// `fixedData` is non-nil only when the timestamp fix (or another repair)
/// was applied — the fixed file is what gets saved and what a later manual
/// push uploads.
struct TrainImportedFit: Identifiable {
    let id = UUID()
    let fileName: String
    let originalData: Data
    let fixedData: Data?
    let startDate: Date?
    let endDate: Date?
    /// Duration in seconds, recovered from the record stream when the file
    /// header lacks it. Nil when it could not be recovered.
    let durationSec: Int?
    let distanceKm: Double?
    /// intervals.icu activity ID embedded in the file, when present.
    let externalActivityId: String?
    let checks: [TrainFitCheck]
    /// True when the Zwift timestamp fix was applied.
    let timestampWasFixed: Bool
    /// Power / HR from the record stream, when the file has them.
    /// Nil means no stream — never read off HR or guessed.
    let normalizedPowerWatts: Int?
    let avgPowerWatts: Int?
    let avgHeartRateBpm: Int?
}

struct FitImportView: View {
    var existingRows: [TrainRideRowData] = []
    /// Wired by the coordinator to FitParser. Returns nil when the file
    /// cannot be parsed — the view then shows an error, not a partial ride.
    var parseFile: (Data, String) -> TrainImportedFit? = { _, _ in nil }
    var onSave: (TrainImportedFit) -> Void = { _ in }
    var onLinkExisting: (TrainRideRowData) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    @State private var showingImporter = false
    @State private var imported: TrainImportedFit? = nil
    @State private var parseError: String? = nil

    private var fitType: UTType { UTType(filenameExtension: "fit") ?? .data }

    /// Dedupe (P0 — the ONE dedupe rule, RideDedupe): same activity
    /// ID, or same performed date AND distance within 0.02 km AND,
    /// when both rows carry a start time, starts within 75 minutes.
    /// Never merges distinct same-day rides differing in distance.
    private var duplicateOf: TrainRideRowData? {
        guard let imported else { return nil }
        for row in existingRows {
            if let externalId = imported.externalActivityId,
               row.ride?.externalActivityId == externalId { return row }
            guard let start = imported.startDate else { continue }
            let startMinutes = Calendar.current.component(.hour, from: start) * 60
                + Calendar.current.component(.minute, from: start)
            let rowStartMinutes = Calendar.current.component(.hour, from: row.date) * 60
                + Calendar.current.component(.minute, from: row.date)
            if RideDedupe.isSameRide(
                RideDedupe.Candidate(performedDate: start, distanceKm: imported.distanceKm, startTimeMinutes: startMinutes),
                RideDedupe.Candidate(performedDate: row.date, distanceKm: row.distanceKm, startTimeMinutes: rowStartMinutes)
            ) { return row }
        }
        return nil
    }

    private var isFutureDated: Bool {
        guard let start = imported?.startDate else { return false }
        return start > Date().addingTimeInterval(60)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let imported {
                    importPreview(imported)
                } else if let parseError {
                    TrainFuelEmptyState(title: "Could not read that file", message: parseError)
                    Button("Choose another file") { showingImporter = true }
                        .buttonStyle(.bordered)
                } else {
                    TrainFuelEmptyState(
                        title: "Upload a .fit file",
                        message: "The file is checked and fixed on import. Nothing is pushed anywhere — a manual push is a separate tap on the ride.",
                        actionLabel: "Choose .fit file",
                        onAction: { showingImporter = true })
                }
                Spacer()
            }
            .padding()
            .navigationTitle("Import .fit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [fitType],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    do {
                        let data = try Data(contentsOf: url)
                        if let parsed = parseFile(data, url.lastPathComponent) {
                            imported = parsed
                            parseError = nil
                        } else {
                            parseError = "“\(url.lastPathComponent)” could not be parsed as a .fit file. No ride was created."
                        }
                    } catch {
                        parseError = "Could not read “\(url.lastPathComponent)”."
                    }
                case .failure:
                    parseError = "The file could not be opened."
                }
            }
        }
    }

    private func importPreview(_ fit: TrainImportedFit) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(fit.fileName).font(.headline)
            if let start = fit.startDate {
                Text("Start: \(TrainFuelFormat.shortDateTime(start))").font(.subheadline)
            }
            if let duration = fit.durationSec {
                Text("Duration: \(TrainFuelFormat.duration(seconds: duration))").font(.subheadline)
            } else {
                Text("Duration: could not be recovered from this file.").font(.subheadline).foregroundStyle(.secondary)
            }
            if let distance = fit.distanceKm {
                Text("Distance: \(TrainFuelFormat.distance(kilometres: distance, useMetric: false))").font(.subheadline)
            }

            Text("Checks").font(.headline)
            ForEach(fit.checks) { check in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: check.status == .flagged ? "exclamationmark.triangle" : "checkmark.circle")
                        .foregroundStyle(check.status == .flagged ? .orange : .green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(check.title).font(.subheadline).bold()
                        Text(check.detail).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if fit.timestampWasFixed {
                Label("Timestamp fixed — the file's local timestamp decoded to a future year and was corrected to the ride's real end time.",
                      systemImage: "wrench.and.screwdriver")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if isFutureDated {
                Label("This file is dated in the future. Check the recording device's clock before saving.",
                      systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }

            if let duplicate = duplicateOf {
                VStack(alignment: .leading, spacing: 8) {
                    Text("This matches an activity you already have: “\(duplicate.title)” (\(TrainFuelFormat.shortDate(duplicate.date))).")
                        .font(.subheadline)
                    Button("Link to the existing activity instead") {
                        onLinkExisting(duplicate)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    Text("Linking avoids a duplicate ride in your history.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Button("Save ride") {
                    onSave(fit)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(fit.startDate == nil)
                if fit.startDate == nil {
                    Text("Cannot save without a start time.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
