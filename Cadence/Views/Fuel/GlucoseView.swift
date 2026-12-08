// GlucoseView.swift
//
// Glucose: Dexcom-style AGP dot chart for the CURRENT calendar week (not a
// rolling 7 days), day-by-day AGP with the same stats, scrollable week by
// week, workout overlay with start/stop + intensity, Patterns DIRECTLY
// under the main graph, top stats (time in range, average daily, estimated
// A1C), GMI/CV/TIR as small chips.
//
// Governing rule, everywhere in this file: glucose is observational and
// analytical only. It NEVER feeds readiness or any training decision, and it
// NEVER produces dosing advice. Trends, not treatment decisions.
//
// Data honesty:
// - Raw samples first. An hourly fallback is tagged explicitly as hourly and
//   never presented as 5-minute readings. Exercise glucose trends need
//   5-minute readings; hourly data gets an honest empty state there.
// - Imported batches stay pending (invisible to all charts) until the user
//   taps "Activate 5-minute import".
// - Glucose is OPT-IN. A user who does not pick it never sees glucose
//   onboarding, cards, or mentions.

import SwiftUI
import Charts
import UniformTypeIdentifiers

/// Reading granularity, judged from the data itself. Hourly data is too
/// coarse for exercise trends and must be flagged as such.
enum FuelGlucoseGranularity {
    case fiveMinute
    case hourly
    case mixed
}

/// A parsed import batch, pending until activated. Parsing is non-destructive
/// and the batch stays invisible to charts and coach until activation.
public struct FuelGlucosePendingBatch: Identifiable {
    public let id = UUID()
    var fileName: String
    var sourceLabel: String // "Apple Health export" or "Dexcom Clarity CSV"
    var readingCount: Int
    var firstDate: Date?
    var lastDate: Date?
    var isFiveMinute: Bool
    var fileData: Data?
}

/// One workout window for the overlay (start/stop + intensity).
struct FuelGlucoseWorkout: Identifiable {
    let id = UUID()
    var title: String
    var start: Date
    var end: Date
    /// e.g. "Easy", "Moderate", "Hard".
    var intensity: String
}

/// One AGP bin: average for that time of day + a variation band.
struct FuelAGPBin: Identifiable {
    let id = UUID()
    var minutesOfDay: Int
    var average: Double
    var lowEdge: Double
    var highEdge: Double
    var count: Int
}

enum FuelAGP {
    /// Bins readings into 30-minute bins of the day and returns the average
    /// plus a variation band per bin. The band is the 10th–90th spread of
    /// the readings in the bin — shown as a band, never as a single line.
    static func bins(for readings: [GlucoseReading]) -> [FuelAGPBin] {
        var grouped: [Int: [Double]] = [:]
        let calendar = Calendar.current
        for reading in readings {
            let comps = calendar.dateComponents([.hour, .minute], from: reading.timestamp)
            let minutes = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
            grouped[(minutes / 30) * 30, default: []].append(reading.valueMgDl)
        }
        return grouped.map { minutes, values in
            let sorted = values.sorted()
            let mean = values.reduce(0, +) / Double(values.count)
            let low = sorted[max(0, Int(Double(sorted.count) * 0.10) - 1)]
            let high = sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.90))]
            return FuelAGPBin(minutesOfDay: minutes, average: mean, lowEdge: low, highEdge: high, count: values.count)
        }.sorted { $0.minutesOfDay < $1.minutesOfDay }
    }

    static func timeInRange(_ readings: [GlucoseReading], low: Double, high: Double) -> Double? {
        guard !readings.isEmpty else { return nil }
        let inside = readings.filter { $0.valueMgDl >= low && $0.valueMgDl <= high }.count
        return Double(inside) / Double(readings.count) * 100
    }

    static func mean(_ readings: [GlucoseReading]) -> Double? {
        guard !readings.isEmpty else { return nil }
        return readings.map(\.valueMgDl).reduce(0, +) / Double(readings.count)
    }

    /// Coefficient of variation, %.
    static func coefficientOfVariation(_ readings: [GlucoseReading]) -> Double? {
        guard let mean = mean(readings), mean > 0, readings.count > 1 else { return nil }
        let variance = readings.map { pow($0.valueMgDl - mean, 2) }.reduce(0, +) / Double(readings.count - 1)
        return sqrt(variance) / mean * 100
    }

    /// Glucose Management Indicator, % (spec formula).
    static func gmi(_ readings: [GlucoseReading]) -> Double? {
        guard let mean = mean(readings) else { return nil }
        return 3.31 + 0.02392 * mean
    }

    /// Estimated A1C from mean glucose (standard ADAG relation).
    static func estimatedA1C(_ readings: [GlucoseReading]) -> Double? {
        guard let mean = mean(readings) else { return nil }
        return (mean + 46.7) / 28.7
    }
}

