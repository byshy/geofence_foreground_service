package com.f2fk.geofence_foreground_service

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.LocationManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import java.util.concurrent.CopyOnWriteArraySet

/**
 * Tells the Dart code of one Flutter engine about everything that can change the status. It can
 * send the same status twice; Dart leaves repeats out.
 */
class GeofencingStatusReporter(private val context: Context, messenger: BinaryMessenger) {
    private val dart = GeofenceStatusFlutterApi(messenger)

    private val locationReceiver = object : BroadcastReceiver() {
        override fun onReceive(receiverContext: Context, intent: Intent?) = report()
    }

    fun start() {
        reporters.add(this)
        ContextCompat.registerReceiver(
            context,
            locationReceiver,
            IntentFilter(LocationManager.MODE_CHANGED_ACTION),
            ContextCompat.RECEIVER_NOT_EXPORTED
        )
    }

    fun stop() {
        if (reporters.remove(this)) context.unregisterReceiver(locationReceiver)
    }

    private fun report() {
        try {
            // Fails if the Dart code does not listen, which is fine.
            dart.onStatusChanged(read(context)) {}
        } catch (e: Exception) {
            Log.w("GeofenceService", "Could not report the geofencing status", e)
        }
    }

    companion object {
        private val reporters = CopyOnWriteArraySet<GeofencingStatusReporter>()
        private val mainHandler = Handler(Looper.getMainLooper())

        /** To call when something that [read] looks at may have changed. */
        fun statusMayHaveChanged() {
            // Posted, so that the caller is done with the change by then.
            mainHandler.post { reporters.forEach { it.report() } }
        }

        fun read(context: Context): StatusMessage {
            fun granted(permission: String) =
                ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED

            val precise = granted(Manifest.permission.ACCESS_FINE_LOCATION)
            return StatusMessage(
                permission = permissionMessage(
                    location = precise || granted(Manifest.permission.ACCESS_COARSE_LOCATION),
                    // Before Android 10 there is no such permission: the location one includes it.
                    background = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
                        granted(Manifest.permission.ACCESS_BACKGROUND_LOCATION)
                ),
                isPreciseLocationAllowed = precise,
                isLocationTurnedOn = GeofenceRestorer.isLocationOn(context),
                isServiceRunning = isServiceRunning(context)
            )
        }

        /**
         * One that is only waiting for handlers is stopped as far as the app is concerned. It has
         * to call start again to keep it.
         */
        fun isServiceRunning(context: Context): Boolean =
            context.isServiceRunning(GeofenceForegroundService::class.java) &&
                !GeofenceForegroundService.isStopping
    }
}

internal fun permissionMessage(location: Boolean, background: Boolean): PermissionMessage = when {
    !location -> PermissionMessage.DENIED
    !background -> PermissionMessage.WHILE_IN_USE
    else -> PermissionMessage.ALWAYS
}
