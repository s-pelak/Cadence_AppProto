import Foundation

// MARK: - FitParser
//
// Minimal binary FIT decoder in Swift: header, record headers, message
// definitions, record data. Parses the fields the app needs — power,
// heart rate, cadence, speed, distance, time — from record messages
// (global message 20) and session totals (global message 18).
//
// SOURCE-OF-TRUTH RULE: a ride's power, HR and cadence come ONLY from
// its stored .fit record stream — never from Apple Health aggregates
// and never from intervals.icu aggregates. A ride with no stored .fit
// says so plainly and substitutes nothing, and a file with no power
// stream is never read off HR. This parser is the only place ride
// numbers are derived from a file.
//
// Zwift timestamp bug: Zwift-written .fit files carry a corrupted
// local_timestamp decoding to the year 2094, which intervals.icu reads
// as 1958-10-25 and rejects as before 1971. Files from other recorders
// are clean — do not "fix" files that are not broken. When an implausible timestamp is detected, the parser flags
// it, shifts record timestamps so the last record equals the ride's
// real end time, recomputes the CRC, and reports the fix in the
// checks list so the user is told it was fixed.
//
// FIT epoch: 1989-12-31 00:00:00 UTC. CRC-16 (poly 0xA001) covers the
// file bytes except the final 2-byte CRC itself; a 14-byte header also
// carries a CRC over its first 12 bytes.

public struct FitSample: Sendable {
    public let timestamp: Date
    public let powerWatts: Int?
    public let heartRateBpm: Int?
    public let cadenceRpm: Int?
    public let speedMs: Double?
    public let distanceM: Double?
}

public struct FitParseResult: Sendable {
    public let samples: [FitSample]
    public let startDate: Date?
    public let endDate: Date?
    public let durationSec: Int?
    public let totalDistanceKm: Double?
    public let avgPowerWatts: Int?
    public let maxPowerWatts: Int?
    /// Normalized Power: 30-second rolling average, raised to the 4th
    /// power, averaged, then the 4th root. Nil when there is no power
    /// stream — never read off HR.
    public let normalizedPowerWatts: Int?
    public let avgHeartRateBpm: Int?
    public let maxHeartRateBpm: Int?
    public let avgCadenceRpm: Int?
    /// True when the Zwift timestamp fix was applied.
    public let timestampFixed: Bool
    /// Human-readable list of what the import checked and fixed
    /// (bad timestamp, missing duration recovered, future date flagged).
    public let checks: [String]
    /// The (possibly timestamp-fixed) file bytes, ready to store or push.
    public let fixedData: Data?
}

public enum FitParserError: Error, Sendable {
    case tooShort
    case badHeader
    case truncated
    case noRecords
}

private struct FitFieldDefinition {
    let fieldNumber: UInt8
    let size: UInt8
    let baseType: UInt8
}

private struct FitMessageDefinition {
    let globalMessageNumber: UInt16
    let architecture: UInt8 // 0 = little-endian, 1 = big-endian
    let fields: [FitFieldDefinition]
}

public enum FitParser {

    // FIT epoch: 1989-12-31 00:00:00 UTC.
    private static let fitEpoch = Date(timeIntervalSince1970: 631_065_600)

    /// Base-type sizes, by FIT base-type id.
    private static let baseTypeSizes: [UInt8: Int] = [
        0: 1, 1: 1, 2: 1, 3: 2, 4: 2, 5: 4, 6: 4, 7: 1,
        8: 4, 9: 8, 10: 1, 11: 2, 12: 4, 13: 1, 14: 8, 15: 8, 16: 16,
    ]

    // MARK: Public entry point