/// Short pattern reads, computed from the week's readings only. Fueling and
/// timing observations only — never dosing.
enum FuelGlucosePatterns {
    static func patterns(for readings: [GlucoseReading], low: Double, high: Double) -> [String] {
        guard !readings.isEmpty else { return [] }
        var out: [String] = []
        let calendar = Calendar.current
        let overnight = readings.filter { (calendar.component(.hour, from: $0.timestamp) < 6) }
        let overnightLows = overnight.filter { $0.valueMgDl < low }.count
        if overnightLows > 0 {
            out.append("\(overnightLows) low reading\(overnightLows == 1 ? "" : "s") overnight (midnight–6am) this week.")
        }
        let highs = readings.filter { $0.valueMgDl > high }.count
        if highs > readings.count / 4 {
            out.append("More than a quarter of readings ran above \(Int(high)) this week.")
        }
        let lows = readings.filter { $0.valueMgDl < low }.count
        if lows > 0 {
            out.append("\(lows) low reading\(lows == 1 ? "" : "s") below \(Int(low)) this week.")
        }
        if out.isEmpty {
            out.append("No strong patterns this week — readings stayed mostly in range.")
        }
        return out
    }
}

struct GlucoseView: View {
    var readings: [GlucoseReading] = []
    var meals: [Meal] = []
    var workouts: [FuelGlucoseWorkout] = []
    var granularity: FuelGlucoseGranularity = .hourly
    var glucoseEnabled: Bool = false
    var onEnableGlucose: () -> Void = {}
    var onActivateBatch: (FuelGlucosePendingBatch) -> Void = { _ in }
    /// Wired by the coordinator to the export parsers. Nil = unparseable.
    var parseHealthExport: (Data, String) -> FuelGlucosePendingBatch? = { _, _ in nil }
    var parseClarityCSV: (Data, String) -> FuelGlucosePendingBatch? = { _, _ in nil }

    @State private var weekOffset = 0
    @State private var selectedDay: Date? = nil
    @State private var lowRange: Double = 70
    @State private var highRange: Double = 180
    @State private var pendingBatches: [FuelGlucosePendingBatch] = []
    @State private var showingHealthImporter = false
    @State private var showingClarityImporter = false
    @State private var importError: String? = nil

    private var calendar: Calendar { Calendar.current }

