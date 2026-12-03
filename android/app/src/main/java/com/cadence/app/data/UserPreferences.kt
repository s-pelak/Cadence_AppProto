package com.cadence.app.data

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.doublePreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.core.stringSetPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.cadence.app.model.AdaptationMode
import com.cadence.app.model.TrainingPlanSettings
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map

private val Context.dataStore: DataStore<Preferences> by preferencesDataStore(name = "cadence_settings")

/**
 * UserPreferences — Settings + Plan Setup, stored in DataStore.
 *
 * These are the settings the Debug what-if editor edits through: push
 * level, hours, ride/strength/rest days, goal targets, and events
 * (events live in Room via the repository). Changing them immediately
 * affects Coach prescriptions, strength weight suggestions and
 * exercise selection — and the plan re-derives.
 *
 * Tuning overrides (readiness weights, Banister taus, form floors,
 * ACWR trigger) live here too, under separate keys, each with its
 * shipped default in [com.cadence.app.engine.ModelConstants]. Debug
 * tuning never changes the shipped defaults for anyone else: a reset
 * restores the default for that control, and Reset-to-defaults clears
 * all tuning keys.
 */
class UserPreferences(private val context: Context) {

    companion object {
        val ONBOARDING_DONE = booleanPreferencesKey("onboarding_done")
        val DEBUG_UNLOCKED = booleanPreferencesKey("debug_unlocked")
        val FTP_WATTS = intPreferencesKey("ftp_watts")
        val BODY_WEIGHT_KG = doublePreferencesKey("body_weight_kg")
        val LTHR_BPM = intPreferencesKey("lthr_bpm")
        val LTHR_TESTED = booleanPreferencesKey("lthr_tested")
        val UNITS = stringPreferencesKey("units")
        val EXPERIENCE = stringPreferencesKey("experience")
        val SELECTED_SPORTS = stringSetPreferencesKey("selected_sports")
        val CYCLING_DISCIPLINE = stringPreferencesKey("cycling_discipline")
        val ADAPTATION_MODE = stringPreferencesKey("adaptation_mode")

        // Plan Setup
        val REST_DAYS = intPreferencesKey("plan_rest_days")
        val STRENGTH_DAYS = intPreferencesKey("plan_strength_days")
        val RIDE_DAYS = intPreferencesKey("plan_ride_days")
        val MIN_HOURS = doublePreferencesKey("plan_min_hours")
        val MAX_HOURS = doublePreferencesKey("plan_max_hours")
        val PUSH_LEVEL = intPreferencesKey("plan_push_level")
        val CANT_TRAIN_DAYS = stringSetPreferencesKey("cant_train_days")
        val CYCLING_PRIORITIES = stringSetPreferencesKey("cycling_priorities")
        val STRENGTH_PRIORITIES = stringSetPreferencesKey("strength_priorities")
        val RANKED_GOALS = stringSetPreferencesKey("ranked_goals")
        val TIME_AVAILABLE_HOURS = doublePreferencesKey("time_available_hours")

        // Debug tuning overrides (null/absent = shipped default)
        val TUNE_CTL_TAU = doublePreferencesKey("tune_ctl_tau")
        val TUNE_ATL_TAU = doublePreferencesKey("tune_atl_tau")
        val TUNE_ACWR_TRIGGER = doublePreferencesKey("tune_acwr_trigger")
        val TUNE_W_SLEEP = doublePreferencesKey("tune_w_sleep")
        val TUNE_W_SLEEP_HIST = doublePreferencesKey("tune_w_sleep_hist")
        val TUNE_W_HRV = doublePreferencesKey("tune_w_hrv")
        val TUNE_W_RHR = doublePreferencesKey("tune_w_rhr")
        val TUNE_W_LOAD = doublePreferencesKey("tune_w_load")
        val TUNE_W_RECOVERY = doublePreferencesKey("tune_w_recovery")
        val TUNE_W_FEEL = doublePreferencesKey("tune_w_feel")
        val TUNE_W_STACKING = doublePreferencesKey("tune_w_stacking")
        val TUNE_FORM_FLOOR_1 = doublePreferencesKey("tune_form_floor_1")
        val TUNE_FORM_FLOOR_2 = doublePreferencesKey("tune_form_floor_2")
        val TUNE_FORM_FLOOR_3 = doublePreferencesKey("tune_form_floor_3")
        val TUNE_FORM_FLOOR_4 = doublePreferencesKey("tune_form_floor_4")
        val TUNE_FORM_FLOOR_5 = doublePreferencesKey("tune_form_floor_5")
        /** Strength cost divisor (web v53): session load = total cost ÷ divisor. Default 82.7 (3721 ÷ 45). */
        val TUNE_STRENGTH_COST_DIVISOR = doublePreferencesKey("tune_strength_cost_divisor")
        /** Auto-push the planned week to intervals.icu when the week changes (web v59). Default on, matching the web app; turn it off here to push manually only. */
        val AUTO_PUSH_INTERVALS = booleanPreferencesKey("auto_push_intervals")

        val TUNING_KEYS = listOf(
            TUNE_CTL_TAU, TUNE_ATL_TAU, TUNE_ACWR_TRIGGER,
            TUNE_W_SLEEP, TUNE_W_SLEEP_HIST, TUNE_W_HRV, TUNE_W_RHR,
            TUNE_W_LOAD, TUNE_W_RECOVERY, TUNE_W_FEEL, TUNE_W_STACKING,
            TUNE_FORM_FLOOR_1, TUNE_FORM_FLOOR_2, TUNE_FORM_FLOOR_3,
            TUNE_FORM_FLOOR_4, TUNE_FORM_FLOOR_5, TUNE_STRENGTH_COST_DIVISOR
        )
    }

