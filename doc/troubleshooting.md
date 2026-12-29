# Troubleshooting

Start with these three:

1. **Check the result.** Most methods return `false` on failure instead of throwing.
2. **Read the log.** The reason is logged with `dart:developer`, so look in the debug console of your IDE
   or in DevTools, not in `print` output. The log's name ends in `_invalid` when the plugin rejected the
   input and in `_failure` when the platform call failed.
3. **Look in the device log too.** On Android run `adb logcat -s GeofenceService`: a service that could not
   start explains itself only there. On iOS look in the Xcode console.

`isInDebugMode: true` in `startGeofencingService` also shows a notification for every handler run.

## A zone cannot be added

| In the log | Platform | Meaning and fix |
|---|---|---|
| `1000` (`GEOFENCE_NOT_AVAILABLE`) | Android | The location or Google Location Accuracy is off. Ask the user to turn it on in the location settings |
| `1001` (`GEOFENCE_TOO_MANY_GEOFENCES`) | Android | The app already monitors 100 zones. Remove one first |
| `1004` (`GEOFENCE_INSUFFICIENT_LOCATION_PERMISSION`) | Android | Usually the background location permission is missing |
| `1005` (`GEOFENCE_REQUEST_TOO_FREQUENT`) | Android | Too many requests in a short time. Wait, then add the zones again |
| `permission_denied` | Android | The precise location permission (`ACCESS_FINE_LOCATION`) is not granted. The approximate one is not enough |
| `permission_denied` | iOS | The location permission is denied or restricted |
| `1` ("You have not properly initialized…") | Android | `startGeofencingService` was never called |
| `invalid_zone`, `invalid_arguments` | Android | A value of the zone, or of the call, was not accepted. The message says which |
| `525601`, `525602` | Android | Google Play services failed to add (`525601`) or remove (`525602`) a zone. The message has its own code, such as `1000` |
| `timeout` | Android | Google Play services did not answer within 30 seconds. It may still take effect later |
| `REGION_LIMIT_REACHED` | iOS | The app would monitor more than 20 zones |
| `ZONE_TOO_LARGE` | iOS | The circle around the polygon is larger than iOS can monitor. Split the polygon |
| `UNSUPPORTED_TRIGGERS` | iOS | The zone has only the `dwell` trigger, which iOS does not have |
| `MONITORING_UNAVAILABLE` | iOS | The device cannot monitor regions |
| `INVALID_COORDINATES`, `INVALID_RADIUS`, `invalidParameters error` | iOS | The zone's values were not accepted |

The plugin itself rejects a blank id, a duplicate id in one `addGeofenceZones` call, no coordinates, a
latitude outside -90 to 90, a longitude outside -180 to 180, a radius that is not greater than 0 and a
negative `polygonMarginMeters`.

## The permission request is denied without a dialog

- On iOS with CocoaPods, permission_handler needs `PERMISSION_LOCATION=1` in the Podfile. See
  [Permissions](../README.md#permissions).
- The user denied it permanently. Offer `openAppSettings()`.

## The service does not start

- **`startGeofencingService` returns `false`.** `callbackDispatcher` must be a top-level or static
  function. The channel id, title and text must not be blank, and `androidLocationInterval` must be at
  least 1 second.
- **It returns `true`, and a "Permission Required" notification appears.** The background location
  permission is missing (Android 10 and newer). `getGeofencingStatus` tells your app, see
  [Knowing when something is in the way](../README.md#knowing-when-something-is-in-the-way).
- **The iOS app crashes.** The `Location updates` background mode is missing. See the
  [iOS setup](../README.md#-ios-setup).

## The zone was added, but no event arrives

**On both platforms**

- A permission is missing, or location is off. Log `getGeofencingStatus()`: its `problems` name both.
- The device was already outside. By default a new zone reports only `enter`. See
  [Knowing the starting state](../README.md#knowing-the-starting-state).
- The dispatcher does not call `handleEvents` or `handleTrigger`, or it lacks
  `@pragma('vm:entry-point')`.

**On Android**

- The zone's id was already monitored, so Android stays silent about the starting state. Use
  `repeatInitialTrigger: true`.
- On an emulator: Google Location Accuracy is off, or `locationUpdateMode` is `balanced` or `off`. See
  [Testing](testing.md#moving-a-simulator-or-emulator).
- The location was off when the zone was added, or during a reboot or an app update. Once it is on again, open
  the app: the plugin then registers the zones again. See
  [Restarts and updates](behaviour.md#restarts-and-updates-on-android).
- The zone is too narrow for the speed of the device. See
  [Reducing battery use](../README.md#reducing-battery-use).
- The user force stopped the app, which removes its zones.
- An earlier handler returned `false` and is waiting to run again. Events behind it wait too.
- Your handler threw or took longer than 3 minutes. That event is not run again.

**On iOS**

- The app was terminated and does not call `setPluginRegistrantCallback` in
  `application(_:didFinishLaunchingWithOptions:)`.
- The user allowed the location only "While Using the App".

## A new mode or interval has no effect

Call `startGeofencingService` again with the new values. In 1.8.0 and older, Android kept the old mode
while the service was still running, also right after `stopGeofencingService`. Update the plugin, or wait a
few seconds between the stop and the start.

## Events arrive late

- With `balanced` or `off`, Android checks zones about every 5 minutes.
- `notificationResponsivenessMs` is set to a large value.
- A slow handler holds up the events after it.

## The notification shows the wrong icon

The plugin looks for `<resPrefix>_<name>` in the folder type of `resType`, so `ic`, `launcher` and `mipmap`
mean `res/mipmap-*/ic_launcher`. A misspelled name does not fail: the service starts without your icon.

## A handler cannot use another plugin on iOS

Call `setPluginRegistrantCallback` in the app delegate. It registers your plugins for the background
handler too.

## Still stuck?

[Open an issue](https://github.com/byshy/geofence_foreground_service/issues) with the platform and OS
version, the plugin and Flutter versions, the zone, and the log.
