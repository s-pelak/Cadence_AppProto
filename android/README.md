# Cadence — Android app

Android port of the Cadence fitness tracker (temporary app name;
Coach and AI: **Cade**). Kotlin + Jetpack Compose, matching the web
app and the iOS app in features and look. Lives in `android/` inside
the `cadence-ios` working tree (one tree, two native codebases — no
separate repo root, no Android watch app in this round; the watchOS
companion prototype is iOS-only).

## Build

Open this folder in Android Studio (Hedgehog or newer) and run the
`app` configuration. Requirements: Android SDK 34, JDK 17, Gradle 8.7
(wrapper properties are included; the wrapper jar is downloaded by
Android Studio on first sync).

> **Not compiled yet.** The Linux VM this tree was authored on has no
> Android SDK (`~/Android` does not exist; no `sdkmanager`, no
> `gradle`, no `java`), and installing a full SDK was out of scope by
> instruction. **Nothing here is claimed to compile.** What was done
> instead: a careful hand syntax review of every file (see
> Verification below), plus unit tests written against the engine's
> published formulas. Open in Android Studio and run
> `./gradlew testDebugUnitTest` first — the engine tests are pure
> Kotlin and do not need a device.

## What was built

- **Five tabs, locked order:** Fuel, Train, Coach (home), Calendar,
  Athlete. Settings via the profile badge. Onboarding is a
  feature-picker flow (Welcome → About you → Sports & goals → Fuel &
  equipment → Start date & review).
- **Coach is the main arbiter:** generates the plan, one decision a
  day, one-line why, accept/undo on every change. Train mirrors Coach
  (previews, downloads, logging) with no Regenerate or plan editing.
- **Engine (hand-ported from Swift, file by file — see Porting map
  below):** Banister PMC (CTL/ATL/TSB), readiness composite,
  power/HR zones, capability levels, muscle budget, strength
  progression, adaptation engine (daily / weekly / phase), week
  planner, stacking scorer, science verdicts, Today analysis.
- **Today session analysis:** 2–3 short sentences, plain words, NO
  numbers in the paragraph (enforced by `TodayAnalysis` — any digit
  is stripped); numbers live behind the "Full numbers in the training
  log" link.
- **Debug workbench (owner only):** all three adaptation models with
  full equations, live values and per-term science verdicts
  (established / practice / heuristic / FLAGGED); all four sports
  even when off (off = zero influence, would-be behaviour shown);
  tuning controls for readiness weights, Banister taus, form floors
  and the ACWR trigger, each with a per-control reset plus one-tap
  Reset to defaults; full form/fatigue/readiness calcs; what-if
  editing of real plan inputs through the same settings the app uses;
  model spreadsheet export (`.xlsx`, Constants with every weight +
  shipped default, live formulas); per-source sync status.
  **Debug is hidden from regular users:** no menu item, no button, no
  label — it opens only by tapping the version row in Settings 7
  times within 10 seconds (`debug/DebugGate.kt`).
- **Health data via Health Connect** (Android's HealthKit
  equivalent): sleep, HR/HRV, weight, workouts, glucose. Nightly sync
  ~12:05am via WorkManager plus a morning sync on app open. **Honest
  note:** WorkManager cannot guarantee an exact 12:05am run — Doze,
  battery optimisation and manufacturer power management can defer
  it; the worker runs as soon as the system allows, the morning sync
  is the reliable backstop, and Debug shows the last run per source so
  a deferred run is visible, not silent.
- **Dexcom Share:** login entered ONCE in the app's Dexcom card and
  verified against Dexcom Share on save; stored in
  EncryptedSharedPreferences. Last 24h of 5-minute readings, polled
  and stored locally. **Never read from any secure vault or credential
  store.** Same pattern as the intervals.icu API key.
- **intervals.icu:** pull-only sync (dedupe by activity ID;
  re-import imports 0 new rides). The ONLY push in the app is the
  user-tapped "Sync to intervals" button on a manually-added .fit
  ride, after the Zwift timestamp check/fix.
- **.fit import:** full FIT parser port, including the Zwift
  timestamp fix (implausible timestamps outside 2000-01-01…now+2d are
  shifted to the ride's real end time, bytes patched, file + header
  CRCs recomputed) and normalised power (30 s rolling average, 4th
  power mean, 4th root). **.zwo:** generator + parser for the week's
  trainer rides.