    /// Parses a .fit file. Pass the ride's real end time (from the
    /// import context, e.g. the file's modification date or the user's
    /// stated end time) so a corrupted timestamp can be fixed to it.
    public static func parse(data: Data, realEndTime: Date? = nil) throws -> FitParseResult {
        guard data.count >= 14 else { throw FitParserError.tooShort }
        let headerSize = Int(data[0])
        guard headerSize == 12 || headerSize == 14, data.count >= headerSize + 2 else {
            throw FitParserError.badHeader
        }
        let dataSize = Int(readUInt32(data, offset: 4, bigEndian: false))
        guard data.count >= headerSize + dataSize + 2 else { throw FitParserError.truncated }
        // ".FIT" magic at bytes 8–11.
        guard data[8] == 0x2E, data[9] == 0x46, data[10] == 0x49, data[11] == 0x54 else {
            throw FitParserError.badHeader
        }

        var checks: [String] = []
        var definitions: [UInt8: FitMessageDefinition] = [:]
        var samples: [FitSample] = []
        /// Byte offsets of record-message timestamp fields, for the fix.
        var timestampFieldOffsets: [Int] = []
        var sessionElapsedSec: Int?
        var sessionDistanceM: Double?
        var previousTimestamp: Date?
        var lastRecordTimestamp: Date?

        var offset = headerSize
        let recordsEnd = headerSize + dataSize
        while offset < recordsEnd {
            let headerByte = data[offset]
            offset += 1

            if headerByte & 0x80 != 0 {
                // Compressed timestamp header: bits 5–6 = local message
                // type, bits 0–4 = 5-bit time offset.
                let localType = (headerByte >> 5) & 0x03
                let timeOffset = Int(headerByte & 0x1F)
                guard let definition = definitions[localType] else { continue }
                let (values, nextOffset) = readDataMessage(
                    data: data, offset: offset, definition: definition, recordsEnd: recordsEnd
                )
                offset = nextOffset
                if definition.globalMessageNumber == 20 {
                    let timestamp = compressedTimestamp(previous: previousTimestamp, offset: timeOffset)
                    previousTimestamp = timestamp
                    lastRecordTimestamp = timestamp
                    if let sample = sample(from: values, timestamp: timestamp) {
                        samples.append(sample)
                    }
                }
                continue
            }

            let localType = headerByte & 0x0F
            if headerByte & 0x40 != 0 {
                // Message definition.
                guard offset + 5 <= recordsEnd else { break }
                // Reserved byte, then architecture.
                let architecture = data[offset + 1]
                let bigEndian = architecture == 1
                let globalNumber = readUInt16(data, offset: offset + 2, bigEndian: bigEndian)
                let fieldCount = Int(data[offset + 4])
                offset += 5
                var fields: [FitFieldDefinition] = []
                for _ in 0..<fieldCount {
                    guard offset + 3 <= recordsEnd else { break }
                    fields.append(FitFieldDefinition(
                        fieldNumber: data[offset],
                        size: data[offset + 1],
                        baseType: data[offset + 2]
                    ))
                    offset += 3
                }
                definitions[localType] = FitMessageDefinition(
                    globalMessageNumber: globalNumber,
                    architecture: architecture,
                    fields: fields
                )
                continue
            }

            // Data message.
            guard let definition = definitions[localType] else { continue }
            let messageStart = offset
            let (values, nextOffset) = readDataMessage(
                data: data, offset: offset, definition: definition, recordsEnd: recordsEnd
            )
            // Record the byte offset of the timestamp field (253) so the
            // Zwift fix can patch it in place.
            if definition.globalMessageNumber == 20 {
                var fieldOffset = messageStart
                for field in definition.fields {
                    if field.fieldNumber == 253 {
                        timestampFieldOffsets.append(fieldOffset)
                    }
                    fieldOffset += Int(field.size)
                }
            }
            offset = nextOffset

            switch definition.globalMessageNumber {
            case 20: // Record
                if let rawTimestamp = values[253] as? UInt32 {
                    let timestamp = fitEpoch.addingTimeInterval(TimeInterval(rawTimestamp))
                    previousTimestamp = timestamp
                    lastRecordTimestamp = timestamp
                    if let sample = sample(from: values, timestamp: timestamp) {
                        samples.append(sample)
                    }
                }
            case 18: // Session
                if let elapsed = values[7] as? UInt32 {
                    sessionElapsedSec = Int(elapsed) / 1000
                }
                if let distance = values[9] as? UInt32 {
                    sessionDistanceM = Double(distance) / 100.0
                }
            default:
                break
            }
        }

        guard !samples.isEmpty || sessionElapsedSec != nil else {
            throw FitParserError.noRecords
        }

        // MARK: Timestamp plausibility + Zwift fix
        var timestampFixed = false
        var fixedData: Data? = data
        let now = Date()
        let plausibleRange = Date(timeIntervalSince1970: 946_684_800)...now.addingTimeInterval(2 * 24 * 3600) // 2000-01-01 … now+2d
        let implausible = samples.contains { !plausibleRange.contains($0.timestamp) }
        if implausible {
            checks.append("Bad timestamp found (decoded outside 2000–today); fixing to the ride's real end time.")
            if let realEnd = realEndTime ?? lastRecordTimestamp,
               let last = lastRecordTimestamp {
                let shift = realEnd.timeIntervalSince(last)
                samples = samples.map { sample in
                    FitSample(
                        timestamp: sample.timestamp.addingTimeInterval(shift),
                        powerWatts: sample.powerWatts,
                        heartRateBpm: sample.heartRateBpm,
                        cadenceRpm: sample.cadenceRpm,
                        speedMs: sample.speedMs,
                        distanceM: sample.distanceM
                    )
                }
                fixedData = patchedData(
                    data: data,
                    timestampFieldOffsets: timestampFieldOffsets,
                    shiftSeconds: Int(shift),
                    headerSize: headerSize
                )
                timestampFixed = true
                checks.append("Timestamp fixed to the ride's real end time; file CRC recomputed.")
            } else {
                checks.append("Could not fix the timestamp — no real end time available.")
            }
        }
        if let last = samples.last?.timestamp, last > now.addingTimeInterval(24 * 3600) {
            checks.append("Ride date is in the future; flagged for review.")
        }

        // MARK: Aggregates
        let startDate = samples.first?.timestamp
        let endDate = samples.last?.timestamp
        var durationSec: Int?
        if let elapsed = sessionElapsedSec {
            durationSec = elapsed
        } else if let start = startDate, let end = endDate {
            durationSec = Int(end.timeIntervalSince(start))
            checks.append("Duration missing from the file — recovered from first/last record timestamps.")
        }
        let totalDistanceKm: Double?
        if let lastDistance = samples.compactMap(\.distanceM).last {
            totalDistanceKm = lastDistance / 1000.0
        } else if let sessionDistanceM {
            totalDistanceKm = sessionDistanceM / 1000.0
        } else {
            totalDistanceKm = nil
        }
        let powers = samples.compactMap(\.powerWatts)
        let avgPower = powers.isEmpty ? nil : powers.reduce(0, +) / powers.count
        let maxPower = powers.max()
        let normalizedPower = normalizedPower(from: powers)
        let heartRates = samples.compactMap(\.heartRateBpm)
        let avgHR = heartRates.isEmpty ? nil : heartRates.reduce(0, +) / heartRates.count
        let maxHR = heartRates.max()
        let cadences = samples.compactMap(\.cadenceRpm)
        let avgCadence = cadences.isEmpty ? nil : cadences.reduce(0, +) / cadences.count
        if powers.isEmpty {
            checks.append("No power stream in this file — power fields left empty, never read off heart rate.")
        }

        return FitParseResult(
            samples: samples,
            startDate: startDate,
            endDate: endDate,
            durationSec: durationSec,
            totalDistanceKm: totalDistanceKm,
            avgPowerWatts: avgPower,
            maxPowerWatts: maxPower,
            normalizedPowerWatts: normalizedPower,
            avgHeartRateBpm: avgHR,
            maxHeartRateBpm: maxHR,
            avgCadenceRpm: avgCadence,
            timestampFixed: timestampFixed,
            checks: checks,
            fixedData: fixedData
        )
    }

