// CalendarEventListView.swift
//
// The combined chronological list under the month calendar: training
// and events in ONE list, not two separate lists. Rows come from logged
// rides, logged strength sessions, planned items and RaceEvents, merged
// and sorted by date. Tapping an event row opens its editor; tapping a
// training row is a plain summary row (detail lives in Train).

import SwiftUI

/// One row in the combined list. Built by the parent; the view only draws.
/// Not Hashable on purpose: the .event case holds a RaceEvent, and
/// model Hashable conformance is owned elsewhere.
enum CalendarListRow: Identifiable {
    case ride(id: UUID, date: Date, title: String, load: Double?, detail: String)
    case strength(id: UUID, date: Date, title: String, load: Double?)
    case planned(id: UUID, date: Date, title: String, kind: CalendarKind, expectedLoad: Double?)
    case event(RaceEvent)

    var id: String {
        switch self {
        case .ride(let id, _, _, _, _): return "ride-\(id.uuidString)"
        case .strength(let id, _, _, _): return "strength-\(id.uuidString)"
        case .planned(let id, _, _, _, _): return "planned-\(id.uuidString)"
        case .event(let event): return "event-\(event.id.uuidString)"
        }
    }

    var date: Date {
        switch self {
        case .ride(_, let date, _, _, _): return date
        case .strength(_, let date, _, _): return date
        case .planned(_, let date, _, _, _): return date
        case .event(let event): return event.date
        }
    }
}

struct CalendarEventListView: View {
    let rows: [CalendarListRow]
    let selectedDate: Date?
    let onClearDateFilter: () -> Void
    let onTapEvent: (RaceEvent) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Schedule")
                    .font(.headline)
                Spacer()
                if let selectedDate {
                    Button("Showing \(CalendarDateHelper.shortDate(selectedDate)) · Show all") {
                        onClearDateFilter()
                    }
                    .font(.caption)
                }
            }

            if rows.isEmpty {
                ContentUnavailableView(
                    "Nothing scheduled",
                    systemImage: "calendar",
                    description: Text(selectedDate == nil
                        ? "No training or events yet. Training appears here once your plan is built."
                        : "Nothing on this day.")
                )
            } else {
                ForEach(rows) { row in
                    CalendarListRowView(row: row, onTapEvent: onTapEvent)
                }
            }
        }
    }
}

private struct CalendarListRowView: View {
    let row: CalendarListRow
    let onTapEvent: (RaceEvent) -> Void

    var body: some View {
        switch row {
        case .ride(_, let date, let title, let load, let detail):
            rowShell(kind: .ride, date: date, title: title, detail: detail, loadText: load.map { "Load \(Int($0))" })
        case .strength(_, let date, let title, let load):
            rowShell(kind: .strength, date: date, title: title, detail: "Strength session", loadText: load.map { "Load \(Int($0))" })
        case .planned(_, let date, let title, let kind, let expectedLoad):
            rowShell(kind: kind, date: date, title: title, detail: "Planned", loadText: expectedLoad.map { "Expected load \(Int($0))" }, hollow: true)
        case .event(let event):
            Button { onTapEvent(event) } label: {
                rowShell(
                    kind: event.priority == .a ? .aRace : .bRace,
                    date: event.date,
                    title: event.name,
                    detail: "\(event.type.rawValue) · Priority \(event.priority.rawValue)",
                    loadText: CalendarDateHelper.countdownText(to: event.date),
                    hollow: false
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func rowShell(kind: CalendarKind, date: Date, title: String, detail: String, loadText: String?, hollow: Bool = false) -> some View {
        HStack(spacing: 12) {
            Group {
                if hollow {
                    Circle().stroke(kind.color, lineWidth: 2)
                } else {
                    Circle().fill(kind.color)
                }
            }
            .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(CalendarDateHelper.shortDate(date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let loadText {
                    Text(loadText)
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
