package com.f2fk.geofence_foreground_service.utils

import android.content.Context
import com.f2fk.geofence_foreground_service.Constants

data class ServiceConfig(
    val channelId: String,
    val contentTitle: String,
    val contentText: String,
    val appIcon: Int,
    /** Opaque ARGB, or NotificationCompat.COLOR_DEFAULT (0). */
    val appIconColor: Int,
    val serviceId: Int
)

object SharedPreferenceHelper {
    private const val SHARED_PREFS_FILE_NAME = "geofence_foreground_service_plugin"
    private const val CALLBACK_DISPATCHER_HANDLE_KEY = "ps.byshy.geofence.CALLBACK_DISPATCHER_HANDLE_KEY"
    private const val SERVICE_CONFIG_KEY = "service_config"
    private const val REGISTERED_GEOFENCE_ZONE_IDS_KEY = "registered_geofence_zone_ids"
    private const val IS_IN_DEBUG_MODE_KEY = "is_in_debug_mode"
    private const val STORED_ZONES_KEY = "stored_zones"
    private const val REGISTERED_AT_KEY_PREFIX = "registered_at_"
    private const val SERVICE_ACTIVE_KEY = "service_active"
    private const val SERVICE_RESTART_REFUSED_KEY = "service_restart_refused"
    private const val LOCATION_UPDATE_MODE_KEY = "location_update_mode"
    private const val LOCATION_INTERVAL_MS_KEY = "location_interval_ms"
    private const val REMOVED_ZONE_IDS_KEY = "removed_zone_ids"
    private const val RESTORE_MARKER_KEY = "restore_marker"

    private fun Context.prefs() = getSharedPreferences(SHARED_PREFS_FILE_NAME, Context.MODE_PRIVATE)

    fun saveCallbackDispatcherHandleKey(ctx: Context, callbackHandle: Long) {
        ctx.prefs()
            .edit()
            .putLong(CALLBACK_DISPATCHER_HANDLE_KEY, callbackHandle)
            .apply()
    }

    fun getCallbackHandle(ctx: Context): Long {
        return ctx.prefs().getLong(CALLBACK_DISPATCHER_HANDLE_KEY, -1L)
    }

    fun hasCallbackHandle(ctx: Context) = ctx.prefs().contains(CALLBACK_DISPATCHER_HANDLE_KEY)

    fun saveIsInDebugMode(ctx: Context, value: Boolean) {
        ctx.prefs().edit().putBoolean(IS_IN_DEBUG_MODE_KEY, value).apply()
    }

    fun getIsInDebugMode(ctx: Context): Boolean =
        ctx.prefs().getBoolean(IS_IN_DEBUG_MODE_KEY, false)

    fun addRegisteredGeofenceZoneId(ctx: Context, zoneId: String) {
        val prefs = ctx.prefs()
        val current = prefs.getStringSet(REGISTERED_GEOFENCE_ZONE_IDS_KEY, null)?.toMutableSet() ?: mutableSetOf()
        current.add(zoneId)
        prefs.edit().putStringSet(REGISTERED_GEOFENCE_ZONE_IDS_KEY, current).apply()
    }

    fun removeRegisteredGeofenceZoneId(ctx: Context, zoneId: String) {
        val prefs = ctx.prefs()
        val current = prefs.getStringSet(REGISTERED_GEOFENCE_ZONE_IDS_KEY, null)?.toMutableSet() ?: mutableSetOf()
        current.remove(zoneId)
        prefs.edit().putStringSet(REGISTERED_GEOFENCE_ZONE_IDS_KEY, current).apply()
    }

    fun getRegisteredGeofenceZoneIds(ctx: Context): Set<String> =
        ctx.prefs().getStringSet(REGISTERED_GEOFENCE_ZONE_IDS_KEY, null) ?: emptySet()

    fun clearRegisteredGeofenceZoneIds(ctx: Context) {
        ctx.prefs().edit().remove(REGISTERED_GEOFENCE_ZONE_IDS_KEY).apply()
    }

