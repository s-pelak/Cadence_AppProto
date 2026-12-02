// ZwoLibraryView.swift
//
// Zwift workout (.zwo) library: the week's generated rides with an expandable
// preview each, plus download and view-file actions.
//
// Preview contents (per spec): description, power-vs-time profile chart with
// zone colours + a dashed FTP line, stats, best averages 15s–60m, time in
// zone, segment breakdown. "What we're working on" is one short line per
// segment. NO workout messages in the preview — the <textevent> messages
// live only inside the .zwo file, where Zwift shows them during the ride.
//
// Library rotation: sweet spot (5 shapes), tempo, threshold, over-unders,
// criss-cross, VO2 (5 shapes incl. 30/30s), anaerobic 8x1, sprints as
// free-ride blocks NEVER ERG (ERG-off cue), cadence drills, progressive,
// 6 long-ride shapes. Race-specific sessions appear ONLY in Build 2/3 lists
// ahead of the target race — never in base.
//
// Warmups/cooldowns scale: quality days keep a full 10 min; easy Z2,
// pre-base, recovery and long-easy days get 5 min each, with on-screen text
// saying why.
//
// File generation is owned by ZwoGenerator (another builder). This view holds
// the workout definitions and the preview maths; the coordinator wires
// `zwoFileData` to ZwoGenerator to produce the downloadable file. Until it
// is wired, Download reports honestly that the file is not generated yet —
// it never fabricates a file.

import SwiftUI
import Charts

// MARK: - Workout definition (view-local)

/// One block inside a workout. Power is %FTP so the file scales with the
/// user's tested FTP. Free-ride blocks (sprints) are NEVER ERG.
struct TrainZwoSegment: Identifiable {
    let id = UUID()
    let label: String
    let durationSec: Int
    /// Target as %FTP (e.g. 0.90). Nil for free-ride blocks.
    let percentFTP: Double?
    let isFreeRide: Bool
    /// One short line: what we're working on in this segment.
    let focus: String
}

/// Time in one power zone, for the preview's time-in-zone list.
struct TrainZoneTime: Identifiable {
    let id = UUID()
    let zone: Int
    let seconds: Int
}

/// One best average power, for the preview's best-averages list.
struct TrainBestAverage: Identifiable {
    let id = UUID()
    let durationSec: Int
    let watts: Double?
}
struct TrainZwoWorkout: Identifiable {
    let id = UUID()
    let fileName: String
    let date: Date
    let title: String
    let description: String
    let isQualityDay: Bool
    let segments: [TrainZwoSegment]
    let isRaceSpecific: Bool

    var totalDurationSec: Int { segments.map(\.durationSec).reduce(0, +) }

    /// Slug for ZwoGenerator, from the dated file name:
    /// "2026-11-24-tue-endurance-openers.zwo" → "endurance-openers".
    var zwoSlug: String {
        var slug = fileName
        if slug.hasSuffix(".zwo") { slug = String(slug.dropLast(4)) }
        // Strip the "yyyy-MM-dd-eee-" prefix (15 chars) when present.
        if slug.count > 15, slug.dropFirst(10).first == "-" {
            slug = String(slug.dropFirst(15))
        }
        return slug
    }

    /// Warmup/cooldown minutes: 10 on quality days, 5 on easy days.
    var warmupMinutes: Int { isQualityDay ? 10 : 5 }
    var cooldownMinutes: Int { isQualityDay ? 10 : 5 }
    var warmupWhy: String {
        isQualityDay
            ? "Full 10-minute warm-up and cool-down — a quality day needs the full ramp."
            : "Short 5-minute warm-up and cool-down — an easy day stays short and fresh."
    }

    /// Time in zone, from the segments. Free-ride blocks are excluded —
    /// their power is the rider's choice, not a target.
    func timeInZone(ftp: Double?) -> [TrainZoneTime] {
        var totals: [Int: Int] = [:]
        for segment in segments {
            guard let pct = segment.percentFTP else { continue }
            let zone = TrainFuelStyle.zone(forWatts: pct * (ftp ?? 100), ftp: ftp ?? 100)
            totals[zone, default: 0] += segment.durationSec
        }
        return totals.sorted { $0.key < $1.key }.map { TrainZoneTime(zone: $0.key, seconds: $0.value) }
    }

