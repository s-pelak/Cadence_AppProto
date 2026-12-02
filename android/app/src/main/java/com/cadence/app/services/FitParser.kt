package com.cadence.app.services

import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import kotlin.math.pow

/**
 * FitParser — hand-port of Swift `Cadence/Services/FitParser.swift`.
 *
 * Parses the FIT binary format: header, message definitions, data
 * messages (including compressed-timestamp headers), record messages
 * (global message 20) and session summaries (global message 18).
 *
 * Timestamp plausibility + Zwift fix (Swift, exact): a sample outside
 * 2000-01-01 … now+2d is implausible. The fix shifts every sample by
 * (real end time − last record timestamp), patches the timestamp
 * fields in a copy of the file by the same shift in seconds, and
 * recomputes the file CRC (last 2 bytes) and, for a 14-byte header,
 * the header CRC. The caller stores the fixed bytes. Pass
 * [realEndTime] (the file's real end time, when known) to anchor the
 * fix; otherwise the last record timestamp is the anchor.
 *
 * Power, HR and cadence come ONLY from the stored .fit record stream.
 * A file with no power stream is never read off HR.
 */
object FitParser {

    /** FIT epoch: 00:00 Dec 31 1989 UTC. */
    private val FIT_EPOCH: Instant = Instant.ofEpochSecond(631_065_600L)

    data class FitSample(
        val timestamp: LocalDateTime,
        val powerWatts: Int? = null,
        val heartRateBpm: Int? = null,
        val cadenceRpm: Int? = null,
        val speedMs: Double? = null,
        val distanceM: Double? = null
    )

    data class FitParseResult(
        val samples: List<FitSample>,
        val startDate: LocalDateTime?,
        val endDate: LocalDateTime?,
        val durationSec: Int?,
        val totalDistanceKm: Double?,
        val avgPowerWatts: Int?,
        val maxPowerWatts: Int?,
        /** Normalised Power: 30-second rolling average, raised to the 4th power, averaged, then the 4th root. Null when there is no power stream — never read off HR. */
        val normalizedPowerWatts: Int?,
        val avgHeartRateBpm: Int?,
        val maxHeartRateBpm: Int?,
        val avgCadenceRpm: Int?,
        /** True when the Zwift timestamp fix was applied. */
        val timestampFixed: Boolean,
        /** Human-readable list of what the import checked and fixed (bad timestamp, missing duration recovered, future date flagged). */
        val checks: List<String>,
        /** The (possibly timestamp-fixed) file bytes, ready to store or push. */
        val fixedData: ByteArray?
    )

    sealed class FitParserError(message: String) : Exception(message) {
        class TooShort : FitParserError("File too short to be a .fit file")
        class BadHeader : FitParserError("Bad .fit header (size or .FIT magic)")
        class Truncated : FitParserError("Truncated .fit file")
        class NoRecords : FitParserError("No records in .fit file")
    }

    private data class FitFieldDefinition(
        val fieldNumber: Int, val size: Int, val baseType: Int
    )

    private data class FitMessageDefinition(
        val globalMessageNumber: Int,
        val architecture: Int,
        val fields: List<FitFieldDefinition>
    )

