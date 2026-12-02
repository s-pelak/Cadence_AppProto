package com.cadence.app.model

/**
 * Shared enums — hand-port of Swift `Cadence/Models/SharedEnums.swift`.
 * All raw values are stable strings so stored data survives renames.
 *
 * NOTE: every value in the app starts empty. Nothing in this file (or
 * anywhere in the codebase) seeds a real person's data.
 */

/** Sports the app can track, plan and use in the coaching model. Only SELECTED sports influence the model; a non-selected sport contributes zero. */
enum class Sport(val rawValue: String, val colourName: String) {
    CYCLING("cycling", "skyBlue"),
    RUNNING("running", "green"),
    SWIMMING("swimming", "violet"),
    STRENGTH("strength", "orange"),
    OTHER("other", "grey")
}

/** Muscle groups tracked by the muscle-group budget. */
enum class MuscleGroup(val rawValue: String, val displayName: String) {
    LEGS("legs", "Legs"),
    ARMS_SHOULDERS("armsShoulders", "Arms / shoulders"),
    BACK_LATS("backLats", "Back / lats"),
    CHEST("chest", "Chest"),
    CORE("core", "Core")
}

enum class UnitsPreference(val rawValue: String) { IMPERIAL("imperial"), METRIC("metric") }

enum class Sex(val rawValue: String) {
    FEMALE("female"), MALE("male"), OTHER("other"), PREFER_NOT_TO_SAY("preferNotToSay")
}

/** Experience level per sport. Sets beginner gates and warnings per sport. */
enum class ExperienceLevel(val rawValue: String) {
    NEWBIE("newbie"), INTERMEDIATE("intermediate"), EXPERIENCED("experienced")
}

/** Discipline is a WEIGHTING, never a filter. General fitness is the default. */
enum class CyclingDiscipline(val rawValue: String) {
    GENERAL_FITNESS("General fitness"), ROAD("road"), GRAVEL("gravel"),
    XC("XC"), MTB("MTB"), ENDURO("enduro")
}

enum class RunningDiscipline(val rawValue: String) {
    GENERAL_FITNESS("General fitness"), MARATHON("marathon"),
    CROSS_COUNTRY("Cross-country"), TRAIL("trail")
}

enum class StrengthDiscipline(val rawValue: String) {
    GENERAL_FITNESS("General fitness"), POWERLIFTING("powerlifting"),
    HYPERTROPHY("hypertrophy"), CALISTHENICS("calisthenics")
}

/** Short goal list from onboarding / Settings -> My plan. */
enum class GoalKind(val rawValue: String) {
    GENERAL_FITNESS("General fitness"),
    GET_FASTER("Get faster"),
    BUILD_TO_LONGER_EVENTS("Build to longer events"),
    RACE_SPECIFIC("Race-specific")
}

/** How the adaptation model applies its decisions. */
enum class AdaptationMode(val rawValue: String) {
    /** Propose and wait for a tap. */
    SUGGEST("suggest"),
    /** Apply and show why, with undo. */
    AUTOMATIC("automatic"),
    /** Nothing moves. */
    OFF("off")
}

/** Race priority. A = peak, B = important but not the peak, C = fun / training race (no taper, no peak, no plan change). */
enum class RacePriority(val rawValue: String) { A("A"), B("B"), C("C") }

enum class RaceType(val rawValue: String) {
    GRAVEL("gravel"), XC("XC"), ROAD("road"), MTB("MTB"), FAT_BIKE("Fat bike")
}

enum class MealType(val rawValue: String) {
    BREAKFAST("Breakfast"), LUNCH("Lunch"), DINNER("Dinner"), SNACK("Snack")
}

enum class EquipmentKind(val rawValue: String) {
    KETTLEBELL("kettlebell"), DUMBBELL("dumbbell"), BAND("band"),
    BARBELL("barbell"), BENCH("bench"), PULL_UP_BAR("Pull-up bar"),
    JUMP_ROPE("Jump rope"), SQUAT_RACK("Squat rack"),
    CABLE_MACHINE("Cable machine"), LEG_PRESS("Leg press"),
    ROWING_MACHINE("Rowing machine"), SUSPENSION_TRAINER("Suspension trainer"),
    MEDICINE_BALL("Medicine ball"), FOAM_ROLLER("Foam roller"), OTHER("other")
}

enum class EquipmentPreset(val rawValue: String) {
    BODYWEIGHT_ONLY("Bodyweight only"), BASICS("Basics"),
    FULL_GYM("Full gym"), CUSTOM("Custom")
}

/** Where a ride came from. Drives the Push-to-intervals visibility rule: the push button appears ONLY on rides manually added via a .fit file. */
enum class RideSource(val rawValue: String) {
    MANUAL("manual"), FIT_FILE("fitFile"),
    INTERVALS_IMPORT("intervalsImport"), HEALTH_CONNECT("healthConnect")
}

/** Sync status shown as a pill on every ride row. */
enum class RideSyncStatus(val rawValue: String) {
    NOT_SYNCED("notSynced"), SYNCED("synced"), PENDING("pending"), FAILED("failed")
}

enum class StrengthSessionKind(val rawValue: String) {
    A_LEGS("Strength A — Legs"),
    B_UPPER_CORE("Strength B — Upper + core"),
    CUSTOM("custom")
}

enum class GlucoseContext(val rawValue: String) { CGM("cgm"), FINGER_STICK("fingerStick") }

enum class GlucoseSource(val rawValue: String) {
    HEALTH_CONNECT("healthConnect"), CLARITY_CSV("clarityCSV"),
    MANUAL("manual"), DEXCOM_SHARE("dexcomShare")
}

/** Granularity of a glucose reading. An hourly fallback must be tagged explicitly as hourly and NEVER presented as a 5-minute reading. */
enum class GlucoseGranularity(val rawValue: String) {
    FIVE_MINUTE("5-minute"), HOURLY("hourly")
}

enum class RestfulnessLabel(val rawValue: String) {
    RESTFUL("Restful"), OK("OK"), ROUGH("Rough")
}

enum class SleepSource(val rawValue: String) { HEALTH_CONNECT("healthConnect"), MANUAL("manual") }

enum class WeighInSource(val rawValue: String) { MANUAL("manual"), HEALTH_CONNECT("healthConnect") }

enum class RiderType(val rawValue: String) {
    ALL_ROUNDER("All-rounder"), SPRINTER("Sprinter"), CLIMBER("Climber"),
    TIME_TRIALLIST("Time triallist"), ENDURANCE("Endurance"), UNKNOWN("Unknown")
}
