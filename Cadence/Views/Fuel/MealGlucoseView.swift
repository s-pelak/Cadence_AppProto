// MealGlucoseView.swift
//
// Meal view + basal trends, both retrospective only.
//
// Meal view: carbs, the user's carb count, insulin only. BG before = the
// CGM reading just before the meal log; BG after = the reading after. The
// retrospective read says whether it looked like enough or not enough —
// never a suggested dose, never a suggested basal change.
//
// Basal trends: the user's pump basal settings, or MDI long-acting settings,
// shown as overall trends over time — so the user can make a more informed
// decision themselves, not so the app suggests a number.

import SwiftUI
import Charts

/// One basal entry, as the user records it (pump basal rate or MDI
/// long-acting dose). The coordinator supplies these; the app never invents
/// or suggests a value.
struct FuelBasalEntry: Identifiable {
    let id = UUID()
    var date: Date
    /// e.g. "Pump basal" or "MDI long-acting".
    var source: String
    var unitsPerDay: Double?
    var ratePerHour: Double?
}

struct MealGlucoseView: View {
    var meals: [Meal] = []
    var readings: [GlucoseReading] = []
    var basalEntries: [FuelBasalEntry] = []

    /// The reading just before a timestamp, or nil.
    private func readingBefore(_ date: Date) -> GlucoseReading? {
        readings.filter { $0.timestamp <= date }.max { $0.timestamp < $1.timestamp }
    }

    /// The reading just after a timestamp, or nil.
    private func readingAfter(_ date: Date) -> GlucoseReading? {
        readings.filter { $0.timestamp > date }.min { $0.timestamp < $1.timestamp }
    }

    /// Retrospective read only: did the logged carbs + insulin look like
    /// enough, from the readings around the meal? Never advice.
    private func retrospective(before: Double?, after: Double?, low: Double = 70, high: Double = 180) -> String {
        guard let after else { return "No reading after this meal yet." }
        if after < low { return "Dropped low afterwards — worth a look back at this meal." }
        if after > high { return "Ran high afterwards — worth a look back at this meal." }
        if let before, after < before - 50 { return "Came down a long way after this meal." }
        return "Looked steady afterwards."
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Meals — retrospective only")
                    .font(.headline)
                    .padding(.horizontal)
                Text("Carbs, your carb count, and insulin only. Nothing here suggests a dose or a basal change — the read is for you to decide from.")
                    .font(.caption).foregroundStyle(.secondary)
                    .padding(.horizontal)

                if meals.isEmpty {
                    TrainFuelEmptyState(title: "No meals logged yet", message: "Log a meal in Food and its glucose window will show up here.")
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(meals.sorted { $0.timestamp > $1.timestamp }) { meal in
                            let before = readingBefore(meal.timestamp)
                            let after = readingAfter(meal.timestamp)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(meal.title).font(.headline)
                                Text(TrainFuelFormat.shortDateTime(meal.timestamp))
                                    .font(.caption).foregroundStyle(.secondary)
                                HStack(spacing: 12) {
                                    if let userCarbs = meal.userCarbEstimateGrams {
                                        Text("Your carbs: \(Int(userCarbs)) g").font(.caption)
                                    }
                                    if let appCarbs = meal.aiCarbEstimateGrams {
                                        Text("App estimate: \(Int(appCarbs)) g").font(.caption)
                                    }
                                    if let insulin = meal.insulinDoseUnits {
                                        Text("Insulin: \(insulin, specifier: "%.1f") u (logged)").font(.caption)
                                    }
                                }
                                .foregroundStyle(.secondary)
                                HStack(spacing: 12) {
                                    Text("BG before: \(before.map { "\(Int($0.valueMgDl))" } ?? "—")").font(.caption)
                                    Text("BG after: \(after.map { "\(Int($0.valueMgDl))" } ?? "—")").font(.caption)
                                }
                                .foregroundStyle(.secondary)
                                Text(retrospective(before: before?.valueMgDl, after: after?.valueMgDl))
                                    .font(.subheadline)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .background(Color.gray.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .padding(.horizontal)
                        }
                    }
                }

                Text("Basal trends")
                    .font(.headline)
                    .padding(.horizontal)
                if basalEntries.isEmpty {
                    TrainFuelEmptyState(
                        title: "No basal entries yet",
                        message: "Record your pump basal or MDI long-acting settings over time and the trend will show here — for you to decide from, not for the app to suggest a number.")
                } else {
                    Chart(basalEntries) { entry in
                        if let rate = entry.ratePerHour {
                            LineMark(
                                x: .value("Date", entry.date),
                                y: .value("Basal rate", rate)
                            )
                            .foregroundStyle(.teal)
                        }
                    }
                    .frame(height: 160)
                    .padding(.horizontal)
                    ForEach(basalEntries.sorted { $0.date > $1.date }) { entry in
                        HStack {
                            Text(entry.source).font(.subheadline)
                            Spacer()
                            Text(TrainFuelFormat.shortDate(entry.date)).font(.caption).foregroundStyle(.secondary)
                            if let rate = entry.ratePerHour {
                                Text(String(format: "%.2f u/hr", rate)).font(.subheadline)
                            } else if let daily = entry.unitsPerDay {
                                Text(String(format: "%.0f u/day", daily)).font(.subheadline)
                            }
                        }
                        .padding(.horizontal)
                    }
                }
            }
            .padding(.vertical)
        }
        .navigationTitle("Meals & basal")
        .navigationBarTitleDisplayMode(.inline)
    }
}