    // ---- Persisted zones (re-registered after reboot / app update) -------------------------

    @Synchronized
    fun saveStoredZone(ctx: Context, zoneId: String, zoneJson: String, registeredAtMs: Long?) {
        val prefs = ctx.prefs()
        val zones = org.json.JSONObject(prefs.getString(STORED_ZONES_KEY, null) ?: "{}")
        zones.put(zoneId, zoneJson)
        val editor = prefs.edit().putString(STORED_ZONES_KEY, zones.toString())
        val key = REGISTERED_AT_KEY_PREFIX + zoneId
        if (registeredAtMs == null) editor.remove(key) else editor.putLong(key, registeredAtMs)
        editor.apply()
    }

    fun getZoneRegisteredAt(ctx: Context, zoneId: String): Long? {
        val prefs = ctx.prefs()
        val key = REGISTERED_AT_KEY_PREFIX + zoneId
        return if (prefs.contains(key)) prefs.getLong(key, 0) else null
    }

    fun saveZoneRegisteredAt(ctx: Context, zoneId: String, registeredAtMs: Long) {
        ctx.prefs().edit().putLong(REGISTERED_AT_KEY_PREFIX + zoneId, registeredAtMs).apply()
    }

    @Synchronized
    fun removeStoredZone(ctx: Context, zoneId: String) {
        val prefs = ctx.prefs()
        val zones = org.json.JSONObject(prefs.getString(STORED_ZONES_KEY, null) ?: "{}")
        zones.remove(zoneId)
        prefs.edit()
            .putString(STORED_ZONES_KEY, zones.toString())
            .putStringSet(REMOVED_ZONE_IDS_KEY, getRemovedZoneIds(ctx) + zoneId)
            .remove(REGISTERED_AT_KEY_PREFIX + zoneId)
            .apply()
    }

    @Synchronized
    fun clearStoredZones(ctx: Context) {
        val prefs = ctx.prefs()
        val editor = prefs.edit()
            .remove(STORED_ZONES_KEY)
            .putStringSet(
                REMOVED_ZONE_IDS_KEY,
                getRemovedZoneIds(ctx) + getStoredZones(ctx).keys + getRegisteredGeofenceZoneIds(ctx)
            )
        prefs.all.keys
            .filter { it.startsWith(REGISTERED_AT_KEY_PREFIX) }
            .forEach { editor.remove(it) }
        editor.apply()
    }

    /**
     * Ids removed through the plugin and not added again. Play services can still deliver a
     * transition for a geofence shortly after removing it; such a transition is dropped.
     */
    fun getRemovedZoneIds(ctx: Context): Set<String> =
        ctx.prefs().getStringSet(REMOVED_ZONE_IDS_KEY, null)?.toSet() ?: emptySet()

    /** Called before a zone is registered, so its events are delivered again. */
    @Synchronized
    fun forgetRemovedZoneId(ctx: Context, zoneId: String) {
        val removed = getRemovedZoneIds(ctx)
        if (zoneId in removed) {
            ctx.prefs().edit().putStringSet(REMOVED_ZONE_IDS_KEY, removed - zoneId).apply()
        }
    }

    fun getRestoreMarker(ctx: Context): String? = ctx.prefs().getString(RESTORE_MARKER_KEY, null)

    /**
     * Atomically reads the restore marker and, if [change] returns a new value, stores it.
     * Returns what [change] returns as its second value.
     */
    @Synchronized
    fun swapRestoreMarker(ctx: Context, change: (String?) -> Pair<String?, Boolean>): Boolean {
        val prefs = ctx.prefs()
        val (newValue, result) = change(prefs.getString(RESTORE_MARKER_KEY, null))
        if (newValue != null) prefs.edit().putString(RESTORE_MARKER_KEY, newValue).commit()
        return result
    }

    /** Zone id -> zone JSON for every zone registered through this plugin. */
    fun getStoredZones(ctx: Context): Map<String, String> {
        val raw = ctx.prefs().getString(STORED_ZONES_KEY, null) ?: return emptyMap()
        val zones = org.json.JSONObject(raw)
        val result = mutableMapOf<String, String>()
        val keys = zones.keys()
        while (keys.hasNext()) {
            val id = keys.next()
            result[id] = zones.getString(id)
        }
        return result
    }