    private var weekStart: Date {
        let today = calendar.date(byAdding: .day, value: weekOffset * 7, to: Date()) ?? Date()
        return calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: today)) ?? today
    }

    private var weekEnd: Date { calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart }

    private var weekReadings: [GlucoseReading] {
        readings.filter { $0.timestamp >= weekStart && $0.timestamp < weekEnd }
    }

    private var dayReadings: [GlucoseReading] {
        guard let selectedDay else { return weekReadings }
        return weekReadings.filter { calendar.isDate($0.timestamp, inSameDayAs: selectedDay) }
    }

    private var weekDays: [Date] {
        (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !glucoseEnabled {
                    TrainFuelEmptyState(
                        title: "Glucose is opt-in",
                        message: "Glucose tracking is observational only — trends, not treatment. It never changes training decisions and never suggests doses. Turn it on to see your CGM data here.",
                        actionLabel: "Turn on glucose tracking",
                        onAction: onEnableGlucose)
                } else if readings.isEmpty {
                    TrainFuelEmptyState(
                        title: "No glucose readings yet",
                        message: "Connect Dexcom Share or import an export below. An empty morning is normal — CGM reaches Apple Health with a delay, so early readings show as not yet flowing, not as an error.")
                    importSection
                } else {
                    // Top stats.
                    FuelGlucoseTopStats(readings: weekReadings, low: lowRange, high: highRange)

                    // Granularity honesty.
                    if granularity != .fiveMinute {
                        Label("These readings are hourly rollups — too coarse for sharp exercise analysis. Import 5-minute readings for the full picture.",
                              systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(.orange)
                            .padding(.horizontal)
                    }

                    // Week navigation.
                    HStack {
                        Button { weekOffset -= 1 } label: { Image(systemName: "chevron.left") }
                        Spacer()
                        Text("Week of \(TrainFuelFormat.shortDate(weekStart))")
                            .font(.headline)
                        Spacer()
                        Button { weekOffset += 1 } label: { Image(systemName: "chevron.right") }
                    }
                    .padding(.horizontal)

                    // Main AGP graph (current calendar week).
                    FuelAGPChart(bins: FuelAGP.bins(for: weekReadings), low: lowRange, high: highRange)
                        .padding(.horizontal)

                    // Patterns DIRECTLY under the main graph.
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Patterns").font(.headline)
                        ForEach(FuelGlucosePatterns.patterns(for: weekReadings, low: lowRange, high: highRange), id: \.self) { pattern in
                            Text("• \(pattern)").font(.subheadline)
                        }
                    }
                    .padding(.horizontal)

                    // Day-by-day AGP with the same stats.
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Day by day").font(.headline)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(weekDays, id: \.self) { day in
                                    Button(TrainFuelFormat.shortDate(day)) {
                                        selectedDay = day
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(selectedDay.map { calendar.isDate($0, inSameDayAs: day) } ?? false ? TrainFuelStyle.accent : nil)
                                }
                            }
                        }
                        if let selectedDay {
                            FuelAGPChart(bins: FuelAGP.bins(for: dayReadings), low: lowRange, high: highRange)
                            FuelGlucoseTopStats(readings: dayReadings, low: lowRange, high: highRange)
                            Text("Day: \(TrainFuelFormat.shortDate(selectedDay))").font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text("Pick a day to see its AGP with the same stats.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal)

                    // Workout overlay: start/stop + intensity.
                    if !workouts.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Workouts this week").font(.headline)
                            ForEach(workouts) { workout in
                                HStack {
                                    Text(workout.title).font(.subheadline)
                                    Spacer()
                                    Text("\(TrainFuelFormat.shortDateTime(workout.start)) – \(workout.end.formatted(date: .omitted, time: .shortened))")
                                        .font(.caption).foregroundStyle(.secondary)
                                    Text(workout.intensity).font(.caption)
                                }
                            }
                            NavigationLink("Exercise glucose trends") {
                                GlucoseWorkoutView(readings: readings, workouts: workouts, granularity: granularity)
                            }
                            .font(.subheadline)
                        }
                        .padding(.horizontal)
                    }

                    NavigationLink("Meals & basal trends") {
                        MealGlucoseView(meals: meals, readings: readings)
                    }
                    .font(.subheadline)
                    .padding(.horizontal)

                    importSection

                    // Settings at the bottom: user-selectable high/low ranges.
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Target range").font(.headline)
                        Stepper("Low: \(Int(lowRange))", value: $lowRange, in: 40...120, step: 5)
                        Stepper("High: \(Int(highRange))", value: $highRange, in: 120...300, step: 5)
                        Text("Glucose is observational only — it never feeds readiness or training decisions, and it never suggests a dose or a basal change.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.vertical)
        }
        .fileImporter(isPresented: $showingHealthImporter, allowedContentTypes: [.xml], allowsMultipleSelection: false) { result in
            handleImport(result, parser: parseHealthExport)
        }
        .fileImporter(isPresented: $showingClarityImporter, allowedContentTypes: [.commaSeparatedText], allowsMultipleSelection: false) { result in
            handleImport(result, parser: parseClarityCSV)
        }
    }

    private var importSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Import").font(.headline)
            Button("Import Apple Health export") { showingHealthImporter = true }
                .buttonStyle(.bordered)
            Button("Import Dexcom Clarity CSV") { showingClarityImporter = true }
                .buttonStyle(.bordered)
            if let importError {
                Text(importError).font(.caption).foregroundStyle(.red)
            }
            ForEach(pendingBatches) { batch in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(batch.fileName) — \(batch.readingCount) readings (\(batch.sourceLabel))")
                        .font(.subheadline)
                    Text(batch.isFiveMinute ? "5-minute readings" : "Hourly readings — tagged as hourly, not 5-minute.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Activate 5-minute import") {
                        onActivateBatch(batch)
                        pendingBatches.removeAll { $0.id == batch.id }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!batch.isFiveMinute)
                    if !batch.isFiveMinute {
                        Text("Hourly batches cannot replace 5-minute data.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            Text("Imported batches stay pending and invisible to all charts until you activate them. Parsing is non-destructive.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal)
    }

    private func handleImport(_ result: Result<[URL], Error>, parser: (Data, String) -> FuelGlucosePendingBatch?) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                let data = try Data(contentsOf: url)
                if let batch = parser(data, url.lastPathComponent) {
                    pendingBatches.append(batch)
                    importError = nil
                } else {
                    importError = "“\(url.lastPathComponent)” could not be parsed. Nothing was imported."
                }
            } catch {
                importError = "Could not read “\(url.lastPathComponent)”."
            }
        case .failure:
            importError = "The file could not be opened."
        }
    }
}