    fun parse(data: ByteArray, realEndTime: LocalDateTime? = null): FitParseResult {
        if (data.size < 14) throw FitParserError.TooShort()
        val headerSize = data[0].toInt() and 0xFF
        if ((headerSize != 12 && headerSize != 14) || data.size < headerSize + 2) {
            throw FitParserError.BadHeader()
        }
        val dataSize = readUInt32(data, 4, bigEndian = false).toInt()
        if (data.size < headerSize + dataSize + 2) throw FitParserError.Truncated()
        // ".FIT" magic at bytes 8-11.
        if (!(data[8] == 0x2E.toByte() && data[9] == 0x46.toByte() &&
                data[10] == 0x49.toByte() && data[11] == 0x54.toByte())
        ) {
            throw FitParserError.BadHeader()
        }

        val checks = mutableListOf<String>()
        var definitions = mutableMapOf<Int, FitMessageDefinition>()
        var samples = mutableListOf<FitSample>()
        /** Byte offsets of record-message timestamp fields, for the fix. */
        val timestampFieldOffsets = mutableListOf<Int>()
        var sessionElapsedSec: Int? = null
        var sessionDistanceM: Double? = null
        var previousTimestamp: LocalDateTime? = null
        var lastRecordTimestamp: LocalDateTime? = null

        var offset = headerSize
        val recordsEnd = headerSize + dataSize
        while (offset < recordsEnd) {
            val headerByte = data[offset].toInt() and 0xFF
            offset += 1

            if (headerByte and 0x80 != 0) {
                // Compressed timestamp header: bits 5-6 = local message
                // type, bits 0-4 = 5-bit time offset.
                val localType = (headerByte shr 5) and 0x03
                val timeOffset = headerByte and 0x1F
                val definition = definitions[localType] ?: continue
                val (values, nextOffset) = readDataMessage(data, offset, definition, recordsEnd)
                offset = nextOffset
                if (definition.globalMessageNumber == 20) {
                    val timestamp = compressedTimestamp(previousTimestamp, timeOffset)
                    previousTimestamp = timestamp
                    lastRecordTimestamp = timestamp
                    samples.add(sample(values, timestamp))
                }
                continue
            }

            val localType = headerByte and 0x0F
            if (headerByte and 0x40 != 0) {
                // Message definition.
                if (offset + 5 > recordsEnd) break
                // Reserved byte, then architecture.
                val architecture = data[offset + 1].toInt() and 0xFF
                val bigEndian = architecture == 1
                val globalNumber = readUInt16(data, offset + 2, bigEndian).toInt()
                val fieldCount = data[offset + 4].toInt() and 0xFF
                offset += 5
                val fields = mutableListOf<FitFieldDefinition>()
                repeat(fieldCount) {
                    if (offset + 3 > recordsEnd) return@repeat
                    fields.add(
                        FitFieldDefinition(
                            fieldNumber = data[offset].toInt() and 0xFF,
                            size = data[offset + 1].toInt() and 0xFF,
                            baseType = data[offset + 2].toInt() and 0xFF
                        )
                    )
                    offset += 3
                }
                definitions[localType] = FitMessageDefinition(globalNumber, architecture, fields)
                continue
            }

            // Data message.
            val definition = definitions[localType] ?: continue
            val messageStart = offset
            val (values, nextOffset) = readDataMessage(data, offset, definition, recordsEnd)
            // Record the byte offset of the timestamp field (253) so the
            // Zwift fix can patch it in place.
            if (definition.globalMessageNumber == 20) {
                var fieldOffset = messageStart
                for (field in definition.fields) {
                    if (field.fieldNumber == 253) {
                        timestampFieldOffsets.add(fieldOffset)
                    }
                    fieldOffset += field.size
                }
            }
            offset = nextOffset

            when (definition.globalMessageNumber) {
                20 -> { // Record
                    val rawTimestamp = (values[253] as? Number)?.toLong()
                    if (rawTimestamp != null) {
                        val timestamp = fitTimeToLocalDateTime(rawTimestamp)
                        previousTimestamp = timestamp
                        lastRecordTimestamp = timestamp
                        samples.add(sample(values, timestamp))
                    }
                }
                18 -> { // Session
                    (values[7] as? Number)?.toLong()?.let { sessionElapsedSec = (it / 1000).toInt() }
                    (values[9] as? Number)?.toLong()?.let { sessionDistanceM = it / 100.0 }
                }
                else -> { /* other messages are not needed for analysis */ }
            }
        }

        if (samples.isEmpty() && sessionElapsedSec == null) {
            throw FitParserError.NoRecords()
        }

        // MARK: Timestamp plausibility + Zwift fix
        var timestampFixed = false
        var fixedData: ByteArray? = data
        val now = LocalDateTime.now()
        val plausibleStart = LocalDateTime.ofInstant(Instant.ofEpochSecond(946_684_800L), ZoneId.systemDefault()) // 2000-01-01
        val plausibleEnd = now.plusDays(2)
        val implausible = samples.any { it.timestamp.isBefore(plausibleStart) || it.timestamp.isAfter(plausibleEnd) }
        if (implausible) {
            checks.add("Bad timestamp found (decoded outside 2000–today); fixing to the ride's real end time.")
            val realEnd = realEndTime ?: lastRecordTimestamp
            val last = lastRecordTimestamp
            if (realEnd != null && last != null) {
                val shiftSeconds = java.time.Duration.between(last, realEnd).seconds
                samples = samples.map { sample ->
                    sample.copy(timestamp = sample.timestamp.plusSeconds(shiftSeconds))
                }
                fixedData = patchedData(
                    data = data,
                    timestampFieldOffsets = timestampFieldOffsets,
                    shiftSeconds = shiftSeconds.toInt(),
                    headerSize = headerSize
                )
                timestampFixed = true
                checks.add("Timestamp fixed to the ride's real end time; file CRC recomputed.")
            } else {
                checks.add("Could not fix the timestamp — no real end time available.")
            }
        }
        if (samples.lastOrNull()?.timestamp?.isAfter(now.plusDays(1)) == true) {
            checks.add("Ride date is in the future; flagged for review.")
        }

        // MARK: Aggregates
        val startDate = samples.firstOrNull()?.timestamp
        val endDate = samples.lastOrNull()?.timestamp
        val durationSec: Int? = if (sessionElapsedSec != null) {
            sessionElapsedSec
        } else if (startDate != null && endDate != null) {
            java.time.Duration.between(startDate, endDate).seconds.toInt().also {
                checks.add("Duration missing from the file — recovered from first/last record timestamps.")
            }
        } else null
        val totalDistanceKm: Double? = if (samples.mapNotNull { it.distanceM }.lastOrNull() != null) {
            samples.mapNotNull { it.distanceM }.last() / 1000.0
        } else if (sessionDistanceM != null) {
            sessionDistanceM / 1000.0
        } else null

        val powers = samples.mapNotNull { it.powerWatts }
        val avgPower = powers.ifEmpty { null }?.average()?.toInt()
        val maxPower = powers.maxOrNull()
        val normalizedPower = normalizedPower(powers)
        val heartRates = samples.mapNotNull { it.heartRateBpm }
        val avgHR = heartRates.ifEmpty { null }?.average()?.toInt()
        val maxHR = heartRates.maxOrNull()
        val cadences = samples.mapNotNull { it.cadenceRpm }
        val avgCadence = cadences.ifEmpty { null }?.average()?.toInt()
        if (powers.isEmpty()) {
            checks.add("No power stream in this file — power fields left empty, never read off heart rate.")
        }

        return FitParseResult(
            samples = samples,
            startDate = startDate,
            endDate = endDate,
            durationSec = durationSec,
            totalDistanceKm = totalDistanceKm,
            avgPowerWatts = avgPower,
            maxPowerWatts = maxPower,
            normalizedPowerWatts = normalizedPower,
            avgHeartRateBpm = avgHR,
            maxHeartRateBpm = maxHR,
            avgCadenceRpm = avgCadence,
            timestampFixed = timestampFixed,
            checks = checks,
            fixedData = fixedData
        )
    }

