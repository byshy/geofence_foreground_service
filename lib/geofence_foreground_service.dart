import 'dart:developer';

import 'geofence_foreground_service_platform_interface.dart';
import 'constants/location_update_mode.dart';
import 'models/background_task_handlers.dart';
import 'models/geofencing_status.dart';
import 'models/notification_icon_data.dart';
import 'models/zone.dart';

/// Monitors geofence zones and runs a Dart callback when the device enters or
/// leaves one, also when the app is in the background or was terminated.
///
/// Call [startGeofencingService] first, then add zones with [addGeofenceZone]
/// or [addGeofenceZones]. The app must have been granted the location and
/// background location permissions; on Android the plugin does not request them.
class GeofenceForegroundService {
  /// Returns the shared instance.
  factory GeofenceForegroundService() => _instance;

  GeofenceForegroundService._internal();

  static final GeofenceForegroundService _instance =
      GeofenceForegroundService._internal();

  /// Starts the geofencing service
  /// This method initiates a geofencing service that monitors the provided geographic areas by [addGeofenceZone].
  /// Parameters:
  ///   - notificationChannelId (String, required): The ID of the notification channel for geofencing notifications.
  ///   - contentTitle (String, required): The title of geofencing-related notifications.
  ///   - contentText (String, required): The content text of geofencing-related notifications.
  ///   - serviceId (int, optional): An optional ID for the geofencing service.
  ///   - notificationIconData ([NotificationIconData], optional): An optional object for specifying the icon used in the mandatory geofencing service foreground notification.
  ///   - locationUpdateMode ([LocationUpdateMode], optional): how much location work the service does while running. Defaults to [LocationUpdateMode.highAccuracy]; use [LocationUpdateMode.balanced] or [LocationUpdateMode.off] to save battery.
  ///   - androidLocationInterval ([Duration], optional): how often the service asks for a location on Android with [LocationUpdateMode.highAccuracy]. Defaults to 5 seconds, and must be at least 1 second. A longer interval can save battery, but a zone that the device crosses between two locations gives no event. Ignored in the other modes and on iOS. To change it, or the mode, call this method again.
  /// Returns:
  ///   A `Future<bool>` that resolves to true if the service was started successfully; otherwise, false.
  Future<bool> startGeofencingService({
    required String notificationChannelId,
    required String contentTitle,
    required String contentText,
    int? serviceId,
    required void Function() callbackDispatcher,
    bool isInDebugMode = false,
    NotificationIconData? notificationIconData,
    LocationUpdateMode locationUpdateMode = LocationUpdateMode.highAccuracy,
    Duration? androidLocationInterval,
  }) {
    if (notificationChannelId.trim().isEmpty ||
        contentTitle.trim().isEmpty ||
        contentText.trim().isEmpty) {
      log(
        'notificationChannelId, contentTitle and contentText must not be blank',
        name: 'startGeofencingService_invalid',
      );
      return Future<bool>.value(false);
    }
    if (androidLocationInterval != null &&
        androidLocationInterval < const Duration(seconds: 1)) {
      log(
        'androidLocationInterval must be at least 1 second',
        name: 'startGeofencingService_invalid',
      );
      return Future<bool>.value(false);
    }
    return GeofenceForegroundServicePlatform.instance.startGeofencingService(
      notificationChannelId: notificationChannelId,
      contentTitle: contentTitle,
      contentText: contentText,
      serviceId: serviceId,
      callbackDispatcher: callbackDispatcher,
      isInDebugMode: isInDebugMode,
      notificationIconData: notificationIconData,
      locationUpdateMode: locationUpdateMode,
      androidLocationInterval: androidLocationInterval,
    );
  }

  /// Registers the handler for geofence transitions. Call it from the
  /// `callbackDispatcher` given to [startGeofencingService].
  ///
  /// Use [handleEvents] instead to also get the location of the transition.
  /// Call only one of the two: the last call wins.
  void handleTrigger({
    required BackgroundTriggerHandler backgroundTriggerHandler,
  }) {
    GeofenceForegroundServicePlatform.instance.handleTrigger(
      backgroundTriggerHandler: backgroundTriggerHandler,
    );
  }

  /// Like [handleTrigger], with the location the transition was detected at.
  ///
  /// Events are handled one at a time, in order. The handler can add and remove
  /// zones, also when the app was terminated.
  void handleEvents({required GeofenceEventHandler onEvent}) {
    GeofenceForegroundServicePlatform.instance.handleEvents(onEvent: onEvent);
  }

  /// Stops the geofencing service
  ///
  /// Can be called from the background handler. On Android the service, and its
  /// notification, stay until the handlers that are running or queued have
  /// finished, for up to 3.5 minutes. The future does not wait for that.
  ///
  /// Parameters: None.
  /// Returns: A `Future<bool>` that resolves to true if the service was stopped successfully; otherwise, false.
  Future<bool> stopGeofencingService() {
    return GeofenceForegroundServicePlatform.instance.stopGeofencingService();
  }

  /// Checks if the geofencing service is running
  ///
  /// Parameters: None.
  /// Returns: A `Future<bool>` that resolves to true if the service is running; otherwise, false.
  Future<bool> isForegroundServiceRunning() {
    return GeofenceForegroundServicePlatform.instance
        .isForegroundServiceRunning();
  }

