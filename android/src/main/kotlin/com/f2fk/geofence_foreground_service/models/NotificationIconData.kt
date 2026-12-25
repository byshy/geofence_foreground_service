package com.f2fk.geofence_foreground_service.models

import java.io.Serializable

class NotificationIconData(
    val resType: String,
    val resPrefix: String,
    val name: String,
    /** Opaque ARGB, or null for the default color. */
    val backgroundColor: Int?
) : Serializable