    private fun sample(values: Map<Int, Any>, timestamp: LocalDateTime): FitSample {
        val power = (values[7] as? Number)?.toInt()
        val heartRate = (values[3] as? Number)?.toInt()
        val cadence = (values[4] as? Number)?.toInt()
        val distanceRaw = (values[5] as? Number)?.toLong()
        val speedRaw = (values[6] as? Number)?.toLong()
        return FitSample(
            timestamp = timestamp,
            powerWatts = power,
            heartRateBpm = heartRate,
            cadenceRpm = cadence,
            speedMs = speedRaw?.let { it / 1000.0 },
            distanceM = distanceRaw?.let { it / 100.0 }
        )
    }

    private fun compressedTimestamp(previous: LocalDateTime?, offset: Int): LocalDateTime {
        if (previous == null) {
            return LocalDateTime.ofInstant(FIT_EPOCH.plusSeconds(offset.toLong()), ZoneId.systemDefault())
        }
        val previousSeconds = java.time.Duration.between(
            LocalDateTime.ofInstant(FIT_EPOCH, ZoneId.systemDefault()), previous
        ).seconds.toInt()
        var seconds = (previousSeconds and 0x1F.inv()) + offset
        if (offset < (previousSeconds and 0x1F)) seconds += 32
        return LocalDateTime.ofInstant(FIT_EPOCH.plusSeconds(seconds.toLong()), ZoneId.systemDefault())
    }

