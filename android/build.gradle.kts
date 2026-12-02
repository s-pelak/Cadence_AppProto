// Top-level build file for the Cadence Android app.
//
// Standard Android Studio project: Kotlin + Jetpack Compose, minSdk 26
// (Health Connect needs API 26+ via the Jetpack client; on-device
// Health Connect itself needs Android 14+ or the Play Store Health
// Connect app). No Android SDK exists on the Linux build VM used to
// author this tree, so this project has NOT been compiled there — see
// android/README.md. Open in Android Studio to build.

plugins {
    id("com.android.application") version "8.5.2" apply false
    id("org.jetbrains.kotlin.android") version "2.0.20" apply false
    id("com.google.devtools.ksp") version "2.0.20-1.0.24" apply false
}
