---
name: geofence-foreground-service-integration
description: >-
  Integrates the geofence_foreground_service Flutter plugin: background geofencing with enter and exit
  events on Android and iOS, and dwell events on Android. Use when adding geofences, arrival or
  departure events, or location-based reminders to a Flutter app with this package, when changing its
  zones, callback dispatcher or battery settings, or when its events do not arrive.
---

# Integrating geofence_foreground_service

Do the steps in order. Step 2 is the one most often left incomplete, and then iOS events are lost without
an error.

The full documentation ships inside the package: `README.md` and `doc/*.md`. Find the package's folder
through `rootUri` in `.dart_tool/package_config.json`, or read it at
https://github.com/byshy/geofence_foreground_service. Where this file and the README of the installed
version disagree, follow the README.

## 1. Check that it fits

- Needs Flutter 3.44, Android 8.0 (`minSdk` 26) and iOS 13.
- At most 100 zones on Android and 20 on iOS. For more places, swap zones in the handler.
- Not for continuous tracking, for zones below about 100 meters radius, or for instant events. The OS
  decides when it reports a crossing.

Add `geofence_foreground_service`, and `permission_handler` unless the app already has a way to ask for
permissions.

## 2. Set up the platforms

**Android**: set `minSdk` to 26 or higher in `android/app/build.gradle.kts`. Do not add permissions, a
service or a receiver to `AndroidManifest.xml`: the plugin's manifest has them.

**iOS**, all four:

1. Deployment target 13.0 or newer, in the Podfile too if there is one. Raise it only if it is lower, and
   never below the Flutter version's own minimum.
2. In `ios/Runner/Info.plist`: `NSLocationWhenInUseUsageDescription`,
   `NSLocationAlwaysAndWhenInUseUsageDescription` and `NSLocationAlwaysUsageDescription`, with a text
   that explains this app's reason.
3. In `ios/Runner/Info.plist`: `UIBackgroundModes` with `location` and `fetch`. Without `location` the app
   crashes when the service starts.
4. In `ios/Runner/AppDelegate.swift`, inside `application(_:didFinishLaunchingWithOptions:)` and before
   its `return`:

   ```swift
   // also: import geofence_foreground_service
   GeofenceForegroundServicePlugin.setPluginRegistrantCallback { registry in
     GeneratedPluginRegistrant.register(with: registry)
   }
   ```

   Not in `didInitializeImplicitFlutterEngine`: iOS can launch the app for a zone without calling it.

With `permission_handler` and CocoaPods, also add `PERMISSION_LOCATION=1` and
`PERMISSION_NOTIFICATIONS=1` to `GCC_PREPROCESSOR_DEFINITIONS` in the Podfile's `post_install`, as its README
explains. Without them every request is denied without a dialog.

## 3. Write the handler

```dart
import 'dart:developer';

import 'package:geofence_foreground_service/geofencing.dart'; // the whole public API

@pragma('vm:entry-point')
void callbackDispatcher() {
  GeofenceForegroundService().handleEvents(
    onEvent: (event) async {
      try {
        // event.zoneId, event.type (enter, exit, unKnown, on Android also dwell),
        // event.location (nullable)
        return true;
      } catch (e) {
        log('$e', name: 'geofence');
        return true; // or false, to run this event again later on Android
      }
    },
  );
}
```

- `callbackDispatcher` must be a **top-level or static** function with the pragma. Not a closure and not
  an instance method.
- It runs in a **new isolate for each event**. It cannot read the app's variables, providers or
  singletons. Initialize there whatever the handler needs, and pass data through storage.
- **Catch errors.** An event whose handler throws is not run again.
- `false` makes Android run it again later, without a limit, and the events behind it wait. iOS does not
  retry. Do not return `false` for an error that will not go away.
- Compare `event.type` with each type you expect. Do not treat "not enter" as `exit`: by default Android
  zones also report `dwell`.
- Keep it short: about 30 seconds on iOS in the background, never more than 3 minutes.

## 4. Ask for permissions, start, add zones

```dart
import 'package:geofence_foreground_service/geofencing.dart';
import 'package:permission_handler/permission_handler.dart';

/// From the UI, when the user turns geofencing on.
Future<bool> enableGeofencing(List<Zone> zones) async {
  if (!await Permission.location.request().isGranted) return false;
  if (!await Permission.locationAlways.request().isGranted) return false;
  await Permission.notification.request();
  return await startService() &&
      await GeofenceForegroundService().addGeofenceZones(zones: zones);
}

/// Also from main(), on every start of the app while geofencing is on.
Future<bool> startService() => GeofenceForegroundService().startGeofencingService(
  notificationChannelId: 'geofencing',
  contentTitle: 'Geofencing is on',
  contentText: 'You will be notified when you arrive or leave',
  callbackDispatcher: callbackDispatcher,
);
```

- Ask in this order: location, then background location, then notifications.
- Start the service **before** adding zones.
- **Check every returned `bool`.** Failures return `false` and do not throw. Only `getGeofenceZoneIds()`
  and `getGeofencingStatus()` throw.
- On **every app start** call only `startService()`, from `main()` after
  `WidgetsFlutterBinding.ensureInitialized()`, if the app saved that geofencing is on. Do not ask for the
  permissions or add the same zones again there.
- Also on every start, listen to `GeofenceForegroundService().onStatusChanged`. It gives the current status
  first. If `status.canMonitorZones` is false, tell the user what `status.problems` names (a missing
  permission, or location turned off). Once it is true again, start the service and add the zones again.
  Android ends the app when a permission is taken away, so the app cannot react at that moment.
- Zones persist between launches. Do not assume a clean start: list them with `getGeofenceZoneIds()` and
  remove the ones that are not wanted.
- To turn geofencing off, call **both** `removeAllGeoFences()` and `stopGeofencingService()`.

## 5. Choose the zone options

- `Zone(id:, radius:, coordinates: [LatLng.degree(lat, lng)])` is a circle.
- Several coordinates are **not** an exact polygon. The phone monitors the smallest circle around them, and
  ignores `radius`. `enter` fires once, at the circle, often before
  the device is in the polygon. For exact borders keep checking the location in the app's own code until
  `exit`; one check in the handler can miss a visit.
- To learn that the device is already *outside*, pass
  `initialTriggers: [GeofenceEventType.enter, GeofenceEventType.exit]`. By default only `enter` is
  reported.
- `dwell`, `dwellLoiteringDelay`, `expirationDuration` and `notificationResponsivenessMs` work on Android
  only. iOS rejects a zone with only `dwell`.
- For fast movement keep `locationUpdateMode` at `highAccuracy` and zones well wider than 5 seconds of
  travel (140 meters at 100 km/h), with a radius of at least 100 to 150 meters. `balanced` and `off`
  save battery, but Android events can come minutes late. On iOS every mode delivers events, so `off` is
  enough unless the app must keep running.
- To change the mode or `androidLocationInterval`, call `startGeofencingService` again with the new values.
  There is no need to stop the service first.

## 6. Verify

1. Run `flutter analyze` and build for both platforms.
2. Check the iOS files again against step 2. Nothing warns about a missing one.
3. On an Android emulator turn on Google Location Accuracy. It is off by default, and adding zones fails
   until it is on. Test `balanced` and `off` on a real phone only.
4. Move the device: `adb emu geo fix <lng> <lat>` or `xcrun simctl location booted set <lat>,<lng>`.
   Mind the different order.

If something fails, look the symptom or error code up in `doc/troubleshooting.md`. For unit tests with a
fake platform see `doc/testing.md`.
