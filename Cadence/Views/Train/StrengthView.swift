// StrengthView.swift
//
// Strength home: progress summary first, then this week's Session A and
// Session B cards, the muscle map for the latest session, then history at
// the bottom (paginated, tappable, every entry deletable).
//
// Sessions are built weekly by StrengthBuilder from the four inputs
// (last week's gaps, ranked goals, bike load, equipment). Wednesday legs /
// Friday upper+core is the user's day-preference setting, not a hard app
// rule — the kind travels with the built session.

import SwiftUI

struct StrengthView: View {
    var sessions: [StrengthSession] = []
    var loggedDrafts: [TrainLoggedStrengthDraft] = []
    var equipment: [EquipmentItem] = []
    var profile: AthleteProfile? = nil
    /// Muscle groups actually trained in the last logged week (gaps lead).
    var lastWeekTrainedGroups: Set<TrainMuscleGroup> = []
    /// The user's ranked strength goals, highest priority first.
    var rankedGoals: [TrainMuscleGroup] = []
    var bikeLoad: TrainBikeLoad = .moderate
    var isRecoveryWeek: Bool = false
    var phaseWeek: Int = 1
    /// Day-preference setting: which weekday holds legs / upper+core.
    var legsWeekday: String = "Wednesday"
    var upperCoreWeekday: String = "Friday"

    var onSaveSession: (TrainLoggedStrengthDraft) -> Void = { _ in }
    var onDeleteSession: (StrengthSession) -> Void = { _ in }
    var onDeleteDraft: (TrainLoggedStrengthDraft) -> Void = { _ in }

    @State private var loggingSession: TrainBuiltSession? = nil
    @State private var showingExpressFor: TrainSessionKind? = nil

    private var ownedTags: Set<String> {
        // The library matches on plain equipment tags ("Kettlebell", "Band",
        // "Pull-up bar", "Jump rope"). Equipment items are named by the user
        // ("Kettlebell 16 kg", "Pull-up bar"), so match by keyword — never
        // by exact name — or owned equipment would silently gate exercises out.
        var tags: Set<String> = ["Bodyweight"]
        for item in equipment {
            let name = item.name.lowercased()
            if name.contains("kettlebell") { tags.insert("Kettlebell") }
            if name.contains("band") { tags.insert("Band") }
            if name.contains("pull") { tags.insert("Pull-up bar") }
            if name.contains("jump rope") || name.contains("skipping rope") { tags.insert("Jump rope") }
            if name.contains("dumbbell") { tags.insert("Dumbbell") }
        }
        return tags
    }

    private var ownedWeights: [Double] { TrainRackSnapper.ownedWeights(from: equipment) }

    private var sessionA: TrainBuiltSession {
        StrengthBuilder.build(
            kind: .legs, ownedEquipmentTags: ownedTags, ownedWeightsKg: ownedWeights,
            lastWeekTrainedGroups: lastWeekTrainedGroups, rankedGoals: rankedGoals,
            bikeLoad: bikeLoad, isRecoveryWeek: isRecoveryWeek, phaseWeek: phaseWeek)
    }

    private var sessionB: TrainBuiltSession {
        StrengthBuilder.build(
            kind: .upperCore, ownedEquipmentTags: ownedTags, ownedWeightsKg: ownedWeights,
            lastWeekTrainedGroups: lastWeekTrainedGroups, rankedGoals: rankedGoals,
            bikeLoad: bikeLoad, isRecoveryWeek: isRecoveryWeek, phaseWeek: phaseWeek)
    }

    private var latestSession: StrengthSession? {
        sessions.sorted { $0.date > $1.date }.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Progress summary before history.
                TrainStrengthSummaryCard(sessions: sessions)

                // This week's sessions.
                TrainBuiltSessionCard(
                    session: sessionA, weekday: legsWeekday,
                    onStart: { loggingSession = sessionA },
                    onStartExpress: { showingExpressFor = .legs })
                TrainBuiltSessionCard(
                    session: sessionB, weekday: upperCoreWeekday,
                    onStart: { loggingSession = sessionB },
                    onStartExpress: { showingExpressFor = .upperCore })

                // Muscle map: session-driven only, latest session.
                if let latest = latestSession {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Muscle map — \(latest.title)").font(.headline)
                        Text("Latest session only. Worked muscles are highlighted; the rest stays dark.")
                            .font(.caption).foregroundStyle(.secondary)
                        MuscleMapView(worked: TrainMuscleMapData.from(session: latest))
                    }
                }

