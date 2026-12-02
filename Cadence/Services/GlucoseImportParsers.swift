import Foundation

// MARK: - GlucoseImportParsers
//
// The two glucose import parsers behind GlucoseView's
// `parseHealthExport` / `parseClarityCSV` callbacks:
//
// - Dexcom Clarity CSV export (90 days at a time, 5-minute EGV rows).
//   Header-driven: finds the Timestamp column and the Glucose Value
//   column, keeps EGV rows only, skips anything else.
// - Apple Health export.xml: `<Record
//   type="HKQuantityTypeIdentifierBloodGlucose" .../>` rows. Values in
//   mg/dL, or mmol/L converted (× 18.0182) when the unit says so.
//
// Both return a pending batch (counts + date range only — the batch
// stays invisible to charts until the user activates it) and, on
// activation, the decoded readings via `readings(from:)`. Granularity
// is judged from the data itself: Clarity EGV rows are 5-minute;
// Health-export rows are tagged hourly and never presented as
// 5-minute readings.

public struct GlucoseImportReading: Sendable {
    public let timestamp: Date
    public let valueMgDl: Double
    public let granularity: GlucoseGranularity
}

public enum GlucoseImportParsers {

    /// Parses a Dexcom Clarity CSV export into a pending batch.
    /// Returns nil when the file has no readable EGV rows.
    public static func parseClarityCSV(_ data: Data, fileName: String) -> FuelGlucosePendingBatch? {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { return nil }
        let readings = clarityReadings(text)
        guard !readings.isEmpty else { return nil }
        let dates = readings.map(\.timestamp)
        return FuelGlucosePendingBatch(
            fileName: fileName,
            sourceLabel: "Dexcom Clarity CSV",
            readingCount: readings.count,
            firstDate: dates.min(),
            lastDate: dates.max(),
            isFiveMinute: true,
            fileData: data
        )
    }

    /// Parses an Apple Health export.xml into a pending batch.
    /// Returns nil when the file has no blood-glucose records.
    public static func parseHealthExport(_ data: Data, fileName: String) -> FuelGlucosePendingBatch? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        let readings = healthExportReadings(text)
        guard !readings.isEmpty else { return nil }
        let dates = readings.map(\.timestamp)
        return FuelGlucosePendingBatch(
            fileName: fileName,
            sourceLabel: "Apple Health export",
            readingCount: readings.count,
            firstDate: dates.min(),
            lastDate: dates.max(),
            isFiveMinute: false,
            fileData: data
        )
    }

    /// Decodes the readings behind an activated batch, from its stored
    /// file data. Returns [] when the data no longer parses.
    public static func readings(from batch: FuelGlucosePendingBatch) -> [GlucoseImportReading] {
        guard let data = batch.fileData else { return [] }
        if batch.isFiveMinute, let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
            return clarityReadings(text)
        }
        if let text = String(data: data, encoding: .utf8) {
            return healthExportReadings(text)
        }
        return []
    }

    // MARK: Clarity CSV

    private static func clarityReadings(_ text: String) -> [GlucoseImportReading] {
        let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let headerLine = lines.first else { return [] }
        let headers = splitCSVLine(headerLine)
        guard let tsIndex = headers.firstIndex(where: { $0.localizedCaseInsensitiveContains("Timestamp") }),
              let valueIndex = headers.firstIndex(where: { $0.localizedCaseInsensitiveContains("Glucose Value") }) else {
            return []
        }
        let eventIndex = headers.firstIndex(where: { $0.localizedCaseInsensitiveContains("Event Type") })
        let formatters: [ISO8601DateFormatter] = {
            let withFraction = ISO8601DateFormatter()
            withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let plain = ISO8601DateFormatter()
            plain.formatOptions = [.withInternetDateTime]
            return [withFraction, plain]
        }()
        var out: [GlucoseImportReading] = []
        for line in lines.dropFirst() {
            let cols = splitCSVLine(line)
            guard cols.count > max(tsIndex, valueIndex) else { continue }
            if let eventIndex, cols.count > eventIndex {
                let event = cols[eventIndex].trimmingCharacters(in: .whitespaces)
                if !event.isEmpty && event != "EGV" { continue }
            }
            let valueText = cols[valueIndex].trimmingCharacters(in: .whitespaces)
            guard let value = Double(valueText), value > 0 else { continue }
            let tsText = cols[tsIndex].trimmingCharacters(in: .whitespaces)
            var date: Date?
            for formatter in formatters {
                if let parsed = formatter.date(from: tsText) { date = parsed; break }
            }
            guard let date else { continue }
            out.append(GlucoseImportReading(timestamp: date, valueMgDl: value, granularity: .fiveMinute))
        }
        return out
    }

    /// Minimal CSV split: honours double-quoted fields.
    private static func splitCSVLine(_ line: String) -> [String] {
        var fields: [String] = []
        var current = ""
        var inQuotes = false
        for char in line {
            if char == "\"" { inQuotes.toggle(); continue }
            if char == "," && !inQuotes {
                fields.append(current)
                current = ""
            } else {
                current.append(char)
            }
        }
        fields.append(current)
        return fields
    }

    // MARK: Apple Health export.xml

    private static func healthExportReadings(_ text: String) -> [GlucoseImportReading] {
        // Lightweight scan: find each <Record .../> tag for blood glucose
        // and pull its startDate / value / unit attributes. The export
        // file can be large; a full XML parse is unnecessary for one type.
        var out: [GlucoseImportReading] = []
        var searchFrom = text.startIndex
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plainFormatter = ISO8601DateFormatter()
        plainFormatter.formatOptions = [.withInternetDateTime]
        while let tagStart = text[searchFrom...].range(of: "<Record") {
            guard let tagEnd = text[tagStart.lowerBound...].range(of: "/>") else { break }
            let tag = String(text[tagStart.lowerBound..<tagEnd.upperBound])
            searchFrom = tagEnd.upperBound
            guard tag.contains("HKQuantityTypeIdentifierBloodGlucose") else { continue }
            guard let dateText = attribute("startDate", in: tag),
                  let valueText = attribute("value", in: tag),
                  let value = Double(valueText), value > 0 else { continue }
            let date = formatter.date(from: dateText) ?? plainFormatter.date(from: dateText)
            guard let date else { continue }
            let unit = attribute("unit", in: tag) ?? ""
            let mgDl = unit.localizedCaseInsensitiveContains("mmol") ? value * 18.0182 : value
            out.append(GlucoseImportReading(timestamp: date, valueMgDl: mgDl, granularity: .hourly))
        }
        return out
    }

    private static func attribute(_ name: String, in tag: String) -> String? {
        let needle = "\(name)=\""
        guard let start = tag.range(of: needle) else { return nil }
        let rest = tag[start.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        return String(rest[..<end])
    }
}
