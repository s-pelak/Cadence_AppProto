package com.cadence.app.engine

/**
 * TodayAnalysis — the Today session analysis paragraph.
 *
 * Rules (locked, v3 spec):
 * - 2-3 short sentences, plain words.
 * - NO numbers in the paragraph: no watts, NP, targets, HR, load, or
 *   durations. Numbers live behind the "Full numbers in the training
 *   log" link.
 * - The composer only ever receives qualitative descriptors; if a
 *   number ever slips into a descriptor it is stripped and the
 *   paragraph is still number-free (enforced by [ensureNoNumbers]).
 */
object TodayAnalysis {

    /** Qualitative shape of a session, as the coach describes it. No numbers. */
    enum class SessionFeel {
        STRONG_START_FADING_FINISH,
        STEADY_THROUGHOUT,
        HARD_EARLY_EASIER_LATE,
        STRUGGLED_THROUGHOUT,
        EASY_AND_CONTROLLED
    }

    data class TodayInput(
        val feel: SessionFeel,
        val completedAsPlanned: Boolean,
        val wasQualityDay: Boolean
    )

    /** Compose the 2-3 sentence paragraph. Never contains a digit. */
    fun compose(input: TodayInput): String {
        val opening = when (input.feel) {
            SessionFeel.STRONG_START_FADING_FINISH ->
                "You started strong and held on well before the finish got harder than planned."
            SessionFeel.STEADY_THROUGHOUT ->
                "A steady session from start to finish, with the effort staying even throughout."
            SessionFeel.HARD_EARLY_EASIER_LATE ->
                "The early part asked a lot of you, and you settled into it as the session went on."
            SessionFeel.STRUGGLED_THROUGHOUT ->
                "A tough one today — the effort never really settled, and you still got it done."
            SessionFeel.EASY_AND_CONTROLLED ->
                "An easy, controlled session, exactly the kind of day that keeps the week on track."
        }
        val middle = if (input.completedAsPlanned) {
            "You did what was planned, which is what the week needed from today."
        } else {
            "It did not go quite to plan, and that is useful information for the week ahead."
        }
        val close = if (input.wasQualityDay) {
            "That quality work is the part that moves your fitness forward."
        } else {
            "Easy days like this one are doing their job — they keep you fresh for the hard days."
        }
        return ensureNoNumbers("$opening $middle $close")
    }

    /** Hard guard: strip any digits (and their surrounding fragments) so the paragraph can never carry a number. */
    fun ensureNoNumbers(text: String): String {
        if (!text.any { it.isDigit() }) return text
        // Remove digit-containing tokens entirely, then tidy spacing.
        return text.split(" ")
            .filter { token -> token.none { it.isDigit() } }
            .joinToString(" ")
            .replace("  ", " ")
            .trim()
    }

    /** The link label under the paragraph. Numbers live behind it. */
    const val FULL_NUMBERS_LINK_LABEL = "Full numbers in the training log"
}