    // ---- Whether the user asked for the service to be running -------------------------------

    fun setServiceActive(ctx: Context, active: Boolean) {
        ctx.prefs().edit()
            .putBoolean(SERVICE_ACTIVE_KEY, active)
            .remove(SERVICE_RESTART_REFUSED_KEY)
            .apply()
    }

    /** Android refused to start the service again from the background. Until it runs or is stopped. */
    fun setServiceRestartRefused(ctx: Context) {
        ctx.prefs().edit().putBoolean(SERVICE_RESTART_REFUSED_KEY, true).apply()
    }

    fun isServiceRestartRefused(ctx: Context): Boolean =
        ctx.prefs().getBoolean(SERVICE_RESTART_REFUSED_KEY, false)

    fun saveLocationUpdateMode(ctx: Context, mode: String) {
        ctx.prefs().edit().putString(LOCATION_UPDATE_MODE_KEY, mode).apply()
    }

    /** One of `highAccuracy` (the default), `balanced` or `off`. */
    fun getLocationUpdateMode(ctx: Context): String =
        ctx.prefs().getString(LOCATION_UPDATE_MODE_KEY, null) ?: "highAccuracy"

    /** Kept, because the system can restart the service without the app. Null is the default. */
    fun saveLocationIntervalMs(ctx: Context, intervalMs: Long?) {
        val editor = ctx.prefs().edit()
        if (intervalMs == null) editor.remove(LOCATION_INTERVAL_MS_KEY)
        else editor.putLong(LOCATION_INTERVAL_MS_KEY, intervalMs)
        editor.apply()
    }

    fun getLocationIntervalMs(ctx: Context): Long? {
        val prefs = ctx.prefs()
        return if (prefs.contains(LOCATION_INTERVAL_MS_KEY)) prefs.getLong(LOCATION_INTERVAL_MS_KEY, 0) else null
    }

    fun isServiceActive(ctx: Context): Boolean = ctx.prefs().getBoolean(SERVICE_ACTIVE_KEY, false)

    fun saveServiceConfig(context: Context, config: ServiceConfig) {
        val prefs = context.getSharedPreferences(Constants.sharedPrefs, Context.MODE_PRIVATE)
        prefs.edit().apply {
            putString("${SERVICE_CONFIG_KEY}_channelId", config.channelId)
            putString("${SERVICE_CONFIG_KEY}_contentTitle", config.contentTitle)
            putString("${SERVICE_CONFIG_KEY}_contentText", config.contentText)
            putInt("${SERVICE_CONFIG_KEY}_appIcon", config.appIcon)
            putInt("${SERVICE_CONFIG_KEY}_appIconColor", config.appIconColor)
            putInt("${SERVICE_CONFIG_KEY}_serviceId", config.serviceId)
            apply()
        }
    }

    fun getServiceConfig(context: Context): ServiceConfig? {
        val prefs = context.getSharedPreferences(Constants.sharedPrefs, Context.MODE_PRIVATE)
        val channelId = prefs.getString("${SERVICE_CONFIG_KEY}_channelId", null)
        val contentTitle = prefs.getString("${SERVICE_CONFIG_KEY}_contentTitle", null)
        val contentText = prefs.getString("${SERVICE_CONFIG_KEY}_contentText", null)
        val appIcon = prefs.getInt("${SERVICE_CONFIG_KEY}_appIcon", 0)
        val appIconColor = prefs.getInt("${SERVICE_CONFIG_KEY}_appIconColor", 0)
        val serviceId = prefs.getInt("${SERVICE_CONFIG_KEY}_serviceId", 525600)

        return if (channelId != null && contentTitle != null && contentText != null) {
            ServiceConfig(channelId, contentTitle, contentText, appIcon, appIconColor, serviceId)
        } else {
            null
        }
    }
}
