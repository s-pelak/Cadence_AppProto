// CadenceApp.swift
//
// App entry point. Builds the SwiftData ModelContainer over the model types
// owned by the model builder, creates the AppStore, and shows onboarding
// until setup is complete — the app opens EMPTY, with no seeded data and
// no demo user.
//
// NOTE FOR THE COORDINATOR: the model types listed in the schema must each
// provide a no-argument initialiser (all stored properties defaulted) for
// `AthleteProfile()` / `AppSettings()` in AppStore to compile. If a model
// type gains a required property, add a default or update those call sites.

import SwiftUI
import SwiftData

@main
struct CadenceApp: App {
    let container: ModelContainer

    @StateObject private var store: AppStore

    init() {
        do {
            container = try ModelContainer(
                for: AdaptationRecord.self,
                     AlcoholLog.self,
                     AppSettings.self,
                     AthleteProfile.self,
                     BadgeDefinition.self,
                     EquipmentItem.self,
                     ExerciseDefinition.self,
                     ExerciseProgression.self,
                     FTPTest.self,
                     FuelingEntry.self,
                     GlucoseReading.self,
                     Meal.self,
                     PlannedSession.self,
                     PowerCurvePoint.self,
                     RaceEvent.self,
                     ReadinessCheck.self,
                     Ride.self,
                     SessionExercise.self,
                     SetEntry.self,
                     SleepLog.self,
                     StrengthSession.self,
                     SupplementItem.self,
                     SupplementLog.self,
                     TrainingPlanSettings.self,
                     WeeklyPlan.self,
                     WeighIn.self
            )
        } catch {
            fatalError("Could not create the Cadence data store: \(error)")
        }
        let appStore = AppStore(modelContext: container.mainContext)
        _store = StateObject(wrappedValue: appStore)
        // Nightly sync (~12:05am local time) + the watch bridge. The nightly
        // task is best-effort — the system may defer or skip it; the
        // morning sync on open is the reliable one (see NightlySync).
        NightlySync.registerTask()
        NightlySync.scheduleNext()
        appStore.watchBridge.activate()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if store.onboardingCompleted {
                    ContentView()
                } else {
                    OnboardingView()
                }
            }
            .environmentObject(store)
            .modelContainer(container)
            .onAppear {
                // Morning sync: same legs as the nightly run, on open.
                Task {
                    await NightlySync.runMorning()
                }
            }
        }
    }
}