    private fun readDataMessage(
        data: ByteArray,
        offset: Int,
        definition: FitMessageDefinition,
        recordsEnd: Int
    ): Pair<Map<Int, Any>, Int> {
        val values = mutableMapOf<Int, Any>()
        var cursor = offset
        val bigEndian = definition.architecture == 1
        for (field in definition.fields) {
            val size = field.size
            if (cursor + size > recordsEnd || cursor + size > data.size) break
            val fieldData = data.copyOfRange(cursor, cursor + size)
            decodeValue(fieldData, field.baseType, bigEndian)?.let { values[field.fieldNumber] = it }
            cursor += size
        }
        return values to cursor
    }

    private fun decodeValue(fieldData: ByteArray, baseType: Int, bigEndian: Boolean): Any? {
        return when (baseType) {
            1 -> { // sint8
                val byte = fieldData.firstOrNull() ?: return null
                if (byte == 0x7F.toByte()) null else byte.toInt()
            }
            2, 10 -> { // uint8 / uint8z
                val byte = fieldData.firstOrNull() ?: return null
                if (byte == 0xFF.toByte()) null else (byte.toInt() and 0xFF).toLong()
            }
            3 -> { // sint16
                if (fieldData.size != 2) return null
                val raw = readUInt16(fieldData, 0, bigEndian)
                if (raw == 0x7FFF) null else raw.toShort().toInt()
            }
            4, 11 -> { // uint16 / uint16z
                if (fieldData.size != 2) return null
                val raw = readUInt16(fieldData, 0, bigEndian)
                if (raw == 0xFFFF) null else raw.toLong()
            }
            5 -> { // sint32
                if (fieldData.size != 4) return null
                val raw = readUInt32(fieldData, 0, bigEndian)
                if (raw == 0x7FFF_FFFFL) null else raw.toInt()
            }
            6, 12 -> { // uint32 / uint32z
                if (fieldData.size != 4) return null
                val raw = readUInt32(fieldData, 0, bigEndian)
                if (raw == 0xFFFF_FFFFL) null else raw
            }
            7 -> { // string
                val bytes = fieldData.takeWhile { it != 0.toByte() }.toByteArray()
                String(bytes, Charsets.UTF_8).takeIf { it.isNotEmpty() }
            }
            8 -> { // float32
                if (fieldData.size != 4) return null
                val bits = readUInt32(fieldData, 0, bigEndian).toInt()
                java.lang.Float.intBitsToFloat(bits).toDouble()
            }
            13 -> fieldData.firstOrNull() // byte
            else -> null
        }
    }

    private fun readUInt16(data: ByteArray, offset: Int, bigEndian: Boolean): Int {
        if (offset + 2 > data.size) return 0
        val low = data[offset].toInt() and 0xFF
        val high = data[offset + 1].toInt() and 0xFF
        return if (bigEndian) (low shl 8) or high else low or (high shl 8)
    }

    private fun readUInt32(data: ByteArray, offset: Int, bigEndian: Boolean): Long {
        if (offset + 4 > data.size) return 0
        return if (bigEndian) {
            ((data[offset].toInt() and 0xFF).toLong() shl 24) or
                ((data[offset + 1].toInt() and 0xFF).toLong() shl 16) or
                ((data[offset + 2].toInt() and 0xFF).toLong() shl 8) or
                (data[offset + 3].toInt() and 0xFF).toLong()
        } else {
            (data[offset].toInt() and 0xFF).toLong() or
                ((data[offset + 1].toInt() and 0xFF).toLong() shl 8) or
                ((data[offset + 2].toInt() and 0xFF).toLong() shl 16) or
                ((data[offset + 3].toInt() and 0xFF).toLong() shl 24)
        }
    }

