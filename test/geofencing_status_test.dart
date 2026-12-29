import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geofence_foreground_service/geofence_foreground_service_method_channel.dart';
import 'package:geofence_foreground_service/geofence_foreground_service_platform_interface.dart';
import 'package:geofence_foreground_service/geofencing.dart';
import 'package:geofence_foreground_service/src/messages.g.dart';

import 'support/fake_geofence_foreground_service_platform.dart';

const _statusChannel =
    'dev.flutter.pigeon.geofence_foreground_service.GeofenceHostApi.getGeofencingStatus';
const _changeChannel =
    'dev.flutter.pigeon.geofence_foreground_service.GeofenceStatusFlutterApi.onStatusChanged';

GeofencingStatus _status({
  GeofencingPermission permission = GeofencingPermission.always,
  bool precise = true,
  bool locationOn = true,
  bool running = true,
}) => GeofencingStatus(
  permission: permission,
  isPreciseLocationAllowed: precise,
  isLocationTurnedOn: locationOn,
  isServiceRunning: running,
);

StatusMessage _message({
  PermissionMessage permission = PermissionMessage.always,
  bool precise = true,
  bool locationOn = true,
  bool running = true,
}) => StatusMessage(
  permission: permission,
  isPreciseLocationAllowed: precise,
  isLocationTurnedOn: locationOn,
  isServiceRunning: running,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const codec = GeofenceHostApi.pigeonChannelCodec;

  group('problems', () {
    test('is empty when everything is allowed', () {
      expect(_status().problems, isEmpty);
      expect(_status().canMonitorZones, isTrue);
    });

    test('does not include a service that does not run', () {
      expect(_status(running: false).canMonitorZones, isTrue);
    });

    for (final permission in [
      GeofencingPermission.denied,
      GeofencingPermission.notDetermined,
    ]) {
      test('names only the location permission when it is $permission', () {
        final status = _status(permission: permission, precise: false);
        expect(status.problems, {GeofencingProblem.locationPermissionMissing});
        expect(status.canMonitorZones, isFalse);
      });
    }

    test('names every separate problem', () {
      expect(
        _status(
          permission: GeofencingPermission.whileInUse,
          precise: false,
          locationOn: false,
        ).problems,
        {
          GeofencingProblem.backgroundPermissionMissing,
          GeofencingProblem.preciseLocationMissing,
          GeofencingProblem.locationTurnedOff,
        },
      );
    });

    test('names a missing precise location with permission to always', () {
      expect(_status(precise: false).problems, {
        GeofencingProblem.preciseLocationMissing,
      });
    });
  });

  test('statuses are equal when all their values are', () {
    expect(_status(), _status());
    expect(_status().hashCode, _status().hashCode);
    for (final other in [
      _status(permission: GeofencingPermission.denied),
      _status(precise: false),
      _status(locationOn: false),
      _status(running: false),
    ]) {
      expect(other, isNot(_status()));
    }
  });

  group('method channel', () {
    late MethodChannelGeofenceForegroundService platform;

    void answer(FutureOr<StatusMessage> Function() status) {
      messenger.setMockMessageHandler(_statusChannel, (_) async {
        try {
          return codec.encodeMessage(<Object?>[await status()]);
        } on PlatformException catch (e) {
          return codec.encodeMessage(<Object?>[e.code, e.message, e.details]);
        }
      });
    }

    Future<void> change(StatusMessage status) =>
        messenger.handlePlatformMessage(
          _changeChannel,
          codec.encodeMessage(<Object?>[status]),
          (_) {},
        );

    setUp(() => platform = MethodChannelGeofenceForegroundService());
    tearDown(() => messenger.setMockMessageHandler(_statusChannel, null));

    test('getGeofencingStatus maps every value', () async {
      for (final permission in PermissionMessage.values) {
        answer(() => _message(permission: permission));
        expect(
          (await platform.getGeofencingStatus()).permission.name,
          permission.name,
        );
      }
      answer(() => _message(precise: false));
      expect(await platform.getGeofencingStatus(), _status(precise: false));
      answer(() => _message(locationOn: false));
      expect(await platform.getGeofencingStatus(), _status(locationOn: false));
      answer(() => _message(running: false));
      expect(await platform.getGeofencingStatus(), _status(running: false));
    });

    test('getGeofencingStatus throws when the platform fails', () async {
      answer(() => throw PlatformException(code: 'status_unavailable'));
      await expectLater(
        platform.getGeofencingStatus(),
        throwsA(isA<PlatformException>()),
      );
    });

    test('onStatusChanged gives the current status, then changes', () async {
      answer(_message);
      final received = <GeofencingStatus>[];
      final subscription = platform.onStatusChanged.listen(received.add);
      await pumpEventQueue();
      await change(_message()); // a repeat
      await change(_message(permission: PermissionMessage.whileInUse));
      await change(_message(permission: PermissionMessage.whileInUse));
      await change(_message());
      await pumpEventQueue();
      expect(received, [
        _status(),
        _status(permission: GeofencingPermission.whileInUse),
        _status(),
      ]);

      await subscription.cancel();
      await change(_message(locationOn: false));
      expect(received, hasLength(3));
    });

    test('a later listener also gets the current status first', () async {
      answer(_message);
      final first = platform.onStatusChanged.listen((_) {});
      await pumpEventQueue();
      answer(() => _message(running: false));
      expect(await platform.onStatusChanged.first, _status(running: false));
      await first.cancel();
    });

    test('a failed first status is an error, and changes still come', () async {
      answer(() => throw PlatformException(code: 'status_unavailable'));
      final received = <GeofencingStatus>[];
      final errors = <Object>[];
      final subscription = platform.onStatusChanged.listen(
        received.add,
        onError: errors.add,
      );
      await pumpEventQueue();
      expect(errors, [isA<PlatformException>()]);
      await change(_message(locationOn: false));
      await pumpEventQueue();
      expect(received, [_status(locationOn: false)]);
      await subscription.cancel();
    });

    test('nothing arrives when cancelled before the first status', () async {
      final reply = Completer<StatusMessage>();
      answer(() => reply.future);
      final received = <GeofencingStatus>[];
      final subscription = platform.onStatusChanged.listen(received.add);
      await subscription.cancel();
      reply.complete(_message());
      await pumpEventQueue();
      expect(received, isEmpty);
    });
  });

  test('the service hands both calls to the platform', () async {
    final initial = GeofenceForegroundServicePlatform.instance;
    addTearDown(() => GeofenceForegroundServicePlatform.instance = initial);
    GeofenceForegroundServicePlatform.instance =
        FakeGeofenceForegroundServicePlatform();
    final service = GeofenceForegroundService();
    expect(await service.getGeofencingStatus(), _status(running: false));
    expect(await service.onStatusChanged.first, _status(running: false));
  });
}
