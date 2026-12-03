// CoachTodayCard.swift
//
// ONE merged "Today" card — not separate Today / "Today, given your body" /
// Training readiness cards. It shows, each exactly once: today's planned
// session, readiness score + band, the take, and rows for Sleep, HRV,
// Form, Glucose today, Protein.
//
// "Today, given my body" is a compact strip under Today that expands in
// place on tap and shrinks on a second tap — no open-then-back navigation.
//
// Today session analysis: for a logged session, a BRIEF PROSE PARAGRAPH
// (2-3 short sentences, plain words, NO numbers in the paragraph — no
// watts, no NP, no targets, no heart rate, no load, no durations).
// Numbers live behind the "Full numbers in the training log" link, which
// switches to the Train tab. A ride's power, HR and cadence come ONLY from
// its stored .fit record stream — never from Apple Health or intervals.icu
// aggregates. A ride with no stored .fit says so plainly and substitutes
// nothing. Honest about missing data throughout (e.g. no CGM in the window).
//
// Coach keeps only the decision + the one-line why. All model-calculation
// detail lives in Settings → Debug, never here.

import SwiftUI

// MARK: - Data

/// One planned / logged session for today.
struct CoachTodaySessionSummary {
    let title: String
    let detail: String
    let kind: String // cycling / strength / rest
    /// For a DONE strength session: the ACTUAL logged workout —
    /// exercises with sets/reps/weights as logged (per-side where
    /// logged). Planned sessions keep showing the plan. Empty for
    /// rides and for sessions not yet done.
    let loggedLines: [String]

    init(title: String, detail: String, kind: String, loggedLines: [String] = []) {
        self.title = title
        self.detail = detail
        self.kind = kind
        self.loggedLines = loggedLines
    }
}

/// Everything the Today card renders, built from stored data by
/// `coachBuildTodayData` (same file, below).
struct CoachTodayData {
    let plannedSessions: [CoachTodaySessionSummary]
    let isRestDay: Bool
    let sleepText: String
    let hrvText: String
    let formText: String
    let glucoseText: String
    let proteinText: String
    /// Brief prose paragraph (3-5 sentences) for a logged session, or nil.
    let sessionAnalysis: String?
    /// One-line "For the week" line.
    let weekLine: String
    /// "Today, given my body" lines, shown when the strip expands.
    let givenMyBodyLines: [String]
}

// MARK: - View

struct CoachTodayCard: View {
    let data: CoachTodayData
    let readiness: ReadinessResult?
    let glucoseEnabled: Bool
    /// Switches to the Train tab (the "Full numbers in the training log" link).
    var onShowFullNumbers: () -> Void = {}

    @State private var givenMyBodyExpanded = false