    val planSettings: Flow<TrainingPlanSettings> = context.dataStore.data.map { prefs ->
        TrainingPlanSettings(
            restDaysPerWeek = prefs[REST_DAYS] ?: 1,
            strengthDaysPerWeek = prefs[STRENGTH_DAYS] ?: 2,
            rideDaysPerWeek = prefs[RIDE_DAYS] ?: 3,
            minHoursPerWeek = prefs[MIN_HOURS] ?: 5.0,
            maxHoursPerWeek = prefs[MAX_HOURS] ?: 8.0,
            aggressiveness = prefs[PUSH_LEVEL] ?: 3,
            cyclingPriorities = prefs[CYCLING_PRIORITIES]?.toList() ?: emptyList(),
            strengthPriorities = prefs[STRENGTH_PRIORITIES]?.toList() ?: emptyList(),
            rankedGoals = prefs[RANKED_GOALS]?.toList() ?: emptyList(),
            cantTrainDays = prefs[CANT_TRAIN_DAYS]?.mapNotNull { it.toIntOrNull() } ?: emptyList(),
            adaptationMode = runCatching {
                AdaptationMode.valueOf(prefs[ADAPTATION_MODE] ?: "SUGGEST")
            }.getOrDefault(AdaptationMode.SUGGEST),
            timeAvailableHoursPerWeek = prefs[TIME_AVAILABLE_HOURS]
        )
    }

    suspend fun planSettingsNow(): TrainingPlanSettings = planSettings.first()

    suspend fun setOnboardingDone(done: Boolean) {
        context.dataStore.edit { it[ONBOARDING_DONE] = done }
    }

    suspend fun isOnboardingDone(): Boolean =
        context.dataStore.data.map { it[ONBOARDING_DONE] ?: false }.first()

    /** Debug is for the app OWNER only. See [com.cadence.app.debug.DebugGate]. */
    suspend fun setDebugUnlocked(unlocked: Boolean) {
        context.dataStore.edit { it[DEBUG_UNLOCKED] = unlocked }
    }

    suspend fun isDebugUnlocked(): Boolean =
        context.dataStore.data.map { it[DEBUG_UNLOCKED] ?: false }.first()

    suspend fun updatePlanSettings(settings: TrainingPlanSettings) {
        context.dataStore.edit { prefs ->
            prefs[REST_DAYS] = settings.restDaysPerWeek
            prefs[STRENGTH_DAYS] = settings.strengthDaysPerWeek
            prefs[RIDE_DAYS] = settings.rideDaysPerWeek
            prefs[MIN_HOURS] = settings.minHoursPerWeek
            prefs[MAX_HOURS] = settings.maxHoursPerWeek
            prefs[PUSH_LEVEL] = settings.aggressiveness
            prefs[CANT_TRAIN_DAYS] = settings.cantTrainDays.map { it.toString() }.toSet()
            prefs[CYCLING_PRIORITIES] = settings.cyclingPriorities.toSet()
            prefs[STRENGTH_PRIORITIES] = settings.strengthPriorities.toSet()
            prefs[RANKED_GOALS] = settings.rankedGoals.toSet()
            prefs[ADAPTATION_MODE] = settings.adaptationMode.name
            if (settings.timeAvailableHoursPerWeek != null) {
                prefs[TIME_AVAILABLE_HOURS] = settings.timeAvailableHoursPerWeek
            } else {
                prefs.remove(TIME_AVAILABLE_HOURS)
            }
        }
    }

    suspend fun setFtpWatts(ftp: Int?) {
        context.dataStore.edit { prefs ->
            if (ftp == null) prefs.remove(FTP_WATTS) else prefs[FTP_WATTS] = ftp
        }
    }

    suspend fun ftpWatts(): Int? =
        context.dataStore.data.map { it[FTP_WATTS] }.first()

    suspend fun setTuning(key: Preferences.Key<Double>, value: Double?) {
        context.dataStore.edit { prefs ->
            if (value == null) prefs.remove(key) else prefs[key] = value
        }
    }

    /** One-tap Reset to defaults: clears every tuning override. */
    suspend fun resetAllTuning() {
        context.dataStore.edit { prefs ->
            for (key in TUNING_KEYS) prefs.remove(key)
        }
    }

    suspend fun tuningOverrides(): Map<Preferences.Key<Double>, Double> {
        val prefs = context.dataStore.data.first()
        return TUNING_KEYS.mapNotNull { key ->
            prefs[key]?.let { key to it }
        }.toMap()
    }

    /** Auto-push the planned week to intervals.icu on week change (web v59). Default on, matching the web app. */
    suspend fun isAutoPushIntervalsEnabled(): Boolean =
        context.dataStore.data.map { it[AUTO_PUSH_INTERVALS] ?: true }.first()

    suspend fun setAutoPushIntervals(enabled: Boolean) {
        context.dataStore.edit { it[AUTO_PUSH_INTERVALS] = enabled }
    }
}