    /** Normalised Power: 30-second rolling average of power, each value raised to the 4th power, averaged, then the 4th root. Null when fewer than 30 power values. */
    private fun normalizedPower(powers: List<Int>): Int? {
        if (powers.size < 30) return null
        val rolling = mutableListOf<Double>()
        for (index in powers.indices) {
            val windowStart = maxOf(0, index - 29)
            val window = powers.subList(windowStart, index + 1)
            rolling.add(window.sum().toDouble() / window.size)
        }
        val meanFourth = rolling.sumOf { it.pow(4) } / rolling.size
        return meanFourth.pow(0.25).roundToInt()
    }

    private fun Double.roundToInt(): Int = kotlin.math.round(this).toInt()

    /**
     * Patches record timestamp fields in place by the shift, then
     * recomputes the file CRC (last 2 bytes) and, for a 14-byte header,
     * the header CRC. Returns the corrected file bytes.
     */
    private fun patchedData(
        data: ByteArray,
        timestampFieldOffsets: List<Int>,
        shiftSeconds: Int,
        headerSize: Int
    ): ByteArray? {
        val patched = data.copyOf()
        for (offset in timestampFieldOffsets) {
            if (offset + 4 > patched.size) continue
            val raw = readUInt32(patched, offset, bigEndian = false)
            val fixed = maxOf(0L, raw + shiftSeconds)
            patched[offset] = (fixed and 0xFF).toByte()
            patched[offset + 1] = ((fixed shr 8) and 0xFF).toByte()
            patched[offset + 2] = ((fixed shr 16) and 0xFF).toByte()
            patched[offset + 3] = ((fixed shr 24) and 0xFF).toByte()
        }
        // File CRC: last 2 bytes, over all preceding bytes.
        if (patched.size < 2) return null
        val fileCRC = crc16(patched.copyOfRange(0, patched.size - 2))
        patched[patched.size - 2] = (fileCRC and 0xFF).toByte()
        patched[patched.size - 1] = ((fileCRC shr 8) and 0xFF).toByte()
        // Header CRC (14-byte header only): over the first 12 bytes.
        if (headerSize == 14 && patched.size >= 14) {
            val headerCRC = crc16(patched.copyOfRange(0, 12))
            patched[12] = (headerCRC and 0xFF).toByte()
            patched[13] = ((headerCRC shr 8) and 0xFF).toByte()
        }
        return patched
    }

    /** FIT CRC-16 (poly 0xA001, init 0x0000). Port of the Swift bitwise version. */
    fun crc16(bytes: ByteArray): Int {
        var crc = 0
        for (byte in bytes) {
            var tmp = crc xor (byte.toInt() and 0xFF)
            repeat(8) {
                tmp = if (tmp and 0x0001 != 0) {
                    (tmp shr 1) xor 0xA001
                } else {
                    tmp shr 1
                }
            }
            crc = tmp
        }
        return crc and 0xFFFF
    }

    /** Best average power for 5s, 60s, 300s, 1200s, 3600s and the radar durations 15s..60m. */
    fun powerCurve(powers: List<Int>): Map<Int, Int> {
        if (powers.isEmpty()) return emptyMap()
        val durations = listOf(5, 15, 30, 60, 120, 300, 600, 1200, 1800, 3600)
        val result = mutableMapOf<Int, Int>()
        for (duration in durations) {
            if (powers.size < duration) continue
            var best = 0
            var windowSum = powers.take(duration).sum()
            best = maxOf(best, windowSum / duration)
            for (i in duration until powers.size) {
                windowSum += powers[i] - powers[i - duration]
                best = maxOf(best, windowSum / duration)
            }
            result[duration] = best
        }
        return result
    }

    private fun fitTimeToLocalDateTime(fitSeconds: Long): LocalDateTime =
        LocalDateTime.ofInstant(FIT_EPOCH.plusSeconds(fitSeconds), ZoneId.systemDefault())
}
