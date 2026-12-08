import Foundation
import SwiftData

// MARK: - Ride
//
// A cycling activity. The .fit file is the source of truth for ride
// analysis: a ride's power, HR and cadence come ONLY from its stored
// .fit record stream — never from Apple Health aggregates and never from
// intervals.icu aggregates. A ride with no stored .fit says so plainly
// and substitutes nothing, and a file with no power stream is never
// read off HR.
//
// Power fields are nil when there is no power meter — never zero-filled.
// Rides without power are excluded from power-curve aggregates and get
// their load from session-RPE instead (see FormCalculator).

@Model
public final class Ride {
    public var id: UUID
    /// intervals.icu activity ID, when imported from there. Dedupe key.
    var externalActivityId: String?
    var startDate: Date
    var endDate: Date?
    var title: String
    var sport: Sport
    /// Moving / elapsed seconds as parsed; both stored when available.
    var durationSec: Int
    var elapsedSec: Int?
    /// Stored metric (km).
    var distanceKm: Double?
    var avgPowerW: Int?
    var maxPowerW: Int?
    var normalizedPowerW: Int?
    var avgHRBpm: Int?
    var maxHRBpm: Int?
    var avgCadenceRpm: Int?
    /// "Load" in intervals.icu terminology (TSS).
    var loadTSS: Double?
    var rpe: Int?
    /// Pre-ride readiness / how the legs felt.
    var readinessNote: String?
    var source: RideSource
    var syncStatus: RideSyncStatus
    /// True when the Zwift 2094 local_timestamp fix was applied on import.
    var timestampFixed: Bool
    // MARK: Chain matching (v58 — power inference, never the title)
    //
    /// Zone this ride's power structure maps to (e.g. "sweet spot"),
    /// inferred from the .fit power stream. Nil when unmapped.
    var chainZone: String?
    /// Rung within the zone (e.g. "2×10"), at or below the demonstrated
    /// effort — never above it.
    var chainRung: String?
    /// Where the chain read came from: "power" (inferred from the .fit
    /// stream) or "unstructured" (no chain signal).
    var chainSource: String?
    /// Why this zone/rung, or why the ride is unstructured.
    var chainNote: String?
    /// On-target / struggled / bailed verdict from the .fit block
    /// structure (power vs target, intervals completed), when known.
    var objVerdict: String?
    /// Whether this ride's load is an estimate (no power and no RPE —
    /// a ride with neither contributes no load, honestly).
    var loadEstimated: Bool { loadTSS == nil && rpe == nil }
    /// The (possibly timestamp-fixed) .fit file bytes, for re-analysis
    /// and for the manual Push-to-intervals upload. External storage:
    /// .fit files are large and do not belong in the main store file.
    @Attribute(.externalStorage)
    var fitData: Data?

    @Relationship(deleteRule: .cascade)
    var powerCurve: [PowerCurvePoint]

    @Relationship(deleteRule: .cascade)
    var fueling: [FuelingEntry]

    init(
        id: UUID = UUID(),
        externalActivityId: String? = nil,
        startDate: Date = Date(),
        endDate: Date? = nil,
        title: String = "",
        sport: Sport = .cycling,
        durationSec: Int = 0,
        elapsedSec: Int? = nil,
        distanceKm: Double? = nil,
        avgPowerW: Int? = nil,
        maxPowerW: Int? = nil,
        normalizedPowerW: Int? = nil,
        avgHRBpm: Int? = nil,
        maxHRBpm: Int? = nil,
        avgCadenceRpm: Int? = nil,
        loadTSS: Double? = nil,
        rpe: Int? = nil,
        readinessNote: String? = nil,
        source: RideSource = .manual,
        syncStatus: RideSyncStatus = .notSynced,
        timestampFixed: Bool = false,
        chainZone: String? = nil,
        chainRung: String? = nil,
        chainSource: String? = nil,
        chainNote: String? = nil,
        objVerdict: String? = nil,
        fitData: Data? = nil,
        powerCurve: [PowerCurvePoint] = [],
        fueling: [FuelingEntry] = []
    ) {
        self.id = id
        self.externalActivityId = externalActivityId
        self.startDate = startDate
        self.endDate = endDate
        self.title = title
        self.sport = sport
        self.durationSec = durationSec
        self.elapsedSec = elapsedSec
        self.distanceKm = distanceKm
        self.avgPowerW = avgPowerW
        self.maxPowerW = maxPowerW
        self.normalizedPowerW = normalizedPowerW
        self.avgHRBpm = avgHRBpm
        self.maxHRBpm = maxHRBpm
        self.avgCadenceRpm = avgCadenceRpm
        self.loadTSS = loadTSS
        self.rpe = rpe
        self.readinessNote = readinessNote
        self.source = source
        self.syncStatus = syncStatus
        self.timestampFixed = timestampFixed
        self.chainZone = chainZone
        self.chainRung = chainRung
        self.chainSource = chainSource
        self.chainNote = chainNote
        self.objVerdict = objVerdict
        self.fitData = fitData
        self.powerCurve = powerCurve
        self.fueling = fueling
    }

