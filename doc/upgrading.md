# Upgrading

The [changelog](../CHANGELOG.md) has the full list of changes. Coming from another package? See
[Migrating from geofence_service](migrating_from_geofence_service.md).

## From 1.10.x

No code changes are required in apps.

- **Listen to `onStatusChanged`** to notice that the user took a permission away or turned location off. See
  [Knowing when something is in the way](../README.md#knowing-when-something-is-in-the-way).
- **Test doubles** that use `implements GeofenceForegroundServicePlatform` must add `getGeofencingStatus` and
  `onStatusChanged`.

## From 1.9.x

No code changes are required.

- **iOS: the plugin starts the service again itself** when iOS launches the terminated app for a zone. If your
  background handler calls `startGeofencingService` only for that, you can remove the call. Keep the one in `main()`.
- **iOS: call `stopGeofencingService` when geofencing is off.** Otherwise a zone that is left registered makes the
  app keep running with `highAccuracy`, even if the app no longer starts the service.

## From 1.8.x

- **iOS: call `setPluginRegistrantCallback`** in `application(_:didFinishLaunchingWithOptions:)`, as in the
  [iOS setup](../README.md#-ios-setup). Without it, an event for which iOS launches a terminated app without
  a scene is lost. In 1.8.0 such an event was lost even with the call.
- **iOS: `highAccuracy`, the default, can use more battery.** The app keeps running after iOS relaunched it
  for a zone, once `startGeofencingService` is called again, and iOS can also launch a terminated app after
  it moved. If you only need the events, use `balanced` or `off` on iOS. See
  [iOS in the background](behaviour.md#ios-in-the-background).
- **Android: `highAccuracy` asks for a location every 5 seconds**, was 20. It misses fewer small zones but can
  use more battery. Pass `androidLocationInterval: const Duration(seconds: 20)` for the old interval.
- **Android: a handler that throws or times out no longer drops the events behind it.** The failed event
  itself is still not run again.
- **Android: `NotificationIconData.backgroundColor` now colors the notification icon.** It had no effect before,
  so remove it if you set it and prefer the old look.
- **Fakes and other platform implementations** that override `startGeofencingService` must add the
  `Duration? androidLocationInterval` parameter.
- **Android 8.0 and 9 are supported.** You can lower `minSdk` to 26, but do not have to.

## From 1.5.x

No code changes are required, but check these:

- **Tests that mock the old method channels** get no calls any more, because the plugin now uses
  typed messages. Mock `GeofenceForegroundServicePlatform.instance` instead, as in
  [Unit tests](testing.md#unit-tests).
- **A batch over Android's limit of 100 zones adds none of them.** Before, the zones up to the
  limit were added and the call returned `false`.
- **`removeGeofenceZone` on iOS returns `true` for an unknown id**, as on Android. Keep track of
  the ids yourself if you used `false` to mean "not found".
- **iOS handlers are limited to 3 minutes**, as on Android.
- **Android zones with an `expirationDuration`** added with 1.5.0 or older get their full duration
  once more on the first restore after the update, even if they had already expired.

## From 1.3.x

- **Polygon zones are a covering circle.** A zone with several coordinates is monitored as the
  smallest circle containing all of them, and `radius` is ignored for it. The circle is never
  smaller than the polygon but can be larger than in 1.3.x.
- **`polygonMarginMeters`** (default 0) widens that circle. Leave it at 0 to keep the exact
  covering circle.
- **iOS `ZONE_TOO_LARGE`:** a polygon larger than the OS maximum region distance is rejected
  instead of being clamped. Check the result of `addGeofenceZone` or split the polygon.
- **iOS initial state:** when there is no location fix yet, the initial `enter`/`exit` is retried
  and may arrive later than before. No code change is needed.