    var body: some View {
        CadenceCard {
            VStack(alignment: .leading, spacing: 12) {
                // Header: date + phase is shown by CoachView above the card.
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Today")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                        if let score = readiness?.score, let band = readiness?.band {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("\(score)")
                                    .font(.cadenceNumber(size: 40))
                                Text(band.rawValue)
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(Color(hex: band.colorHex))
                            }
                            .accessibilityLabel("Readiness \(score), \(band.rawValue)")
                        } else {
                            Text("Not enough data yet")
                                .font(.system(size: 20, weight: .semibold))
                        }
                    }
                    Spacer()
                    // The take, one line.
                    Text(CoachReadinessTake.text(for: readiness))
                        .font(.system(size: 15, weight: .semibold))
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 140)
                }

                CoachReadinessBar(score: readiness?.score)

                // Today's planned session.
                VStack(alignment: .leading, spacing: 4) {
                    Text("Planned today")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                    if data.isRestDay {
                        Text("Rest day")
                            .font(.system(size: 17, weight: .semibold))
                    } else if data.plannedSessions.isEmpty {
                        Text("Nothing planned yet")
                            .font(.system(size: 17, weight: .semibold))
                        Text("Your plan fills in from your start date.")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(data.plannedSessions.enumerated()), id: \.offset) { _, session in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(session.title)
                                    .font(.system(size: 17, weight: .semibold))
                                Text(session.detail)
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                // Done strength session: the logged
                                // workout as logged, not the plan.
                                ForEach(Array(session.loggedLines.enumerated()), id: \.offset) { _, line in
                                    Text(line)
                                        .font(.system(size: 13))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                Divider()

                // Rows — each exactly once.
                todayRow(label: "Sleep", value: data.sleepText, icon: "bed.double")
                todayRow(label: "HRV", value: data.hrvText, icon: "waveform.path.ecg")
                todayRow(label: "Form", value: data.formText, icon: "chart.line.uptrend.xyaxis")
                if glucoseEnabled {
                    todayRow(label: "Glucose today", value: data.glucoseText, icon: "drop")
                }
                todayRow(label: "Protein", value: data.proteinText, icon: "fork.knife")

                // Today session analysis — brief prose paragraph, no numbers.
                if let analysis = data.sessionAnalysis {
                    Divider()
                    Text("Today's session")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(analysis)
                        .font(.system(size: 15))
                    Button("Full numbers in the training log", action: onShowFullNumbers)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.cadenceAccent)
                }

                // "For the week", one line.
                Divider()
                HStack(spacing: 6) {
                    Text("For the week")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(data.weekLine)
                        .font(.system(size: 13))
                }

                // "Today, given my body" — compact strip, expands in place.
                Button(action: { givenMyBodyExpanded.toggle() }) {
                    HStack {
                        Text("Today, given my body")
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 13, weight: .semibold))
                            .rotationEffect(.degrees(givenMyBodyExpanded ? 180 : 0))
                    }
                    .frame(minHeight: CadenceLayout.minTouchTarget)
                }
                .buttonStyle(.plain)
                if givenMyBodyExpanded {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(data.givenMyBodyLines, id: \.self) { line in
                            Text("•  \(line)")
                                .font(.system(size: 15))
                        }
                    }
                }
            }
        }
    }

    private func todayRow(label: String, value: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .frame(width: 22)
            Text(label)
                .font(.system(size: 15))
            Spacer()
            Text(value)
                .font(.system(size: 15, weight: .semibold))
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value)")
    }
}

// MARK: - Builder

/// Builds the Today card's data from stored records. Numbers for a ride
/// come only from its stored .fit record stream (see the analysis builder).
func coachBuildTodayData(
    ridesToday: [Ride],
    strengthToday: [StrengthSession],
    isRestDay: Bool,
    latestSleep: SleepLog?,
    glucoseToday: [GlucoseReading],
    mealsToday: [Meal],
    proteinTargetGrams: Double?,
    formTSB: Double?,
    readiness: ReadinessResult?,
    hardDaysBanked: Int,
    loadSoFar: Double,
    tomorrowTitle: String?
) -> CoachTodayData {
    var sessions: [CoachTodaySessionSummary] = []
    for ride in ridesToday {
        sessions.append(CoachTodaySessionSummary(
            title: ride.title,
            detail: coachRideDetail(ride),
            kind: "cycling"
        ))
    }
    for session in strengthToday {
        // Done session: the logged workout as logged — sets/reps/
        // weights per exercise, per-side where logged.
        let loggedLines = session.exercises.sorted { $0.order < $1.order }.map { ex -> String in
            let done = ex.sets.filter(\.isDone)
            let setText = done.map { set -> String in
                var parts: [String] = []
                if let reps = set.reps { parts.append("\(reps) reps") }
                if let secs = set.durationSec { parts.append("\(secs) s") }
                if let w = set.weightKg {
                    let wText = w.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(w)) : String(format: "%.1f", w)
                    parts.append("@ \(wText) kg")
                }
                if set.perSide { parts.append("per side") }
                return parts.isEmpty ? "—" : parts.joined(separator: " ")
            }.joined(separator: ", ")
            return "\(ex.exerciseName) — \(done.count) × \(setText)"
        }
        sessions.append(CoachTodaySessionSummary(
            title: session.title,
            detail: session.rpe.map { "Session RPE \($0)" } ?? "Logged",
            kind: "strength",
            loggedLines: loggedLines
        ))
    }

    let sleepText: String
    if let sleep = latestSleep {
        sleepText = "\(sleep.totalMinutes / 60)h \(sleep.totalMinutes % 60)m"
    } else {
        sleepText = "Not logged"
    }
    let hrvText: String
    if let hrv = latestSleep?.hrvMs {
        hrvText = "\(Int(hrv)) ms"
    } else {
        hrvText = "Not logged"
    }
    let formText: String
    if let tsb = formTSB {
        formText = "\(Int(tsb)) TSS · \(coachFormBandLabel(tsb))"
    } else {
        formText = "Not enough data yet"
    }
    let glucoseText: String
    if glucoseToday.isEmpty {
        glucoseText = "Not yet flowing"
    } else {
        let values = glucoseToday.map(\.valueMgDl)
        let average = values.reduce(0, +) / Double(values.count)
        glucoseText = "Avg \(Int(average)) mg/dL · \(values.count) readings"
    }
    let proteinText: String
    let proteinToday = mealsToday.compactMap(\.proteinGrams).reduce(0, +)
    if mealsToday.isEmpty {
        proteinText = "Not logged"
    } else if let target = proteinTargetGrams, target > 0 {
        proteinText = "\(Int(proteinToday)) of \(Int(target)) g"
    } else {
        proteinText = "\(Int(proteinToday)) g"
    }

    let weekLine = "Hard day \(hardDaysBanked) banked · load so far \(Int(loadSoFar))" +
        (tomorrowTitle.map { " · tomorrow: \($0)" } ?? "")

    let givenMyBodyLines: [String]
    if let readiness, !readiness.factors.isEmpty {
        givenMyBodyLines = readiness.factors.map { factor in
            "\(factor.name) \(factor.valueText) — \(factor.stalenessText == "Fresh" ? "looks fine" : factor.stalenessText.lowercased())"
        }
    } else {
        givenMyBodyLines = ["Not enough data yet — log sleep, HRV, or a workout and this fills in."]
    }

    return CoachTodayData(
        plannedSessions: sessions,
        isRestDay: isRestDay,
        sleepText: sleepText,
        hrvText: hrvText,
        formText: formText,
        glucoseText: glucoseText,
        proteinText: proteinText,
        sessionAnalysis: coachSessionAnalysis(
            ridesToday: ridesToday,
            strengthToday: strengthToday,
            glucoseToday: glucoseToday,
            readiness: readiness,
            formTSB: formTSB
        ),
        weekLine: weekLine,
        givenMyBodyLines: givenMyBodyLines
    )
}

