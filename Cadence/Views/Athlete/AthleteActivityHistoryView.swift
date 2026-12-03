// AthleteActivityHistoryView.swift
//
// Athlete → Activity History: a REAL filter + labelled sort.
// The old Date/Type/Duration/Load row was a sort pretending to be a
// filter — do not copy it. This view has: name search, type chips with
// counts, date-range chips, a live match count, Clear filters, a
// labelled sort control, an empty state, and paging. Filter changes
// reset paging.

import SwiftUI

struct AthleteActivityHistoryView: View {
    let rides: [Ride]
    let strengthSessions: [StrengthSession]
    /// FTP in watts, for the forensic TSS in the detail view.
    var ftpWatts: Int? = nil
    /// Per-exercise progression records by exercise name, for the
    /// strength forensic detail.
    var strengthRecords: [String: ExerciseProgression] = [:]

    @State private var searchText = ""
    @State private var selectedType: AthleteHistoryType = .all
    @State private var selectedRange: AthleteHistoryRange = .allTime
    @State private var sort: AthleteHistorySort = .newest
    @State private var visibleCount = 25

    private let pageSize = 25

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SearchField(text: $searchText)

            // Type chips with counts.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(AthleteHistoryType.allCases) { type in
                        AthleteHistoryChip(
                            label: "\(type.label) (\(count(for: type)))",
                            isSelected: selectedType == type
                        ) {
                            selectedType = type
                            resetPaging()
                        }
                    }
                }
            }

            // Date-range chips.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(AthleteHistoryRange.allCases) { range in
                        AthleteHistoryChip(
                            label: range.label,
                            isSelected: selectedRange == range
                        ) {
                            selectedRange = range
                            resetPaging()
                        }
                    }
                }
            }

            // Live match count + labelled sort + Clear filters.
            HStack {
                Text("\(filteredItems.count) of \(allItems.count) workouts match")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(AthleteHistorySort.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                } label: {
                    Label("Sort: \(sort.label)", systemImage: "arrow.up.arrow.down")
                        .font(.caption)
                }
                if hasActiveFilters {
                    Button("Clear filters") {
                        searchText = ""
                        selectedType = .all
                        selectedRange = .allTime
                        sort = .newest
                        resetPaging()
                    }
                    .font(.caption)
                }
            }

            if filteredItems.isEmpty {
                ContentUnavailableView(
                    "No workouts match",
                    systemImage: "magnifyingglass",
                    description: Text("Try clearing the search or widening the date range.")
                )
            } else {
                ForEach(pagedItems) { item in
                    // Forensic detail: tapping a row opens the session
                    // detail (mean-max, decoupling, efficiency factor,
                    // work + TSS for rides; logged sets + volume + RPE
                    // + record direction for strength).
                    NavigationLink {
                        RideDetailView(
                            row: item.rowData,
                            ftpWatts: ftpWatts,
                            strengthRecords: strengthRecords)
                    } label: {
                        AthleteHistoryRow(item: item)
                    }
                    .buttonStyle(.plain)
                }
                if filteredItems.count > visibleCount {
                    Button("Load more (\(filteredItems.count - visibleCount) remaining)") {
                        visibleCount += pageSize
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
        }
        .onChange(of: searchText) { _, _ in resetPaging() }
    }

    // MARK: - Data

    private var allItems: [AthleteHistoryItem] {
        let rideItems = rides.map { ride in
            AthleteHistoryItem(
                id: "ride-\(ride.id.uuidString)",
                date: ride.startDate,
                title: ride.title,
                type: .ride,
                durationMinutes: Double(ride.durationSec) / 60.0,
                load: ride.loadTSS,
                detail: ride.normalizedPowerW.map { "NP \($0) W" } ?? "",
                rowData: TrainRideRowData(ride: ride)
            )
        }
        let strengthItems = strengthSessions.map { session in
            AthleteHistoryItem(
                id: "strength-\(session.id.uuidString)",
                date: session.date,
                title: session.title,
                type: .strength,
                durationMinutes: nil,
                load: nil,
                detail: "Strength",
                rowData: TrainRideRowData(session: session)
            )
        }
        return rideItems + strengthItems
    }

    private var filteredItems: [AthleteHistoryItem] {
        var items = allItems
        if selectedType != .all {
            items = items.filter { $0.type == selectedType }
        }
        if let start = selectedRange.startDate {
            items = items.filter { $0.date >= start }
        }
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        if !query.isEmpty {
            items = items.filter { $0.title.lowercased().contains(query) }
        }
        switch sort {
        case .newest: items.sort { $0.date > $1.date }
        case .oldest: items.sort { $0.date < $1.date }
        case .longest: items.sort { ($0.durationMinutes ?? 0) > ($1.durationMinutes ?? 0) }
        case .highestLoad: items.sort { ($0.load ?? 0) > ($1.load ?? 0) }
        }
        return items
    }

    private var pagedItems: [AthleteHistoryItem] {
        Array(filteredItems.prefix(visibleCount))
    }

    private func count(for type: AthleteHistoryType) -> Int {
        type == .all ? allItems.count : allItems.filter { $0.type == type }.count
    }

    private var hasActiveFilters: Bool {
        !searchText.isEmpty || selectedType != .all || selectedRange != .allTime
    }

    private func resetPaging() {
        visibleCount = pageSize
    }
}

