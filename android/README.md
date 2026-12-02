# Cadence — Android

Android version of Cadence, the training, fueling, and coaching app. Kotlin + Jetpack Compose, the same features and look as the iOS app.

## Tabs

Same five tabs as iOS — Fuel, Train, Coach (home), Calendar, Athlete — plus Settings. Coach is the main arbiter: it generates the plan and makes one decision a day, with a one-line why and accept/undo on every change. Train mirrors Coach with previews, downloads, and logging, and never edits the plan.

## The model

The same deterministic coaching model as iOS: Banister impulse-response (fitness, fatigue, form), a readiness composite, per-zone capability levels, muscle-group budgets, weekly planning, and phased periodisation. The language model is only for chat and prose — on Android it is a clearly-marked stub until a real on-device model replaces it. Glucose is never a readiness input.

## Data

Health Connect for sleep, heart rate, workouts, and glucose. Dexcom Share and intervals.icu sync, `.fit` import, `.zwo` trainer files. Everything is stored on-device first, with a nightly sync and a morning sync on open.

## Status

Work in progress — not yet compiled. Engine tests are written, not yet run.