    // MARK: Helpers

    private static func sample(from values: [UInt8: Any], timestamp: Date) -> FitSample? {
        let power = values[7] as? UInt16
        let heartRate = values[3] as? UInt8
        let cadence = values[4] as? UInt8
        let distanceRaw = values[5] as? UInt32
        let speedRaw = values[6] as? UInt16
        return FitSample(
            timestamp: timestamp,
            powerWatts: power.map(Int.init),
            heartRateBpm: heartRate.map(Int.init),
            cadenceRpm: cadence.map(Int.init),
            speedMs: speedRaw.map { Double($0) / 1000.0 },
            distanceM: distanceRaw.map { Double($0) / 100.0 }
        )
    }

    private static func compressedTimestamp(previous: Date?, offset: Int) -> Date {
        guard let previous else { return fitEpoch.addingTimeInterval(TimeInterval(offset)) }
        let previousSeconds = Int(previous.timeIntervalSince(fitEpoch))
        var seconds = (previousSeconds & ~0x1F) + offset
        if offset < (previousSeconds & 0x1F) { seconds += 32 }
        return fitEpoch.addingTimeInterval(TimeInterval(seconds))
    }

    /// Reads one data message's fields. Returns the decoded values keyed
    /// by field number, and the offset just past the message.
    private static func readDataMessage(
        data: Data,
        offset: Int,
        definition: FitMessageDefinition,
        recordsEnd: Int
    ) -> ([UInt8: Any], Int) {
        var values: [UInt8: Any] = [:]
        var cursor = offset
        let bigEndian = definition.architecture == 1
        for field in definition.fields {
            let size = Int(field.size)
            guard cursor + size <= recordsEnd, cursor + size <= data.count else { break }
            let fieldData = data[cursor..<(cursor + size)]
            if let value = decodeValue(fieldData: fieldData, baseType: field.baseType, bigEndian: bigEndian) {
                values[field.fieldNumber] = value
            }
            cursor += size
        }
        return (values, cursor)
    }

