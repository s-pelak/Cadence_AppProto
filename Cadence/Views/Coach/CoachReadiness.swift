// CoachReadiness.swift
//
// Coach-facing readiness helpers. The readiness maths is owned by the
// engine builder — ReadinessCalculator / ReadinessResult / ReadinessBand —
// so nothing here re-implements scoring or weights. This file only maps
// the engine result into the one-line "take" Cade speaks, and resolves
// the current training phase from the engine's trajectory.
//
// Glucose is deliberately NOT an input to readiness (engine contract),
// and readiness never produces dosing advice.

import Foundation

/// The one-line take Cade speaks under the readiness score. The take is
/// a plain-language read of the engine's score and band, not a second
/// calculation.
enum CoachReadinessTake {
    static func text(for result: ReadinessResult?) -> String {
        guard let result, let score = result.score, let band = result.band else {
            return "Not enough data yet. Log sleep or a check-in and Cade will read it."
        }
        switch band {
        case .prime:
            return "Prime — \(score). You can go as planned — today is a good day to add stress."
        case .high:
            return "High — \(score). You can go with the plan as written."
        case .moderate:
            return "Moderate — \(score). You can ride today as planned, with the top end trimmed."
        case .low:
            return "Low — \(score). You can swap the hard work for easy today."
        case .poor:
            return "Poor — \(score). You can rest today and let form come back."
        }
    }
}

/// Resolves the current phase label from the engine's trajectory, using
/// the nearest A race. Returns nil when there is no start date to
/// anchor from, so the UI shows the honest empty state.
enum CoachPhase {
    static func label(
        startDate: Date?,
        aRaceDate: Date?,
        currentPhase: TrainingPhase,
        weekInPhase: Int
    ) -> String? {
        guard startDate != nil else { return nil }
        let weeksUntilRace = aRaceDate.map {
            max(0, Calendar.current.dateComponents([.weekOfYear], from: Date(), to: $0).weekOfYear ?? 0)
        }
        let trajectory = AdaptationEngine.phaseTrajectory(
            weeksUntilARace: weeksUntilRace,
            currentPhase: currentPhase,
            weekInPhase: weekInPhase
        )
        return trajectory.label
    }
}

/// ACWR from a PMC series: acute = mean daily load over the last 7 days,
/// chronic = mean over the last 28. Nil until 28 days of history exist —
/// the model never computes it on thin data.
func coachACWR(points: [FormCalculator.DailyForm]) -> Double? {
    FormCalculator.acwr(dailyLoads: points.map(\.dailyLoad))
}

/// Current phase from the engine, anchored on the start date and the
/// nearest A race when one is known. Without a race, the 4-week
/// mesocycle position (3 load + 1 recovery) is the phase.
func coachCurrentPhase(startDate: Date?, aRaceDate: Date? = nil) -> (phase: String, weekInPhase: Int, totalWeeks: Int) {
    guard let startDate else { return ("Pre-base", 1, 1) }
    let calendar = Calendar.current
    let weeksSinceStart = max(0, calendar.dateComponents([.weekOfYear], from: startDate, to: Date()).weekOfYear ?? 0)
    if let aRaceDate {
        let weeksUntilRace = max(0, calendar.dateComponents([.weekOfYear], from: Date(), to: aRaceDate).weekOfYear ?? 0)
        let trajectory = AdaptationEngine.phaseTrajectory(
            weeksUntilARace: weeksUntilRace,
            currentPhase: .base,
            weekInPhase: (weeksSinceStart % 4) + 1
        )
        return (trajectory.phase.rawValue, trajectory.weekInPhase, trajectory.weeksInPhase)
    }
    let position = AdaptationEngine.mesocyclePosition(weeksSinceBlockStart: weeksSinceStart)
    if position.isRecoveryWeek { return ("Recovery", 4, 4) }
    return (position.block, position.weekInBlock + 1, 4)
}
