// CalendarEventsView.swift
//
// Calendar → Events: races with countdown chips + race-plan buttons,
// the add-event form, and the race planner. Events are user-entered
// only — nothing here seeds any race, date or stage list. This is one
// shared list with My plan in Settings: add in either place, shows in
// the other. B and C events stay in Calendar only.
//
// Priority behaviour (locked, v3 spec §9):
// - A race = peak: full taper week before, peak form. Saving an A race
//   generates taper/recovery weeks automatically (the engine does the
//   generation; this view reports it and shows the result on the
//   Training calendar).
// - B race = important, not the peak: short taper, a couple of easy days
//   before, reduced volume that week, no full peak; also a rehearsal
//   for fuel/pacing/gear.
// - C race = fun / training race: no taper, no peak, no plan change;
//   it slots in as a training day.
// - A staged race lets the user set stage dates. As a C race it must
//   NOT affect the training plan.

import SwiftUI

struct CalendarEventsView: View {
    let events: [RaceEvent]
    /// Called with the saved draft, the event being edited (nil for a
    /// new event), and the stage dates. The parent persists everything.
    let onSaveEvent: (CalendarEventDraft, RaceEvent?, [Date]) -> Void
    let onDeleteEvent: (RaceEvent) -> Void

    @State private var showingAddEvent = false
    @State private var editingEvent: RaceEvent?

    private var sortedEvents: [RaceEvent] {
        events.sorted { $0.date < $1.date }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if sortedEvents.isEmpty {
                    ContentUnavailableView(
                        "No events yet",
                        systemImage: "flag",
                        description: Text("Add your first race or challenge below. Events you add here also show in My plan in Settings.")
                    )
                } else {
                    ForEach(sortedEvents) { event in
                        CalendarEventRow(
                            event: event,
                            onRacePlan: { editingEvent = event },
                            onDelete: { onDeleteEvent(event) }
                        )
                    }
                }

                // Add Event sits at the bottom (spec §2.2).
                Button {
                    showingAddEvent = true
                } label: {
                    Label("Add Event", systemImage: "plus")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .sheet(isPresented: $showingAddEvent) {
            CalendarEventEditorView(
                existingEvent: nil,
                existingStageDates: [],
                onSave: { draft, stages in
                    onSaveEvent(draft, nil, stages)
                    showingAddEvent = false
                },
                onCancel: { showingAddEvent = false }
            )
        }
        .sheet(item: $editingEvent) { event in
            CalendarEventEditorView(
                existingEvent: event,
                existingStageDates: [],
                onSave: { draft, stages in
                    onSaveEvent(draft, event, stages)
                    editingEvent = nil
                },
                onCancel: { editingEvent = nil }
            )
        }
    }
}

private struct CalendarEventRow: View {
    let event: RaceEvent
    let onRacePlan: () -> Void
    let onDelete: () -> Void

    private var kind: CalendarKind {
        switch event.priority {
        case .a: return .aRace
        case .b: return .bRace
        default: return .planned
        }
    }

    private var priorityText: String {
        switch event.priority {
        case .a: return "A race · Peak"
        case .b: return "B race · Important"
        default: return "C race · Fun / training"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Circle().fill(kind.color).frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.name)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    Text("\(CalendarDateHelper.shortDate(event.date)) · \(event.type.rawValue)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                // Countdown chip.
                Text(CalendarDateHelper.countdownText(to: event.date))
                    .font(.caption)
                    .fontWeight(.semibold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(kind.color.opacity(0.15), in: Capsule())
                    .foregroundStyle(kind.color)
            }
            HStack {
                Text(priorityText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let distanceKm = event.distanceKm {
                    Text("· \(distanceKm, format: .number.precision(.fractionLength(0))) km")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if event.isFunEvent {
                    Text("· Fun event")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            // Race-plan button + delete, on their own row so neither is clipped.
            HStack {
                Button("Race plan") { onRacePlan() }
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Spacer()
                Button(role: .destructive) { onDelete() } label: {
                    Label("Delete", systemImage: "trash")
                        .font(.subheadline)
                }
            }
        }
        .padding(12)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityLabel("\(event.name), \(priorityText), \(CalendarDateHelper.countdownText(to: event.date))")
    }
}