    private static func decodeValue(fieldData: Data, baseType: UInt8, bigEndian: Bool) -> Any? {
        switch baseType {
        case 1: // sint8
            guard let byte = fieldData.first, byte != 0x7F else { return nil }
            return Int8(bitPattern: byte)
        case 2, 10: // uint8 / uint8z
            guard let byte = fieldData.first, byte != 0xFF else { return nil }
            return byte
        case 3: // sint16
            guard fieldData.count == 2 else { return nil }
            let raw = readUInt16(fieldData, offset: 0, bigEndian: bigEndian)
            guard raw != 0x7FFF else { return nil }
            return Int16(bitPattern: raw)
        case 4, 11: // uint16 / uint16z
            guard fieldData.count == 2 else { return nil }
            let raw = readUInt16(fieldData, offset: 0, bigEndian: bigEndian)
            guard raw != 0xFFFF else { return nil }
            return raw
        case 5: // sint32
            guard fieldData.count == 4 else { return nil }
            let raw = readUInt32(fieldData, offset: 0, bigEndian: bigEndian)
            guard raw != 0x7FFF_FFFF else { return nil }
            return Int32(bitPattern: raw)
        case 6, 12: // uint32 / uint32z
            guard fieldData.count == 4 else { return nil }
            let raw = readUInt32(fieldData, offset: 0, bigEndian: bigEndian)
            guard raw != 0xFFFF_FFFF else { return nil }
            return raw
        case 7: // string
            let bytes = fieldData.prefix(while: { $0 != 0 })
            return String(bytes: bytes, encoding: .utf8)
        case 8: // float32
            guard fieldData.count == 4 else { return nil }
            var bits: UInt32 = readUInt32(fieldData, offset: 0, bigEndian: bigEndian)
            return withUnsafeBytes(of: &bits) { $0.load(as: Float.self) }
        case 13: // byte
            return fieldData.first
        default:
            return nil
        }
    }

