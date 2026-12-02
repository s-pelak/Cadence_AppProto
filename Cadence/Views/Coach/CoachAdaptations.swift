// CoachAdaptations.swift
//
// Adaptation rows + "Missed a session?" + the Coach-only rebuild control.
//
// Adaptation (real, not just a card): the coach reads every logged workout
// and adapts — easier, harder, or keep — with the why as ONE short line of
// actual numbers (readiness, form, HRV, ACWR, yesterday's load), never
// "you asked" without numbers. Undo on every adapted row, flowing through
// to Train and the files.
//
// "Missed a session?": only the session planned for TODAY, current week
// only. Confirm before marking a session missed, and allow undo/remove
// afterwards. If the user actually did the session, it is automatically
// removed from the missed list — if they did it, they did not miss it.
//
// Rebuild ("ask Cade to rebuild the plan") lives on Coach only, never in
// Settings. ENGINE SEAM: the rebuild itself is owned by the coaching
// engine; the button below tells the user plainly when it is not wired up
// yet instead of faking success.

import SwiftUI
import SwiftData

// MARK: - Adaptation rows

struct CoachAdaptationsSection: View {
    @EnvironmentObject private var store: AppStore
    @Query(sort: \AdaptationRecord.date, order: .reverse) private var records: [AdaptationRecord]

    private var activeRecords: [AdaptationRecord] {
        records.filter { !$0.undone }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Adaptations")
                .font(.system(size: 17, weight: .bold))
            if activeRecords.isEmpty {
                Text("No adaptations yet — when Cade eases or hardens a session, it shows here with the reason and an undo.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(activeRecords) { record in
                    CadenceCard {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(record.decision.rawValue.capitalized)
                                    .font(.system(size: 15, weight: .semibold))
                                Spacer()
                                Text(record.date.formatted(date: .abbreviated, time: .omitted))
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                            }
                            Text(record.whyLine)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                            Button("Undo") {
                                store.undoAdaptation(record)
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.cadenceAccent)
                            .frame(minHeight: 32)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Missed a session?

/// "Missed a session?" — today only, current week only.
struct CoachMissedSessionSection: View {
    @EnvironmentObject private var store: AppStore
    let todaySessions: [CoachTodaySessionSummary]

    @State private var pendingMissed: CoachTodaySessionSummary? = nil
    @State private var showingConfirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Missed a session?")
                .font(.system(size: 17, weight: .bold))
            if todaySessions.isEmpty {
                Text("No session planned for today.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(todaySessions.enumerated()), id: \.offset) { _, session in
                    let key = missedKey(for: session)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.title)
                                .font(.system(size: 15, weight: .semibold))
                            Text(session.detail)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if store.missedSessionKeys.contains(key) {
                            Button("Undo") {
                                store.unmarkSessionMissed(key: key)
                            }
                            .buttonStyle(.bordered)
                            .frame(minHeight: CadenceLayout.minTouchTarget)
                        } else {
                            Button("Mark missed") {
                                pendingMissed = session
                                showingConfirm = true
                            }
                            .buttonStyle(.bordered)
                            .frame(minHeight: CadenceLayout.minTouchTarget)
                        }
                    }
                    .padding()
                    .background(Color.cadenceCardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: CadenceLayout.cardRadius, style: .continuous))
                }
            }
        }
        .confirmationDialog(
            "Mark this session missed?",
            isPresented: $showingConfirm,
            presenting: pendingMissed
        ) { session in
            Button("Mark missed", role: .destructive) {
                store.markSessionMissed(key: missedKey(for: session))
            }
            Button("Cancel", role: .cancel) {}
        } message: { session in
            Text("\(session.title) will be marked missed for today. If you do it after all, it comes off the missed list automatically.")
        }
    }

    private func missedKey(for session: CoachTodaySessionSummary) -> String {
        let day = DateFormatter.cadenceDay.string(from: Date())
        return "\(day)|\(session.title)"
    }
}

// MARK: - Rebuild (Coach only)

/// "Ask Cade to rebuild the plan" — Coach only, never in Settings.
/// ENGINE SEAM: the rebuild is owned by the coaching engine
/// (AppStore.requestPlanRebuild). Until it lands, tapping the button says
/// so plainly instead of pretending the plan was rebuilt.
struct CoachRebuildSection: View {
    @EnvironmentObject private var store: AppStore
    @State private var showingNotReady = false

    var body: some View {
        Button(action: {
            store.requestPlanRebuild()
            showingNotReady = true
        }) {
            HStack {
                Image(systemName: "arrow.triangle.2.circlepath")
                Text("Ask Cade to rebuild the plan")
                    .font(.system(size: 15, weight: .semibold))
            }
            .frame(maxWidth: .infinity, minHeight: CadenceLayout.minTouchTarget)
        }
        .buttonStyle(.bordered)
        .alert("Rebuild not wired up yet", isPresented: $showingNotReady) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Plan rebuilds are handled by the coaching engine, which is not connected yet. Your current plan is unchanged.")
        }
    }
}

extension DateFormatter {
    /// yyyy-MM-dd, for missed-session keys.
    static let cadenceDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
