// A tiny app for tool/run_device_tests.py's restart scenarios: the process
// being killed, a reboot, an app update and a revoked permission. Those end
// the app, so the handler reports through the system log instead of a test.
//
// On its first launch after install it starts the service and adds two zones
// on the location device_test.dart calls inside: "keep", and "expires" that
// ends after GEOFENCE_EXPIRY_SECONDS (default 120). Later launches change
// nothing, so opening the app does not redo the setup. They report every 2
// seconds that they still run: iOS suspends the app when the plugin does not
// start the service again. They do what the README says about a lost
// permission: report the status, and once a problem is solved start the service
// and add "keep" again.
//
// When "keep" is entered, the handler replaces it with "next", 2 km south: a
// zone that was added while the app was not running. When "next" is entered, the
// handler stops the service and then works for another 3 seconds.

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:geofence_foreground_service/constants/geofence_event_type.dart';
import 'package:geofence_foreground_service/exports.dart';
import 'package:geofence_foreground_service/geofence_foreground_service.dart';
import 'package:geofence_foreground_service/models/zone.dart';

const _expirySeconds = int.fromEnvironment(
  'GEOFENCE_EXPIRY_SECONDS',
  defaultValue: 120,
);

@pragma('vm:entry-point')
void callbackDispatcher() {
  final service = GeofenceForegroundService();
  service.handleEvents(
    onEvent: (event) async {
      // ignore: avoid_print
      print(
        'SCENARIO_EVENT ${event.zoneId}:${event.type.name} '
        'located=${event.location != null}',
      );
      if (event.zoneId == 'keep' && event.type.isEnter) {
        final removed = await service.removeGeofenceZone(zoneId: 'keep');
        final added = await service.addGeofenceZone(
          zone: Zone(
            id: 'next',
            radius: 200,
            coordinates: [LatLng.degree(37.4039983, -122.084)],
            triggers: const [GeofenceEventType.enter, GeofenceEventType.exit],
          ),
        );
        // ignore: avoid_print
        print('SCENARIO_SLID removed=$removed added=$added');
      } else if (event.zoneId == 'next' && event.type.isEnter) {
        await service.stopGeofencingService();
        await Future<void>.delayed(const Duration(seconds: 3));
        // ignore: avoid_print
        print('SCENARIO_FINISHED');
      }
      return true;
    },
  );
}

Future<bool> _start(GeofenceForegroundService service) =>
    service.startGeofencingService(
      notificationChannelId: 'restart_scenario',
      contentTitle: 'Restart scenario',
      contentText: 'Watching two zones',
      callbackDispatcher: callbackDispatcher,
    );

void _recoverFromProblems() {
  final service = GeofenceForegroundService();
  var hadProblem = false;
  service.onStatusChanged.listen((status) async {
    // ignore: avoid_print
    print(
      'SCENARIO_STATUS ${status.permission.name} '
      'problems=${status.problems.map((p) => p.name).join(',')} '
      'running=${status.isServiceRunning}',
    );
    if (!status.canMonitorZones) {
      hadProblem = true;
    } else if (hadProblem) {
      hadProblem = false;
      final started = await _start(service);
      final added = await service.addGeofenceZone(
        zone: Zone(
          id: 'keep',
          radius: 200,
          coordinates: [LatLng.degree(37.4219983, -122.084)],
          triggers: const [GeofenceEventType.enter, GeofenceEventType.exit],
        ),
      );
      // ignore: avoid_print
      print('SCENARIO_RECOVERED started=$started added=$added');
    }
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const Center(
      child: Text('restart scenario', textDirection: TextDirection.ltr),
    ),
  );

  final data = Directory.systemTemp.parent.path;
  final marker = File(
    Platform.isIOS
        ? '$data/Library/restart_scenario_ready'
        : '$data/restart_scenario_ready',
  );
  if (marker.existsSync()) {
    // ignore: avoid_print
    print('SCENARIO_RELAUNCHED');
    // ignore: avoid_print
    Timer.periodic(const Duration(seconds: 2), (_) => print('SCENARIO_ALIVE'));
    _recoverFromProblems();
    return;
  }

  final service = GeofenceForegroundService();
  final started = await _start(service);
  await service.removeAllGeoFences();
  final inside = LatLng.degree(37.4219983, -122.084);
  const triggers = [GeofenceEventType.enter, GeofenceEventType.exit];
  final added = await service.addGeofenceZones(
    zones: [
      Zone(id: 'keep', radius: 200, coordinates: [inside], triggers: triggers),
      Zone(
        id: 'expires',
        radius: 200,
        coordinates: [inside],
        triggers: triggers,
        expirationDuration: const Duration(seconds: _expirySeconds),
      ),
    ],
  );
  marker.writeAsStringSync('${DateTime.now()}');
  // ignore: avoid_print
  print('SCENARIO_READY started=$started added=$added');
}
