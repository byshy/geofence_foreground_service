package com.f2fk.geofence_foreground_service_example

import android.Manifest
import android.app.Instrumentation
import android.os.Build
import android.os.ParcelFileDescriptor

/** Grants the location permissions that exist on this Android version. */
fun Instrumentation.grantLocationPermissions() {
    val permissions = mutableListOf(
        Manifest.permission.ACCESS_FINE_LOCATION,
        Manifest.permission.ACCESS_COARSE_LOCATION,
    )
    // Before Android 10 the other two include it, and granting it fails.
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
        permissions += Manifest.permission.ACCESS_BACKGROUND_LOCATION
    }
    // Through the shell, because UiAutomation.grantRuntimePermission needs Android 9.
    permissions.forEach {
        ParcelFileDescriptor.AutoCloseInputStream(
            uiAutomation.executeShellCommand("pm grant ${targetContext.packageName} $it")
        ).use { output -> output.readBytes() }
    }
}