- **Cycling history with real filters** (all / .fit only /
  intervals.icu / manual). **Strength logger** with an
  always-resetting rest timer. **Dynamic strength builder** from the
  50-exercise library (built each week from last week's gaps, the bike
  work and the user's goals — broad library, not a fixed rotation).
  **Food log, meal plan** (two themes per week, prep day, scalable
  recipes), **glucose trends** from 5-minute readings (Dexcom-style
  dot chart). **Learn** with the science check. **Athlete
  Progress/Awards** (awards ONLY from logged activity — entering an
  FTP earns zero; a wiped app shows zero earned) and **Power Skills**
  ("Better than X% of riders your age").
- **Coach AI:** coaching decisions are deterministic math (the model
  engine). The LLM is ONLY for the chat/prose layer. For Android the
  on-device equivalent is an **honest STUB** behind the
  `CadeLanguageModel` interface (`services/CadeChat.kt`,
  `OnDeviceCadeStub`): deterministic template answers grounded in the
  engine's own outputs, labelled as a stub. No cloud dependency, no
  server, nothing invented. A real on-device model can replace the
  stub without touching the UI or the engine.
- **Glucose is NEVER a readiness input.** No fake numbers, honest
  empty states ("Not enough data yet"), honest stubs marked (paywall,
  Wahoo). No third-party social/segment integrations anywhere.
- **Erase all data** deletes every table including meals (a wipe that
  missed the meals table was flagged in the reference build) and the
  stored .fit files.

## Look

Flat solid-grey cards; **Archivo** for display/numbers; teal accent
`#0E7C86`; colour ONLY in charts/graphics and change indicators,
everything else white/grey text on flat grey. Sport colours: cycling
sky blue, running green, swimming violet, strength orange.
Explanations ONLY on Coach + Learn; the rest of the app is
numbers/labels/one-line takeaways. W/kg never W/lb.

> **Archivo font files are NOT bundled yet.** Binary assets can't go
> through the push tool, so no `.ttf` files are in this tree. Display
> type falls back to the system font until the files are added under
> `app/src/main/res/font/` and referenced in
> `ui/theme/DesignTokens.kt` (`CadenceTypography.Display` /
> `Numbers`). Do not ship a public build on the fallback without
> adding the files.

## Porting map (Swift → Kotlin, hand-ported file by file)

| Swift source | Kotlin |
|---|---|
| `Cadence/Engine/FormCalculator.swift` | `engine/FormCalculator.kt` |
| `Cadence/Engine/ReadinessCalculator.swift` | `engine/ReadinessCalculator.kt` (+ live v3 8-factor composite from the Dec 1 snapshot; Swift 6-factor version kept as `calculateSwift`) |
| `Cadence/Engine/ZoneCalculator.swift` | `engine/ZoneCalculator.kt` |
| `Cadence/Engine/CapabilityTracker.swift` | `engine/CapabilityTracker.kt` (+ live v3 1–5 ratio bands) |
| `Cadence/Engine/MuscleBudget.swift` | `engine/MuscleBudget.kt` |
| `Cadence/Engine/StrengthProgression.swift` | `engine/StrengthProgression.kt` |
| `Cadence/Engine/AdaptationEngine.swift` | `engine/AdaptationEngine.kt` |
| `Cadence/Engine/ModelTuning.swift` | `engine/ModelTuning.kt` (effective values + per-control/all reset; overrides persist in DataStore tuning keys) |
| `Cadence/Models/Planning.swift` (week shape) | `engine/WeekPlanner.kt` |
| `Cadence/Models/SharedEnums.swift` | `model/Enums.kt` |
| `Cadence/Models/AthleteProfile.swift`, `Ride.swift`, `Strength.swift`, `Food.swift`, `GlucoseSleep.swift`, `RaceEvent.swift`, `Planning.swift` | `model/Models.kt`, `model/ExerciseLibrary.kt` (50 exercises; first 18 from Swift, extended pool same shape) |
| `Cadence/Services/FitParser.swift` | `services/FitParser.kt` |
| `Cadence/Services/ZwoGenerator.swift` | `services/ZwoGenerator.kt` (generator + parser) |
| `Cadence/Services/IntervalsClient.swift` | `services/IntervalsClient.kt` + `services/SecureCredentialStore.kt` (EncryptedSharedPreferences replaces Keychain) |
| `Cadence/Services/DexcomShareClient.swift` | `services/DexcomShareClient.kt` |
| `Cadence/Services/HealthKitManager.swift` | `services/HealthConnectManager.kt` (Health Connect) |
| `Cadence/Services/SyncCoordinator.swift` | `services/SyncCoordinator.kt` + `services/NightlySyncWorker.kt` (WorkManager) |
| `Cadence/Services/LearnContent.swift` | `services/LearnContent.kt` |
| `Cadence/Views/Components/DesignTokens.swift` | `ui/theme/DesignTokens.kt`, `ui/theme/Theme.kt`, `ui/components/Components.kt` |
| `Cadence/Views/Coach/*`, `Train/*`, `Fuel/*`, `Calendar/*`, `Athlete/*`, `Settings/*`, `Onboarding/*`, `Learn/*` | `ui/coach/`, `ui/train/`, `ui/fuel/`, `ui/calendar/`, `ui/athlete/`, `ui/settings/`, `ui/onboarding/`, `ui/learn/` |
| `Cadence/Views/Settings/DebugView.swift` | `ui/debug/DebugScreen.kt` + `debug/DebugGate.kt` |
| SwiftData models | `data/AppDatabase.kt` (Room) + `data/CadenceRepository.kt` + `data/UserPreferences.kt` (DataStore) |
| (new) | `export/XlsxWriter.kt` (minimal dependency-free .xlsx writer) |
| (new) | `services/CadeChat.kt` (LLM interface + on-device STUB) |

**No Kotlin Multiplatform in this round** — the engine is a
hand-port, file by file, as instructed. The two places the Swift
engine and the live v3 snapshot differ are both kept and labelled in
code: readiness (Swift 6 factors/weights vs live 8-factor composite —
the live composite is the shipped behaviour, the Swift version is kept
as `calculateSwift` for reference) and capability (Swift 1–10 tracker
vs live 1–5 ratio bands — both implemented).

**Artifact actions note:** the `fitness-tracker-v3` artifact actions
named in the task (`getAdaptationModels`, `getmodeldebug`,
`getTrainingReadiness`, `getConnectedApps`) are not callable from
this subagent — the artifact namespace exposed here only has
restore/share/unshare. The live snapshot values in the task were used
as the verified source and cross-checked against the Swift engine
where they overlap (Banister taus, form floors, ACWR, week shape,
muscle writes, strength rules all agree).

## Verification actually done

- `ls ~/Android` → absent; `which sdkmanager gradle java kotlin` →
  nothing. **No SDK, no JDK — compilation was never attempted and is
  NOT claimed.**
- Hand syntax review of every Kotlin file (scope below): full read of
  all engine files against their Swift originals (including a
  line-by-line re-check of `FitParser` after the first draft diverged
  from Swift on the timestamp shift, NP window, CRC and signed
  decoding — all corrected), plus a brace/paren balance pass and an
  import/use pass over the UI and data layers.
- `EngineTest` (pure-Kotlin JUnit): 30 tests asserting the published
  formulas, including the week-shape formulas, the stacking,
  capability-band, form-floor and readiness-band tables. **Tests were
  written, not run** (no JDK on the VM).
- Personal-data grep: zero hits for the forbidden terms and for
  personal values (see report). The single `3.31` hit is the published
  GMI formula constant (`3.31 + 0.02392 × mean`), not a personal
  value.
- `.xlsx` writer: the XML templates in `XlsxWriter.kt` were extracted
  and validated as well-formed XML with the expected sheet names
  (Constants / Readiness / Banister / WeeklyPlan) and live formulas
  (`=SUM`, `=B2-B3`, `=1-EXP(-1/42)`) by a Python check script. The
  writer itself was not executed (no JDK).
- Exercise library: 50 entries counted.
- iOS/watchOS files and the root `README.md` were not touched.

## What remains

1. **Compile in Android Studio** (`./gradlew testDebugUnitTest`,
   then `assembleDebug`) and fix whatever the compiler finds — the
   hand review is not a substitute for a build.
2. **Run the engine tests** and the app on a device/emulator; verify
   the Debug 7-tap gate, the nightly sync timing, Health Connect
   permissions, the Dexcom login verification, and the .xlsx export
   opening in Excel/Sheets.
3. **Add Archivo font files** under `app/src/main/res/font/` and wire
   them in `DesignTokens.kt` before any public build.
4. **Verify Erase-all-data** leaves meals = 0 (flagged in the v3 spec
   §14) and that onboarding appears on a fresh launch.
5. **Trademark check for the name Cadence** before any public launch
   (temporary name; collides with an existing App Store app).
6. **On-device language model** to replace the Cade stub (interface
   is ready in `services/CadeChat.kt`).
7. **Gradle wrapper jar**: `gradle/wrapper/gradle-wrapper.properties`
   is included; Android Studio downloads the distribution on first
   sync.
