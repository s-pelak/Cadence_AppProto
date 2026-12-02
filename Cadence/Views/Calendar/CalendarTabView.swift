// CalendarTabView.swift
//
// Calendar tab root: sub-tabs Training | Events, one visible at a
// time. Data is passed in by the parent (wired from the store); this
// view owns only the selected sub-tab and the event being edited from
// the Training list.

import SwiftUI

struct CalendarTabView: View {
    enum SubTab: String, CaseIterable {
        case training = "Training"
        case events = "Events"
    }

    let rides: [Ride]
    let strengthSessions: [StrengthSession]
    let events: [RaceEvent]
    let plannedItems: [CalendarPlannedItem]
    let planSummary: CalendarPlanSummary
    let startDate: Date?
    let onSaveEvent: (CalendarEventDraft, RaceEvent?, [Date]) -> Void
    let onDeleteEvent: (RaceEvent) -> Void
    let onEditPlanInSettings: () -> Void

    @State private var subTab: SubTab = .training
    @State private var editingEvent: RaceEvent?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Calendar", selection: $subTab) {
                    ForEach(SubTab.allCases, id: \.self) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)

                switch subTab {
                case .training:
                    CalendarTrainingView(
                        rides: rides,
                        strengthSessions: strengthSessions,
                        events: events,
                        plannedItems: plannedItems,
                        planSummary: planSummary,
                        startDate: startDate,
                        onTapEvent: { editingEvent = $0 },
                        onEditPlanInSettings: onEditPlanInSettings
                    )
                case .events:
                    CalendarEventsView(
                        events: events,
                        onSaveEvent: onSaveEvent,
                        onDeleteEvent: onDeleteEvent
                    )
                }
            }
            .navigationTitle("Calendar")
            .navigationBarTitleDisplayMode(.large)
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
}
