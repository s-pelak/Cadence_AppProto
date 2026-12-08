// CalendarEventEditorView.swift
//
// Add-event form + race planner + A-race race-day plan editor.
// Fields (spec §2.2): name, date, type (gravel / XC / road / MTB /
// fat bike), distance, priority A / B / C.
//
// - The race-day fueling and pacing plan editor (fueling in g carbs /
//   hour, pacing caps in watts, notes) is shown for A races only.
// - A staged race lets the user set stage dates. As a C race it must
//   NOT affect the training plan, and this editor never triggers any
//   plan change for a C race.
// - Saving an A race is what triggers taper/recovery generation (the
//   engine generates; this view states it plainly so the user knows
//   what saving will do).
// - If no distance is entered, the parent may suggest one from ride
//   history; this form never invents a distance itself.

import SwiftUI

struct CalendarEventEditorView: View {
    let existingEvent: RaceEvent?
    let existingStageDates: [Date]
    let onSave: (CalendarEventDraft, [Date]) -> Void
    let onCancel: () -> Void

    @State private var draft: CalendarEventDraft
    @State private var stageDates: [Date]
    @State private var newStageDate = Date()
    @State private var distanceText: String
    @State private var fuelingText: String
    @State private var pacingText: String

    init(existingEvent: RaceEvent?, existingStageDates: [Date], onSave: @escaping (CalendarEventDraft, [Date]) -> Void, onCancel: @escaping () -> Void) {
        self.existingEvent = existingEvent
        self.existingStageDates = existingStageDates
        self.onSave = onSave
        self.onCancel = onCancel
        if let existingEvent {
            _draft = State(initialValue: CalendarEventDraft(
                name: existingEvent.name,
                date: existingEvent.date,
                type: existingEvent.type.rawValue,
                distanceKm: existingEvent.distanceKm,
                priority: existingEvent.priority.rawValue,
                isFunEvent: existingEvent.isFunEvent,
                isStaged: false,
                fuelingCarbsPerHour: existingEvent.fuelingCarbsPerHour,
                pacingCapWatts: existingEvent.pacingCapWatts,
                racePlanNotes: existingEvent.racePlanNotes ?? ""
            ))
            _distanceText = State(initialValue: existingEvent.distanceKm.map { String(format: "%.0f", $0) } ?? "")
            _fuelingText = State(initialValue: existingEvent.fuelingCarbsPerHour.map { String(format: "%.0f", $0) } ?? "")
            _pacingText = State(initialValue: existingEvent.pacingCapWatts.map { String($0) } ?? "")
        } else {
            _draft = State(initialValue: CalendarEventDraft())
            _distanceText = State(initialValue: "")
            _fuelingText = State(initialValue: "")
            _pacingText = State(initialValue: "")
        }
        _stageDates = State(initialValue: existingStageDates)
    }

    private var isValid: Bool {
        !draft.name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Event") {
                    TextField("Name", text: $draft.name)
                    DatePicker("Date", selection: $draft.date, displayedComponents: .date)
                    Picker("Type", selection: $draft.type) {
                        ForEach(CalendarEventDraft.eventTypes, id: \.self) { type in
                            Text(type).tag(type)
                        }
                    }
                    HStack {
                        Text("Distance")
                        Spacer()
                        TextField("km", text: $distanceText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                        Text("km").foregroundStyle(.secondary)
                    }
                    Picker("Priority", selection: $draft.priority) {
                        ForEach(CalendarEventDraft.priorities, id: \.self) { priority in
                            Text(priorityLabel(priority)).tag(priority)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text(priorityExplanation(draft.priority))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Toggle("Fun event (not a race)", isOn: $draft.isFunEvent)
                }

                Section("Staged race") {
                    Toggle("Has stages on different days", isOn: $draft.isStaged)
                    if draft.isStaged {
                        ForEach(stageDates, id: \.self) { stageDate in
                            HStack {
                                Text(CalendarDateHelper.shortDate(stageDate))
                                Spacer()
                                Button(role: .destructive) {
                                    stageDates.removeAll { $0 == stageDate }
                                } label: {
                                    Image(systemName: "trash")
                                }
                            }
                        }
                        DatePicker("Add stage date", selection: $newStageDate, displayedComponents: .date)
                        Button("Add stage") {
                            if !stageDates.contains(where: { CalendarDateHelper.isSameDay($0, newStageDate) }) {
                                stageDates.append(newStageDate)
                                stageDates.sort()
                            }
                        }
                        if draft.priority == "C" {
                            Text("As a C race, stage dates do not change the training plan.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                // Race-day plan editor: A races only.
                if draft.priority == "A" {
                    Section("Race-day plan") {
                        HStack {
                            Text("Fueling")
                            Spacer()
                            TextField("g carbs / hour", text: $fuelingText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 110)
                            Text("g/h").foregroundStyle(.secondary)
                        }
                        HStack {
                            Text("Pacing cap")
                            Spacer()
                            TextField("watts", text: $pacingText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 90)
                            Text("W").foregroundStyle(.secondary)
                        }
                        TextField("Notes", text: $draft.racePlanNotes, axis: .vertical)
                            .lineLimit(3...6)
                        Text("Saving an A race builds a full taper week before it and recovery weeks after it.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(existingEvent == nil ? "Add Event" : "Race Plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onCancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!isValid)
                }
            }
        }
    }

    private func priorityLabel(_ priority: String) -> String {
        switch priority {
        case "A": return "A · Peak"
        case "B": return "B · Important"
        default: return "C · Fun"
        }
    }

    private func priorityExplanation(_ priority: String) -> String {
        switch priority {
        case "A": return "A race — peak. The whole plan builds around it, with a full taper week before."
        case "B": return "B race — important, not the peak. Short taper, a couple of easy days before, reduced volume that week."
        default: return "C race — fun / training race. No taper, no peak, no plan change; it slots in as a training day."
        }
    }

    private func save() {
        var result = draft
        result.distanceKm = Double(distanceText)
        result.fuelingCarbsPerHour = draft.priority == "A" ? Double(fuelingText) : nil
        result.pacingCapWatts = draft.priority == "A" ? Int(pacingText) : nil
        result.racePlanNotes = draft.priority == "A" ? draft.racePlanNotes : ""
        onSave(result, draft.isStaged ? stageDates : [])
    }
}
