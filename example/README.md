# geofence_foreground_service_example

Shows how to ask for the permissions, start the service and add a circle and a polygon with
[geofence_foreground_service](https://pub.dev/packages/geofence_foreground_service).

## Run it

The example needs Flutter 3.47 or newer. The plugin itself needs only 3.44.

```bash
flutter run
```

1. Tap **Create Circular London Geofence** (1000 m around 51.509865, -0.118092) or **Create Polygon Times
   Square Geofence**.
2. Allow the location "Always" and the notifications.
3. [Move the device](https://github.com/byshy/geofence_foreground_service/blob/main/doc/testing.md#moving-a-simulator-or-emulator)
   into the zone. On an Android emulator turn on Google Location Accuracy first.

The app runs with `isInDebugMode: true`, so a notification reports every event. On iOS put the app in
the background to see it.

To try another location mode, add `--dart-define=LOCATION_MODE=balanced` (or `off`).

## Where to look

- [`lib/main.dart`](lib/main.dart): the handler, the permissions, the service and the zones
- [`ios/Runner/AppDelegate.swift`](ios/Runner/AppDelegate.swift) and
  [`ios/Runner/Info.plist`](ios/Runner/Info.plist): the iOS setup
- [`integration_test`](integration_test): tests with real geofence transitions, run with
  `tool/run_device_tests.py`