// MARK: - View-local types

enum AthleteHistoryType: String, CaseIterable, Identifiable {
    case all, ride, strength
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "All"
        case .ride: return "Rides"
        case .strength: return "Strength"
        }
    }
}

enum AthleteHistoryRange: String, CaseIterable, Identifiable {
    case allTime, oneWeek, oneMonth, threeMonths, sixMonths, oneYear
    var id: String { rawValue }
    var label: String {
        switch self {
        case .allTime: return "All time"
        case .oneWeek: return "1 wk"
        case .oneMonth: return "1 month"
        case .threeMonths: return "3 mo"
        case .sixMonths: return "6 mo"
        case .oneYear: return "1 yr"
        }
    }
    var startDate: Date? {
        switch self {
        case .allTime: return nil
        case .oneWeek: return Calendar.current.date(byAdding: .day, value: -7, to: Date())
        case .oneMonth: return Calendar.current.date(byAdding: .day, value: -28, to: Date())
        case .threeMonths: return Calendar.current.date(byAdding: .day, value: -91, to: Date())
        case .sixMonths: return Calendar.current.date(byAdding: .day, value: -182, to: Date())
        case .oneYear: return Calendar.current.date(byAdding: .day, value: -365, to: Date())
        }
    }
}

enum AthleteHistorySort: String, CaseIterable, Identifiable {
    case newest, oldest, longest, highestLoad
    var id: String { rawValue }
    var label: String {
        switch self {
        case .newest: return "Newest first"
        case .oldest: return "Oldest first"
        case .longest: return "Longest"
        case .highestLoad: return "Highest load"
        }
    }
}

struct AthleteHistoryItem: Identifiable, Hashable {
    let id: String
    let date: Date
    let title: String
    let type: AthleteHistoryType
    let durationMinutes: Double?
    let load: Double?
    let detail: String
    /// The underlying row, for the forensic detail navigation.
    let rowData: TrainRideRowData

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (lhs: AthleteHistoryItem, rhs: AthleteHistoryItem) -> Bool { lhs.id == rhs.id }
}

private struct AthleteHistoryChip: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.15), in: Capsule())
                .foregroundStyle(isSelected ? Color.white : Color.primary)
        }
        .frame(minHeight: 44)
    }
}

private struct AthleteHistoryRow: View {
    let item: AthleteHistoryItem

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(item.type == .ride ? Color.blue : Color.orange)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Text(item.date, format: .dateTime.day().month().year())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let durationMinutes = item.durationMinutes {
                    Text("\(Int(durationMinutes)) min")
                        .font(.caption)
                }
                if let load = item.load {
                    Text("Load \(Int(load))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if !item.detail.isEmpty {
                    Text(item.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct SearchField: View {
    @Binding var text: String

    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search workouts", text: $text)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }
}
