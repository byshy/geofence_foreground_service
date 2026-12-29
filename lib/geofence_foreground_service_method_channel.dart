import 'dart:async';
import 'dart:developer';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:geofence_foreground_service/constants/geofence_event_type.dart';
import 'package:geofence_foreground_service/models/zone.dart';

import 'constants/location_update_mode.dart';
import 'geofence_foreground_service_platform_interface.dart';
import 'models/background_task_handlers.dart';
import 'models/geofence_event.dart';
import 'models/geofencing_status.dart';
import 'models/notification_icon_data.dart';
import 'src/message_mapping.dart';
import 'src/messages.g.dart';

/// An implementation of [GeofenceForegroundServicePlatform] that uses platform
/// channels.
class MethodChannelGeofenceForegroundService
    extends GeofenceForegroundServicePlatform {
  final GeofenceHostApi _hostApi = GeofenceHostApi();
  final GeofenceBackgroundHostApi _backgroundHostApi =
      GeofenceBackgroundHostApi();

  /// Runs [call] and maps any failure to `false`, logging it under [logName].
  Future<bool> _invokeBool(String logName, Future<bool> Function() call) async {
    try {
      return await call();
    } catch (e) {
      log(e.toString(), name: logName);
      return false;
    }
  }

  /// This method is used to start the geofencing foreground service
  @override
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
  }) async {
    final callback = PluginUtilities.getCallbackHandle(callbackDispatcher);

    if (callback == null) {
      // An `assert` would vanish in release builds and leave a confusing native failure.
      log(
        'The callbackDispatcher must be a top-level or static function so it '
        'can be used as a Flutter entry point.',
        name: 'startGeofencingService_failure',
      );
      return false;
    }

    return _invokeBool(
      'startGeofencingService_failure',
      () => _hostApi.startGeofencingService(
        StartServiceMessage(
          notificationChannelId: notificationChannelId,
          contentTitle: contentTitle,
          contentText: contentText,
          serviceId: serviceId,
          callbackHandle: callback.toRawHandle(),
          isInDebugMode: isInDebugMode,
          locationUpdateMode: locationUpdateModeToMessage(locationUpdateMode),
          androidLocationIntervalMs: androidLocationInterval?.inMilliseconds,
          iconData: notificationIconData == null
              ? null
              : notificationIconToMessage(notificationIconData),
        ),
      ),
    );
  }

  @override
  void handleTrigger({
    required BackgroundTriggerHandler backgroundTriggerHandler,
  }) => handleEvents(
    onEvent: (event) => backgroundTriggerHandler(event.zoneId, event.type),
  );

  @override
  void handleEvents({required GeofenceEventHandler onEvent}) {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();

    GeofenceBackgroundFlutterApi.setUp(_TriggerReceiver(onEvent));

    // Not awaited, as before: the native side starts the trigger when it gets this call.
    unawaited(_backgroundHostApi.backgroundChannelInitialized());
  }

  /// This method is used to stop the geofencing foreground service
  @override
  Future<bool> stopGeofencingService() => _invokeBool(
    'stopGeofencingService_failure',
    _hostApi.stopGeofencingService,
  );

  /// This method is used to check if the geofencing foreground service is running
  @override
  Future<bool> isForegroundServiceRunning() => _invokeBool(
    'isForegroundServiceRunning_failure',
    _hostApi.isForegroundServiceRunning,
  );

  /// This method is used to add a geofence area
  @override
  Future<bool> addGeofence({required Zone zone}) => _invokeBool(
    'addGeofence_failure',
    () => _hostApi.addGeofence(zoneToMessage(zone)),
  );

  /// This method is used to add several geofence areas in one call
  @override
  Future<bool> addGeoFences({required List<Zone> zones}) => _invokeBool(
    'addGeoFences_failure',
    () => _hostApi.addGeoFences(zones.map(zoneToMessage).toList()),
  );

  /// This method is used to remove a geofence area
  @override
  Future<bool> removeGeofence({required String zoneId}) => _invokeBool(
    'removeGeofence_failure',
    () => _hostApi.removeGeofence(zoneId),
  );

  /// This method is used to remove all geofence areas
  @override
  Future<bool> removeAllGeoFences() =>
      _invokeBool('removeAllGeoFences_failure', _hostApi.removeAllGeoFences);

  /// This method is used to get the ids of the monitored geofence areas
  @override
  Future<Set<String>> getGeofenceZoneIds() async =>
      (await _hostApi.getGeofenceZoneIds()).toSet();

  /// This method is used to find out whether zones can be monitored
  @override
  Future<GeofencingStatus> getGeofencingStatus() async =>
      statusFromMessage(await _hostApi.getGeofencingStatus());

  final StreamController<GeofencingStatus> _nativeStatuses =
      StreamController.broadcast(sync: true);

  @override
  late final Stream<GeofencingStatus> onStatusChanged = Stream.multi((
    listener,
  ) {
    GeofenceStatusFlutterApi.setUp(_StatusReceiver(_nativeStatuses.add));
    GeofencingStatus? last;
    void add(GeofencingStatus status) {
      if (listener.isClosed || status == last) return;
      last = status;
      listener.add(status);
    }

    // Listen first, so that no change is lost while the current status is read.
    final changes = _nativeStatuses.stream.listen(add);
    listener.onCancel = changes.cancel;
    getGeofencingStatus().then(
      add,
      onError: (Object error, StackTrace stackTrace) {
        if (!listener.isClosed) listener.addError(error, stackTrace);
      },
    );
  }, isBroadcast: true);
}

class _StatusReceiver implements GeofenceStatusFlutterApi {
  _StatusReceiver(this._onStatus);

  final void Function(GeofencingStatus status) _onStatus;

  @override
  Future<void> onStatusChanged(StatusMessage status) async =>
      _onStatus(statusFromMessage(status));
}

class _TriggerReceiver implements GeofenceBackgroundFlutterApi {
  _TriggerReceiver(this._handler);

  final GeofenceEventHandler _handler;

  @override
  Future<bool> onTrigger(
    String zoneId,
    String? eventType,
    LocationMessage? location,
  ) async {
    if (eventType == null) {
      log('Ignoring a trigger without an event type', name: 'handleTrigger');
      return false;
    }
    return _handler(
      GeofenceEvent(
        zoneId: zoneId,
        type: GeofenceEventType.findById(int.tryParse(eventType)),
        location: location == null ? null : locationFromMessage(location),
      ),
    );
  }
}