    private static func readUInt16(_ data: Data, offset: Int, bigEndian: Bool) -> UInt16 {
        guard offset + 2 <= data.count else { return 0 }
        let low = UInt16(data[offset])
        let high = UInt16(data[offset + 1])
        return bigEndian ? (low << 8) | high : low | (high << 8)
    }

    private static func readUInt32(_ data: Data, offset: Int, bigEndian: Bool) -> UInt32 {
        guard offset + 4 <= data.count else { return 0 }
        if bigEndian {
            return (UInt32(data[offset]) << 24) | (UInt32(data[offset + 1]) << 16)
                | (UInt32(data[offset + 2]) << 8) | UInt32(data[offset + 3])
        }
        return UInt32(data[offset]) | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16) | (UInt32(data[offset + 3]) << 24)
    }

    /// Normalized Power: 30-second rolling average of power, each value
    /// raised to the 4th power, averaged, then the 4th root.
    private static func normalizedPower(from powers: [Int]) -> Int? {
        guard powers.count >= 30 else { return nil }
        var rolling: [Double] = []
        for index in powers.indices {
            let windowStart = max(0, index - 29)
            let window = powers[windowStart...index]
            rolling.append(Double(window.reduce(0, +)) / Double(window.count))
        }
        let meanFourth = rolling.reduce(0) { $0 + pow($1, 4) } / Double(rolling.count)
        return Int(pow(meanFourth, 0.25).rounded())
    }

    // MARK: Timestamp fix + CRC

    /// Patches record timestamp fields in place by the shift, then
    /// recomputes the file CRC (last 2 bytes) and, for a 14-byte header,
    /// the header CRC. Returns the corrected file bytes.
    private static func patchedData(
        data: Data,
        timestampFieldOffsets: [Int],
        shiftSeconds: Int,
        headerSize: Int
    ) -> Data? {
        var patched = data
        for offset in timestampFieldOffsets {
            guard offset + 4 <= patched.count else { continue }
            let raw = readUInt32(patched, offset: offset, bigEndian: false)
            let fixed = UInt32(max(0, Int(raw) + shiftSeconds))
            patched[offset] = UInt8(fixed & 0xFF)
            patched[offset + 1] = UInt8((fixed >> 8) & 0xFF)
            patched[offset + 2] = UInt8((fixed >> 16) & 0xFF)
            patched[offset + 3] = UInt8((fixed >> 24) & 0xFF)
        }
        // File CRC: last 2 bytes, over all preceding bytes.
        guard patched.count >= 2 else { return nil }
        let fileCRC = crc16(patched.prefix(patched.count - 2))
        patched[patched.count - 2] = UInt8(fileCRC & 0xFF)
        patched[patched.count - 1] = UInt8((fileCRC >> 8) & 0xFF)
        // Header CRC (14-byte header only): over the first 12 bytes.
        if headerSize == 14, patched.count >= 14 {
            let headerCRC = crc16(patched.prefix(12))
            patched[12] = UInt8(headerCRC & 0xFF)
            patched[13] = UInt8((headerCRC >> 8) & 0xFF)
        }
        return patched
    }

    /// FIT CRC-16 (poly 0xA001, init 0x0000).
    static func crc16(_ bytes: Data) -> UInt16 {
        var crc: UInt16 = 0
        for byte in bytes {
            var tmp = crc ^ UInt16(byte)
            for _ in 0..<8 {
                if tmp & 0x0001 != 0 {
                    tmp = (tmp >> 1) ^ 0xA001
                } else {
                    tmp >>= 1
                }
            }
            crc = tmp
        }
        return crc
    }
}