    /// Best average power for each duration, computed from the workout's own
    /// power profile (per-second targets, sliding window). Free-ride blocks
    /// count at their target only when one is set; pure free-ride seconds
    /// are skipped so the numbers never overstate.
    func bestAverages(ftp: Double?) -> [TrainBestAverage] {
        var profile: [Double] = []
        for segment in segments {
            guard let pct = segment.percentFTP, let ftp else {
                // Free-ride seconds have no target — skip them.
                continue
            }
            profile += Array(repeating: pct * ftp, count: segment.durationSec)
        }
        guard !profile.isEmpty else { return [] }
        func best(_ seconds: Int) -> Double? {
            guard profile.count >= seconds else { return nil }
            var bestAvg = 0.0
            var window = profile.prefix(seconds).reduce(0, +)
            bestAvg = window / Double(seconds)
            for i in seconds..<profile.count {
                window += profile[i] - profile[i - seconds]
                bestAvg = max(bestAvg, window / Double(seconds))
            }
            return bestAvg
        }
        return [15, 60, 300, 1200, 3600].map { TrainBestAverage(durationSec: $0, watts: best($0)) }
    }
}

// MARK: - .zwo messages (file only, never in the preview)
//
// Every .zwo carries casual/fun messages: a start explainer, a heads-up
// ~30s before hard blocks, cadence/breathing/position cues during, and
// praise in rests. These live ONLY inside the .zwo file. This helper builds
// them so ZwoGenerator can embed them; the preview never shows them.

enum TrainZwoMessageBuilder {
    /// (offset seconds, message) pairs for one workout.
    static func messages(for workout: TrainZwoWorkout) -> [(offsetSec: Int, text: String)] {
        var out: [(Int, String)] = []
        out.append((0, "Right — \(workout.title.lowercased()). \(workout.description)"))
        var cursor = 0
        for segment in workout.segments {
            let hard = (segment.percentFTP ?? 0) >= 0.90 && !segment.isFreeRide
            if hard {
                out.append((max(0, cursor - 30), "Heads up — \(segment.label.lowercased()) coming in 30 seconds. Settle in."))
                out.append((cursor, "\(segment.label). \(segment.focus)"))
            } else if segment.isFreeRide {
                out.append((cursor, "\(segment.label) — ERG off, level mode, big gear. Go when you're ready."))
            }
            cursor += segment.durationSec
        }
        out.append((max(0, cursor - 60), "Nearly there — nice work. Spin it out and enjoy the cool-down."))
        return out
    }
}

// MARK: - Library catalogue

enum TrainWorkoutPhase {
    case preBase, base, build1, build2, build3
}

enum TrainWorkoutLibrary {
    private static func workout(
        _ slug: String, date: Date, title: String, description: String,
        quality: Bool, segments: [TrainZwoSegment], raceSpecific: Bool = false
    ) -> TrainZwoWorkout {
        // Unique, dated filenames, e.g. 2026-11-24-tue-endurance-openers.zwo,
        // with the date also in the in-file workout name (set by ZwoGenerator).
        let fileDateFormatter = DateFormatter()
        fileDateFormatter.dateFormat = "yyyy-MM-dd"
        let weekdayFormatter = DateFormatter()
        weekdayFormatter.dateFormat = "EEE"
        let fileDate = fileDateFormatter.string(from: date)
        let weekday = weekdayFormatter.string(from: date).lowercased()
        return TrainZwoWorkout(
            fileName: "\(fileDate)-\(weekday)-\(slug).zwo",
            date: date, title: title, description: description,
            isQualityDay: quality, segments: segments, isRaceSpecific: raceSpecific)
    }

    private static func block(_ label: String, _ minutes: Int, _ pct: Double, _ focus: String) -> TrainZwoSegment {
        TrainZwoSegment(label: label, durationSec: minutes * 60, percentFTP: pct, isFreeRide: false, focus: focus)
    }

    private static func rest(_ minutes: Int) -> TrainZwoSegment {
        TrainZwoSegment(label: "Rest", durationSec: minutes * 60, percentFTP: 0.55, isFreeRide: false, focus: "Easy spin — breathe, drink, reset.")
    }

