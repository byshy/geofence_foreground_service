package com.f2fk.geofence_foreground_service.utils

/**
 * The zones the app has added and that can still report events.
 *
 * Play services has no call that lists geofences, so this reads what the plugin recorded. An
 * expired zone stays recorded until its next event or restore removes it, so it is left out here.
 */
internal object MonitoredZones {
    fun ids(
        registeredIds: Set<String>,
        storedZones: Map<String, String>,
        registeredAtMs: (zoneId: String) -> Long?,
        nowMs: Long
    ): List<String> = (registeredIds + storedZones.keys).filterNot { id ->
        val duration = storedZones[id]?.let { ZoneCodec.decode(it).expirationDuration }
        val registeredAt = registeredAtMs(id)
        // Null or negative never expires; see ZoneRestore.
        duration != null && duration >= 0 && registeredAt != null &&
            timeLeftMs(duration, registeredAt, nowMs) <= 0
    }
}
