import Foundation

// MARK: - ZwoGenerator
//
// Zwift .zwo workout file generation. Every generated ride gets a
// unique, dated filename (e.g. 2026-11-24-tue-endurance-openers.zwo)
// with the date also in the in-file workout name.
//
// Workout messages (<textevent>) live ONLY inside the .zwo file —
// Zwift shows them during the ride. Ride previews in the app show NO
// workout messages, only the description, power profile, stats and
// segment breakdown.
//
// Warmups/cooldowns scale: quality days keep a full 10 min; easy Z2,
// pre-base, recovery and long-easy days get 5 min each.
//
// Sprints are free-ride blocks, NEVER ERG: the file cues ERG off →
// level mode + big gear, ERG back on after.

public struct ZwoSegment: Sendable {
    public enum Kind: Sendable {
        case warmup
        case steadyState
        case intervals
        case freeRide
        case ramp
        case cooldown
    }

    public let kind: Kind
    /// Duration in seconds.
    public let durationSec: Int
    /// Power as a fraction of FTP (0.55 = 55% FTP). Nil for free-ride.
    public let powerLow: Double?
    public let powerHigh: Double?
    /// One short line: what this segment is working on.
    public let focusLine: String?
    /// Cadence cue, when the segment has one.
    public let cadence: Int?
    /// Number of repeats (intervals only).
    public let repeatCount: Int?

    public init(
        kind: Kind,
        durationSec: Int,
        powerLow: Double? = nil,
        powerHigh: Double? = nil,
        focusLine: String? = nil,
        cadence: Int? = nil,
        repeatCount: Int? = nil
    ) {
        self.kind = kind
        self.durationSec = durationSec
        self.powerLow = powerLow
        self.powerHigh = powerHigh
        self.focusLine = focusLine
        self.cadence = cadence
        self.repeatCount = repeatCount
    }
}

public struct ZwoWorkout: Sendable {
    public let title: String
    /// Slug used in the filename, e.g. "endurance-openers".
    public let slug: String
    public let date: Date
    public let descriptionText: String
    public let segments: [ZwoSegment]
    /// Casual/fun messages shown by Zwift during the ride:
    /// start explainer, heads-up ~30s before hard blocks, cadence /
    /// breathing / position cues during, praise in rests.
    public let messages: [(timeOffsetSec: Int, text: String)]

    public init(
        title: String,
        slug: String,
        date: Date,
        descriptionText: String,
        segments: [ZwoSegment],
        messages: [(timeOffsetSec: Int, text: String)] = []
    ) {
        self.title = title
        self.slug = slug
        self.date = date
        self.descriptionText = descriptionText
        self.segments = segments
        self.messages = messages
    }
}

public struct ZwoFile: Sendable {
    public let fileName: String
    public let xml: String
}

public enum ZwoGenerator {

    /// Unique, dated filename, e.g. 2026-11-24-tue-endurance-openers.zwo.
    public static func fileName(for workout: ZwoWorkout) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-EEE"
        let datePart = formatter.string(from: workout.date).lowercased()
        return "\(datePart)-\(workout.slug).zwo"
    }

    /// Builds the .zwo XML. The in-file workout name carries the date.
    public static func build(workout: ZwoWorkout) -> ZwoFile {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let datedName = "\(formatter.string(from: workout.date)) \(workout.title)"

        var xml = ""
        xml += "<workout_file>\n"
        xml += "  <author>Cade</author>\n"
        xml += "  <name>\(escape(datedName))</name>\n"
        xml += "  <description>\(escape(workout.descriptionText))</description>\n"
        xml += "  <sportType>bike</sportType>\n"
        xml += "  <workout>\n"

        for segment in workout.segments {
            xml += segmentXML(segment)
        }
        for message in workout.messages {
            xml += "    <textevent timeoffset=\"\(message.timeOffsetSec)\" message=\"\(escape(message.text))\"/>\n"
        }
        xml += "  </workout>\n"
        xml += "</workout_file>\n"

        return ZwoFile(fileName: fileName(for: workout), xml: xml)
    }

    /// Warmup/cooldown duration by day type. Quality days keep a full
    /// 10 min; easy Z2, pre-base, recovery and long-easy days get 5 min.
    public static func warmupDurationSec(isQualityDay: Bool) -> Int {
        isQualityDay ? 600 : 300
    }

    public static func cooldownDurationSec(isQualityDay: Bool) -> Int {
        isQualityDay ? 600 : 300
    }

    // MARK: Private

    private static func segmentXML(_ segment: ZwoSegment) -> String {
        let powerLow = segment.powerLow.map { String(format: "%.2f", $0) } ?? "0.50"
        let powerHigh = segment.powerHigh.map { String(format: "%.2f", $0) } ?? powerLow
        let cadenceAttr = segment.cadence.map { " Cadence=\"\($0)\"" } ?? ""
        switch segment.kind {
        case .warmup:
            return "    <Warmup Duration=\"\(segment.durationSec)\" PowerLow=\"\(powerLow)\" PowerHigh=\"\(powerHigh)\"\(cadenceAttr)/>\n"
        case .steadyState:
            return "    <SteadyState Duration=\"\(segment.durationSec)\" Power=\"\(powerLow)\"\(cadenceAttr)/>\n"
        case .intervals:
            let repeats = segment.repeatCount ?? 1
            // Intervals: on/off blocks at the segment's low/high power.
            return "    <IntervalsT Repeat=\"\(repeats)\" OnDuration=\"\(segment.durationSec)\" OffDuration=\"\(segment.durationSec)\" OnPower=\"\(powerHigh)\" OffPower=\"\(powerLow)\"\(cadenceAttr)/>\n"
        case .freeRide:
            // Sprints are free-ride blocks, NEVER ERG. The message cues
            // ERG off → level mode + big gear, ERG back on after.
            return "    <FreeRide Duration=\"\(segment.durationSec)\" FlatRoad=\"1\"/>\n"
        case .ramp:
            return "    <Ramp Duration=\"\(segment.durationSec)\" PowerLow=\"\(powerLow)\" PowerHigh=\"\(powerHigh)\"\(cadenceAttr)/>\n"
        case .cooldown:
            return "    <Cooldown Duration=\"\(segment.durationSec)\" PowerLow=\"\(powerLow)\" PowerHigh=\"\(powerHigh)\"\(cadenceAttr)/>\n"
        }
    }

    private static func escape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