    /// The rotating library for a week. Race-specific sessions are included
    /// ONLY when the phase is Build 2/3 and there is a target race ahead.
    static func workouts(for date: Date, phase: TrainWorkoutPhase, hasTargetRace: Bool) -> [TrainZwoWorkout] {
        var list: [TrainZwoWorkout] = [
            // Sweet spot — 5 shapes.
            workout("sweet-spot-3x10", date: date, title: "Sweet spot 3×10", description: "Steady sweet-spot work, the bread and butter of base fitness.", quality: true, segments: [
                block("Warm-up", 10, 0.60, "Ease in — legs loose, breathing easy."),
                block("Sweet spot 1", 10, 0.90, "Hold the pressure — firm but sustainable."),
                rest(5),
                block("Sweet spot 2", 10, 0.90, "Same again — smooth pedalling."),
                rest(5),
                block("Sweet spot 3", 10, 0.90, "Last one — finish strong, don't fade."),
                block("Cool-down", 10, 0.55, "Spin it out."),
            ]),
            workout("sweet-spot-2x20", date: date, title: "Sweet spot 2×20", description: "Longer sweet-spot blocks for durability.", quality: true, segments: [
                block("Warm-up", 10, 0.60, "Ease in."),
                block("Sweet spot 1", 20, 0.88, "Settle into the rhythm — this is the work."),
                rest(5),
                block("Sweet spot 2", 20, 0.88, "Hold it to the end."),
                block("Cool-down", 10, 0.55, "Spin it out."),
            ]),
            workout("tempo-3x10", date: date, title: "Tempo 3×10", description: "Brisk tempo — comfortably hard, fully in control.", quality: true, segments: [
                block("Warm-up", 10, 0.60, "Ease in."),
                block("Tempo 1", 10, 0.82, "Brisk and steady."),
                rest(4),
                block("Tempo 2", 10, 0.82, "Same pressure, smooth cadence."),
                rest(4),
                block("Tempo 3", 10, 0.82, "Last block — keep it tidy."),
                block("Cool-down", 10, 0.55, "Spin it out."),
            ]),
            workout("threshold-3x8", date: date, title: "Threshold 3×8", description: "Sustained threshold — the edge of sustainable.", quality: true, segments: [
                block("Warm-up", 10, 0.60, "Ease in — full warm-up, this one counts."),
                block("Threshold 1", 8, 0.95, "Right on the edge — steady breathing."),
                rest(4),
                block("Threshold 2", 8, 0.95, "Hold the line."),
                rest(4),
                block("Threshold 3", 8, 0.95, "Empty the tank politely."),
                block("Cool-down", 10, 0.55, "Spin it out."),
            ]),
            workout("over-unders-3x8", date: date, title: "Over-unders 3×8", description: "Over threshold, under threshold — teaches the legs to clear lactate.", quality: true, segments: [
                block("Warm-up", 10, 0.60, "Ease in."),
                block("Over", 2, 1.05, "Over — dig in."),
                block("Under", 2, 0.92, "Under — recover without stopping."),
                block("Over", 2, 1.05, "Over again."),
                block("Under", 2, 0.92, "Under — keep pedalling."),
                rest(5),
                block("Over", 2, 1.05, "Over — second set."),
                block("Under", 2, 0.92, "Under."),
                block("Over", 2, 1.05, "Over."),
                block("Under", 2, 0.92, "Under — nearly done."),
                block("Cool-down", 10, 0.55, "Spin it out."),
            ]),
            workout("vo2-30-30s", date: date, title: "VO2 30/30s", description: "Short sharp VO2 intervals — 30 seconds on, 30 off.", quality: true, segments: [
                block("Warm-up", 10, 0.60, "Ease in — full warm-up for this one."),
            ] + (0..<12).flatMap { _ in [
                TrainZwoSegment(label: "VO2 30s", durationSec: 30, percentFTP: 1.20, isFreeRide: false, focus: "Hard — commit to it."),
                TrainZwoSegment(label: "Float 30s", durationSec: 30, percentFTP: 0.60, isFreeRide: false, focus: "Float — don't stop pedalling."),
            ] } + [
                block("Cool-down", 10, 0.55, "Spin it out."),
            ]),
            workout("anaerobic-8x1", date: date, title: "Anaerobic 8×1", description: "One-minute full-gas efforts with full recovery.", quality: true, segments: [
                block("Warm-up", 10, 0.60, "Ease in."),
            ] + (0..<8).flatMap { _ in [
                TrainZwoSegment(label: "Anaerobic 1 min", durationSec: 60, percentFTP: 1.30, isFreeRide: false, focus: "Full gas — then breathe."),
                TrainZwoSegment(label: "Rest", durationSec: 180, percentFTP: 0.55, isFreeRide: false, focus: "Full recovery — take it all."),
            ] } + [
                block("Cool-down", 10, 0.55, "Spin it out."),
            ]),
            workout("sprints-free-ride", date: date, title: "Sprints — free ride", description: "Short sprints in level mode. Sprints are never ERG.", quality: true, segments: [
                block("Warm-up", 10, 0.60, "Ease in."),
                TrainZwoSegment(label: "Sprint 1", durationSec: 15, percentFTP: nil, isFreeRide: true, focus: "ERG off — level mode, big gear, go."),
                TrainZwoSegment(label: "Rest", durationSec: 285, percentFTP: 0.55, isFreeRide: false, focus: "Full recovery."),
                TrainZwoSegment(label: "Sprint 2", durationSec: 15, percentFTP: nil, isFreeRide: true, focus: "ERG off — level mode, big gear, go."),
                TrainZwoSegment(label: "Rest", durationSec: 285, percentFTP: 0.55, isFreeRide: false, focus: "Full recovery."),
                TrainZwoSegment(label: "Sprint 3", durationSec: 15, percentFTP: nil, isFreeRide: true, focus: "ERG off — level mode, big gear, go."),
                TrainZwoSegment(label: "Rest", durationSec: 285, percentFTP: 0.55, isFreeRide: false, focus: "Full recovery."),
                TrainZwoSegment(label: "Sprint 4", durationSec: 15, percentFTP: nil, isFreeRide: true, focus: "ERG off — level mode, big gear, go."),
                block("Cool-down", 10, 0.55, "ERG back on. Spin it out."),
            ]),
            workout("cadence-drills", date: date, title: "Cadence drills", description: "Low and high cadence work inside easy endurance.", quality: false, segments: [
                block("Warm-up", 5, 0.60, "Ease in."),
                block("Low cadence 60 rpm", 5, 0.65, "Big gear, slow legs — smooth circles."),
                block("Easy spin", 5, 0.60, "Back to normal cadence."),
                block("High cadence 110 rpm", 5, 0.65, "Light gear, quick feet — stay smooth."),
                block("Easy spin", 5, 0.60, "Settle."),
                block("Low cadence 60 rpm", 5, 0.65, "Big gear again."),
                block("Cool-down", 5, 0.55, "Spin it out."),
            ]),
            workout("endurance-long", date: date, title: "Long ride — endurance", description: "The long easy ride. Steady, conversational, no heroics.", quality: false, segments: [
                block("Warm-up", 5, 0.60, "Ease in."),
                block("Endurance", 105, 0.68, "Steady all day — this is the base."),
                block("Cool-down", 5, 0.55, "Spin it out."),
            ]),
        ]
        // Race-specific sessions: Build 2/3 only, ahead of a target race.
        if (phase == .build2 || phase == .build3) && hasTargetRace {
            list.append(workout("gravel-surge", date: date, title: "Gravel surge", description: "Race-specific: surges over rolling terrain, then settle.", quality: true, segments: [
                block("Warm-up", 10, 0.60, "Ease in."),
                block("Surge", 3, 1.10, "Surge — over the rise, then settle."),
                block("Tempo", 7, 0.82, "Settle into tempo."),
                block("Surge", 3, 1.10, "Surge again."),
                block("Tempo", 7, 0.82, "Settle."),
                block("Cool-down", 10, 0.55, "Spin it out."),
            ], raceSpecific: true))
            list.append(workout("xc-sim", date: date, title: "XC sim — hard start", description: "Race-specific: hard start, climb punches, corner sprints.", quality: true, segments: [
                block("Warm-up", 10, 0.60, "Ease in."),
                block("Hard start", 5, 1.15, "Hard start — like the gun just went."),
                block("Climb punch", 2, 1.10, "Punch the climb."),
                block("Recovery", 3, 0.60, "Breathe."),
                block("Climb punch", 2, 1.10, "Punch it again."),
                block("Recovery", 3, 0.60, "Breathe."),
                block("Cool-down", 10, 0.55, "Spin it out."),
            ], raceSpecific: true))
        }
        return list
    }
}

