package com.f2fk.geofence_foreground_service.utils

import com.f2fk.geofence_foreground_service.models.Zone
import org.junit.Assert.assertEquals
import org.junit.Test

class MonitoredZonesTest {
    private fun stored(id: String, expirationDuration: Long?) =
        id to ZoneCodec.encode(Zone(id, 100f, arrayListOf(), null, 1, expirationDuration, null, null))

    private fun ids(
        registered: Set<String> = emptySet(),
        stored: Map<String, String> = emptyMap(),
        registeredAt: Long? = 1_000,
        now: Long = 500_000
    ) = MonitoredZones.ids(registered, stored, { registeredAt }, now).toSet()

    @Test
    fun noZones() {
        assertEquals(emptySet<String>(), ids())
    }

    @Test
    fun aZoneKnownInBothPlacesIsListedOnce() {
        val list = MonitoredZones.ids(setOf("a"), mapOf(stored("a", null), stored("b", null)), { 1 }, 2)
        assertEquals(listOf("a", "b"), list.sorted())
    }

    @Test
    fun anExpiredZoneIsLeftOut() {
        val zones = mapOf(stored("old", 60_000), stored("valid", 600_000), stored("forever", -1))
        assertEquals(setOf("valid", "forever"), ids(zones.keys, zones))
    }

    @Test
    fun aZoneWithoutARegistrationTimeIsKept() {
        val zones = mapOf(stored("legacy", 60_000))
        assertEquals(setOf("legacy"), ids(zones.keys, zones, registeredAt = null))
    }
}
