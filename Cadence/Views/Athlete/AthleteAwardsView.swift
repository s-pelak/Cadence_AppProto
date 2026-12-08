// AthleteAwardsView.swift
//
// Athlete → Awards: a large, fun badge set across cycling, power,
// strength, consistency, recovery, and races & places. Every badge
// is tiered bronze / silver / gold / platinum, with platinum
// reserved for the hardest. Secret achievements stay masked until
// earned — no title or progress leaks before they are earned.
//
// THE locked rule: awards are earned ONLY from actual logged
// activity. Never from a number typed in onboarding. Entering an FTP
// in onboarding earns ZERO awards. A wiped app with nothing logged
// shows ZERO earned awards. FTP badges therefore check LOGGED FTP
// TESTS (FTPTest records), never AthleteProfile.ftpWatts.
//
// The catalog below is data-driven: each definition names a metric
// and a threshold, and evaluation runs against logged data only.
// The catalog is generated from badge families so the set stays
// large without hand-writing hundreds of entries; the tier thresholds
// are the rebuild's badge table, stated here rather than presented
// as original copy.

import SwiftUI

// MARK: - Badge model (view-local)

enum AthleteAwardTier: String, CaseIterable {
    case bronze, silver, gold, platinum

    var label: String { rawValue.capitalized }

    var color: Color {
        switch self {
        case .bronze: return Color(red: 0.72, green: 0.45, blue: 0.20)
        case .silver: return Color(red: 0.65, green: 0.65, blue: 0.68)
        case .gold: return Color(red: 0.85, green: 0.65, blue: 0.10)
        case .platinum: return Color(red: 0.55, green: 0.75, blue: 0.85)
        }
    }
}

enum AthleteAwardCategory: String, CaseIterable {
    case cycling, power, strength, consistency, recovery, racesAndPlaces

    var label: String {
        switch self {
        case .cycling: return "Cycling"
        case .power: return "Power"
        case .strength: return "Strength"
        case .consistency: return "Consistency"
        case .recovery: return "Recovery"
        case .racesAndPlaces: return "Races & places"
        }
    }
}

/// What a badge measures. Evaluation reads logged data only.
enum AthleteAwardMetric: Hashable {
    case longestRideKm
    case totalDistanceKm
    case rideCount
    case bestNormalizedPower
    case bestFiveMinutePower
    case bestTwentyMinutePower
    case testedFTP // logged FTP tests only — never a typed-in FTP
    case wattsPerKg // from a logged test + weigh-in, never typed FTP alone
    case strengthSessionCount
    case heaviestEstimated1RMKg
    case weekStreak
    case longestWeekStreak
    case sleepNightsLogged
    case restfulNights
    case eventsCompleted
    case totalTonnageKg
}

struct AthleteAwardDefinition: Identifiable, Hashable {
    let id: String
    let title: String
    let category: AthleteAwardCategory
    let tier: AthleteAwardTier
    let metric: AthleteAwardMetric
    let threshold: Double
    let isSecret: Bool
    let thresholdLabel: String
}

// MARK: - Catalog

