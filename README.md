# geofence_foreground_service

[![CI](https://github.com/byshy/geofence_foreground_service/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/byshy/geofence_foreground_service/actions/workflows/ci.yml)
![Flutter Version](https://img.shields.io/badge/flutter-%3E%3D3.44.0-blue.svg)
![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg)
![Platform](https://img.shields.io/badge/platform-android-lightgrey.svg)
![Platform](https://img.shields.io/badge/platform-ios-lightgrey.svg)

Background geofencing for Flutter on Android and iOS. Get a Dart callback when the device enters or
leaves an area, also when your app is in the background or was terminated.

It uses the OS geofencing APIs: Google Play services
[Geofence](https://developer.android.com/training/location/geofencing) with a foreground service and
[WorkManager](https://developer.android.com/topic/libraries/architecture/workmanager) on Android, and
[CLLocationManager](https://developer.apple.com/documentation/corelocation/cllocationmanager) region
monitoring on iOS.

Android|iOS
--|--
![Android Demo](https://raw.githubusercontent.com/byshy/geofence_foreground_service/main/assets/gifs/Geofencing_Android.gif)|![iOS Demo](https://raw.githubusercontent.com/byshy/geofence_foreground_service/main/assets/gifs/Geofencing_iOS.gif)

## Quick start

```dart
import 'package:geofence_foreground_service/geofencing.dart';

// Top level, because it runs in a background isolate.
@pragma('vm:entry-point')
void callbackDispatcher() {
  GeofenceForegroundService().handleEvents(
    onEvent: (event) async {
      print('${event.zoneId}: ${event.type.name}'); // "office: enter"
      return true;
    },
  );
}

// Request the location, background location and notification permissions first.
Future<bool> startGeofencing() async {
  final service = GeofenceForegroundService();
  final started = await service.startGeofencingService(
    notificationChannelId: 'geofencing',
    contentTitle: 'Geofencing is on',
    contentText: 'You will be notified when you arrive or leave',
    callbackDispatcher: callbackDispatcher,
  );
  if (!started) return false;

  return service.addGeofenceZone(
    zone: Zone(
      id: 'office',
      radius: 150, // meters
      coordinates: [LatLng.degree(51.509865, -0.118092)],
    ),
  );
}
```

See [Setup](#setup) for the platform configuration.

## Features

- **Works in the foreground, in the background and when the app was terminated**
- **Circles and polygons.** A polygon is monitored as the **smallest circle that covers it**, plus an
  optional `polygonMarginMeters`, so near its edge a device can be reported inside while it is just
  outside (see [Behaviour worth knowing](#behaviour-worth-knowing))
- **Enter and exit events, and dwell on Android**
- **Survives restarts.** Zones keep working after a reboot or an app update
- **Starting state.** Learn right away whether the device is
  [inside or outside](#knowing-the-starting-state) a new zone
- **Event location** with its [accuracy and time](#getting-the-location-of-an-event)
- **Change zones from the background handler**, to
  [watch more places than the OS limit](#changing-zones-from-the-background-handler)
- **Add several zones at once**, [rolled back](#adding-several-zones-at-once) if one of them fails
- **No `AndroidManifest.xml` changes.** The plugin declares its service, receiver and permissions
- **Configurable battery use** with [three location modes](#reducing-battery-use-android)
- **Customizable notification** (title, text and icon) for the foreground service Android requires

A [device test suite](https://github.com/byshy/geofence_foreground_service/blob/main/example/integration_test/device_test.dart)
checks real geofence transitions on Android and iOS.
[Further scenarios](https://github.com/byshy/geofence_foreground_service/blob/main/example/integration_test/restart_scenario.dart)
cover the app being terminated on both platforms, and reboots and app updates on Android.

## When to use this plugin

It fits when your app has to react to arriving at or leaving a place while it is not open:
attendance, deliveries, reminders, arrival notifications.

Use something else when you need:

- **Android 7 or older.** This plugin needs Android 8.0 (`minSdk` 26).
  [native_geofence](https://pub.dev/packages/native_geofence) supports API 23.
- **Continuous location tracking**, such as recording a route.
  [flutter_background_geolocation](https://pub.dev/packages/flutter_background_geolocation) does that.
- **Finding users or places near a point**, such as the closest drivers in a database.
  [flutter_geofire](https://pub.dev/packages/flutter_geofire) does that with Firebase.
- **Exact polygon borders.** Both platforms only monitor circles. Check the event's location against
  your polygon, in the handler or on your server.
- **Very small areas or instant events.** The OS decides when to report a crossing. Google recommends
  a radius of at least 100 to 150 meters.

Coming from the discontinued `geofence_service`? See the
[migration guide](doc/migrating_from_geofence_service.md).

## Setup

### 🔧 Android Setup

- The plugin's manifest already declares the service, the boot receiver and the permissions
  (`FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `ACCESS_FINE_LOCATION`,
  `ACCESS_COARSE_LOCATION`, `ACCESS_BACKGROUND_LOCATION`, `POST_NOTIFICATIONS`,
  `RECEIVE_BOOT_COMPLETED`), so there is nothing to add to your `AndroidManifest.xml`. You still
  have to **request** the location, background location and notification permissions at runtime.
  If you want to customise the service declaration, declaring it in your own manifest overrides
  the plugin's. To ship a build without them, see
  [Leaving the permissions out of a build](#leaving-the-permissions-out-of-a-build-android).
- Make sure the `minSdkVersion` in the `app/build.gradle` file is 26+
- Your app needs `compileSdk` 36 or newer (Flutter's default `flutter.compileSdkVersion` is 36).
- Flutter 3.44 or newer. The plugin uses Android's built-in Kotlin and doesn't apply the Kotlin
  Gradle Plugin. It works with apps on AGP 8, and with AGP 9 whether `android.builtInKotlin` is
  `false` or `true` (`true` needs Flutter 3.47+). On Flutter older than 3.44, use version 1.4.0.

### 🔧 iOS Setup

- Set the iOS version to 13 or newer, or to your Flutter version's own minimum if that is higher.
  If your app uses CocoaPods, set it in the Podfile too
```
platform :ios, '13.0'
```
- Make sure to add the following permission to your Info.plist
```
<key>NSLocationAlwaysAndWhenInUseUsageDescription</key>
<string>This app need your location to provide best feature based on location</string>
<key>NSLocationAlwaysUsageDescription</key>
<string>This app need your location to provide best feature based on location</string>
<key>NSLocationWhenInUseUsageDescription</key>
<string>This app need your location to provide best feature based on location</string>
```
- Turn on the `Location updates` and `Background fetch` capabilities from XCode
  ![iOS capabilities](https://raw.githubusercontent.com/byshy/geofence_foreground_service/main/assets/images/ios_setup_steps.png)
- In `ios/Runner/AppDelegate.swift`, call `setPluginRegistrantCallback` when the app launches:

```swift
import geofence_foreground_service

// in application(_:didFinishLaunchingWithOptions:), before the return
GeofenceForegroundServicePlugin.setPluginRegistrantCallback { registry in
  GeneratedPluginRegistrant.register(with: registry)
}
```

  Keep it there even if your app registers its plugins in `didInitializeImplicitFlutterEngine`. iOS
  can launch a terminated app for a zone without a scene. That method is then not called, and without
  this call the event is lost. It also makes your other plugins available in the background handler.

## Full example

Define the method that will handle the Geofence triggers

```dart
import 'dart:developer';

import 'package:geofence_foreground_service/geofencing.dart';

// This method is a top level method
@pragma('vm:entry-point')
void callbackDispatcher() async {
  GeofenceForegroundService().handleTrigger(
    backgroundTriggerHandler: (zoneID, triggerType) {
      log(zoneID, name: 'zoneID');

      if (triggerType == GeofenceEventType.enter) {
        log('enter', name: 'triggerType');
      } else if (triggerType == GeofenceEventType.exit) {
        log('exit', name: 'triggerType');
      } else if (triggerType == GeofenceEventType.dwell) {
        log('dwell', name: 'triggerType');
      } else {
        log('unknown', name: 'triggerType');
      }

      return Future.value(true);
    },
  );
}
```

Return `true` when the work succeeded. The handler has **3 minutes** to complete on both platforms,
after which it is stopped and counts as failed. Returning `false` makes Android run the handler
again later; iOS does not retry. While the app is in the background iOS usually allows much less
than 3 minutes (about 30 seconds), so keep the handler short.

Handlers run one at a time, in the order the events happened. A handler that takes long delays the
events after it.

Then create an instance of the plugin to initiate it and assign GeoFences to it

```dart
final List<LatLng> timesSquarePolygon = [
  LatLng.degree(40.758078, -73.985640),
  LatLng.degree(40.757983, -73.985417),
  LatLng.degree(40.757881, -73.985493),
  LatLng.degree(40.757956, -73.985688),
];

Future<void> initPlatformState() async {
  // Remember to handle permissions before initiating the plugin

  bool hasServiceStarted = await GeofenceForegroundService().startGeofencingService(
    contentTitle: 'Test app is running in the background',
    contentText: 'Test app will be running to ensure seamless integration with ops team',
    notificationChannelId: 'com.app.geofencing_notifications_channel',
    serviceId: 525600,
    callbackDispatcher: callbackDispatcher,
  );

  if (hasServiceStarted) {
    await GeofenceForegroundService().addGeofenceZone(
      zone: Zone(
        id: 'zone#1_id',
        radius: 10000, // measured in meters; ignored for a polygon
        coordinates: timesSquarePolygon,
        polygonMarginMeters: 25, // optional safety margin around the polygon
        triggers: [
          GeofenceEventType.dwell,
          GeofenceEventType.enter,
          GeofenceEventType.exit
        ], // iOS supports enter and exit only
        expirationDuration: const Duration(days: 1), // Currently, only available on Android
        dwellLoiteringDelay: const Duration(hours: 1), // Currently, only available on Android
        // Report the state the device is already in when the zone is added:
        // `enter` if it is inside, `exit` if it is outside.
        initialTriggers: [GeofenceEventType.enter, GeofenceEventType.exit],
      ),
    );
  }
}
```

> Something important to point out is the callbackDispatcher method will run in an entirely
> different isolate than the actual app, so if you were to handle UI related code inside of it
> you'll
> need to use Ports, you can find more
> information
> [here](https://github.com/fluttercommunity/flutter_workmanager/issues/151#issuecomment-612637579)

You can pass a custom icon to the foreground service notification if you wish while initializing the
service, this icon will be placed inside the android/app/src/main/res folder, you can check the
example for more information, by default, it will take the app icon

```dart
const NotificationIconData(
  resType: ResourceType.mipmap,
  resPrefix: ResourcePrefix.ic,
  name: 'launcher',
)
```

## Getting the location of an event

Call `handleEvents` instead of `handleTrigger` to also get where the device was when the transition
was detected:

```dart
@pragma('vm:entry-point')
void callbackDispatcher() {
  GeofenceForegroundService().handleEvents(
    onEvent: (event) async {
      final location = event.location; // can be null
      if (location != null) {
        log('${location.coordinate} ±${location.accuracyMeters} m at ${location.timestamp}');
      }
      return true;
    },
  );
}
```

The location is null when the platform had none,
and it can be older than the event, so check its `timestamp` and `accuracyMeters`.

## Changing zones from the background handler

The handler can call `addGeofenceZone`, `addGeofenceZones`, `removeGeofenceZone` and
`removeAllGeoFences` on both platforms, also when the event started a terminated app. This lets you
watch more places than the OS limit, by replacing zones as the device moves. When the limit is
reached, remove a zone before you add the next one.

An event that happened before its zone was removed can still be waiting for its turn, and is then
delivered after the removal.

On iOS, **other** plugins work in the handler only if the app calls `setPluginRegistrantCallback`, as
shown in the [iOS setup](#-ios-setup).

## Knowing the starting state

By default only `initialTrigger: GeofenceEventType.enter` is reported, so a device that starts
*outside* a zone gets no event until it crosses the boundary. Pass both triggers to learn which
side it is on right away:

```dart
Zone(
  id: 'site',
  radius: 150,
  coordinates: [site],
  initialTriggers: [GeofenceEventType.enter, GeofenceEventType.exit],
)
```

Exactly one event arrives per zone: `enter` if the device is inside, `exit` if it is outside.
It is delivered through the same `handleTrigger` callback as any other transition. `initialTrigger`
(single value) keeps working and is equivalent to a one element `initialTriggers`.

Android reports this only for a zone it does not monitor yet. If you add a zone again with the same id,
it stays silent, even if the device is inside. Pass `repeatInitialTrigger: true` to get the event then
too. iOS always reports it, and so do versions of Google Play services from 2020 and 2021.

## Reducing battery use (Android)

While the foreground service runs it keeps one location request open. Geofence transitions are
delivered by Google Play services regardless of it, so you can lower it:

```dart
await GeofenceForegroundService().startGeofencingService(
  // ...
  locationUpdateMode: LocationUpdateMode.balanced, // or .off
);
```

| Mode | Android | iOS |
|------|---------|-----|
| `highAccuracy` (default) | high accuracy, every 5 s (see `androidLocationInterval`) | best accuracy updates |
| `balanced` | balanced power, every 60 s | 100 m accuracy and distance filter |
| `off` | no location request | no continuous updates; region monitoring only |

On Android a zone that the device crosses between two locations gives no event. With `highAccuracy`,
make zones wider than the distance covered in about 5 seconds: 60 m at 40 km/h, 140 m at 100 km/h.

If your zones are large or your users move slowly, a longer `androidLocationInterval` can save battery.
Versions up to 1.8.0 used 20 seconds:

```dart
await GeofenceForegroundService().startGeofencingService(
  // ...
  androidLocationInterval: const Duration(seconds: 20), // at least 1 second
);
```

It applies to `highAccuracy` only, and takes effect when the service starts. To change it, or the mode,
while the service runs, call `stopGeofencingService` first.

On Android, with `balanced` or `off` Google Play services checks geofences with network location
(Wi-Fi and cell) about every 5 minutes, so a transition can arrive minutes after the crossing.
GPS is not used for them unless some app asks for it. An emulator has no network location, so it
delivers no transitions in these modes; test them on a real phone, and check the delay against
your own requirements before shipping. On iOS, region monitoring delivers transitions in every
mode.

## Adding several zones at once

```dart
final ok = await GeofenceForegroundService().addGeofenceZones(zones: [zoneA, zoneB]);
```

Every zone is validated first, so an invalid zone (or a duplicate id) means nothing is registered.
If registering one of the zones fails on Android, the zones already added by the call are rolled
back, and a zone that the call replaced is put back. This is best effort, and an initial trigger
may have fired before the failure.

## Listing zones

Zones stay registered between launches. `getGeofenceZoneIds` returns their ids, for example to remove
the ones your app no longer needs:

```dart
final service = GeofenceForegroundService();
for (final id in await service.getGeofenceZoneIds()) {
  if (!wantedIds.contains(id)) await service.removeGeofenceZone(zoneId: id);
}
```

Google Play services cannot list geofences, so on Android this is what the plugin recorded. Zones that
Play services removed itself are still listed, for example after the user force stopped the app or
cleared the data of Play services. To be sure that a zone is monitored, add it again: a zone with the
same id is replaced.

Unlike the other methods this one throws a `PlatformException` if it fails, so that a failure does
not look like "no zones".

## Removing zones and stopping the service

```dart
final plugin = GeofenceForegroundService();

await plugin.removeGeofenceZone(zoneId: 'zone#1_id');
await plugin.removeAllGeoFences();

final isRunning = await plugin.isForegroundServiceRunning();
await plugin.stopGeofencingService();
```

`removeGeofenceZone` also returns `true` for an id that is not being monitored.

`stopGeofencingService` can be called from the background handler. On Android the notification stays
until the handlers that are running or queued have finished (3.5 minutes at most), so that the system
does not end the app halfway. A handler that returned `false` and waits to be tried again is not
waited for.

**Stopping the service does not remove the zones.** They stay registered and can still trigger
`backgroundTriggerHandler`, and on Android such an event can bring the foreground notification
back. To stop geofencing completely, call `removeAllGeoFences` as well.

## Leaving the permissions out of a build (Android)

Google Play asks for a declaration, and may ask for a video, when an app has the background location
or location foreground service permission. If one of your builds does not use geofencing, for example
one flavor or an urgent release, remove the plugin's entries from it. You can keep the dependency and
your code.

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

## Platform differences

| Feature                                              | Android | iOS                     |
|------------------------------------------------------|---------|-------------------------|
| Enter / exit events                                  | ✅      | ✅                      |
| Dwell event (`dwellLoiteringDelay`)                  | ✅      | ❌ ignored              |
| `triggers`                                           | ✅      | enter and exit only; a zone with only `dwell` is rejected |
| `initialTrigger` / `initialTriggers`                 | ✅      | ✅ (enter / exit)       |
| `repeatInitialTrigger`                               | ✅      | always on               |
| `locationUpdateMode`                                 | ✅      | ✅                      |
| `androidLocationInterval`                            | ✅      | ❌ ignored              |
| `expirationDuration`                                 | ✅      | ❌ ignored              |
| `notificationResponsivenessMs`                       | ✅      | ❌ ignored              |
| Foreground notification (title, text, icon)          | ✅      | n/a                     |
| Max monitored zones                                  | 100     | 20 (`REGION_LIMIT_REACHED`) |
| Re-registered after reboot / app update              | ✅      | handled by the OS       |

## Behaviour worth knowing

- On Android, `expirationDuration` counts from when you added the zone. A reboot or an app update
  re-registers the zone for the time it has left, and removes it if it has already expired. A zone
  saved by a plugin version that did not record when it was added gets its full duration once
  more, counted from the first reboot or update after upgrading.
- A zone with several coordinates is monitored as the **smallest circle that covers all of
  them**, widened by `polygonMarginMeters` (default 0), on both platforms. `radius` is ignored for
  such a zone (it must still be a number greater than 0). The polygon's outline is not used by the
  device, so a server that does an exact point-in-polygon test can disagree near the edge: the
  circle is never smaller than the polygon, so the device can say *inside* for a point just outside
  a concave corner, but never *outside* for a point inside it. Raise `polygonMarginMeters` to
  absorb GPS jitter at the edge.
- On iOS a polygon whose covering circle is larger than the OS maximum
  (`maximumRegionMonitoringDistance`) is rejected with `ZONE_TOO_LARGE` instead of being monitored
  smaller than its outline.
- On iOS the initial state is asked of Core Location when the zone is added. If it cannot answer
  yet (no location fix), the plugin asks again on every location update and every 2 seconds, up to
  10 times (the timer covers `LocationUpdateMode.off`). Past that, no initial event is reported and
  later `enter` and `exit` events still arrive.
- On iOS, call `startGeofencingService` on every start of the app, also when iOS started it in the
  background. With `highAccuracy` the app then keeps running and getting locations. Without the call,
  or with `balanced` or `off`, iOS suspends it about 10 seconds after the event. With `highAccuracy` iOS
  can also launch a terminated app after it moved about 500 meters. `stopGeofencingService` ends both.
- On **Android 12+** the system does not let a killed service restart itself from the background,
  so the foreground notification and location updates only come back with the next geofence
  transition or when the app is opened. Geofence registrations themselves are unaffected.
- After an app update on Android, zones are registered again about 5 seconds later, because Google
  Play services is still dropping the old ones until then. A zone the device is in at that moment
  reports its initial event again.
- Some phones (seen on Samsung) do not tell an app that was open during its update that it was updated.
  Its zones then come back when the app is next opened.
- If the user force stops the app in the Android settings, Google Play services removes its zones. Add
  them again when the app is opened.
- The background location permission is required on Android 10 and newer. If it is revoked, the
  service stops and posts a "Permission Required" notification. Android 8 and 9 do not have it: the
  location permission includes the background there.
- On Android, Google Play services refuses to add zones while the location, or **Google Location
  Accuracy** in the location settings, is off. Adding a zone then returns `false`, and the log says
  `1000` (`GEOFENCE_NOT_AVAILABLE`). Ask the user to turn it on. It is off on a new emulator.
- Methods that return a `bool` resolve to `false` (and log the reason with `dart:developer`) instead of throwing, both
  for invalid input and when the platform call fails, for example because of a missing permission
  or the zone limit.
- On Android, adding or removing a zone fails if Google Play services does not answer within 30
  seconds. The request cannot be cancelled, so it may still take effect later.

## Upgrading from 1.5.x

No code changes are required, but check these:

- **Tests that mock the old method channels** get no calls any more, because the plugin now uses
  typed messages. Mock `GeofenceForegroundServicePlatform.instance` instead.
- **A batch over Android's limit of 100 zones adds none of them.** Before, the zones up to the
  limit were added and the call returned `false`.
- **`removeGeofenceZone` on iOS returns `true` for an unknown id**, as on Android. Keep track of
  the ids yourself if you used `false` to mean "not found".
- **iOS handlers are limited to 3 minutes**, as on Android.
- **Android zones with an `expirationDuration`** added with 1.5.0 or older get their full duration
  once more on the first restore after the update, even if they had already expired.

See the [changelog](CHANGELOG.md) for the full list.

## Upgrading from 1.3.x

- **Polygon zones are a covering circle.** A zone with several coordinates is monitored as the
  smallest circle containing all of them, and `radius` is ignored for it. The circle is never
  smaller than the polygon but can be larger than in 1.3.x.
- **`polygonMarginMeters`** (default 0) widens that circle. Leave it at 0 to keep the exact
  covering circle.
- **iOS `ZONE_TOO_LARGE`:** a polygon larger than the OS maximum region distance is rejected
  instead of being clamped. Check the result of `addGeofenceZone` or split the polygon.
- **iOS initial state:** when there is no location fix yet, the initial `enter`/`exit` is retried
  and may arrive later than before. No code change is needed.

## Notes

Handling permissions is not a part of the package, so please refer
to [permission_handler](https://pub.dev/packages/permission_handler) plugin to grant the required
permissions (it's used in the example too)

- location
- locationAlways
- notification

## Credits

The [workmanager](https://pub.dev/packages/workmanager) and
[flutter_foreground_task](https://pub.dev/packages/flutter_foreground_task) plugins were a great
source of inspiration for this one.

## Contributing

We welcome contributions. Please read **[CONTRIBUTING.md](CONTRIBUTING.md)** for pull request expectations (including **small PRs** and a **maximum of 15 files** per PR), testing, changelog updates, and review practices.
