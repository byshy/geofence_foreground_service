package com.f2fk.geofence_foreground_service.utils

import com.f2fk.geofence_foreground_service.LocationUpdateModeMessage
import com.f2fk.geofence_foreground_service.NotificationIconMessage
import com.f2fk.geofence_foreground_service.ZoneMessage
import com.f2fk.geofence_foreground_service.models.NotificationIconData
import com.f2fk.geofence_foreground_service.models.Zone
import com.google.android.gms.maps.model.LatLng

/**
 * Builds the same [Zone] that [Zone.fromJson] built from the map the Dart side sent before pigeon,
 * so registration and the persisted JSON do not change.
 */
fun ZoneMessage.toZone(): Zone = Zone(
    id,
    radius.toFloat(),
    ArrayList(coordinates.map { LatLng(it.latitude, it.longitude) }),
    notificationResponsivenessMs?.toInt(),
    // The event triggers are passed as a bitwise-OR operation value.
    triggers.fold(0) { acc, trigger -> acc or trigger.toInt() },
    expirationDurationMs,
    dwellLoiteringDelayMs?.toInt(),
    initialTrigger.toInt(),
    polygonMarginMeters,
    repeatInitialTrigger,
)

fun NotificationIconMessage.toNotificationIconData() =
    NotificationIconData(resType, resPrefix, name, backgroundColorRgb?.let(::parseRgb))

/** Reads "red,green,blue", each 0 to 255, as an opaque ARGB color. Null if it is anything else. */
private fun parseRgb(rgb: String): Int? {
    val parts = rgb.split(",").map { it.toIntOrNull()?.takeIf { part -> part in 0..255 } ?: return null }
    if (parts.size != 3) return null
    return parts.fold(0xFF) { color, part -> (color shl 8) or part }
}

/** The name stored in SharedPreferences, as `LocationUpdateMode.wireName` on the Dart side. */
val LocationUpdateModeMessage.wireName: String
    get() = when (this) {
        LocationUpdateModeMessage.HIGH_ACCURACY -> "highAccuracy"
        LocationUpdateModeMessage.BALANCED -> "balanced"
        LocationUpdateModeMessage.OFF -> "off"
    }