/// Data-driven tiered catalog. Families expand into bronze / silver /
/// gold / platinum rows; platinum is the hardest in every family.
enum AthleteAwardCatalog {
    static func definitions() -> [AthleteAwardDefinition] {
        var defs: [AthleteAwardDefinition] = []
        func add(_ family: String, category: AthleteAwardCategory, metric: AthleteAwardMetric, thresholds: [(AthleteAwardTier, Double, String)], secret: Bool = false) {
            for (tier, value, label) in thresholds {
                defs.append(AthleteAwardDefinition(
                    id: "\(family)-\(tier.rawValue)",
                    title: "\(family) · \(tier.label)",
                    category: category,
                    tier: tier,
                    metric: metric,
                    threshold: value,
                    isSecret: secret,
                    thresholdLabel: label
                ))
            }
        }
        add("Longest ride", category: .cycling, metric: .longestRideKm, thresholds: [
            (.bronze, 50, "Ride 50 km"), (.silver, 100, "Ride 100 km"),
            (.gold, 160, "Ride 160 km"), (.platinum, 200, "Ride 200 km"),
        ])
        add("Total distance", category: .cycling, metric: .totalDistanceKm, thresholds: [
            (.bronze, 500, "Ride 500 km total"), (.silver, 1000, "Ride 1,000 km total"),
            (.gold, 5000, "Ride 5,000 km total"), (.platinum, 10000, "Ride 10,000 km total"),
        ])
        add("Rides logged", category: .cycling, metric: .rideCount, thresholds: [
            (.bronze, 10, "Log 10 rides"), (.silver, 50, "Log 50 rides"),
            (.gold, 100, "Log 100 rides"), (.platinum, 250, "Log 250 rides"),
        ])
        add("Best Normalized Power", category: .power, metric: .bestNormalizedPower, thresholds: [
            (.bronze, 150, "NP 150 W"), (.silver, 200, "NP 200 W"),
            (.gold, 250, "NP 250 W"), (.platinum, 300, "NP 300 W"),
        ])
        add("Best 5-minute power", category: .power, metric: .bestFiveMinutePower, thresholds: [
            (.bronze, 200, "5 min 200 W"), (.silver, 250, "5 min 250 W"),
            (.gold, 300, "5 min 300 W"), (.platinum, 350, "5 min 350 W"),
        ])
        add("Best 20-minute power", category: .power, metric: .bestTwentyMinutePower, thresholds: [
            (.bronze, 150, "20 min 150 W"), (.silver, 200, "20 min 200 W"),
            (.gold, 250, "20 min 250 W"), (.platinum, 300, "20 min 300 W"),
        ])
        // FTP badges: only a LOGGED test counts. A typed onboarding
        // FTP earns none of these.
        add("Tested FTP", category: .power, metric: .testedFTP, thresholds: [
            (.bronze, 150, "Test FTP 150 W"), (.silver, 175, "Test FTP 175 W"),
            (.gold, 200, "Test FTP 200 W"), (.platinum, 225, "Test FTP 225 W"),
        ])
        add("Power to weight", category: .power, metric: .wattsPerKg, thresholds: [
            (.bronze, 2.0, "Test 2.0 W/kg"), (.silver, 2.5, "Test 2.5 W/kg"),
            (.gold, 3.0, "Test 3.0 W/kg"), (.platinum, 4.0, "Test 4.0 W/kg"),
        ])
        add("Strength sessions", category: .strength, metric: .strengthSessionCount, thresholds: [
            (.bronze, 5, "Log 5 strength sessions"), (.silver, 25, "Log 25 strength sessions"),
            (.gold, 50, "Log 50 strength sessions"), (.platinum, 100, "Log 100 strength sessions"),
        ])
        add("Heaviest estimated 1RM", category: .strength, metric: .heaviestEstimated1RMKg, thresholds: [
            (.bronze, 20, "Estimated 1RM 20 kg"), (.silver, 32, "Estimated 1RM 32 kg"),
            (.gold, 50, "Estimated 1RM 50 kg"), (.platinum, 80, "Estimated 1RM 80 kg"),
        ])
        add("Total tonnage", category: .strength, metric: .totalTonnageKg, thresholds: [
            (.bronze, 1000, "Lift 1,000 kg total"), (.silver, 10000, "Lift 10,000 kg total"),
            (.gold, 50000, "Lift 50,000 kg total"), (.platinum, 100000, "Lift 100,000 kg total"),
        ])
        add("Week streak", category: .consistency, metric: .weekStreak, thresholds: [
            (.bronze, 2, "Train 2 weeks in a row"), (.silver, 4, "Train 4 weeks in a row"),
            (.gold, 8, "Train 8 weeks in a row"), (.platinum, 16, "Train 16 weeks in a row"),
        ])
        add("Longest week streak", category: .consistency, metric: .longestWeekStreak, thresholds: [
            (.bronze, 4, "Longest streak 4 weeks"), (.silver, 8, "Longest streak 8 weeks"),
            (.gold, 16, "Longest streak 16 weeks"), (.platinum, 26, "Longest streak 26 weeks"),
        ])
        add("Nights logged", category: .recovery, metric: .sleepNightsLogged, thresholds: [
            (.bronze, 7, "Log 7 nights"), (.silver, 30, "Log 30 nights"),
            (.gold, 90, "Log 90 nights"), (.platinum, 180, "Log 180 nights"),
        ])
        add("Restful nights", category: .recovery, metric: .restfulNights, thresholds: [
            (.bronze, 5, "5 restful nights"), (.silver, 20, "20 restful nights"),
            (.gold, 50, "50 restful nights"), (.platinum, 100, "100 restful nights"),
        ])
        add("Events finished", category: .racesAndPlaces, metric: .eventsCompleted, thresholds: [
            (.bronze, 1, "Finish 1 event"), (.silver, 3, "Finish 3 events"),
            (.gold, 5, "Finish 5 events"), (.platinum, 10, "Finish 10 events"),
        ])
        // Secret achievements: masked until earned. No title or
        // progress leaks before they are earned.
        add("Century weekend", category: .cycling, metric: .longestRideKm, thresholds: [
            (.platinum, 160, "Ride 160 km on back-to-back days"),
        ], secret: true)
        add("Before sunrise", category: .consistency, metric: .rideCount, thresholds: [
            (.gold, 5, "Log 5 rides starting before 6am"),
        ], secret: true)
        return defs
    }
}

