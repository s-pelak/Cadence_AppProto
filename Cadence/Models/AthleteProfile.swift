import Foundation
import SwiftData

// MARK: - AthleteProfile
//
// The single athlete record. All values start nil/empty — onboarding
// collects them. Nothing here is seeded with a real person's data:
// no name, weight, FTP, or ratio is hard-coded anywhere in the app.
//
// All stored values are metric internally; imperial/metric is a display
// choice only (UnitsPreference). A unit swap converts a typed value live
// and never clears it; stored metric values never change on a unit swap.

@Model
final class AthleteProfile {
    var id: UUID

    /// Display name, collected in onboarding. Cade uses it when speaking.
    var displayName: String?
    var dateOfBirth: Date?
    var sex: Sex?
    /// Stored metric (cm). Display converts from this.
    var heightCm: Double?
    /// Stored metric (kg). Updated automatically by a new WeighIn.
    /// Never overwritten from a stale external source.
    var bodyWeightKg: Double?

    /// Current FTP in watts. Updated automatically by a new FTPTest.
    /// A typed FTP from onboarding is a starting estimate, NOT a test:
    /// it earns nothing and is not shown as a tested result.
    var ftpWatts: Int?
    /// Date of the most recent logged FTP *test* (not a typed estimate).
    /// Drives the <2 months FTP-outlook rule: the outlook is shown only
    /// while the most recent test is less than 2 months old.
    var ftpTestDate: Date?
    var maxHRBpm: Int?
    var restingHRBpm: Int?

    /// Insulin-to-carb ratio, stored as data only (e.g. "1:8").
    /// NEVER used to compute a dose. The app never suggests insulin.
    var insulinToCarbRatio: String?

    var unitsPreference: UnitsPreference

    /// Cached rider type, derived from the W/kg power profile.
    /// Recomputed from logged data; never typed in by hand.
    var riderTypeCached: RiderType?

    var onboardingCompleted: Bool
    var planStartDate: Date?

    @Relationship(deleteRule: .cascade)
    var ftpTests: [FTPTest]

    @Relationship(deleteRule: .cascade)
    var weighIns: [WeighIn]

    init(
        id: UUID = UUID(),
        displayName: String? = nil,
        dateOfBirth: Date? = nil,
        sex: Sex? = nil,
        heightCm: Double? = nil,
        bodyWeightKg: Double? = nil,
        ftpWatts: Int? = nil,
        ftpTestDate: Date? = nil,
        maxHRBpm: Int? = nil,
        restingHRBpm: Int? = nil,
        insulinToCarbRatio: String? = nil,
        unitsPreference: UnitsPreference = .imperial,
        riderTypeCached: RiderType? = nil,
        onboardingCompleted: Bool = false,
        planStartDate: Date? = nil,
        ftpTests: [FTPTest] = [],
        weighIns: [WeighIn] = []
    ) {
        self.id = id
        self.displayName = displayName
        self.dateOfBirth = dateOfBirth
        self.sex = sex
        self.heightCm = heightCm
        self.bodyWeightKg = bodyWeightKg
        self.ftpWatts = ftpWatts
        self.ftpTestDate = ftpTestDate
        self.maxHRBpm = maxHRBpm
        self.restingHRBpm = restingHRBpm
        self.insulinToCarbRatio = insulinToCarbRatio
        self.unitsPreference = unitsPreference
        self.riderTypeCached = riderTypeCached
        self.onboardingCompleted = onboardingCompleted
        self.planStartDate = planStartDate
        self.ftpTests = ftpTests
        self.weighIns = weighIns
    }

    /// W/kg from the current FTP and body weight. Nil until both exist.
    var wattsPerKg: Double? {
        guard let ftpWatts, let bodyWeightKg, bodyWeightKg > 0 else { return nil }
        return Double(ftpWatts) / bodyWeightKg
    }

    /// The most recent *logged test* (not a typed estimate), if any.
    var latestFTPTest: FTPTest? {
        ftpTests.filter { !$0.isOnboardingEstimate }.max(by: { $0.date < $1.date })
    }

    /// True when the most recent FTP test is less than 2 months old.
    /// Only then may the FTP outlook be shown.
    var hasCurrentFTPTest: Bool {
        guard let testDate = latestFTPTest?.date else { return false }
        let twoMonthsAgo = Calendar.current.date(byAdding: .month, value: -2, to: Date()) ?? Date.distantPast
        return testDate >= twoMonthsAgo
    }
}

/// Rider type, derived from the W/kg power profile across durations.
/// Labels only; thresholds live in the Engine (ZoneCalculator / capability
/// code) and the reasoning is always shown alongside the label.
public enum RiderType: String, Codable, Sendable {
    case puncheur = "Puncheur"
    case climber = "Climber"
    case sprinter = "Sprinter"
    case allRounder = "All-rounder"
    case timeTrialist = "Time Trialist"
    case unknown
}

// MARK: - FTPTest
//
// A logged FTP test. Logging a test updates AthleteProfile.ftpWatts and
// recalculates all zones. A typed FTP from onboarding is stored with
// isOnboardingEstimate = true and is NOT a test: it earns zero awards
// and does not count toward the FTP-outlook gate.

@Model
final class FTPTest {
    var id: UUID
    var date: Date
    var ftpWatts: Int
    /// e.g. "Zwift ramp test". Free text, user-entered.
    var method: String?
    /// e.g. the trainer or meter used. Free text, user-entered.
    var device: String?
    var bestMinuteWatts: Int?
    /// True for a value typed in onboarding. Never a test, never an award.
    var isOnboardingEstimate: Bool

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        ftpWatts: Int,
        method: String? = nil,
        device: String? = nil,
        bestMinuteWatts: Int? = nil,
        isOnboardingEstimate: Bool = false
    ) {
        self.id = id
        self.date = date
        self.ftpWatts = ftpWatts
        self.method = method
        self.device = device
        self.bestMinuteWatts = bestMinuteWatts
        self.isOnboardingEstimate = isOnboardingEstimate
    }
}

// MARK: - WeighIn
//
// Weekly, same-time weigh-ins; trend only. A new weigh-in updates
// AthleteProfile.bodyWeightKg automatically. A single weigh-in is never
// shown as a weight trend (gated: needs more than one reading).

@Model
final class WeighIn {
    var id: UUID
    var date: Date
    /// Stored metric (kg).
    var weightKg: Double
    var source: WeighInSource

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        weightKg: Double,
        source: WeighInSource = .manual
    ) {
        self.id = id
        self.date = date
        self.weightKg = weightKg
        self.source = source
    }
}
