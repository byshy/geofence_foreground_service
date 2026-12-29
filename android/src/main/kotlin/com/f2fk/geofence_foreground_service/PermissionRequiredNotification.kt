package com.f2fk.geofence_foreground_service

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import androidx.core.app.NotificationCompat

/** Tells the user why geofencing stopped, also while the app is not open. */
internal object PermissionRequiredNotification {
    fun post(context: Context) {
        val channelId = "${context.packageName}.geofence_permission_required"
        val notificationId = 500_000 + (context.packageName.hashCode() and 0x7FFF)
        val notificationManager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        notificationManager.createNotificationChannel(
            NotificationChannel(channelId, "Permission Required", NotificationManager.IMPORTANCE_HIGH)
        )

        val notification = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setContentTitle("Permission Required")
            .setContentText("Background location permission is required for geofencing.")
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()

        notificationManager.notify(notificationId, notification)
    }
}