// MARK: - AGP chart + top stats

/// Dexcom-style AGP dot chart: dots = average for that time of day, with a
/// variation band. Midnight to midnight, current calendar week by default.
struct FuelAGPChart: View {
    var bins: [FuelAGPBin]
    var low: Double
    var high: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if bins.isEmpty {
                TrainFuelEmptyState(title: "No readings in this period", message: "Readings will appear here once they flow in.")
            } else {
                Chart {
                    ForEach(bins) { bin in
                        AreaMark(
                            x: .value("Time", bin.minutesOfDay),
                            yStart: .value("Low", bin.lowEdge),
                            yEnd: .value("High", bin.highEdge)
                        )
                        .foregroundStyle(Color.teal.opacity(0.15))
                    }
                    ForEach(bins) { bin in
                        PointMark(
                            x: .value("Time", bin.minutesOfDay),
                            y: .value("Average", bin.average)
                        )
                        .foregroundStyle(.teal)
                    }
                    RuleMark(y: .value("Low", low))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(.green)
                    RuleMark(y: .value("High", high))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(.orange)
                }
                .chartXAxis {
                    AxisMarks(values: [0, 360, 720, 1080, 1440]) { value in
                        AxisValueLabel {
                            if let minutes = value.as(Int.self) {
                                Text("\(minutes / 60):00")
                            }
                        }
                    }
                }
                .frame(height: 180)
                Text("Dots = average for that time of day; band = variation. Dashed lines = your target range.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct FuelGlucoseTopStats: View {
    var readings: [GlucoseReading]
    var low: Double
    var high: Double

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 16) {
                if let tir = FuelAGP.timeInRange(readings, low: low, high: high) {
                    TrainFuelHeroValue(value: String(format: "%.0f", tir), unit: "% in range")
                }
                if let mean = FuelAGP.mean(readings) {
                    TrainFuelHeroValue(value: "\(Int(mean))", unit: "mg/dL avg")
                }
                if let a1c = FuelAGP.estimatedA1C(readings) {
                    TrainFuelHeroValue(value: String(format: "%.1f", a1c), unit: "est. A1C")
                }
            }
            HStack(spacing: 8) {
                if let gmi = FuelAGP.gmi(readings) {
                    Text("GMI \(String(format: "%.1f", gmi))%")
                        .font(.caption).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.gray.opacity(0.2)).clipShape(Capsule())
                }
                if let cv = FuelAGP.coefficientOfVariation(readings) {
                    Text("CV \(String(format: "%.0f", cv))%")
                        .font(.caption).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.gray.opacity(0.2)).clipShape(Capsule())
                }
                if let tir = FuelAGP.timeInRange(readings, low: low, high: high) {
                    Text("TIR \(String(format: "%.0f", tir))%")
                        .font(.caption).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.gray.opacity(0.2)).clipShape(Capsule())
                }
            }
            if readings.isEmpty {
                Text("No readings in this period yet.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }
}
