package com.cadence.app.services

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

/**
 * SecureCredentialStore — Android equivalent of the iOS Keychain
 * helper in `Cadence/Services/IntervalsClient.swift` and the Dexcom
 * keychain storage in `DexcomShareClient.swift`.
 *
 * Credentials are stored in EncryptedSharedPreferences (AES-256-GCM,
 * key in the Android Keystore). They are entered by the user IN THE
 * APP (Dexcom card / Connected Apps card) and verified against the
 * service on save. Credentials are NEVER read from any secure vault
 * or credential store outside the app, NEVER bundled in code, and
 * NEVER logged. Only the last-4-characters label is ever displayed.
 */
class SecureCredentialStore(context: Context) {

    private val prefs: SharedPreferences

    init {
        val masterKey = MasterKey.Builder(context)
            .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
            .build()
        prefs = EncryptedSharedPreferences.create(
            context,
            "cadence_credentials",
            masterKey,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
        )
    }

    fun save(service: String, account: String, value: String) {
        prefs.edit().putString("$service:$account", value).apply()
    }

    fun read(service: String, account: String): String? =
        prefs.getString("$service:$account", null)

    fun delete(service: String, account: String) {
        prefs.edit().remove("$service:$account").apply()
    }

    fun has(service: String, account: String): Boolean =
        prefs.contains("$service:$account")
}
