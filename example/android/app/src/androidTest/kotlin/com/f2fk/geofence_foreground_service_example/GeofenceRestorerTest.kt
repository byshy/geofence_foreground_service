package com.f2fk.geofence_foreground_service_example

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.location.LocationManager
import android.os.Build
import android.os.ParcelFileDescriptor
import androidx.core.location.LocationManagerCompat
import androidx.test.platform.app.InstrumentationRegistry
import com.f2fk.geofence_foreground_service.GeofenceForegroundService
import com.f2fk.geofence_foreground_service.GeofenceRegistrar
import com.f2fk.geofence_foreground_service.GeofenceRestorer
import com.f2fk.geofence_foreground_service.isServiceRunning
import com.f2fk.geofence_foreground_service.models.Zone
import com.f2fk.geofence_foreground_service.utils.RestoreMarker
import com.f2fk.geofence_foreground_service.utils.ServiceConfig
import com.f2fk.geofence_foreground_service.utils.SharedPreferenceHelper
import com.google.android.gms.location.LocationServices
import com.google.android.gms.maps.model.LatLng
import com.google.android.gms.tasks.Tasks
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test

/**
 * Runs [GeofenceRestorer] against the real Play services geofencing client, so it needs a device
 * or emulator with Google Play services. Permissions are granted and location is switched on by
 * the test itself.
 */
class GeofenceRestorerTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context: Context
        get() = instrumentation.targetContext
    private val prefs: SharedPreferences
        get() = context.getSharedPreferences("geofence_foreground_service_plugin", Context.MODE_PRIVATE)

    @Before
    fun setUp() {
        instrumentation.grantLocationPermissions()
        setLocationEnabled(true)

        prefs.edit().clear().commit()
        SharedPreferenceHelper.saveCallbackDispatcherHandleKey(context, 1L)
    }

    @After
    fun tearDown() {
        GeofenceRegistrar.failRegistrationForTesting = null
        context.stopService(Intent(context, GeofenceForegroundService::class.java))
        assertTrue("the service did not stop", waitUntil { !serviceRuns() })
        if (!isLocationEnabled()) {
            setLocationEnabled(true)
            // Old Play services still refuse zones for a moment (seen in 20.18).
            Thread.sleep(3_000)
        }
        Tasks.await(
            LocationServices.getGeofencingClient(context).removeGeofences(listOf(ZONE_ID)),
            10, TimeUnit.SECONDS
        )
        prefs.edit().clear().commit()
    }

    @Test
    fun registeringRecordsTheRegistrationTime() {
        val before = System.currentTimeMillis()
        register(HOUR_MS)
        assertTrue(registeredAt() in before..System.currentTimeMillis())
    }

    @Test
    fun anExpiredZoneIsRemovedInsteadOfRestored() {
        register(2_000)
        Thread.sleep(3_500)

        restore()

        assertFalse(isStored())
        assertFalse(ZONE_ID in SharedPreferenceHelper.getRegisteredGeofenceZoneIds(context))
        assertFalse(prefs.contains(REGISTERED_AT_KEY))
    }

    @Test
    fun aPartlyElapsedZoneKeepsItsOriginalRegistrationTime() {
        register(HOUR_MS)
        val original = System.currentTimeMillis() - HOUR_MS / 2
        prefs.edit().putLong(REGISTERED_AT_KEY, original).commit()

        restore()

        assertTrue(isStored())
        assertEquals(original, registeredAt())
    }

    @Test
    fun aZoneThatNeverExpiresIsRestoredHoweverOldItIs() {
        register(null)
        prefs.edit().putLong(REGISTERED_AT_KEY, 1L).commit()

        restore()

        assertTrue(isStored())
        assertEquals(1L, registeredAt())
    }

    @Test
    fun aZoneStoredWithoutARegistrationTimeStartsItsClockAtTheFirstRestore() {
        register(HOUR_MS)
        prefs.edit().remove(REGISTERED_AT_KEY).commit()

        val before = System.currentTimeMillis()
        restore()
        val stamped = registeredAt()
        assertTrue(isStored())
        assertTrue(stamped in before..System.currentTimeMillis())

        restore()
        assertEquals("a second restore must not restart the clock", stamped, registeredAt())
    }

    @Test
    fun aZoneAddedWithLocationOnNeedsNoRestore() {
        register(null)
        assertNotEquals(RestoreMarker.RESTORE_NEEDED, marker())
    }

    @Test
    fun aZoneAddedWithLocationOffIsRestoredOnceItIsOn() {
        registerWithLocationOff()
        val original = registeredAt()

        setLocationEnabled(true)

        assertTrue("not restored", waitUntil { marker() == RestoreMarker.current(context) })
        assertTrue(isStored())
        assertEquals(original, registeredAt())
    }

    @Test
    fun startingThePluginWhileLocationIsStillOffKeepsTheRestorePending() {
        registerWithLocationOff()

        instrumentation.runOnMainSync { GeofenceRestorer.restoreIfMissed(context) }
        Thread.sleep(3_000)
        assertEquals(RestoreMarker.RESTORE_NEEDED, marker())

        setLocationEnabled(true)
        assertTrue("not restored", waitUntil { marker() == RestoreMarker.current(context) })
        assertTrue(isStored())
    }

    @Test
    fun locationThatIsOnOnlyBrieflyDoesNotLoseTheRestore() {
        registerWithLocationOff()

        setLocationEnabled(true)
        Thread.sleep(500)
        setLocationEnabled(false)
        Thread.sleep(4_000)
        assertEquals(RestoreMarker.RESTORE_NEEDED, marker())

        setLocationEnabled(true)
        assertTrue("not restored", waitUntil { marker() == RestoreMarker.current(context) })
        assertTrue(isStored())
    }

    @Test
    fun aZoneRemovedWhileLocationIsOffStaysRemoved() {
        registerWithLocationOff()
        SharedPreferenceHelper.removeRegisteredGeofenceZoneId(context, ZONE_ID)
        SharedPreferenceHelper.removeStoredZone(context, ZONE_ID)

        setLocationEnabled(true)

        assertTrue("not claimed", waitUntil { marker() == RestoreMarker.current(context) })
        Thread.sleep(1_000)
        assertFalse(isStored())
    }

    @Test
    fun aZoneThatExpiredWhileLocationWasOffIsRemoved() {
        registerWithLocationOff(expirationDuration = 1_000)
        Thread.sleep(1_500)

        setLocationEnabled(true)

        assertTrue("still stored", waitUntil { !isStored() })
    }

    @Test
    fun aFailedRestoreIsTriedAgainWhenThePluginNextStarts() {
        register(null)
        val original = registeredAt()

        GeofenceRegistrar.failRegistrationForTesting = { true }
        restore()
        assertEquals(RestoreMarker.RESTORE_NEEDED, marker())
        assertTrue("the zone was forgotten", isStored())

        // Still failing: it stays pending.
        instrumentation.runOnMainSync { GeofenceRestorer.restoreIfMissed(context) }
        assertTrue(waitUntil { marker() == RestoreMarker.RESTORE_NEEDED })

        GeofenceRegistrar.failRegistrationForTesting = null
        instrumentation.runOnMainSync { GeofenceRestorer.restoreIfMissed(context) }
        Thread.sleep(3_000)
        assertEquals(RestoreMarker.current(context), marker())
        assertTrue(isStored())
        assertEquals(original, registeredAt())
    }

    @Test
    fun aSuccessfulRestoreIsNotRepeated() {
        register(null)
        instrumentation.runOnMainSync {
            GeofenceRestorer.restoreAfter(context, waitMs = 0, restoreIfUnknown = true) {}
        }
        Thread.sleep(3_000)
        assertEquals(RestoreMarker.current(context), marker())
        assertFalse(RestoreMarker.isRestorePending(context))
    }

    @Test
    fun aRefusedServiceRestartIsRetriedWhenTheAppIsOpened() {
        storeServiceThatShouldRun()
        SharedPreferenceHelper.setServiceRestartRefused(context)

        instrumentation.runOnMainSync { GeofenceRestorer.retryRefusedServiceRestart(context) }

        assertTrue("not started", waitUntil { serviceRuns() })
        assertTrue("still marked as refused", waitUntil {
            !SharedPreferenceHelper.isServiceRestartRefused(context)
        })
    }

    @Test
    fun openingTheAppStartsNoServiceThatWasNotRefused() {
        storeServiceThatShouldRun()

        instrumentation.runOnMainSync { GeofenceRestorer.retryRefusedServiceRestart(context) }

        Thread.sleep(2_000)
        assertFalse(serviceRuns())
    }

    @Test
    fun openingTheAppStartsNoServiceThatWasStoppedAfterTheRefusal() {
        storeServiceThatShouldRun()
        SharedPreferenceHelper.setServiceRestartRefused(context)
        SharedPreferenceHelper.setServiceActive(context, false)

        instrumentation.runOnMainSync { GeofenceRestorer.retryRefusedServiceRestart(context) }

        Thread.sleep(2_000)
        assertFalse(serviceRuns())
    }

    private fun storeServiceThatShouldRun() {
        val channel = NotificationChannel("restorer-test", "Test", NotificationManager.IMPORTANCE_LOW)
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        SharedPreferenceHelper.saveServiceConfig(
            context,
            ServiceConfig(
                channelId = "restorer-test",
                contentTitle = "Restorer test",
                contentText = "Running",
                appIcon = android.R.drawable.ic_dialog_info,
                appIconColor = 0,
                serviceId = 4711
            )
        )
        SharedPreferenceHelper.setServiceActive(context, true)
    }

    private fun serviceRuns() = context.isServiceRunning(GeofenceForegroundService::class.java)

    private fun registerWithLocationOff(expirationDuration: Long? = null) {
        setLocationEnabled(false)
        val failure = tryRegister(expirationDuration)
        // Old Play services refuse the zone, and the app is told (seen in 20.18).
        assumeTrue("refused: $failure", failure == null)
        assertEquals(RestoreMarker.RESTORE_NEEDED, marker())
    }

    private fun setLocationEnabled(enabled: Boolean) {
        // "cmd location" does not exist before Android 10.
        val command = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            "cmd location set-location-enabled $enabled"
        } else {
            "settings put secure location_mode ${if (enabled) 3 else 0}"
        }
        ParcelFileDescriptor.AutoCloseInputStream(
            instrumentation.uiAutomation.executeShellCommand(command)
        ).use { it.readBytes() }
        assertTrue(waitUntil { isLocationEnabled() == enabled })
    }

    private fun isLocationEnabled() = LocationManagerCompat.isLocationEnabled(
        context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
    )

    private fun waitUntil(condition: () -> Boolean): Boolean {
        val deadline = System.currentTimeMillis() + 15_000
        while (System.currentTimeMillis() < deadline) {
            if (condition()) return true
            Thread.sleep(200)
        }
        return false
    }

    private fun register(expirationDuration: Long?) = assertEquals(null, tryRegister(expirationDuration))

    private fun tryRegister(expirationDuration: Long?): String? {
        val zone = Zone(
            ZONE_ID, 200f, arrayListOf(LatLng(37.422, -122.084)), null, 3,
            expirationDuration, null, 0
        )
        val done = CountDownLatch(1)
        var failure: String? = null
        instrumentation.runOnMainSync {
            GeofenceRegistrar.register(context, zone) { success, code, message, _ ->
                if (!success) failure = "$code: $message"
                done.countDown()
            }
        }
        assertTrue("registration did not complete", done.await(15, TimeUnit.SECONDS))
        return failure
    }

    private fun restore() {
        val done = CountDownLatch(1)
        val startedAt = System.currentTimeMillis()
        instrumentation.runOnMainSync { GeofenceRestorer.restore(context) { done.countDown() } }
        assertTrue("restore did not complete", done.await(15, TimeUnit.SECONDS))
        // The restorer also completes on its 8s timeout; that would prove nothing.
        assertTrue("restore timed out", System.currentTimeMillis() - startedAt < 7_500)
    }

    private fun isStored() = ZONE_ID in SharedPreferenceHelper.getStoredZones(context)

    private fun marker() = SharedPreferenceHelper.getRestoreMarker(context)

    private fun registeredAt() = prefs.getLong(REGISTERED_AT_KEY, -1L)

    private companion object {
        const val ZONE_ID = "restorer-test-zone"
        const val REGISTERED_AT_KEY = "registered_at_$ZONE_ID"
        const val HOUR_MS = 3_600_000L
    }
}
