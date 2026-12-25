import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geofence_foreground_service/geofence_foreground_service_platform_interface.dart';
import 'package:geofence_foreground_service/geofencing.dart';
import 'package:geofence_foreground_service_example/main.dart';
import 'package:material_ui/material_ui.dart';

const _permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
const _denied = 0;
const _granted = 1;

/// Records what the app asks the plugin to do.
class _FakePlatform extends GeofenceForegroundServicePlatform {
  int starts = 0;
  final zones = <Zone>[];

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
    starts++;
    return true;
  }

  @override
  Future<bool> addGeofence({required Zone zone}) async {
    zones.add(zone);
    return true;
  }
}

void main() {
  late _FakePlatform platform;

  void answerPermissionsWith(WidgetTester tester, int status) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _permissions,
      (call) async => switch (call.method) {
        'checkPermissionStatus' => status,
        'requestPermissions' => {
          for (final permission in call.arguments as List) permission: status,
        },
        _ => null,
      },
    );
  }

  setUp(() {
    platform = _FakePlatform();
    GeofenceForegroundServicePlatform.instance = platform;
  });

  testWidgets('the buttons start the service once and add both zones', (
    tester,
  ) async {
    answerPermissionsWith(tester, _granted);
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.text('Create Circular London Geofence'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Polygon Times Square Geofence'));
    await tester.pumpAndSettle();

    expect(platform.starts, 1);
    expect(platform.zones.map((zone) => zone.id), ['zone#1_id', 'zone#2_id']);
    expect(platform.zones.first.coordinates, hasLength(1));
    expect(platform.zones.last.coordinates, hasLength(4));
  });

  testWidgets('nothing starts without the permissions', (tester) async {
    answerPermissionsWith(tester, _denied);
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.text('Create Circular London Geofence'));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(platform.starts, 0);
    expect(platform.zones, isEmpty);
  });

  testWidgets('returning without the background permission asks for it', (
    tester,
  ) async {
    answerPermissionsWith(tester, _denied);
    await tester.pumpWidget(const MyApp());

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('Permission Required'), findsOneWidget);
  });
}