// MARK: - Evaluation (logged activity only)

enum AthleteAwardEvaluation {
    /// Current value of each metric, computed from logged data only.
    static func metricValues(inputs: AthleteProgressInputs, events: [RaceEvent]) -> [AthleteAwardMetric: Double] {
        var values: [AthleteAwardMetric: Double] = [:]
        values[.longestRideKm] = inputs.rides.compactMap(\.distanceKm).max() ?? 0
        values[.totalDistanceKm] = inputs.rides.compactMap(\.distanceKm).reduce(0, +)
        values[.rideCount] = Double(inputs.rides.count)
        values[.bestNormalizedPower] = Double(inputs.rides.compactMap(\.normalizedPowerW).max() ?? 0)
        values[.bestFiveMinutePower] = Double(bestPower(rides: inputs.rides, durationSec: 300) ?? 0)
        values[.bestTwentyMinutePower] = Double(bestPower(rides: inputs.rides, durationSec: 1200) ?? 0)
        // Logged FTP tests only. profile.ftpWatts is deliberately
        // NOT read here — a typed onboarding FTP earns zero awards.
        values[.testedFTP] = Double(inputs.ftpTests.map(\.ftpWatts).max() ?? 0)
        let latestTest = inputs.ftpTests.max { $0.date < $1.date }
        if let test = latestTest, let weight = inputs.profile?.bodyWeightKg, weight > 0 {
            values[.wattsPerKg] = Double(test.ftpWatts) / weight
        } else {
            values[.wattsPerKg] = 0
        }
        values[.strengthSessionCount] = Double(inputs.strengthSessions.count)
        values[.heaviestEstimated1RMKg] = heaviest1RM(sessions: inputs.strengthSessions)
        values[.totalTonnageKg] = inputs.strengthSessions.reduce(0) { $0 + AthleteStrengthStats.tonnage(of: $1) }
        let streaks = weekStreaks(sessions: inputs.strengthSessions, rides: inputs.rides)
        values[.weekStreak] = Double(streaks.current)
        values[.longestWeekStreak] = Double(streaks.longest)
        values[.sleepNightsLogged] = Double(inputs.sleepLogs.count)
        values[.restfulNights] = Double(inputs.sleepLogs.filter {
            AthleteSleepRead.read(totalMinutes: $0.totalMinutes, deepMinutes: $0.deepMinutes, remMinutes: $0.remMinutes) == .restful
        }.count)
        // RaceEvent carries no completion flag, so past events are NOT
        // counted as finished — a date passing is not a finish. This
        // family stays unearned until the model owner adds a
        // completion record. Never award it from a date alone.
        values[.eventsCompleted] = 0
        return values
    }

    /// Earned check for one definition. Secret badges get their own
    /// evaluation so a shared metric cannot earn them by accident.
    static func isEarned(_ definition: AthleteAwardDefinition, values: [AthleteAwardMetric: Double], inputs: AthleteProgressInputs) -> Bool {
        switch definition.id {
        case "Century weekend-platinum":
            // 160 km rides on two consecutive days.
            let longDays = Set(inputs.rides.filter { ($0.distanceKm ?? 0) >= 160 }.map {
                Calendar.current.startOfDay(for: $0.startDate)
            })
            return longDays.contains { day in
                longDays.contains(Calendar.current.date(byAdding: .day, value: 1, to: day) ?? day)
            }
        case "Before sunrise-gold":
            let earlyRides = inputs.rides.filter {
                Calendar.current.component(.hour, from: $0.startDate) < 6
            }
            return earlyRides.count >= 5
        default:
            return (values[definition.metric] ?? 0) >= definition.threshold
        }
    }

