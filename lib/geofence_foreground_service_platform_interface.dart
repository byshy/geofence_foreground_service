import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'constants/location_update_mode.dart';
import 'geofence_foreground_service_method_channel.dart';
import 'models/background_task_handlers.dart';
import 'models/geofencing_status.dart';
import 'models/notification_icon_data.dart';
import 'models/zone.dart';

/// The interface that platform implementations of this plugin extend.
///
/// Apps use `GeofenceForegroundService`. Replace [instance] with a fake to test
/// code that uses the plugin.
abstract class GeofenceForegroundServicePlatform extends PlatformInterface {
  /// Constructs a GeofenceForegroundServicePlatform.
  GeofenceForegroundServicePlatform() : super(token: _token);

  static final Object _token = Object();

  static GeofenceForegroundServicePlatform _instance =
      MethodChannelGeofenceForegroundService();

  /// The default instance of [GeofenceForegroundServicePlatform] to use.
  ///
  /// Defaults to [MethodChannelGeofenceForegroundService].
  static GeofenceForegroundServicePlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [GeofenceForegroundServicePlatform] when
  /// they register themselves.
  static set instance(GeofenceForegroundServicePlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// Starts the service. See `GeofenceForegroundService.startGeofencingService`.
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
    throw UnimplementedError(
      'startGeofencingService() has not been implemented.',
    );
  }

  /// Registers the handler for transitions, without their location.
  void handleTrigger({
    required BackgroundTriggerHandler backgroundTriggerHandler,
  }) {
    throw UnimplementedError('handleTrigger() has not been implemented.');
  }

  /// Registers the handler for transitions, with their location.
  void handleEvents({required GeofenceEventHandler onEvent}) {
    throw UnimplementedError('handleEvents() has not been implemented.');
  }

  /// Stops the service. The zones stay registered.
  Future<bool> stopGeofencingService() {
    throw UnimplementedError(
      'stopGeofencingService() has not been implemented.',
    );
  }

  /// Whether the service is running.
  Future<bool> isForegroundServiceRunning() {
    throw UnimplementedError(
      'isForegroundServiceRunning() has not been implemented.',
    );
  }

  /// Starts monitoring [zone].
  Future<bool> addGeofence({required Zone zone}) {
    throw UnimplementedError('addGeofence() has not been implemented.');
  }

  /// Starts monitoring all [zones], or none of them if one fails.
  Future<bool> addGeoFences({required List<Zone> zones}) {
    throw UnimplementedError('addGeoFences() has not been implemented.');
  }

  /// Stops monitoring the zone with the id [zoneId].
  Future<bool> removeGeofence({required String zoneId}) {
    throw UnimplementedError('removeGeofence() has not been implemented.');
  }

  /// Stops monitoring every zone.
  Future<bool> removeAllGeoFences() {
    throw UnimplementedError('removeAllGeoFences() has not been implemented.');
  }

  /// The ids of the zones that are being monitored.
  Future<Set<String>> getGeofenceZoneIds() {
    throw UnimplementedError('getGeofenceZoneIds() has not been implemented.');
  }

  /// Whether zones can be monitored right now.
  Future<GeofencingStatus> getGeofencingStatus() {
    throw UnimplementedError('getGeofencingStatus() has not been implemented.');
  }

  /// The current status, and then every change of it.
  Stream<GeofencingStatus> get onStatusChanged {
    throw UnimplementedError('onStatusChanged has not been implemented.');
  }
}
