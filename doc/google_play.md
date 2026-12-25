# Google Play and the location permissions

The plugin's manifest adds the background location permission and the location foreground service
permission to your app. Google Play reviews both.

## What Google Play asks for

- A **declaration** in the Play Console, and it may ask for a **video**, for
  [background location](https://support.google.com/googleplay/android-developer/answer/9799150).
- A declaration for the
  [location foreground service](https://support.google.com/googleplay/android-developer/answer/13392821).
  Geofencing is one of the use cases it lists.
- A **disclosure inside the app** before the background location dialog, and a privacy policy.

These rules change, so read the linked pages before you submit.

## Leaving the permissions out

If one of your builds does not use geofencing, for example one flavor or an urgent release, remove the
plugin's entries from it. You can keep the dependency and your code.

Put this in the manifest of that build, such as `android/app/src/<flavor>/AndroidManifest.xml`, or in
`src/main` for every build:

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools">
    <uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION" tools:node="remove" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION" tools:node="remove" />
    <!-- Keep these two if the app uses the location for something else. -->
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" tools:node="remove" />
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" tools:node="remove" />

    <application>
        <service
            android:name="com.f2fk.geofence_foreground_service.GeofenceForegroundService"
            tools:node="remove" />
        <receiver
            android:name="com.f2fk.geofence_foreground_service.GeofenceBootReceiver"
            tools:node="remove" />
    </application>
</manifest>
```

This removes the permissions whichever package declares them, so check that no other plugin needs
them. Do not call `startGeofencingService` or add zones in such a build: geofencing cannot work in it.
