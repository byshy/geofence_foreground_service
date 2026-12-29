# Behaviour in detail

What the plugin and the OS do in the less obvious cases. The [README](../README.md) covers the everyday
use, and [Troubleshooting](troubleshooting.md) starts from a symptom.

- [Polygons](#polygons)
- [Restarts and updates on Android](#restarts-and-updates-on-android)
- [Expiry on Android](#expiry-on-android)
- [Permissions and settings on Android](#permissions-and-settings-on-android)
- [The geofencing status](#the-geofencing-status)
- [Starting state on iOS](#starting-state-on-ios)
- [iOS in the background](#ios-in-the-background)
- [Failures and timeouts](#failures-and-timeouts)

## Polygons

![One coordinate is a circle with your radius. Several coordinates are monitored as the smallest circle that covers every point, optionally widened by polygonMarginMeters.](https://raw.githubusercontent.com/byshy/geofence_foreground_service/main/assets/images/zones.svg)

A zone with several coordinates is monitored as the **smallest circle that covers all of them**, widened
by `polygonMarginMeters` (default 0), on both platforms. `radius` is ignored for such a zone, but it must
still be a number greater than 0.

The device does not use the polygon's outline, so a server that does an exact point-in-polygon test can
disagree with it. The circle is never smaller than the polygon: a point outside the polygon can count as
*inside*, but a point in the polygon is always in the circle. How far the circle reaches beyond the
outline depends on the shape. It is a little for a square, and a lot for a long, thin or L-shaped polygon.
Raise `polygonMarginMeters` to absorb GPS jitter at the edge.

### Checking the exact outline

`enter` fires once, when the device crosses the **circle**. At that moment it is often still outside the
polygon, and no second event comes when it crosses the polygon's own edge. A handler that drops the event
because its [location](../README.md#getting-the-location-of-an-event) is outside the polygon can therefore
miss a real visit.

If you need the exact shape:

- Treat `enter` as "close to the polygon", and check the device's location against the outline in your own
  code until `exit` arrives. The plugin does not provide this check or a stream of locations.
- On Android a `dwell` event can serve as one later check, after `dwellLoiteringDelay`.
- Or cover a long or L-shaped area with several smaller zones, which follow the outline more closely. Each
  one counts towards the [zone limit](../README.md#platform-differences) and sends its own events.

On iOS a circle cannot be larger than the OS maximum (`maximumRegionMonitoringDistance`):

- A **polygon** that needs a larger one is rejected with `ZONE_TOO_LARGE`, instead of being monitored
  smaller than its outline.
- A **single point** with a larger `radius` is monitored with the maximum.

## Restarts and updates on Android

Google Play services drops geofences on a reboot and on an app update. The plugin stores the zones and
registers them again.

- Registering a zone again also reports its [initial event](../README.md#knowing-the-starting-state) again,
  after a reboot as well as after an update. With the default `initialTrigger`, a device that is in the zone
  at that moment gets another `enter`, so your handler should cope with a repeated event.
- After an **app update** this happens about 5 seconds later, because Google Play services is still
  dropping the old ones until then.
- Some phones (seen on Samsung) do not tell an app that was open during its update that it was updated.
  Its zones then come back when the app is next opened.
- If the user **force stops** the app in the Android settings, Google Play services removes its zones. Add
  them again when the app is opened.
- On **Android 12+** the system does not let a killed service restart itself from the background, so the
  foreground notification and location updates only come back with the next geofence transition or when
  the app is opened and calls `startGeofencingService`. Geofence registrations themselves are unaffected.
- If **location is off** during a reboot or an app update, or when you add a zone, Google Play services does
  not watch the zones, also not once location is on again. The plugin then registers them again as soon as
  location is on if the app is running, and otherwise when it is next opened. On **Android 14+** the service
  does not start in the background while location is off either; it comes back with the next geofence
  transition or when the app is opened, and sometimes already together with the zones.
- If registering a zone again fails, for example because Google Location Accuracy is off, the plugin tries again
  when the app is next opened.

## Expiry on Android

`expirationDuration` counts from when you added the zone. A reboot or an app update registers the zone
again for the time it has left, and removes it if it has already expired. A zone saved by a plugin version
that did not record when it was added (1.5.0 or older) gets its full duration once more, counted from the
first reboot or update after upgrading.

## Permissions and settings on Android

- The background location permission is required on Android 10 and newer. If it is missing or revoked, the
  service stops and posts a "Permission Required" notification. `startGeofencingService` can still
  return `true` then, because the service checks it only after it started, so check
  `getGeofencingStatus` first. Android 8 and 9 do not have it: the location permission includes the background there.
- Google Play services refuses to add zones while the location, or **Google Location Accuracy** in the
  location settings, is off. Adding a zone then returns `false`, and the log says `1000`
  (`GEOFENCE_NOT_AVAILABLE`). Ask the user to turn it on. It is off on a new emulator. Newer versions (seen
  in 26.49) accept a zone while the location is off, and the plugin registers it again once it is on.

## The geofencing status

[`getGeofencingStatus` and `onStatusChanged`](../README.md#knowing-when-something-is-in-the-way) report the
permissions, whether location is on, and whether the service runs.

- Changes arrive only while the app runs. A permission that was changed in the system settings is reported
  when the user comes back to the app.
- **Android ends the app when a permission is taken away.** The next start of the app reports it. Google Play
  services keeps the zones meanwhile, but the service stays stopped until the app starts it.
- iOS lets the app run on, so a running app is told at once.
- On iOS the permission is `notDetermined` until the user has answered the prompt that
  `startGeofencingService` shows. While Location Services are off for the whole device, iOS reports it as
  `denied`, whatever the user chose for the app.
- iOS also reports "Always" while it is provisional: the user has not confirmed it yet, and iOS asks later.
- Every engine has its own stream, so it works in the background handler too.
- The status knows nothing about Google Location Accuracy, the background mode in the iOS app's `Info.plist`,
  or battery restrictions of the phone's maker.

## Starting state on iOS

The [initial state](../README.md#knowing-the-starting-state) is asked of Core Location when the zone is
added. If it cannot answer yet (no location fix), the plugin asks again on every location update and every
2 seconds, up to 10 times (the timer covers `LocationUpdateMode.off`). Past that, no initial event is
reported and later `enter` and `exit` events still arrive.

## iOS in the background

Call `startGeofencingService` on every start of the app, also when iOS started it in the background.
`main()` is the place for it. When iOS starts the app for a zone, the plugin also starts the service again itself,
in the mode of the last call and until `stopGeofencingService` is called. This covers a start without a scene, where
`main()` does not run and only your handler does.

| Mode | After iOS started the app for a zone |
|---|---|
| `highAccuracy` | The app keeps running and getting locations |
| `balanced` or `off`, or the service was stopped | iOS suspends the app about 10 seconds after the event |

With `highAccuracy` iOS can also launch a terminated app after it moved about 500 meters.
`stopGeofencingService` ends both.

`startGeofencingService` returns `true` on iOS even if the user has not allowed the location. Adding a
zone fails while the permission is denied.

## Failures and timeouts

- Methods that return a `bool` resolve to `false` (and log the reason with `dart:developer`) instead of
  throwing, both for invalid input and when the platform call fails, for example because of a missing
  permission or the zone limit. `getGeofenceZoneIds` and `getGeofencingStatus` are the
  exceptions: they throw a `PlatformException`.
- On Android the reason why the service could not start is only in logcat, under the tag `GeofenceService`.
- On iOS a zone can still fail after `addGeofenceZone` returned `true`, because Core Location reports some
  errors later. The device log then says `Region monitoring failed for <id>`. This also happens to a zone that is
  added before the user has answered the location prompt. That one works once the user allows the location.
- On Android, adding or removing a zone fails if Google Play services does not answer within 30 seconds.
  The request cannot be cancelled, so it may still take effect later.
- Calls that add or remove zones run one at a time on Android, in the order they were made.
