package com.cadence.app.debug

/**
 * DebugGate — Debug is for the app OWNER only. It must be hidden from
 * regular users in the shipped app (not discoverable in normal
 * Settings use).
 *
 * Access: tap the app-version row in Settings 7 times. There is no
 * menu item, no button, and no label for it. Once unlocked on a device
 * it stays unlocked on that device only (DataStore flag). The gate
 * records taps; unlocking requires 7 taps within 10 seconds.
 */
object DebugGate {

    /** Taps needed on the version row to unlock Debug. */
    const val TAPS_TO_UNLOCK = 7

    /** Window in which the taps must land (milliseconds). */
    const val TAP_WINDOW_MS = 10_000L

    /**
     * Returns true when [tapTimesMs] (most recent first, epoch millis)
     * contains enough taps inside the window to unlock.
     */
    fun shouldUnlock(tapTimesMs: List<Long>, nowMs: Long): Boolean {
        val recent = tapTimesMs.filter { nowMs - it <= TAP_WINDOW_MS }
        return recent.size >= TAPS_TO_UNLOCK
    }
}