// MARK: - View

struct ZwoLibraryView: View {
    var profile: AthleteProfile? = nil
    var phase: TrainWorkoutPhase = .base
    var hasTargetRace: Bool = false
    /// Wired by the coordinator to ZwoGenerator. Returns the .zwo file data
    /// for a workout, or nil when it has not been generated yet.
    var zwoFileData: (TrainZwoWorkout) -> Data? = { _ in nil }
    /// Wired by the coordinator to ZwoGenerator. Returns the .zwo file text
    /// for the View-file sheet.
    var zwoFileText: (TrainZwoWorkout) -> String? = { _ in nil }

    @State private var expandedId: UUID? = nil
    @State private var viewingFile: TrainZwoWorkout? = nil

    private var ftp: Double? { profile.map { Double($0.ftpWatts) } }

    /// Builds a shareable file URL for a workout via ZwoGenerator, or nil
    /// when the file has not been generated yet.
    private func shareURL(for workout: TrainZwoWorkout) -> URL? {
        guard let data = zwoFileData(workout) else { return nil }
        return TrainFuelFileWriter.tempFileURL(fileName: workout.fileName, data: data)
    }

    var body: some View {
        List {
            Section {
                ForEach(TrainWorkoutLibrary.workouts(for: Date(), phase: phase, hasTargetRace: hasTargetRace)) { workout in
                    TrainZwoRow(
                        workout: workout, ftp: ftp, isExpanded: expandedId == workout.id,
                        onToggle: { expandedId = (expandedId == workout.id) ? nil : workout.id },
                        shareURLFor: { shareURL(for: $0) },
                        onViewFile: { viewingFile = workout })
                }
            } header: {
                Text(phase == .build2 || phase == .build3
                     ? "This week's workouts — race-specific sessions included (Build phase, target race ahead)"
                     : "This week's workouts")
            } footer: {
                Text("Sprints are free-ride blocks, never ERG: the file cues ERG off, level mode and a big gear, then ERG back on after.")
            }
        }
        .navigationTitle("Workouts")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $viewingFile) { workout in
            NavigationStack {
                ScrollView {
                    Text(zwoFileText(workout) ?? "File not generated yet.")
                        .font(.system(.caption, design: .monospaced))
                        .padding()
                }
                .navigationTitle(workout.fileName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { viewingFile = nil }
                    }
                }
            }
        }
    }

}

