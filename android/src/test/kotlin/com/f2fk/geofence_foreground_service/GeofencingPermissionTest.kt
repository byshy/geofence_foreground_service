package com.f2fk.geofence_foreground_service

import org.junit.Assert.assertEquals
import org.junit.Test

class GeofencingPermissionTest {
    private fun permission(location: Boolean, background: Boolean) =
        permissionMessage(location, background)

    @Test
    fun bothPermissionsAreAlways() =
        assertEquals(PermissionMessage.ALWAYS, permission(location = true, background = true))

    @Test
    fun withoutTheBackgroundPermissionItIsWhileInUse() =
        assertEquals(PermissionMessage.WHILE_IN_USE, permission(location = true, background = false))

    @Test
    fun withoutALocationPermissionItIsDenied() =
        assertEquals(PermissionMessage.DENIED, permission(location = false, background = false))

    @Test
    fun theBackgroundPermissionAloneIsDenied() =
        assertEquals(PermissionMessage.DENIED, permission(location = false, background = true))
}
