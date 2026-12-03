# Cadence

Cadence is a training, fueling, and coaching app for endurance athletes. It builds a training plan from your sports, goals, available time, and events, then adapts that plan day by day from measured readiness and fatigue. Everything lives on-device first and syncs with the services you connect.

## Tabs

- **Coach** (home): today's decision — go as planned, ease, or rest — with a one-line why, plus the week's plan, readiness, and form.
- **Train**: workouts, ride history, `.fit` import, trainer (`.zwo`) library, and the strength logger.
- **Fuel**: food log, weekly meal plan, and glucose trends around workouts.
- **Calendar**: the training plan alongside races and events.
- **Athlete**: activity history, progress, power skills, and awards earned from logged activity.
- **Settings**: the inputs that drive the plan — sports, goals, time, rest days, food, glucose source, and connections.

## The model

Deterministic coaching math: Banister impulse-response (fitness, fatigue, form), a readiness composite from sleep, heart rate variability, resting heart rate, and recent load, per-zone capability levels, muscle-group budgets, weekly planning, and phased periodisation toward the next A race. Progression runs on per-exercise records and variation ladders (prescribe only at or below the demonstrated level), driven by one RPE-derivative model across cycling and strength, with plan adaptation from both RPE and load/fatigue signals. Planned cycling workouts can be pushed to intervals.icu, which ports them to Zwift. A language model only writes the prose and chats — it never makes a coaching decision. Glucose is never a readiness input, and the app never gives dosing advice.

## Apps in this repo

- **iOS**: SwiftUI + SwiftData + HealthKit, iOS 17+, with a watchOS companion for logging strength sets and the rest timer.
- **Android**: Kotlin + Jetpack Compose + Health Connect, same features and look. See `android/README.md`.

## Status

Work in progress — not yet compiled.