private func coachRideDetail(_ ride: Ride) -> String {
    let minutes = ride.durationSec / 60
    var parts: [String] = ["\(minutes) min"]
    if let km = ride.distanceKm, km > 0 {
        parts.append(String(format: "%.1f km", km))
    }
    if let np = ride.normalizedPowerW {
        parts.append("NP \(np) W")
    }
    return parts.joined(separator: " · ")
}

/// Form band label for a TSB value in TSS points.
func coachFormBandLabel(_ tsb: Double) -> String {
    switch tsb {
    case 30...: return "recharging"
    case 5..<30: return "fresh"
    case -10..<5: return "maintaining"
    case -30..<(-10): return "optimal training"
    default: return "overloading"
    }
}

/// Builds the brief prose paragraph (2-3 short sentences, plain words,
/// NO numbers) for today's logged session, via the Cade prose service.
/// The numbers still decide the take — they just never appear in the
/// text; they live behind the "Full numbers in the training log" link.
/// Ride power, HR and cadence come ONLY from the stored .fit record
/// stream: a ride without one says so plainly and substitutes nothing,
/// and a file with no power stream is never read off HR.
private func coachSessionAnalysis(
    ridesToday: [Ride],
    strengthToday: [StrengthSession],
    glucoseToday: [GlucoseReading],
    readiness: ReadinessResult?,
    formTSB: Double?
) -> String? {
    let prose = TemplateCadeProseService()
    if let ride = ridesToday.first {
        let evidence: String
        if ride.source == .fitFile, ride.normalizedPowerW != nil {
            evidence = "completed"
        } else if ride.source == .fitFile {
            evidence = "no power stream"
        } else {
            evidence = "no file"
        }
        let change: String
        if let score = readiness?.score, score < 50 {
            change = "ease"
        } else if let tsb = formTSB, tsb <= -30 {
            change = "rest"
        } else if let score = readiness?.score, score >= 95 {
            change = "harden"
        } else {
            change = "none"
        }
        let windowReadings = glucoseToday.filter { reading in
            reading.timestamp >= ride.startDate &&
            reading.timestamp <= ride.startDate.addingTimeInterval(TimeInterval(ride.durationSec))
        }
        return prose.todayParagraph(take: TodayTake(
            kind: "ride", evidence: evidence, change: change,
            glucoseCovered: !windowReadings.isEmpty
        ))
    }
    if strengthToday.first != nil {
        return prose.todayParagraph(take: TodayTake(
            kind: "strength", evidence: "completed", change: "none",
            glucoseCovered: !glucoseToday.isEmpty
        ))
    }
    return nil
}
