package com.cadence.app.services

/**
 * ZwoGenerator + ZwoParser — hand-port of Swift
 * `Cadence/Services/ZwoGenerator.swift`.
 *
 * Builds Zwift .zwo workout files for the week's trainer rides and
 * parses .zwo files the user imports. A .zwo file is XML: a workout
 * with Warmup / SteadyState / Intervals / Cooldown segments, each with
 * a duration in seconds and power as a fraction of FTP.
 */
object ZwoGenerator {

    enum class SegmentKind { WARMUP, STEADY_STATE, INTERVALS, COOLDOWN, FREERIDE, RAMPS }

    data class ZwoSegment(
        val kind: SegmentKind,
        val durationSec: Int,
        /** Power as a fraction of FTP (e.g. 0.75 = 75% FTP). */
        val power: Double? = null,
        val powerLow: Double? = null,
        val powerHigh: Double? = null,
        /** Repeat count for intervals. */
        val repeat: Int? = null,
        /** On-duration per interval, seconds. */
        val onDurationSec: Int? = null,
        /** Off-duration per interval, seconds. */
        val offDurationSec: Int? = null,
        val onPower: Double? = null,
        val offPower: Double? = null
    )

    data class ZwoWorkout(
        val name: String,
        val description: String = "",
        val sportType: String = "bike",
        val tags: List<String> = emptyList(),
        val segments: List<ZwoSegment>
    )

    data class ZwoFile(val fileName: String, val xml: String)

    fun fileName(forWorkout: ZwoWorkout): String {
        val safe = forWorkout.name
            .replace(Regex("[^A-Za-z0-9]+"), "_")
            .trim('_')
        return "$safe.zwo"
    }

    fun build(workout: ZwoWorkout): ZwoFile {
        val sb = StringBuilder()
        sb.appendLine("<workout_file>")
        sb.appendLine("  <author>Cadence</author>")
        sb.appendLine("  <name>${escape(workout.name)}</name>")
        sb.appendLine("  <description>${escape(workout.description)}</description>")
        sb.appendLine("  <sportType>${escape(workout.sportType)}</sportType>")
        for (tag in workout.tags) {
            sb.appendLine("  <tags><tag name=\"${escape(tag)}\"/></tags>")
        }
        sb.appendLine("  <workout>")
        for (segment in workout.segments) {
            sb.appendLine("    ${segmentXML(segment)}")
        }
        sb.appendLine("  </workout>")
        sb.appendLine("</workout_file>")
        return ZwoFile(fileName(workout), sb.toString())
    }

    /** Warmup is longer on quality days. */
    fun warmupDurationSec(isQualityDay: Boolean): Int = if (isQualityDay) 900 else 600

    /** Cooldown is longer on quality days. */
    fun cooldownDurationSec(isQualityDay: Boolean): Int = if (isQualityDay) 600 else 300

    /** Build a standard week workout: warmup, main block, cooldown. */
    fun buildWeekWorkout(
        name: String,
        mainDurationSec: Int,
        mainPowerFraction: Double,
        isQualityDay: Boolean,
        description: String = ""
    ): ZwoFile {
        val workout = ZwoWorkout(
            name = name,
            description = description,
            segments = listOf(
                ZwoSegment(SegmentKind.WARMUP, warmupDurationSec(isQualityDay), powerLow = 0.45, powerHigh = 0.65),
                ZwoSegment(SegmentKind.STEADY_STATE, mainDurationSec, power = mainPowerFraction),
                ZwoSegment(SegmentKind.COOLDOWN, cooldownDurationSec(isQualityDay), powerLow = 0.65, powerHigh = 0.40)
            )
        )
        return build(workout)
    }

    private fun segmentXML(segment: ZwoSegment): String = when (segment.kind) {
        SegmentKind.WARMUP -> "<Warmup Duration=\"${segment.durationSec}\" PowerLow=\"${segment.powerLow ?: 0.45}\" PowerHigh=\"${segment.powerHigh ?: 0.65}\"/>"
        SegmentKind.STEADY_STATE -> "<SteadyState Duration=\"${segment.durationSec}\" Power=\"${segment.power ?: 0.75}\"/>"
        SegmentKind.COOLDOWN -> "<Cooldown Duration=\"${segment.durationSec}\" PowerLow=\"${segment.powerLow ?: 0.65}\" PowerHigh=\"${segment.powerHigh ?: 0.40}\"/>"
        SegmentKind.FREERIDE -> "<FreeRide Duration=\"${segment.durationSec}\"/>"
        SegmentKind.RAMPS -> "<Ramp Duration=\"${segment.durationSec}\" PowerLow=\"${segment.powerLow ?: 0.5}\" PowerHigh=\"${segment.powerHigh ?: 1.0}\"/>"
        SegmentKind.INTERVALS -> "<IntervalsT Repeat=\"${segment.repeat ?: 1}\" OnDuration=\"${segment.onDurationSec ?: 60}\" OffDuration=\"${segment.offDurationSec ?: 60}\" OnPower=\"${segment.onPower ?: 1.0}\" OffPower=\"${segment.offPower ?: 0.5}\"/>"
    }

    private fun escape(text: String): String = text
        .replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace("\"", "&quot;")
}

/** Minimal .zwo parser: reads a workout's name, description and segments back out of its XML. */
object ZwoParser {

    fun parse(xml: String): ZwoGenerator.ZwoWorkout? {
        val name = Regex("<name>(.*?)</name>", RegexOption.DOT_MATCHES_ALL)
            .find(xml)?.groupValues?.getOrNull(1)?.trim()
            ?: return null
        val description = Regex("<description>(.*?)</description>", RegexOption.DOT_MATCHES_ALL)
            .find(xml)?.groupValues?.getOrNull(1)?.trim().orEmpty()
        val segments = mutableListOf<ZwoGenerator.ZwoSegment>()
        val segmentRegex = Regex("<(Warmup|SteadyState|Cooldown|FreeRide|Ramp|IntervalsT)([^/>]*)/?>")
        for (match in segmentRegex.findAll(xml)) {
            val tag = match.groupValues[1]
            val attrs = match.groupValues[2]
            fun attr(key: String): String? =
                Regex("$key=\"([^\"]+)\"").find(attrs)?.groupValues?.getOrNull(1)
            val duration = attr("Duration")?.toIntOrNull() ?: continue
            val kind = when (tag) {
                "Warmup" -> ZwoGenerator.SegmentKind.WARMUP
                "SteadyState" -> ZwoGenerator.SegmentKind.STEADY_STATE
                "Cooldown" -> ZwoGenerator.SegmentKind.COOLDOWN
                "FreeRide" -> ZwoGenerator.SegmentKind.FREERIDE
                "Ramp" -> ZwoGenerator.SegmentKind.RAMPS
                else -> ZwoGenerator.SegmentKind.INTERVALS
            }
            segments.add(
                ZwoGenerator.ZwoSegment(
                    kind = kind,
                    durationSec = duration,
                    power = attr("Power")?.toDoubleOrNull(),
                    powerLow = attr("PowerLow")?.toDoubleOrNull(),
                    powerHigh = attr("PowerHigh")?.toDoubleOrNull(),
                    repeat = attr("Repeat")?.toIntOrNull(),
                    onDurationSec = attr("OnDuration")?.toIntOrNull(),
                    offDurationSec = attr("OffDuration")?.toIntOrNull(),
                    onPower = attr("OnPower")?.toDoubleOrNull(),
                    offPower = attr("OffPower")?.toDoubleOrNull()
                )
            )
        }
        return ZwoGenerator.ZwoWorkout(name = name, description = description, segments = segments)
    }
}