                // History at the bottom.
                Text("History").font(.headline).padding(.horizontal)
                if sessions.isEmpty && loggedDrafts.isEmpty {
                    TrainFuelEmptyState(
                        title: "No strength sessions yet",
                        message: "Start Session A or B above — your sets, weights and RPE will land here.")
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(sessions.sorted { $0.date > $1.date }) { session in
                            TrainStrengthHistoryRow(session: session, onDelete: { onDeleteSession(session) })
                        }
                        ForEach(loggedDrafts) { draft in
                            TrainStrengthDraftRow(draft: draft, onDelete: { onDeleteDraft(draft) })
                        }
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.vertical)
        }
        .sheet(item: $loggingSession) { built in
            StrengthLoggerView(
                builtSession: built,
                ownedWeightsKg: ownedWeights,
                onSave: { draft in
                    onSaveSession(draft)
                    loggingSession = nil
                })
        }
        .sheet(item: $showingExpressFor) { kind in
            // Express variant: same built session, ~20 minutes.
            let built = kind == .legs ? sessionA : sessionB
            StrengthLoggerView(
                builtSession: built, ownedWeightsKg: ownedWeights, isExpress: true,
                onSave: { draft in
                    onSaveSession(draft)
                    showingExpressFor = nil
                })
        }
    }
}

// Make TrainSessionKind usable as a sheet item.

/// Progress summary: session count and per-group coverage. Numbers only —
/// no explanation text outside Coach/Learn.
struct TrainStrengthSummaryCard: View {
    var sessions: [StrengthSession]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Strength").font(.headline)
            if sessions.isEmpty {
                Text("No sessions logged yet.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 16) {
                    TrainFuelHeroValue(value: "\(sessions.count)", unit: "sessions")
                    TrainFuelHeroValue(value: "\(Set(sessions.map { Calendar.current.component(.weekOfYear, from: $0.date) }).count)", unit: "weeks")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }
}

/// One built-session card: one-line why, exercise list with progression
/// notes, Start + ~20-min Express actions.
struct TrainBuiltSessionCard: View {
    let session: TrainBuiltSession
    let weekday: String
    var onStart: () -> Void = {}
    var onStartExpress: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(session.title).font(.headline)
                Spacer()
                Text(weekday).font(.caption).foregroundStyle(.secondary)
            }
            Text(session.why).font(.subheadline).foregroundStyle(.secondary)
            ForEach(session.exercises) { row in
                HStack {
                    Text(row.exercise.name).font(.subheadline)
                    Spacer()
                    Text("\(row.sets) × \(row.targetReps.lowerBound)–\(row.targetReps.upperBound)")
                        .font(.caption).foregroundStyle(.secondary)
                    if let note = row.progressionNote {
                        Text(note).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            HStack(spacing: 12) {
                Button("Start session", action: onStart).buttonStyle(.borderedProminent)
                Button("Express (~20 min)", action: onStartExpress).buttonStyle(.bordered)
            }
        }
        .padding()
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }
}

struct TrainStrengthHistoryRow: View {
    let session: StrengthSession
    var onDelete: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(session.title).font(.headline)
                Spacer()
                Text(TrainFuelFormat.shortDate(session.date)).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Text("\(session.exercises.count) exercises").font(.caption).foregroundStyle(.secondary)
                if let rpe = session.rpe { Text("RPE \(rpe)").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button("Delete", role: .destructive, action: onDelete).font(.caption)
            }
        }
        .padding()
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct TrainStrengthDraftRow: View {
    let draft: TrainLoggedStrengthDraft
    var onDelete: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(draft.title).font(.headline)
                Spacer()
                Text(TrainFuelFormat.shortDate(draft.date)).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Text("\(draft.exercises.count) exercises · \(TrainFuelFormat.duration(seconds: draft.elapsedSec))")
                    .font(.caption).foregroundStyle(.secondary)
                if let rpe = draft.rpe { Text("RPE \(rpe)").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button("Delete", role: .destructive, action: onDelete).font(.caption)
            }
        }
        .padding()
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
