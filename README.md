<p align="center">
  <img src="https://raw.githubusercontent.com/byshy/geofence_foreground_service/main/assets/images/banner.svg" alt="geofence_foreground_service: background geofencing for Flutter. A Dart callback when the device enters or leaves an area, even if the app is closed." width="100%">
</p>

[![pub package](https://img.shields.io/pub/v/geofence_foreground_service.svg)](https://pub.dev/packages/geofence_foreground_service)
[![CI](https://github.com/byshy/geofence_foreground_service/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/byshy/geofence_foreground_service/actions/workflows/ci.yml)
[![Flutter 3.44 or newer](https://img.shields.io/badge/flutter-%3E%3D3.44.0-blue.svg)](#requirements)
[![Platforms: Android and iOS](https://img.shields.io/badge/platform-android%20%7C%20ios-lightgrey.svg)](#requirements)
[![License: Apache 2.0](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

Background geofencing for Flutter on Android and iOS. Get a Dart callback when the device enters or
leaves an area, also when your app is in the background or was terminated.

**[Quick start](#quick-start)** · **[Setup](#setup)** · **[Usage](#usage)** ·
**[Options](#options)** · **[Battery](#reducing-battery-use)** ·
**[Platform differences](#platform-differences)** · **[Troubleshooting](#troubleshooting)** · **[AI agents](#using-an-ai-coding-agent)**

| Android | iOS |
|:--:|:--:|
| ![Recording: the device moves out of and into a zone in an Android emulator, and a notification reports each event](https://raw.githubusercontent.com/byshy/geofence_foreground_service/main/assets/gifs/demo_android.gif) | ![Recording: the device moves out of and into a zone in the iOS simulator, and a notification reports each event](https://raw.githubusercontent.com/byshy/geofence_foreground_service/main/assets/gifs/demo_ios.gif) |

## Features

- **Works in the foreground, in the background and when the app was terminated**
- **Circles and polygons.** A polygon is monitored as the
  [smallest circle that covers it](#circles-and-polygons)
- **Enter and exit events, and dwell on Android**
- **Survives restarts.** Zones keep working after a reboot or an app update
- **Starting state.** Learn right away whether the device is
  [inside or outside](#knowing-the-starting-state) a new zone
- **Event location** with its [accuracy and time](#getting-the-location-of-an-event)
- **Problem reports.** Learn when a [lost permission or location being off](#knowing-when-something-is-in-the-way)
  keeps events from arriving
- **Change zones from the background handler**, to
  [watch more places than the OS limit](#changing-zones-from-the-background-handler)
- **Add several zones at once**, [rolled back](#adding-several-zones-at-once) if one of them fails
- **No `AndroidManifest.xml` changes.** The plugin declares its service, receiver and permissions
- **Configurable battery use** with [three location modes](#reducing-battery-use)
- **Customizable notification** ([title, text and icon](#the-android-notification)) for the
  foreground service Android requires

### When to use this plugin

It fits when your app has to react to arriving at or leaving a place while it is not open:
attendance, deliveries, reminders, arrival notifications. Use something else when you need:

| You need | Use |
|---|---|
| Android 7 or older | This plugin needs Android 8.0. [native_geofence](https://pub.dev/packages/native_geofence) supports API 23 |
| Continuous tracking, such as recording a route | [flutter_background_geolocation](https://pub.dev/packages/flutter_background_geolocation) |
| Users or places near a point, such as the closest drivers in a database | [flutter_geofire](https://pub.dev/packages/flutter_geofire), with Firebase |
| Exact polygon borders | Both platforms only monitor circles. Treat `enter` as "close to the polygon" and [check the outline yourself](doc/behaviour.md#checking-the-exact-outline) |
| Very small areas or instant events | The OS decides when to report a crossing. Google [recommends](https://developer.android.com/develop/sensors-and-location/location/geofencing) a radius of at least 100 to 150 meters |

Coming from the discontinued `geofence_service`? See the
[migration guide](doc/migrating_from_geofence_service.md).

### Requirements

Flutter 3.44 or newer, and for each platform:

| | Android | iOS |
|---|---|---|
| OS version | 8.0 (`minSdk` 26) | 13, or your Flutter version's own minimum if that is higher |
| Build | `compileSdk` 36 (Flutter's default) or newer | CocoaPods or Swift Package Manager |
| Zones per app | 100 | 20 |

## Quick start

**1. Add the plugin**, and [permission_handler](https://pub.dev/packages/permission_handler) (or a
similar package) to ask for the permissions:

```bash
flutter pub add geofence_foreground_service permission_handler
```

**2. Prepare the platforms.** On Android set `minSdk` to 26. On iOS add the usage descriptions, two
background modes and one call in the app delegate: see [Setup](#setup).

**3. Write a handler, start the service and add a zone:**

```dart
import 'package:geofence_foreground_service/geofencing.dart';
import 'package:permission_handler/permission_handler.dart';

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

/// Call this from your UI, for example when the user turns reminders on.
Future<bool> enableGeofencing() async {
  // In this order: the system only offers "Always" after the first one.
  if (!await Permission.location.request().isGranted) return false;
  if (!await Permission.locationAlways.request().isGranted) return false;
  await Permission.notification.request(); // Android 13+: shows the service's notification

  if (!await startService()) return false;
  return GeofenceForegroundService().addGeofenceZone(
    zone: Zone(
      id: 'office',
      radius: 150, // meters
      coordinates: [LatLng.degree(51.509865, -0.118092)],
      triggers: [GeofenceEventType.enter, GeofenceEventType.exit],
    ),
  );
}

/// Call this from main() too, on every start of the app while geofencing is turned on.
Future<bool> startService() => GeofenceForegroundService().startGeofencingService(
  notificationChannelId: 'geofencing',
  contentTitle: 'Geofencing is on',
  contentText: 'You will be notified when you arrive or leave',
  callbackDispatcher: callbackDispatcher,
);
```

The zones stay registered between launches, so the next start of the app needs only `startService()`. It
brings the Android notification back if the system ended the service, and
[keeps an iOS app running](doc/behaviour.md#ios-in-the-background). Remember in your app's settings
whether the user turned geofencing on.

**4. Try it.** On an Android emulator, first turn on **Google Location Accuracy** in the location
settings: no zone can be added without it. Then replace the coordinates with where you are, and the
`enter` event arrives soon after the zone is added, or
[move the simulator or emulator](doc/testing.md#moving-a-simulator-or-emulator) into the zone. The
`print` shows up in the console of `flutter run`. No event? See [Troubleshooting](#troubleshooting).

## Setup

### 🔧 Android Setup

Set the minimum version in `android/app/build.gradle.kts` (or `build.gradle`):

```kotlin
android {
    defaultConfig {
        minSdk = 26
    }
}
```

There is nothing to add to your `AndroidManifest.xml`. The plugin's manifest already declares the
service, the boot receiver and the permissions `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`,
`ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `ACCESS_BACKGROUND_LOCATION`, `POST_NOTIFICATIONS`
and `RECEIVE_BOOT_COMPLETED`.

- To customise the service declaration, declare it in your own manifest. Yours overrides the plugin's.
- To ship a build without these permissions, see
  [Leaving the permissions out of a build](#leaving-the-permissions-out-of-a-build-android).
- Publishing on Google Play? It asks for a [declaration](doc/google_play.md) of these permissions.
- The plugin uses Android's built-in Kotlin and doesn't apply the Kotlin Gradle Plugin. It works with
  apps on AGP 8, and with AGP 9 whether `android.builtInKotlin` is `false` or `true` (`true` needs
  Flutter 3.47+).

### 🔧 iOS Setup

**1.** Set the iOS version to 13 or newer, or to your Flutter version's own minimum if that is higher.
If it is already higher, leave it. If your app uses CocoaPods, set it in the Podfile too:

```ruby
platform :ios, '13.0'
```

**2.** Explain in `ios/Runner/Info.plist` why you need the location. The user sees these texts:

```xml
<key>NSLocationAlwaysAndWhenInUseUsageDescription</key>
<string>Your location is used to notice when you arrive at or leave a place, also when the app is closed.</string>
<key>NSLocationAlwaysUsageDescription</key>
<string>Your location is used to notice when you arrive at or leave a place, also when the app is closed.</string>
<key>NSLocationWhenInUseUsageDescription</key>
<string>Your location is used to notice when you arrive at or leave a place.</string>
```

**3.** Turn on the `Location updates` and `Background fetch` background modes in Xcode, or add them to
`Info.plist` yourself. Without `location`, iOS
[terminates the app](https://developer.apple.com/documentation/corelocation/cllocationmanager/allowsbackgroundlocationupdates)
when the service starts.

```xml
<key>UIBackgroundModes</key>
<array>
  <string>fetch</string>
  <string>location</string>
</array>
```

<details>
<summary>Where to find them in Xcode</summary>

![Xcode: the Runner target, Signing & Capabilities, Background Modes, with Location updates and Background fetch checked](https://raw.githubusercontent.com/byshy/geofence_foreground_service/main/assets/images/ios_setup_steps.png)

</details>

**4.** In `ios/Runner/AppDelegate.swift`, call `setPluginRegistrantCallback` when the app launches:

```swift
import geofence_foreground_service

// in application(_:didFinishLaunchingWithOptions:), before the return
GeofenceForegroundServicePlugin.setPluginRegistrantCallback { registry in
  GeneratedPluginRegistrant.register(with: registry)
}
```

> [!IMPORTANT]
> Keep it there even if your app registers its plugins in `didInitializeImplicitFlutterEngine`. iOS
> can launch a terminated app for a zone without a scene. That method is then not called, and without
> this call the event is lost. It also makes your other plugins available in the background handler.

<details>
<summary>A complete <code>AppDelegate.swift</code></summary>

```swift
import Flutter
import UIKit
import geofence_foreground_service

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeofenceForegroundServicePlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
```

</details>

### Permissions

Your app asks for the permissions at runtime, before it starts the service. The plugin does not show a
dialog on Android. On iOS it asks for "Always" when the service starts, unless the user already allowed or denied that.

| Permission | `permission_handler` | Needed for |
|---|---|---|
| Location, precise | `Permission.location` | Adding zones. Android refuses them with only the approximate location |
| Background location ("Always" on iOS) | `Permission.locationAlways` | Everything on Android 10 and newer, and events on iOS while the app is not open. Android 8 and 9 do not have it: the location permission includes the background there |
| Notifications | `Permission.notification` | Android 13 and newer: showing the service's notification. Events arrive without it |

> [!IMPORTANT]
> **permission_handler on iOS with CocoaPods** leaves out every permission you do not turn on. A request
> is then denied without a dialog. Add `PERMISSION_LOCATION=1` and `PERMISSION_NOTIFICATIONS=1` to the
> `Podfile`, as in the [example's Podfile](example/ios/Podfile). Its
> [setup section](https://pub.dev/packages/permission_handler#setup) has the details.

On Android 11 and newer the request for the background location opens a settings page, where the user has
to choose "Allow all the time". Tell the user before. Once a permission is permanently denied no dialog
appears any more, so offer `openAppSettings()`.

## Usage

### How it works

<p align="center">
  <img src="https://raw.githubusercontent.com/byshy/geofence_foreground_service/main/assets/images/event_flow.svg" alt="The device crosses a zone. On Android, Google Play services tells the foreground service, which queues the event in WorkManager. On iOS, Core Location tells the plugin, which queues it and is started by iOS if the app was closed. Both then start a new background isolate, one event at a time and in order, which runs callbackDispatcher and your handler." width="640">
</p>

The plugin uses the geofencing of the OS: Google Play services
[Geofence](https://developer.android.com/develop/sensors-and-location/location/geofencing) with a
foreground service and
[WorkManager](https://developer.android.com/topic/libraries/architecture/workmanager) on Android, and
[CLLocationManager](https://developer.apple.com/documentation/corelocation/cllocationmanager) region
monitoring on iOS.

### Circles and polygons

<p align="center">
  <img src="https://raw.githubusercontent.com/byshy/geofence_foreground_service/main/assets/images/zones.svg" alt="One coordinate is a circle with your radius. Several coordinates are monitored as the smallest circle that covers every point, optionally widened by polygonMarginMeters. A point outside the polygon but inside that circle is reported as inside." width="640">
</p>

One coordinate makes a circle. Several make a polygon, which is monitored as the smallest circle that
covers all of them, plus an optional margin. `radius` is ignored for a polygon, but it must still be
greater than 0.

```dart
final circle = Zone(
  id: 'office',
  radius: 150, // meters
  coordinates: [LatLng.degree(51.509865, -0.118092)],
);

final polygon = Zone(
  id: 'times-square',
  radius: 1, // ignored for a polygon
  coordinates: [
    LatLng.degree(40.758078, -73.985640),
    LatLng.degree(40.757983, -73.985417),
    LatLng.degree(40.757881, -73.985493),
    LatLng.degree(40.757956, -73.985688),
  ],
  polygonMarginMeters: 25, // optional
);
```

The plugin does not check the polygon's outline. A device that is in the circle but outside the polygon
(the orange dot) gets a normal `enter` event. Only the event's
[location](#getting-the-location-of-an-event), when it has one, can show the difference. For a long, thin or
L-shaped polygon the circle can reach far beyond the outline. The circle never leaves out a part
of the polygon.

If you need the exact shape, one check when `enter` arrives is not enough. See
[Checking the exact outline](doc/behaviour.md#checking-the-exact-outline).

### Handling events

<p align="center">
  <img src="https://raw.githubusercontent.com/byshy/geofence_foreground_service/main/assets/images/transitions.svg" alt="A device moves through a zone: enter when it comes in, dwell after it stayed for dwellLoiteringDelay (Android only), exit when it leaves." width="640">
</p>

`callbackDispatcher` must be a top-level or static function with `@pragma('vm:entry-point')`. It
registers your handler, which returns whether the work succeeded.

By default a zone reports `enter`, `exit` and, on Android, `dwell`. Compare `event.type` with each type you
expect, because `event.type` can also be `unKnown`. Pass `triggers` to get only some of them.

| The handler | Android | iOS |
|---|---|---|
| returns `true` | Done | Done |
| returns `false` | Runs again later: after about 30 seconds, then with growing delays and without a limit. Events behind it wait | Not run again |
| throws, or takes longer than **3 minutes** | Not run again | Not run again |

- **Catch your errors.** An event whose handler throws is lost. On Android return `false` to run it again.
- **Keep it short.** While the app is in the background iOS usually allows much less than 3 minutes,
  about 30 seconds.
- **Handlers run one at a time**, in the order the events happened. A handler that takes long delays the
  events after it.
- **Nothing is shared with your app.** Each event gets a new isolate, so the handler sees none of the
  app's variables, and none of its own from the event before. Store what you need, for example in a
  file or a database.

<details>
<summary><b>Showing an event in the UI</b> while the app is open</summary>

The handler runs in a different isolate, so send the event to the UI through a port:

```dart
import 'dart:isolate';
import 'dart:ui';

import 'package:geofence_foreground_service/geofencing.dart';

const portName = 'geofence_events';

@pragma('vm:entry-point')
void callbackDispatcher() {
  GeofenceForegroundService().handleEvents(
    onEvent: (event) async {
      // Null when the app is not running, so save anything important first.
      IsolateNameServer.lookupPortByName(portName)
          ?.send([event.zoneId, event.type.name]);
      return true;
    },
  );
}

// In the app, for example from initState.
ReceivePort listenForEvents(void Function(String zoneId, String type) onEvent) {
  final port = ReceivePort();
  IsolateNameServer.removePortNameMapping(portName);
  IsolateNameServer.registerPortWithName(port.sendPort, portName);
  port.listen((message) {
    final [zoneId as String, type as String] = message as List;
    onEvent(zoneId, type);
  });
  return port; // close it in dispose
}
```

[This discussion](https://github.com/fluttercommunity/flutter_workmanager/issues/151#issuecomment-612637579)
explains the idea.

</details>

### Getting the location of an event

`handleEvents` tells you where the device was when the transition was detected:

```dart
@pragma('vm:entry-point')
void callbackDispatcher() {
  GeofenceForegroundService().handleEvents(
    onEvent: (event) async {
      final location = event.location; // can be null
      if (location != null) {
        final latitude = location.coordinate.latitude.degrees;
        final longitude = location.coordinate.longitude.degrees;
        print('$latitude, $longitude ±${location.accuracyMeters} m at ${location.timestamp}');
      }
      return true;
    },
  );
}
```

The location is null when the platform had none, and it can be older than the event, so check its
`timestamp` (in UTC) and `accuracyMeters` (null when unknown).

`handleTrigger` is the older form. It only gives the zone id and the event type. Call one of the two:
the last call wins.

### Changing zones from the background handler

The handler can call `addGeofenceZone`, `addGeofenceZones`, `removeGeofenceZone` and
`removeAllGeoFences` on both platforms, also when the event started a terminated app. This lets you
watch more places than the OS limit, by replacing zones as the device moves. When the limit is
reached, remove a zone before you add the next one:

```dart
@pragma('vm:entry-point')
void callbackDispatcher() {
  final service = GeofenceForegroundService();
  service.handleEvents(
    onEvent: (event) async {
      if (event.zoneId == 'stop-1' && event.type.isExit) {
        await service.removeGeofenceZone(zoneId: 'stop-1');
        return service.addGeofenceZone(
          zone: Zone(
            id: 'stop-2',
            radius: 150,
            coordinates: [LatLng.degree(51.5138, -0.0984)],
          ),
        );
      }
      return true;
    },
  );
}
```

An event that happened before its zone was removed can still be waiting for its turn, and is then
delivered after the removal.

On iOS, **other** plugins work in the handler only if the app calls `setPluginRegistrantCallback`, as
shown in the [iOS setup](#-ios-setup).

### Knowing the starting state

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

One event arrives per zone: `enter` if the device is inside, `exit` if it is outside. None arrives if
the zone's `triggers` leave that type out, or if iOS
[finds no location](doc/behaviour.md#starting-state-on-ios). It is delivered through the same handler as any other transition. `initialTrigger` (single value) keeps
working and is equivalent to a one element `initialTriggers`.

Android reports this only for a zone it does not monitor yet. If you add a zone again with the same id,
it stays silent, even if the device is inside. Pass `repeatInitialTrigger: true` to get the event then
too. iOS always reports it, and so do versions of Google Play services from 2020 and 2021.

### Adding several zones at once

```dart
final ok = await GeofenceForegroundService().addGeofenceZones(zones: [zoneA, zoneB]);
```

Every zone is validated first, so an invalid zone (or a duplicate id) means nothing is registered.
If registering one of the zones fails on Android, the zones already added by the call are rolled
back, and a zone that the call replaced is put back. This is best effort, and an initial trigger
may have fired before the failure.

### Listing zones

Zones stay registered between launches. `getGeofenceZoneIds` returns their ids, for example to remove
the ones your app no longer needs:

```dart
final service = GeofenceForegroundService();
for (final id in await service.getGeofenceZoneIds()) {
  if (!wantedIds.contains(id)) await service.removeGeofenceZone(zoneId: id);
}
```

Google Play services cannot list geofences, so on Android this is what the plugin recorded, without the
zones whose `expirationDuration` has passed. Zones that Play services removed itself are still listed,
for example after the user force stopped the app or cleared the data of Play services. To be sure that a
zone is monitored, add it again: a zone with the same id is replaced.

Unlike the other methods this one throws a `PlatformException` if it fails, so that a failure does
not look like "no zones".

### Knowing when something is in the way

The user can take a permission away or turn location off at any time. `getGeofencingStatus` says whether
zones can be monitored right now, and what is in the way if not. `onStatusChanged` gives the current
status first and then every change. Listen to it on every start of the app while geofencing is on:

```dart
var hadProblem = false;

GeofenceForegroundService().onStatusChanged.listen((status) async {
  if (!status.canMonitorZones) {
    hadProblem = true;
    showProblems(status.problems); // yours: explain it, and offer openAppSettings()
  } else if (hadProblem) {
    hadProblem = false;
    await startGeofencing(); // yours: starts the service and adds the zones again
  }
});
```

| `GeofencingProblem` | What the user has to do |
|---|---|
| `locationPermissionMissing` | Allow the location |
| `backgroundPermissionMissing` | Choose "Allow all the time" on Android, "Always" on iOS |
| `preciseLocationMissing` | Allow the precise location |
| `locationTurnedOff` | Turn on location for the device |

`status.isServiceRunning` says whether the service runs. It is not a problem by itself, because only your
app knows whether it should.

> [!IMPORTANT]
> **Your code cannot run at the moment a permission is taken away** on Android, because Android ends the
> app. It finds out the next time the app is opened. Until then the user usually sees the plugin's
> "Permission Required" notification, if the app may show notifications.

The status does not cover Google Location Accuracy on Android, which must be on too. While it is off,
`addGeofenceZone` returns `false`. [Behaviour in detail](doc/behaviour.md#the-geofencing-status) has the
other limits.

### Removing zones and stopping the service

```dart
final plugin = GeofenceForegroundService();

await plugin.removeGeofenceZone(zoneId: 'office');
await plugin.removeAllGeoFences();

final isRunning = await plugin.isForegroundServiceRunning();
await plugin.stopGeofencingService();
```

> [!WARNING]
> **Stopping the service does not remove the zones.** They stay registered and can still trigger your
> handler, and on Android such an event can bring the foreground notification back. To stop geofencing
> completely, call `removeAllGeoFences` as well.

`removeGeofenceZone` also returns `true` for an id that is not being monitored.

`stopGeofencingService` can be called from the background handler. On Android the notification stays
until the handlers that are running or queued have finished (3.5 minutes at most), so that the system
does not end the app halfway. A handler that returned `false` and waits to be tried again is not
waited for.

### The Android notification

Android requires a notification while the service runs. You choose its title, text and icon. By default
it shows the app icon. To use your own, put it in `android/app/src/main/res` and name it:

```dart
// res/mipmap-*/ic_launcher.png
const icon = NotificationIconData(
  resType: ResourceType.mipmap, // or drawable
  resPrefix: ResourcePrefix.ic, // ic_ or img_
  name: 'launcher', // the rest of the file name
);
```

Pass it to `startGeofencingService` as `notificationIconData`. The example app does this. Android tints
the small icon, so a single-colour drawable looks best. Set `backgroundColor` to choose the color behind it.
Android 11 and older color the icon itself instead.

<p align="center">
  <img src="https://raw.githubusercontent.com/byshy/geofence_foreground_service/main/assets/screenshots/android_notifications.png" alt="Screenshot of the example app on Android 16: the service's notification, and above it a debug notification for an enter event" width="300">
</p>

The upper notification is from `isInDebugMode: true`, which reports every handler run on both platforms.
Use it while you develop. On Android `inputData` is the event: 1 is enter, 2 is exit and 4 is dwell. On iOS
it shows only the time and the result, and you have to put the app in the background to see it.

### Options

`startGeofencingService`:

| Parameter | Default | What it does |
|---|---|---|
| `notificationChannelId`, `contentTitle`, `contentText` | required | The Android notification. They must not be blank, on iOS either |
| `callbackDispatcher` | required | The top-level or static function that registers your handler |
| `serviceId` | `525600` | The id of the Android notification |
| `notificationIconData` | app icon | The [icon](#the-android-notification) of the Android notification |
| `locationUpdateMode` | `highAccuracy` | How much the service [asks for the location](#reducing-battery-use) |
| `androidLocationInterval` | 5 seconds | How often `highAccuracy` does that on Android. At least 1 second. Ignored on iOS |
| `isInDebugMode` | `false` | Shows a notification when a handler starts and ends |

`Zone`:

| Parameter | Default | What it does | iOS |
|---|---|---|---|
| `id` | required | Identifies the zone. Adding the same id again replaces the zone | ✅ |
| `radius` | required | Meters, greater than 0. Ignored for a [polygon](#circles-and-polygons) | ✅ |
| `coordinates` | required | One point for a circle, more for a polygon | ✅ |
| `polygonMarginMeters` | `0` | Widens the circle around a polygon | ✅ |
| `triggers` | enter, exit, dwell | The events to report | Enter and exit only. A zone with only `dwell` is rejected |
| `initialTriggers`, `initialTrigger` | enter | The [starting state](#knowing-the-starting-state) to report | ✅ enter and exit |
| `repeatInitialTrigger` | `false` | Report it again for a known id | Always on |
| `dwellLoiteringDelay` | none: at once | How long the device stays before `dwell` | ❌ ignored |
| `expirationDuration` | never | Removes the zone after this time | ❌ ignored |
| `notificationResponsivenessMs` | `0` | Lets Android report later, to save power | ❌ ignored |

The [API reference](https://pub.dev/documentation/geofence_foreground_service/latest/) describes each of
them in full.

### Full example

<details>
<summary>A polygon with every trigger, using <code>handleTrigger</code></summary>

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
          GeofenceEventType.exit,
        ], // iOS supports enter and exit only
        expirationDuration: const Duration(days: 1), // Android only
        dwellLoiteringDelay: const Duration(hours: 1), // Android only
        // Report the state the device is already in when the zone is added:
        // `enter` if it is inside, `exit` if it is outside.
        initialTriggers: [GeofenceEventType.enter, GeofenceEventType.exit],
      ),
    );
  }
}
```

</details>

There is also an [example app](example/lib/main.dart) with the permission dialogs.

## Reducing battery use

While the service runs it also asks for the device's location. The default, `highAccuracy`, does that all
the time and uses by far the most battery. Google Play services and iOS deliver zone events in every mode,
so choose the one that fits your app:

```dart
await GeofenceForegroundService().startGeofencingService(
  // ...
  locationUpdateMode: LocationUpdateMode.balanced, // or .off
);
```

| Mode | Android | iOS |
|------|---------|-----|
| `highAccuracy` (default) | High accuracy, every 5 s (see `androidLocationInterval`) | Best accuracy updates |
| `balanced` | Balanced power, every 60 s | 100 m accuracy and distance filter |
| `off` | No location request | No continuous updates; region monitoring only |

**Which one to choose**

- **iOS, and you only need zone events:** `off`. They arrive through region monitoring in every mode.
- **iOS, and the app must keep running in the background:** `highAccuracy`.
- **Android, with small zones or fast crossings:** `highAccuracy`. The other modes can miss them.
- **Android, and events may arrive minutes late:** `balanced` or `off`.

To use a different mode on each platform:

```dart
locationUpdateMode: Platform.isIOS ? LocationUpdateMode.off : LocationUpdateMode.highAccuracy,
```

### Measured battery use

Measured in December 2026 on devices lying still with the screen off, outside the zone.

Samsung Galaxy Tab A9, Android 16:

| Mode | Hours | Whole tablet, mAh per hour | GPS on, minutes per hour | Time awake |
|------|-------|----------------------------|--------------------------|------------|
| Without the service | 11.3 | 7.5 | 0 | 2% |
| `off` | 12.9 | 4.4 | 0 | 1% |
| `balanced` | 11.3 | 5.0 | 0 | 2% |
| `highAccuracy` (5 s) | 4.6 | 36.9 | 60 | 100% |

The first three are equal within the precision of the measurement, so the foreground service itself costs
next to nothing. `highAccuracy` used 5 to 8 times as much, because it kept GPS on and the tablet awake.

iPhone 11, iOS 18.1, with a worn battery (71% of its original capacity):

| Mode | Hours | Battery per hour | App active in the background |
|------|-------|------------------|------------------------------|
| Without the service | 7 | 0.3–0.4% | Almost never |
| `off` | 15 | About 0.7% | Almost never |
| `balanced` | Not measured | | |
| `highAccuracy` | 13.5 | 2.5–2.8% | All the time |

Use these numbers to compare the modes of one device, not as the battery use to expect in your app or to
compare Android with iOS. It was one run per mode, a moving device can behave differently, and Low Power
Mode was on during the iPhone's `off` run. To measure your own devices, see
[Measuring usage](https://github.com/byshy/geofence_foreground_service/blob/main/tool/measuring_usage.md).

### Choosing zones and intervals

**With `highAccuracy`, make zones wide enough.** On Android a zone that the device crosses between two
locations gives no event. The distance covered in about 5 seconds is the lower limit for the width (twice
the `radius`): 60 m at 40 km/h, 140 m at 100 km/h. Go well above it, because a device that crosses near the
edge is in the zone for a shorter distance, and keep to the `radius` of at least 100 to 150 meters that
Google recommends.

<p align="center">
  <img src="https://raw.githubusercontent.com/byshy/geofence_foreground_service/main/assets/images/location_interval.svg" alt="At 100 km/h a car covers about 140 meters between two locations 5 seconds apart. An 85 meter wide zone that lies between them gives no event. A 200 meter wide zone gives enter and exit." width="640">
</p>

If your zones are large or your users move slowly, a longer `androidLocationInterval` can save battery.
Versions up to 1.8.0 used 20 seconds:

```dart
await GeofenceForegroundService().startGeofencingService(
  // ...
  androidLocationInterval: const Duration(seconds: 20), // at least 1 second
);
```

It applies to `highAccuracy` only. To change it, or the mode, call `startGeofencingService` again with the
new values. They apply at once, and you do not have to stop the service first.

**With `balanced` or `off`, expect delays.** On Android, Google Play services then checks geofences with
network location (Wi-Fi and cell) about every 5 minutes, so a transition can arrive minutes after the
crossing. GPS is not used for them unless some app asks for it. An emulator has no network location, so
it delivers no transitions in these modes; test them on a real phone, and check the delay against your
own requirements before shipping.

**On iOS, region monitoring delivers transitions in every mode.** `highAccuracy` also keeps the app running
and getting locations, which costs battery. If you only need the events, `off` is enough there.

## Platform differences

| | Android | iOS |
|---|---|---|
| Enter and exit events | ✅ | ✅ |
| Dwell events | ✅ | ❌ |
| Zone options | All | [Some are ignored](#options) |
| Max monitored zones | 100 | 20 (`REGION_LIMIT_REACHED`) |
| Foreground notification (title, text, icon) | ✅ | Not needed |
| After a reboot or app update | The plugin registers the zones again | Handled by the OS |
| `isForegroundServiceRunning` | Whether the service runs | Whether it was started since the app was launched |

## Behaviour worth knowing

The points that surprise people most. [Behaviour in detail](doc/behaviour.md) has the rest: restarts,
updates, expiry, timing and background limits.

- **Failures do not throw.** Methods that return a `bool` resolve to `false`, both for invalid input and
  when the platform call fails. Check the result, and look for the reason in the
  [log](doc/troubleshooting.md).
- **The location and Google Location Accuracy must be on** in the Android location settings. While either
  is off, Google Play services can refuse to add zones, and no events arrive. Newer versions accept zones
  while the location is off, and the plugin [registers them again](doc/behaviour.md#restarts-and-updates-on-android)
  once it is on. Google Location Accuracy is off on a new emulator.
- **Call `startGeofencingService` on every start of the app** while geofencing is on, from `main()`.
  On iOS nothing else starts it again when the user opens the app. The plugin does so only when
  [iOS starts the app for a zone](doc/behaviour.md#ios-in-the-background).
- **A force stop removes the zones.** If the user force stops the app in the Android settings, add them
  again when the app is opened.
- **Revoking the background location permission stops the service** on Android 10 and newer. It does not
  start again by itself when the permission is back:
  [listen to the status](#knowing-when-something-is-in-the-way) and start it.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `addGeofenceZone` returns `false` | Read the logged reason. On Android often Google Location Accuracy is off (`1000`), or the precise location permission is missing |
| The permission request is denied without a dialog on iOS | permission_handler's [Podfile lines](#permissions) are missing |
| No events on an Android emulator | Location Accuracy is off, or the mode is `balanced` or `off`, which need a real phone |
| No events on iOS after the app was closed | `setPluginRegistrantCallback` is missing in `application(_:didFinishLaunchingWithOptions:)`, or "Always" was not granted |
| The iOS app crashes when the service starts | The `Location updates` background mode is missing |
| A car drives through a zone without an event | The zone is too narrow for the [location interval](#reducing-battery-use) |
| Events stopped after they worked before | The user took a permission away or turned location off. Check [`getGeofencingStatus`](#knowing-when-something-is-in-the-way) |
| Events come minutes late on Android | The mode is `balanced` or `off` |

[The troubleshooting guide](doc/troubleshooting.md) has more, with the error codes, and
[Testing](doc/testing.md) shows how to simulate movement and how to write unit tests.

## Leaving the permissions out of a build (Android)

Google Play asks for a declaration, and may ask for a video, when an app has the background location
or location foreground service permission. If one of your builds does not use geofencing, for example
one flavor or an urgent release, you can remove the plugin's entries from its manifest and keep the
dependency and your code.
**[How to leave them out](doc/google_play.md#leaving-the-permissions-out)** has the manifest to copy.

## Using an AI coding agent

The package ships an [agent skill](skills/geofence-foreground-service-integration/SKILL.md) that teaches
a coding agent to set the plugin up on both platforms and to avoid the usual mistakes. Install it into
your project with the Dart team's [skills](https://pub.dev/packages/skills) tool:

```bash
dart run skills@ get geofence_foreground_service --all
```

## How it is tested

[Device tests](https://github.com/byshy/geofence_foreground_service/blob/main/example/integration_test/device_test.dart)
check real geofence transitions on Android and iOS.
[Further scenarios](https://github.com/byshy/geofence_foreground_service/blob/main/example/integration_test/restart_scenario.dart)
cover the app being terminated on both platforms, and reboots and app updates on Android. They ran on
Android 8.0, 9 and 16 emulators and the iOS 26.5 simulator. The plugin was also driven through zones with
one Samsung phone (Android 17) and one iPhone (iOS 18.1).

## Upgrading

<a name="upgrading-from-15x"></a><a name="upgrading-from-13x"></a>
The [upgrade notes](doc/upgrading.md) list what to check when you come from 1.8.x, 1.5.x or 1.3.x. The
[changelog](CHANGELOG.md) has every change.

## Credits

The [workmanager](https://pub.dev/packages/workmanager) and
[flutter_foreground_task](https://pub.dev/packages/flutter_foreground_task) plugins were a great
source of inspiration for this one.

## Contributing

We welcome contributions. Please read **[CONTRIBUTING.md](CONTRIBUTING.md)** for pull request
expectations (including **small PRs** and a **maximum of 15 files** per PR), testing, changelog updates,
and review practices.
