// The app that tool/measure_usage.py measures. It runs the service in one
// locationUpdateMode with one zone, and does nothing else.
//
// What to run comes from the initial route on Android, so that every mode is
// measured with the same build: /usage?mode=balanced&lat=1.5&lng=2.5. On iOS it
// comes from --dart-define=USAGE_ROUTE. The mode "baseline" does not start the
// service. Without lat and lng no zone is added.

import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:geofence_foreground_service/constants/location_update_mode.dart';
import 'package:geofence_foreground_service/exports.dart';
import 'package:geofence_foreground_service/geofence_foreground_service.dart';
import 'package:geofence_foreground_service/models/zone.dart';
import 'package:permission_handler/permission_handler.dart';

const _definedRoute = String.fromEnvironment('USAGE_ROUTE');

@pragma('vm:entry-point')
void callbackDispatcher() {
  GeofenceForegroundService().handleEvents(onEvent: (_) async => true);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final route = Uri.parse(
    _definedRoute.isNotEmpty
        ? _definedRoute
        : PlatformDispatcher.instance.defaultRouteName,
  );
  final result = await _run(route.queryParameters);
  // ignore: avoid_print
  print('USAGE_READY $result');
  runApp(Center(child: Text(result, textDirection: TextDirection.ltr)));
}

Future<String> _run(Map<String, String> options) async {
  final mode = options['mode'] ?? '';
  final service = GeofenceForegroundService();
  if (await service.isForegroundServiceRunning()) {
    await service.stopGeofencingService();
  }
  await service.removeAllGeoFences();
  if (mode == 'baseline') return 'mode=baseline started=false zone=none';
  if (!LocationUpdateMode.values.any((m) => m.wireName == mode)) {
    return 'mode=unknown started=false zone=none';
  }

  await Permission.locationWhenInUse.request();
  await Permission.locationAlways.request();
  final started = await service.startGeofencingService(
    notificationChannelId: 'usage',
    contentTitle: 'Measuring $mode',
    contentText: 'Leave the phone alone until you collect the result',
    callbackDispatcher: callbackDispatcher,
    locationUpdateMode: LocationUpdateMode.fromWireName(mode),
  );
  final lat = double.tryParse(options['lat'] ?? '');
  final lng = double.tryParse(options['lng'] ?? '');
  if (lat == null || lng == null) {
    return 'mode=$mode started=$started zone=none';
  }
  final added = await service.addGeofenceZone(
    zone: Zone(
      id: 'usage',
      radius: 200,
      coordinates: [LatLng.degree(lat, lng)],
    ),
  );
  return 'mode=$mode started=$started zone=${added ? 'added' : 'failed'}';
}
