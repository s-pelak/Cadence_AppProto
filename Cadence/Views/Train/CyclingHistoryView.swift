// CyclingHistoryView.swift
//
// Cycling history: the REAL filter plus the ride list. Filter = name search,
// segmented All / Rides / Strength, ride-type chips with counts, date-range
// chips, live "N of M workouts match", Clear filters, sort toggle, empty
// state. Any filter change resets paging to the first page.
//
// Wiring note: ride type chips read the model's Ride.sport field (the
// CSV `Type` column on import), via TrainRideRowData.typeLabel.

import SwiftUI

enum TrainHistoryKind: String {
    case ride = "Ride"
    case strength = "Strength"
}

enum TrainDateRange: String, CaseIterable {
    case all = "All time"
    case week = "This week"
    case month = "This month"
    case threeMonths = "3 months"
}

enum TrainSortOption: String, CaseIterable {
    case newest = "Newest"
    case oldest = "Oldest"
    case longest = "Longest"
    case highestLoad = "Highest load"
}

struct CyclingHistoryView: View {
    var rideRows: [TrainRideRowData]
    var strengthSessions: [StrengthSession] = []
    var profile: AthleteProfile? = nil
    var onDeleteRide: (TrainRideRowData) -> Void = { _ in }
    var onSyncRideToIntervals: (TrainRideRowData) -> Void = { _ in }
    var onSaveManualRide: (TrainManualRideDraft) -> Void = { _ in }
    /// Wired by the coordinator (via TrainView) to the store: persists
    /// an imported .fit file as a Ride.
    var onSaveFit: (TrainImportedFit) -> Void = { _ in }

    @State private var searchText = ""
    @State private var segment: TrainHistoryKind? = nil // nil = All
    @State private var selectedType: String? = nil
    @State private var dateRange: TrainDateRange = .all
    @State private var sort: TrainSortOption = .newest
    @State private var shownCount = 20
    @State private var showingManualEntry = false
    @State private var showingFitImport = false

    private let pageSize = 20

    // Unified history: rides + strength sessions, newest first by default.
    private var allRows: [TrainRideRowData] {
        rideRows + strengthSessions.map(TrainRideRowData.init(session:))
    }

    private var typeCounts: [(type: String, count: Int)] {
        let rides = allRows.filter { $0.kind == .ride }
        var counts: [String: Int] = [:]
        for row in rides { counts[row.typeLabel, default: 0] += 1 }
        return counts.map { ($0.key, $0.value) }.sorted { $0.type < $1.type }
    }