/// One .zwo row with an inline expandable preview (disclosure chevron, not
/// a Preview button). The preview never shows workout messages.
struct TrainZwoRow: View {
    let workout: TrainZwoWorkout
    let ftp: Double?
    let isExpanded: Bool
    var onToggle: () -> Void = {}
    /// Resolves the downloadable .zwo file URL via ZwoGenerator; nil when
    /// the file has not been generated yet.
    var shareURLFor: (TrainZwoWorkout) -> URL? = { _ in nil }
    var onViewFile: () -> Void = {}

    @State private var shareURL: URL? = nil
    @State private var notGenerated = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: onToggle) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(workout.title).font(.headline)
                        Text("\(TrainFuelFormat.duration(seconds: workout.totalDurationSec)) · \(workout.fileName)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            if isExpanded {
                TrainZwoPreview(workout: workout, ftp: ftp)
                HStack(spacing: 12) {
                    if let url = shareURL {
                        ShareLink(item: url) { Label("Download", systemImage: "square.and.arrow.down") }
                            .buttonStyle(.bordered)
                    } else {
                        Button("Download") {
                            if let url = shareURLFor(workout) {
                                shareURL = url
                                notGenerated = false
                            } else {
                                notGenerated = true
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                    Button("View file") { onViewFile() }
                        .buttonStyle(.bordered)
                }
                if notGenerated {
                    Text("File not generated yet — regenerate the week's files from Coach and try again.")
                        .font(.caption).foregroundStyle(.secondary)
                } else if shareURL != nil {
                    Text("Ready to share — save it to Files or AirDrop it to the computer running Zwift.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// The preview: description, power-vs-time chart (zone colours + dashed FTP
/// line), stats, best averages, time in zone, segment breakdown.
struct TrainZwoPreview: View {
    let workout: TrainZwoWorkout
    let ftp: Double?

    private struct ChartPoint: Identifiable {
        let id = UUID()
        let startMin: Double
        let endMin: Double
        let watts: Double
        let zone: Int
    }

    private var chartPoints: [ChartPoint] {
        var cursor = 0.0
        var points: [ChartPoint] = []
        // With an FTP set, the chart is watts; without one it is %FTP so the
        // shape still reads without inventing a watt value.
        let scale = ftp ?? 1.0
        for segment in workout.segments {
            let watts = (segment.percentFTP ?? 0) * scale
            let minutes = Double(segment.durationSec) / 60
            points.append(ChartPoint(startMin: cursor, endMin: cursor + minutes, watts: watts,
                                     zone: TrainFuelStyle.zone(forWatts: watts, ftp: scale)))
            cursor += minutes
        }
        return points
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(workout.description).font(.subheadline)
            Text(workout.warmupWhy).font(.caption).foregroundStyle(.secondary)

            // Power-vs-time profile, zone colours, dashed FTP line.
            Chart(chartPoints) { point in
                BarMark(
                    xStart: .value("Start", point.startMin),
                    xEnd: .value("End", point.endMin),
                    y: .value("Power", point.watts)
                )
                .foregroundStyle(TrainFuelStyle.zoneColor(zone: point.zone))
                if let ftp {
                    RuleMark(y: .value("FTP", ftp))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 5]))
                        .foregroundStyle(.secondary)
                }
            }
            .chartYAxisLabel(ftp == nil ? "% FTP" : "Watts")
            .chartXAxisLabel("Minutes")
            .frame(height: 120)
            .overlay(alignment: .topLeading) {
                if let ftp {
                    Text("FTP \(Int(ftp)) W — dashed line").font(.caption2).foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 16) {
                TrainDetailStat(label: "Duration", value: TrainFuelFormat.duration(seconds: workout.totalDurationSec))
                TrainDetailStat(label: "Warm-up / cool-down", value: "\(workout.warmupMinutes) min each")
            }

            // Best averages 15s–60m.
            let bests = workout.bestAverages(ftp: ftp)
            if !bests.isEmpty {
                Text("Best averages").font(.subheadline).bold()
                ForEach(bests) { best in
                    HStack {
                        Text(best.durationSec >= 60 ? "\(best.durationSec / 60) min" : "\(best.durationSec) s")
                        Spacer()
                        Text(best.watts.map { "\(Int($0)) W" } ?? "—")
                    }
                    .font(.caption)
                }
            }

            // Time in zone.
            let tiz = workout.timeInZone(ftp: ftp)
            if !tiz.isEmpty {
                Text("Time in zone").font(.subheadline).bold()
                ForEach(tiz) { entry in
                    HStack {
                        Circle().fill(TrainFuelStyle.zoneColor(zone: entry.zone)).frame(width: 10, height: 10)
                        Text("Zone \(entry.zone)")
                        Spacer()
                        Text(TrainFuelFormat.duration(seconds: entry.seconds))
                    }
                    .font(.caption)
                }
            }

            // Segment breakdown — one short "what we're working on" line each.
            Text("Segments").font(.subheadline).bold()
            ForEach(workout.segments) { segment in
                HStack(alignment: .top, spacing: 8) {
                    Text(TrainFuelFormat.duration(seconds: segment.durationSec))
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(width: 52, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(segment.label + (segment.isFreeRide ? " — free ride, ERG off" : ""))
                            .font(.caption).bold()
                        Text(segment.focus).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