  /// Adds a geofence zone for monitoring
  /// This method adds a geofence zone to be monitored by the geofencing service.
  /// A zone with several coordinates is monitored as the smallest circle that covers them.
  /// Parameters:
  ///   - zone (Zone, required): The geofence zone configuration to add.
  /// Returns: A `Future<bool>` that resolves to true if the zone was added successfully; otherwise, false.
  Future<bool> addGeofenceZone({required Zone zone}) {
    final problem = _validateZone(zone);
    if (problem != null) {
      log(problem, name: 'addGeofenceZone_invalid');
      return Future<bool>.value(false);
    }
    return GeofenceForegroundServicePlatform.instance.addGeofence(zone: zone);
  }

  /// Adds several geofence zones in one call.
  ///
  /// Every zone is validated first; if any is invalid, or two zones share an
  /// id, nothing is registered and the future resolves to false. An empty list
  /// is a no-op that resolves to true.
  ///
  /// If the platform fails to register one of the zones, the zones already
  /// registered by this call are rolled back (best effort) and the future
  /// resolves to false. An initial trigger may have fired for them by then.
  ///
  /// Parameters:
  ///   - zones (`List<Zone>`, required): The geofence zones to add.
  /// Returns: A `Future<bool>` that resolves to true if all zones were added successfully; otherwise, false.
  Future<bool> addGeofenceZones({required List<Zone> zones}) {
    if (zones.isEmpty) {
      return Future<bool>.value(true);
    }

    final seenIds = <String>{};
    for (final zone in zones) {
      final problem = _validateZone(zone);
      if (problem != null) {
        log(problem, name: 'addGeofenceZones_invalid');
        return Future<bool>.value(false);
      }
      if (!seenIds.add(zone.id)) {
        log('Duplicate zone id "${zone.id}"', name: 'addGeofenceZones_invalid');
        return Future<bool>.value(false);
      }
    }

    return GeofenceForegroundServicePlatform.instance.addGeoFences(
      zones: zones,
    );
  }

  /// Removes a geofence zone
  ///
  /// Parameters:
  ///   - zoneId (String, required): The ID of the geofence zone to remove.
  /// Returns: A `Future<bool>` that resolves to true if the zone was removed or
  ///   was not being monitored in the first place; false if removal failed.
  Future<bool> removeGeofenceZone({required String zoneId}) {
    if (zoneId.trim().isEmpty) {
      log('zoneId must not be blank', name: 'removeGeofenceZone_invalid');
      return Future<bool>.value(false);
    }
    return GeofenceForegroundServicePlatform.instance.removeGeofence(
      zoneId: zoneId,
    );
  }

  /// Removes all geofence zones
  ///
  /// Parameters: None.
  /// Returns: A `Future<bool>` that resolves to true if all zones were removed successfully; otherwise, false.
  Future<bool> removeAllGeoFences() {
    return GeofenceForegroundServicePlatform.instance.removeAllGeoFences();
  }

  /// Returns the ids of the zones that are being monitored.
  ///
  /// Includes zones added in earlier runs of the app. On Android, zones whose
  /// `expirationDuration` has passed are left out.
  ///
  /// On Android this is what the plugin has recorded, because Google Play
  /// services cannot list geofences. Zones that Play services removed itself,
  /// for example after the user force stopped the app, are still listed. Add a
  /// zone again to be sure that it is monitored.
  ///
  /// Unlike the other methods this throws a `PlatformException` when the
  /// platform call fails, so that a failure is not mistaken for "no zones".
  Future<Set<String>> getGeofenceZoneIds() {
    return GeofenceForegroundServicePlatform.instance.getGeofenceZoneIds();
  }

  /// Returns whether zones can be monitored right now, and what is in the way
  /// if not: a missing permission, or location being turned off.
  ///
  /// Check it when the app opens. When the user takes a permission away,
  /// Android ends the app, so nothing can tell your code at that moment.
  ///
  /// Once the problem is solved, call [startGeofencingService] and add the
  /// zones again.
  ///
  /// Google Location Accuracy on Android is not covered. While that is off,
  /// adding a zone resolves to false.
  ///
  /// Like [getGeofenceZoneIds] this throws a `PlatformException` when the
  /// platform call fails.
  Future<GeofencingStatus> getGeofencingStatus() {
    return GeofenceForegroundServicePlatform.instance.getGeofencingStatus();
  }

  /// The current [GeofencingStatus], followed by a new one whenever it changes.
  ///
  /// Every listener gets the current status first, so listening when the app
  /// starts also covers what happened while it was not running. Changes arrive
  /// only while the app runs; a permission changed in the system settings can
  /// be reported once the user is back in the app.
  Stream<GeofencingStatus> get onStatusChanged =>
      GeofenceForegroundServicePlatform.instance.onStatusChanged;
}

/// Returns why [zone] cannot be monitored, or null when it is valid.
String? _validateZone(Zone zone) {
  if (zone.id.trim().isEmpty) {
    return 'Zone id must not be blank';
  }
  if (!zone.radius.isFinite || zone.radius <= 0) {
    return 'Zone "${zone.id}" radius must be a finite number greater than 0';
  }
  if (!zone.polygonMarginMeters.isFinite || zone.polygonMarginMeters < 0) {
    return 'Zone "${zone.id}" polygonMarginMeters must be a finite number '
        '0 or more';
  }
  if (zone.coordinates.isEmpty) {
    return 'Zone "${zone.id}" must have at least one coordinate';
  }
  for (final coordinate in zone.coordinates) {
    final latitude = coordinate.latitude.degrees;
    final longitude = coordinate.longitude.degrees;
    if (!latitude.isFinite || latitude < -90 || latitude > 90) {
      return 'Zone "${zone.id}" has a latitude outside -90..90: $latitude';
    }
    if (!longitude.isFinite || longitude < -180 || longitude > 180) {
      return 'Zone "${zone.id}" has a longitude outside -180..180: $longitude';
    }
  }
  return null;
}