    private static func bestPower(rides: [Ride], durationSec: Int) -> Int? {
        var best: Int?
        for ride in rides {
            if let point = ride.powerCurve.first(where: { $0.durationSec == durationSec }) {
                best = max(best ?? 0, point.watts)
            }
        }
        return best
    }

    private static func heaviest1RM(sessions: [StrengthSession]) -> Double {
        var best = 0.0
        for session in sessions {
            for exercise in session.exercises {
                if let value = AthleteStrengthStats.bestEstimated1RM(in: session, exerciseId: exercise.exerciseId) {
                    best = max(best, value)
                }
            }
        }
        return best
    }

    /// Consecutive weeks with training logged, current + longest.
    /// Weeks are Monday-anchored; a week counts if it has a ride or
    /// a strength session.
    static func weekStreaks(sessions: [StrengthSession], rides: [Ride]) -> (current: Int, longest: Int) {
        var weeks = Set<Date>()
        let calendar = Calendar.current
        func weekStart(_ date: Date) -> Date {
            let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
            return calendar.date(from: components) ?? calendar.startOfDay(for: date)
        }
        for ride in rides { weeks.insert(weekStart(ride.startDate)) }
        for session in sessions { weeks.insert(weekStart(session.date)) }
        guard !weeks.isEmpty else { return (0, 0) }
        let sorted = weeks.sorted()
        var longest = 1
        var run = 1
        for index in sorted.indices.dropFirst() {
            let gap = calendar.dateComponents([.day], from: sorted[index - 1], to: sorted[index]).day ?? 0
            if gap == 7 { run += 1 } else { run = 1 }
            longest = max(longest, run)
        }
        // Current streak: count back from this week while weeks are consecutive.
        var current = 0
        var cursor = weekStart(Date())
        while weeks.contains(cursor) {
            current += 1
            cursor = calendar.date(byAdding: .day, value: -7, to: cursor) ?? cursor
        }
        return (current, longest)
    }
}

// MARK: - View

struct AthleteAwardsView: View {
    let inputs: AthleteProgressInputs
    let events: [RaceEvent]

    @State private var selectedCategory: AthleteAwardCategory?

    private var definitions: [AthleteAwardDefinition] {
        AthleteAwardCatalog.definitions()
    }

    private var values: [AthleteAwardMetric: Double] {
        AthleteAwardEvaluation.metricValues(inputs: inputs, events: events)
    }

    private func isEarned(_ definition: AthleteAwardDefinition) -> Bool {
        AthleteAwardEvaluation.isEarned(definition, values: values, inputs: inputs)
    }

    private var earnedCount: Int {
        definitions.filter(isEarned).count
    }

    private var shownDefinitions: [AthleteAwardDefinition] {
        guard let selectedCategory else { return definitions }
        return definitions.filter { $0.category == selectedCategory }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(earnedCount) of \(definitions.count) earned")
                    .font(.headline)
                Spacer()
                Text("Awards are motivation — earned from logged activity only.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    AthleteAwardChip(label: "All", isSelected: selectedCategory == nil) {
                        selectedCategory = nil
                    }
                    ForEach(AthleteAwardCategory.allCases, id: \.self) { category in
                        AthleteAwardChip(label: category.label, isSelected: selectedCategory == category) {
                            selectedCategory = category
                        }
                    }
                }
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(shownDefinitions) { definition in
                    AthleteAwardBadgeView(definition: definition, isEarned: isEarned(definition))
                }
            }
        }
    }
}

private struct AthleteAwardChip: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.15), in: Capsule())
                .foregroundStyle(isSelected ? Color.white : Color.primary)
        }
        .frame(minHeight: 44)
    }
}

private struct AthleteAwardBadgeView: View {
    let definition: AthleteAwardDefinition
    let isEarned: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: isEarned ? "medal.fill" : "medal")
                    .foregroundStyle(isEarned ? definition.tier.color : Color.secondary)
                Spacer()
                Text(definition.tier.label)
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(definition.tier.color.opacity(isEarned ? 0.2 : 0.08), in: Capsule())
            }
            if definition.isSecret && !isEarned {
                // Masked: no title or progress leaks before it is earned.
                Text("Secret achievement")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text("Keep training to reveal it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(definition.title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text(definition.thresholdLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .opacity(isEarned ? 1 : 0.6)
    }
}