    private var filteredRows: [TrainRideRowData] {
        var rows = allRows
        if let segment { rows = rows.filter { $0.kind.rawValue == segment.rawValue } }
        if let selectedType { rows = rows.filter { $0.typeLabel == selectedType } }
        if !searchText.isEmpty {
            rows = rows.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
        }
        let now = Date()
        let calendar = Calendar.current
        switch dateRange {
        case .all: break
        case .week:
            let start = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)) ?? now
            rows = rows.filter { $0.date >= start }
        case .month:
            let start = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
            rows = rows.filter { $0.date >= start }
        case .threeMonths:
            let start = calendar.date(byAdding: .month, value: -3, to: now) ?? now
            rows = rows.filter { $0.date >= start }
        }
        switch sort {
        case .newest: rows.sort { $0.date > $1.date }
        case .oldest: rows.sort { $0.date < $1.date }
        case .longest: rows.sort { ($0.durationSec ?? 0) > ($1.durationSec ?? 0) }
        case .highestLoad: rows.sort { ($0.loadTSS ?? 0) > ($1.loadTSS ?? 0) }
        }
        return rows
    }

    private var hasActiveFilters: Bool {
        !searchText.isEmpty || segment != nil || selectedType != nil || dateRange != .all
    }

    private func resetPaging() { shownCount = pageSize }

    // MARK: - Wiring bridges (coordinator-owned, implemented here)

    /// FitParser → FitImportView: parses one .fit file into the view's
    /// imported shape. Nil when the file cannot be parsed — the view
    /// shows an error, never a partial ride. Checks come from the
    /// parser's own check list; the timestamp fix and the fixed bytes
    /// carry through so the saved Ride stores the repaired file.
    private func parseFitFile(data: Data, fileName: String) -> TrainImportedFit? {
        guard let result = try? FitParser.parse(data: data) else { return nil }
        return TrainImportedFit(
            fileName: fileName,
            originalData: data,
            fixedData: result.fixedData,
            startDate: result.startDate,
            endDate: result.endDate,
            durationSec: result.durationSec,
            distanceKm: result.totalDistanceKm,
            externalActivityId: nil,
            checks: result.checks.map { TrainFitCheck(title: $0, detail: "", status: .ok) },
            timestampWasFixed: result.timestampFixed,
            normalizedPowerWatts: result.normalizedPowerWatts,
            avgPowerWatts: result.avgPowerWatts,
            avgHeartRateBpm: result.avgHeartRateBpm
        )
    }

    /// ZwoGenerator → .zwo library: builds the .zwo file (data and text)
    /// for one library workout. Segment kinds are implied by the
    /// library's labels: Warm-up / Cool-down / free-ride, everything
    /// else a steady-state block at its %FTP.
    private func zwoWorkout(for workout: TrainZwoWorkout) -> ZwoWorkout {
        ZwoWorkout(
            title: workout.title,
            slug: workout.zwoSlug,
            date: workout.date,
            descriptionText: workout.description,
            segments: workout.segments.map { segment in
                if segment.isFreeRide {
                    return ZwoSegment(kind: .freeRide, durationSec: segment.durationSec, focusLine: segment.focus)
                }
                let kind: ZwoSegment.Kind
                switch segment.label {
                case "Warm-up": kind = .warmup
                case "Cool-down": kind = .cooldown
                default: kind = .steadyState
                }
                return ZwoSegment(
                    kind: kind, durationSec: segment.durationSec,
                    powerLow: segment.percentFTP, powerHigh: segment.percentFTP,
                    focusLine: segment.focus
                )
            },
            messages: TrainZwoMessageBuilder.messages(for: workout)
                .map { (timeOffsetSec: $0.offsetSec, text: $0.text) }
        )
    }

    private func zwoData(for workout: TrainZwoWorkout) -> Data? {
        ZwoGenerator.build(workout: zwoWorkout(for: workout)).xml.data(using: .utf8)
    }

    private func zwoText(for workout: TrainZwoWorkout) -> String? {
        ZwoGenerator.build(workout: zwoWorkout(for: workout)).xml
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // Import / log actions lead the tab (sync itself lives only
                // in Connected Apps — these are file import and manual entry).
                HStack(spacing: 12) {
                    Button("Log a ride") { showingManualEntry = true }
                        .buttonStyle(.borderedProminent)
                    Button("Upload .fit") { showingFitImport = true }
                        .buttonStyle(.bordered)
                    NavigationLink("Workouts (.zwo)") {
                        ZwoLibraryView(
                            profile: profile,
                            zwoFileData: zwoData(for:),
                            zwoFileText: zwoText(for:)
                        )
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.horizontal)

                // Search.
                TextField("Search workouts", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal)
                    .onChange(of: searchText) { _, _ in resetPaging() }

                // Segmented All / Rides / Strength.
                Picker("Type", selection: $segment) {
                    Text("All").tag(nil as TrainHistoryKind?)
                    Text("Rides").tag(TrainHistoryKind.ride as TrainHistoryKind?)
                    Text("Strength").tag(TrainHistoryKind.strength as TrainHistoryKind?)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .onChange(of: segment) { _, _ in resetPaging() }

                // Ride-type chips with counts.
                if !typeCounts.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(typeCounts, id: \.type) { entry in
                                Button("\(entry.type) (\(entry.count))") {
                                    selectedType = (selectedType == entry.type) ? nil : entry.type
                                    resetPaging()
                                }
                                .buttonStyle(.bordered)
                                .tint(selectedType == entry.type ? TrainFuelStyle.accent : nil)
                            }
                        }
                        .padding(.horizontal)
                    }
                }

                // Date-range chips.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(TrainDateRange.allCases, id: \.self) { range in
                            Button(range.rawValue) {
                                dateRange = range
                                resetPaging()
                            }
                            .buttonStyle(.bordered)
                            .tint(dateRange == range ? TrainFuelStyle.accent : nil)
                        }
                    }
                    .padding(.horizontal)
                }

                // Match count + sort + clear.
                HStack {
                    Text("\(filteredRows.count) of \(allRows.count) workouts match")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Menu {
                        Picker("Sort", selection: $sort) {
                            ForEach(TrainSortOption.allCases, id: \.self) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                    } label: {
                        Label("Sort: \(sort.rawValue)", systemImage: "arrow.up.arrow.down")
                            .font(.subheadline)
                    }
                    .onChange(of: sort) { _, _ in resetPaging() }
                    if hasActiveFilters {
                        Button("Clear filters") {
                            searchText = ""
                            segment = nil
                            selectedType = nil
                            dateRange = .all
                            resetPaging()
                        }
                        .font(.subheadline)
                    }
                }
                .padding(.horizontal)

                // History list (paginated).
                if filteredRows.isEmpty {
                    TrainFuelEmptyState(
                        title: allRows.isEmpty ? "No workouts yet" : "No workouts match",
                        message: allRows.isEmpty
                            ? "Log a ride or upload a .fit file to start your history."
                            : "Try a different search or clear the filters.")
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(Array(filteredRows.prefix(shownCount))) { row in
                            NavigationLink {
                                RideDetailView(
                                    row: row,
                                    ftpWatts: profile?.ftpWatts,
                                    onDelete: { onDeleteRide(row) },
                                    onSyncToIntervals: { onSyncRideToIntervals(row) })
                            } label: {
                                TrainRideRowView(row: row)
                            }
                            .buttonStyle(.plain)
                        }
                        if filteredRows.count > shownCount {
                            Button("Show more") { shownCount += pageSize }
                                .buttonStyle(.bordered)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.vertical)
        }
        .sheet(isPresented: $showingManualEntry) {
            ManualRideEntryView(onSave: { draft in
                onSaveManualRide(draft)
                showingManualEntry = false
            })
        }
        .sheet(isPresented: $showingFitImport) {
            FitImportView(
                existingRows: rideRows,
                parseFile: parseFitFile,
                onSave: { imported in
                    onSaveFit(imported)
                    showingFitImport = false
                }
            )
        }
    }
}

/// One history row: date, title, key numbers, sync-status pill.
struct TrainRideRowView: View {
    let row: TrainRideRowData

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(TrainFuelFormat.shortDate(row.date)).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(row.syncStatus)
                    .font(.caption2)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color.gray.opacity(0.2))
                    .clipShape(Capsule())
            }
            Text(row.title).font(.headline).lineLimit(2)
            HStack(spacing: 12) {
                if let duration = row.durationSec {
                    Label(TrainFuelFormat.duration(seconds: duration), systemImage: "clock")
                }
                if let distance = row.distanceKm {
                    Label(TrainFuelFormat.distance(kilometres: distance, useMetric: false), systemImage: "point.topleft.down.curved.to.point.bottomright.up")
                }
                if let np = row.normalizedPowerW {
                    Label("\(np) W NP", systemImage: "bolt")
                }
                if let load = row.loadTSS {
                    Label(String(format: "%.0f load", load), systemImage: "gauge.with.dots.needle.33percent")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding()
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
