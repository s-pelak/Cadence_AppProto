// GlucoseWorkoutView.swift
//
// Exercise glucose trends — the workout time-aligned CGM analysis. It
// aggregates real CGM ride windows into drop rate, time to low, post-ride
// and delayed-low patterns, and a fueling-timing read.
//
// This needs workout time-aligned data AND 5-minute readings. Hourly data is
// too coarse and gets an honest empty state — never presented as 5-minute
// readings. Workout glucose = actual CGM readings only, in the window: the
// hour before, the workout itself, and the hour after.
//
// Observational only: fueling and timing observations, never dosing advice.

import SwiftUI
import Charts

/// One workout's glucose window, from actual readings only.
struct FuelWorkoutGlucoseWindow: Identifiable {
    let id = UUID()
    var title: String
    var start: Date
    var end: Date
    var startGlucose: Double?
    var minGlucose: Double?
    var endGlucose: Double?
    /// Minutes from workout start to the first reading below the low bound.
    var minutesToLow: Int?
    /// Lowest reading in the 2 hours after the workout (delayed low check).
    var postLow: Double?
    /// Glucose at the start of the window (hour before) vs at workout start.
    var preWindowGlucose: Double?
    var readingCount: Int

    /// Drop rate in mg/dL per hour from workout start to the low point.
    var dropRatePerHour: Double? {
        guard let start = startGlucose, let min = minGlucose,
              let minutes = minutesToLow, minutes > 0 else { return nil }
        return (start - min) / (Double(minutes) / 60.0)
    }
}

enum FuelWorkoutGlucose {
    /// Builds one window per workout from actual readings only.
    static func windows(
        readings: [GlucoseReading], workouts: [FuelGlucoseWorkout], low: Double = 70
    ) -> [FuelWorkoutGlucoseWindow] {
        workouts.map { workout in
            let preStart = workout.start.addingTimeInterval(-3600)
            let postEnd = workout.end.addingTimeInterval(3600)
            let window = readings.filter { $0.timestamp >= preStart && $0.timestamp <= postEnd }
                .sorted { $0.timestamp < $1.timestamp }
            let during = window.filter { $0.timestamp >= workout.start && $0.timestamp <= workout.end }
            let pre = window.filter { $0.timestamp < workout.start }
            let post = readings.filter { $0.timestamp > workout.end && $0.timestamp <= workout.end.addingTimeInterval(7200) }
            let firstLow = during.first { $0.valueMgDl < low }
            let minutesToLow = firstLow.map { Int($0.timestamp.timeIntervalSince(workout.start) / 60) }
            return FuelWorkoutGlucoseWindow(
                title: workout.title,
                start: workout.start, end: workout.end,
                startGlucose: during.first?.valueMgDl,
                minGlucose: during.map(\.valueMgDl).min(),
                endGlucose: during.last?.valueMgDl,
                minutesToLow: minutesToLow,
                postLow: post.map(\.valueMgDl).min(),
                preWindowGlucose: pre.first?.valueMgDl,
                readingCount: window.count)
        }
    }

    /// Fueling-timing read: the typical minute into a workout when the drop
    /// starts, across windows that actually dropped. Returns nil with too
    /// little data — never a made-up timing.
    static func typicalDropMinute(_ windows: [FuelWorkoutGlucoseWindow]) -> Int? {
        let minutes = windows.compactMap(\.minutesToLow).sorted()
        guard minutes.count >= 3 else { return nil }
        return minutes[minutes.count / 2]
    }
}

struct GlucoseWorkoutView: View {
    var readings: [GlucoseReading] = []
    var workouts: [FuelGlucoseWorkout] = []
    var granularity: FuelGlucoseGranularity = .hourly
    var low: Double = 70

    private var windows: [FuelWorkoutGlucoseWindow] {
        FuelWorkoutGlucose.windows(readings: readings, workouts: workouts, low: low)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if granularity != .fiveMinute {
                    TrainFuelEmptyState(
                        title: "5-minute readings make this analysis sharp",
                        message: "Your glucose data is hourly, which is too coarse to time drops, lows, or fueling windows. Import 5-minute readings (Dexcom Share or Clarity CSV) to unlock exercise glucose trends. Hourly data is never presented here as 5-minute readings.")
                } else if windows.isEmpty || windows.allSatisfy({ $0.readingCount == 0 }) {
                    TrainFuelEmptyState(
                        title: "No workout glucose yet",
                        message: "Log a workout with CGM readings in the hour before, during, and hour after, and its window will appear here.")
                } else {
                    // Summary read.
                    if let dropMinute = FuelWorkoutGlucose.typicalDropMinute(windows) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Fueling-timing read").font(.headline)
                            Text("You typically start dropping after about \(dropMinute) minutes — eat by the \(max(0, dropMinute - 15))-minute mark.")
                                .font(.subheadline)
                            Text("A timing observation from your own windows, not a prescription.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding()
                        .background(Color.gray.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .padding(.horizontal)
                    } else {
                        Text("Not enough dropping windows yet to time your fueling — keep logging workouts with CGM on.")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .padding(.horizontal)
                    }

                    // Per-workout windows.
                    ForEach(windows) { window in
                        FuelWorkoutGlucoseCard(window: window, low: low)
                    }
                }
            }
            .padding(.vertical)
        }
        .navigationTitle("Exercise glucose")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct FuelWorkoutGlucoseCard: View {
    let window: FuelWorkoutGlucoseWindow
    var low: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(window.title).font(.headline)
            Text("\(TrainFuelFormat.shortDateTime(window.start)) – \(window.end.formatted(date: .omitted, time: .shortened))")
                .font(.caption).foregroundStyle(.secondary)
            if window.readingCount == 0 {
                Text("No CGM readings in this window yet.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 16) {
                    if let start = window.startGlucose {
                        TrainFuelHeroValue(value: "\(Int(start))", unit: "start")
                    }
                    if let min = window.minGlucose {
                        TrainFuelHeroValue(value: "\(Int(min))", unit: "low point")
                    }
                    if let rate = window.dropRatePerHour {
                        TrainFuelHeroValue(value: String(format: "%.0f", rate), unit: "mg/dL/hr drop")
                    }
                }
                if let minutes = window.minutesToLow {
                    Text("First low after \(minutes) minutes.").font(.subheadline)
                }
                if let postLow = window.postLow, postLow < low {
                    Text("Delayed low after the workout — lowest \(Int(postLow)) in the 2 hours after.")
                        .font(.subheadline).foregroundStyle(.orange)
                } else if window.postLow != nil {
                    Text("No delayed low in the 2 hours after.").font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }
}
