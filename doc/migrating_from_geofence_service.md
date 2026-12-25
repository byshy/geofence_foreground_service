# Migrating from geofence_service

[geofence_service](https://pub.dev/packages/geofence_service) is discontinued. This guide moves an
app to `geofence_foreground_service`.

## Is this the right replacement?

The two packages work differently, so decide this first.

| | geofence_service | geofence_foreground_service |
|---|---|---|
| How it detects a crossing | Compares a location stream with your geofences in Dart | The OS does it: Google Play services on Android, Core Location on iOS |
| Where your code runs | In the app's isolate, while the app is alive | In a background isolate, also when the app was terminated |
| Delay | Until the next location update (the `interval` option, 5 seconds by default) | Decided by the OS, from seconds to minutes |
| Battery | Continuous location updates | Also location updates by default, every 20 seconds on Android. Fewer or none with `LocationUpdateMode.balanced` or `off` |

Use this package when events must arrive while the app is in the background or terminated. If you
only need quick updates while the app is open, `geofence_service`'s author recommends
[geofencing_api](https://pub.dev/packages/geofencing_api), which is closer to the old API.

## What has no equivalent

- **Activity recognition** (`useActivityRecognition`, `Activity`). Use a separate package.
- **`remainingDistance`** and the location change listener. An event carries the location of the
  transition only, see `handleEvents`.
- **`data`** on a geofence. Store it yourself, with the zone id as the key.
- **`pause()` and `resume()`**. Remove the zones and add them again.
- **`interval`, `accuracy`, `statusChangeDelayMs` and `allowMockLocations`**. The OS decides when a
  crossing is reported, and mock locations are not filtered.
- **Error codes.** Adding and removing zones returns `false` on failure, and the reason is logged.

## Requirements

Flutter 3.44, Android 8.0 (`minSdk` 26) and iOS 13 or newer. You also need the background location
permission ("Always" on iOS, none before Android 10), which `geofence_service` did not need. Request it with
[permission_handler](https://pub.dev/packages/permission_handler).

## API mapping

| geofence_service | geofence_foreground_service |
|---|---|
| `GeofenceService.instance.setup(...)` and `start(list)` | `startGeofencingService(...)`, then `addGeofenceZones(zones: list)` |
| `Geofence` with one `GeofenceRadius` | `Zone` |
| `Geofence` with several `GeofenceRadius` | One `Zone` per radius, each with its own id |
| `addGeofenceStatusChangeListener` | `handleEvents` in the `callbackDispatcher` |
| `GeofenceStatus.ENTER` / `EXIT` | `GeofenceEventType.enter` / `exit` |
| `GeofenceStatus.DWELL` | `GeofenceEventType.dwell`, Android only |
| `loiteringDelayMs` | `Zone.dwellLoiteringDelay`, Android only |
| `addGeofence`, `addGeofenceList` | `addGeofenceZone`, `addGeofenceZones` |
| `removeGeofenceById` | `removeGeofenceZone` |
| `clearGeofenceList` | `removeAllGeoFences` |
| `stop()` (also clears the geofences) | `removeAllGeoFences()` and `stopGeofencingService()` |

Android monitors at most 100 zones per app and iOS 20. Every radius you split into its own zone
counts.

## Before

```dart
final service = GeofenceService.instance.setup(loiteringDelayMs: 60000);

service.addGeofenceStatusChangeListener((geofence, radius, status, location) async {
  print('${geofence.id} ${radius.id}: $status');
});

await service.start([
  Geofence(
    id: 'office',
    latitude: 35.103422,
    longitude: 129.036023,
    radius: [
      GeofenceRadius(id: 'near', length: 100),
      GeofenceRadius(id: 'far', length: 250),
    ],
  ),
]);
```

## After

```dart
import 'package:geofence_foreground_service/geofencing.dart';

// Top level, because it runs in a background isolate. It cannot use your app's state.
@pragma('vm:entry-point')
void callbackDispatcher() {
  GeofenceForegroundService().handleEvents(
    onEvent: (event) async {
      print('${event.zoneId}: ${event.type.name}');
      return true;
    },
  );
}

Future<bool> startGeofencing() async {
  final service = GeofenceForegroundService();
  final started = await service.startGeofencingService(
    notificationChannelId: 'geofencing',
    contentTitle: 'Geofencing is on',
    contentText: 'You will be notified when you arrive or leave',
    callbackDispatcher: callbackDispatcher,
  );
  if (!started) return false;

  final office = LatLng.degree(35.103422, 129.036023);
  return service.addGeofenceZones(
    zones: [
      for (final (name, radius) in [('near', 100.0), ('far', 250.0)])
        Zone(
          id: 'office-$name',
          radius: radius,
          coordinates: [office],
          dwellLoiteringDelay: const Duration(minutes: 1),
        ),
    ],
  );
}
```

`geofence_service` started from scratch on every launch. Here zones stay registered between
launches, so remove the ones you no longer need. `getGeofenceZoneIds()` lists them.
