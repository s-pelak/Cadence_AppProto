package com.cadence.app

import android.app.Application
import com.cadence.app.data.CadenceRepository
import com.cadence.app.data.UserPreferences
import com.cadence.app.services.CadeLanguageModel
import com.cadence.app.services.DexcomShareClient
import com.cadence.app.services.HealthConnectManager
import com.cadence.app.services.IntervalsClient
import com.cadence.app.services.NightlySync
import com.cadence.app.services.NightlySyncWorker
import com.cadence.app.services.OnDeviceCadeStub
import com.cadence.app.services.SecureCredentialStore

/**
 * CadenceApplication — wires the app's services together.
 *
 * No cloud dependency, no server. The coaching engine is deterministic
 * math in `engine/`; the only network calls are the user's own
 * intervals.icu and Dexcom Share pulls, with credentials the user
 * entered in the app.
 */
class CadenceApplication : Application() {

    lateinit var repository: CadenceRepository
        private set
    lateinit var preferences: UserPreferences
        private set
    lateinit var credentialStore: SecureCredentialStore
        private set
    lateinit var intervalsClient: IntervalsClient
        private set
    lateinit var dexcomClient: DexcomShareClient
        private set
    lateinit var healthConnect: HealthConnectManager
        private set
    lateinit var nightlySync: NightlySync
        private set

    /** The language model behind Cade's chat. STUB — see CadeChat.kt. */
    val cadeLanguageModel: CadeLanguageModel = OnDeviceCadeStub()

    override fun onCreate() {
        super.onCreate()
        credentialStore = SecureCredentialStore(this)
        repository = CadenceRepository(this)
        preferences = UserPreferences(this)
        intervalsClient = IntervalsClient(credentialStore)
        dexcomClient = DexcomShareClient(credentialStore)
        healthConnect = HealthConnectManager(this)
        nightlySync = NightlySync(
            repository, intervalsClient, dexcomClient, healthConnect,
            pushService = IntervalsPushService(credentialStore),
            autoPushEnabled = { preferences.isAutoPushIntervalsEnabled() },
            ftpWatts = { preferences.ftpWatts() }
        )
        NightlySyncWorker.schedule(this)
    }
}
