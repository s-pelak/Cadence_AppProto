import Foundation

// MARK: - ZoneCalculator
//
// Power and heart-rate zones, scaled from FTP.
//
// Power zones scale proportionally from FTP, using the reference
// percentages recorded in the spec (Z1 <55%, Z2 56–75%, Tempo 76–90%,
// Sweet spot 88–94%, Threshold 91–105%, VO2max 106–120%), rounded to
// whole watts. The overlaps are intentional and preserved exactly as
// recorded (sweet spot sits inside tempo / threshold) — do not "tidy"
// them into non-overlapping bands.
//
// HR zones anchor to threshold HR (Coggan % of LTHR), not % of max.

public struct PowerZone: Sendable {
    public let name: String
    public let lowerPercentFTP: Double
    public let upperPercentFTP: Double?
    public let lowerWatts: Int
    public let upperWatts: Int?

    public var label: String {
        if let upperWatts {
            return "\(name): \(lowerWatts)–\(upperWatts) W"
        }
        return "\(name): \(lowerWatts)+ W"
    }
}

public enum ZoneCalculator {

    /// Reference %FTP bands, in order. Upper bound nil = open-ended.
    public static let powerZoneDefinitions: [(name: String, lower: Double, upper: Double?)] = [
        ("Z1 Recovery", 0, 55),
        ("Z2 Endurance", 56, 75),
        ("Tempo", 76, 90),
        ("Sweet spot", 88, 94),
        ("Threshold", 91, 105),
        ("VO2max", 106, 120),
    ]

    /// Zones for any FTP, scaled proportionally and rounded to whole watts.
    public static func powerZones(ftpWatts: Int) -> [PowerZone] {
        powerZoneDefinitions.map { def in
            let lower = Int((Double(ftpWatts) * def.lower / 100).rounded())
            let upper = def.upper.map { Int((Double(ftpWatts) * $0 / 100).rounded()) }
            return PowerZone(
                name: def.name,
                lowerPercentFTP: def.lower,
                upperPercentFTP: def.upper,
                lowerWatts: lower,
                upperWatts: upper
            )
        }
    }

    /// W/kg = FTP / body weight (kg). The standard unit is W/kg.
    public static func wattsPerKg(ftpWatts: Int, bodyWeightKg: Double) -> Double? {
        guard bodyWeightKg > 0 else { return nil }
        return Double(ftpWatts) / bodyWeightKg
    }

    /// Which power zone a wattage falls in. Sweet spot / threshold
    /// overlap is resolved in favour of the narrower (more specific)
    /// band that contains the value.
    public static func zone(forWatts watts: Int, ftpWatts: Int) -> PowerZone? {
        let zones = powerZones(ftpWatts: ftpWatts)
        // Prefer the narrowest containing band (sweet spot over tempo).
        let containing = zones.filter { zone in
            watts >= zone.lowerWatts && (zone.upperWatts.map { watts <= $0 } ?? true)
        }
        return containing.min(by: {
            let widthA = ($0.upperWatts ?? Int.max) - $0.lowerWatts
            let widthB = ($1.upperWatts ?? Int.max) - $1.lowerWatts
            return widthA < widthB
        })
    }

    // MARK: Heart-rate zones (Coggan % of LTHR)

    public struct HeartRateZone: Sendable {
        public let name: String
        public let lowerPercentLTHR: Double
        public let upperPercentLTHR: Double?
        public let lowerBpm: Int
        public let upperBpm: Int?
    }

    public static let hrZoneDefinitions: [(name: String, lower: Double, upper: Double?)] = [
        ("Z1 Recovery", 0, 81),
        ("Z2 Endurance", 81, 89),
        ("Z3 Tempo", 90, 93),
        ("Z4 Threshold", 94, 99),
        ("Z5a", 100, 102),
        ("Z5b", 103, 105),
        ("Z5c", 106, nil),
    ]

    /// HR zones from LTHR. LTHR is editable in Settings and always
    /// labelled "estimated" unless the user has tested it.
    public static func heartRateZones(lthrBpm: Int) -> [HeartRateZone] {
        hrZoneDefinitions.map { def in
            HeartRateZone(
                name: def.name,
                lowerPercentLTHR: def.lower,
                upperPercentLTHR: def.upper,
                lowerBpm: Int((Double(lthrBpm) * def.lower / 100).rounded()),
                upperBpm: def.upper.map { Int((Double(lthrBpm) * $0 / 100).rounded()) }
            )
        }
    }
}