    /// True when this ride may show the "Sync to intervals" button:
    /// ONLY rides the user manually added via a .fit file, future files
    /// only. Never on imported / synced rides. Never auto-pushed.
    var canPushToIntervals: Bool {
        source == .fitFile && fitData != nil
    }

    /// Chain read for the RPE engine, from the stored chain fields.
    /// Nil when the ride was never mapped (no power inference run).
    var chainSignal: ChainRideInput? {
        guard let chainZone, let chainRung else { return nil }
        let zone = CyclingZone(rawValue: chainZone.lowercased().replacingOccurrences(of: " ", with: ""))
            ?? CyclingZone.allCases.first { $0.label.lowercased() == chainZone.lowercased() }
        guard let zone else { return nil }
        let rungIndex = (cyclingChains[zone] ?? []).firstIndex { $0.label == chainRung }
        return ChainRideInput(
            title: title, rpe: rpe, durationMin: durationSec / 60,
            performedDate: startDate,
            objVerdict: objVerdict.flatMap(ObjectiveVerdict.init(rawValue:)),
            chainZone: zone, chainRung: rungIndex, chainSource: chainSource)
    }

    /// True when the ride has a stored .fit record stream to analyse.
    var hasFitRecordStream: Bool { fitData != nil }

    /// Load for the PMC, preferring power-based TSS and falling back to
    /// session-RPE load when there is no power. Nil only when neither
    /// exists (in which case the ride contributes no load, honestly).
    func loadForPMC() -> Double? {
        if let loadTSS { return loadTSS }
        if let rpe { return FormCalculator.sessionRPELoad(rpe: rpe, minutes: Double(durationSec) / 60.0) }
        return nil
    }
}

// MARK: - PowerCurvePoint
//
// Best average power for one duration, belonging to a ride. Aggregated
// per period (last 8 weeks / all time / custom range) for the power
// curve and Power Skills views. Durations include 5, 60, 300, 1200,
// 3600 seconds and the radar durations 15s…60m.

@Model
final class PowerCurvePoint {
    var id: UUID
    var durationSec: Int
    var watts: Int
    /// Nil for an aggregated (per-period) point that belongs to no
    /// single ride; set for points parsed from a ride's .fit file.
    var ride: Ride?

    init(id: UUID = UUID(), durationSec: Int, watts: Int, ride: Ride? = nil) {
        self.id = id
        self.durationSec = durationSec
        self.watts = watts
        self.ride = ride
    }
}

// MARK: - FuelingEntry
//
// On-bike fueling, logged per ride. Timestamps align to CGM in the
// Workout Glucose view so the user can see what glucose did during
// each workout and how fueling lined up.

@Model
final class FuelingEntry {
    var id: UUID
    var timestamp: Date
    var descriptionText: String
    var carbsGrams: Double
    var ride: Ride?

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        descriptionText: String = "",
        carbsGrams: Double = 0,
        ride: Ride? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.descriptionText = descriptionText
        self.carbsGrams = carbsGrams
        self.ride = ride
    }
}
