# Testing

## Moving a simulator or emulator

Add a zone first, then move the device into and out of it. Use `highAccuracy`, the default.

### Android emulator

Use an image with Google Play services, and turn on **Google Location Accuracy** in its location settings.
It is off on a new emulator, and no zone can be added until it is on.

Set the position in Extended controls > Location, or with `adb`. The longitude comes first:

```bash
adb emu geo fix -0.118092 51.509865
```

An emulator has no network location, so `balanced` and `off` deliver nothing there. Test those on a real
phone.

### iOS simulator

Set the position in Features > Location > Custom Location, or with `simctl`. The latitude comes first:

```bash
xcrun simctl location booted set 51.509865,-0.118092
```

### On a real phone

Walk or drive. Results on a desk say little about how fast a phone that moves reports a crossing.

## Unit tests

Replace the platform with a fake. Extend the platform class, so that your fake keeps compiling when the
plugin gains a method:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:geofence_foreground_service/geofence_foreground_service_platform_interface.dart';
import 'package:geofence_foreground_service/geofencing.dart';

class FakeGeofencing extends GeofenceForegroundServicePlatform {
  final zones = <String, Zone>{};

  @override
  Future<bool> addGeofence({required Zone zone}) async {
    zones[zone.id] = zone;
    return true;
  }
}

void main() {
  test('adds the office', () async {
    final fake = FakeGeofencing();
    GeofenceForegroundServicePlatform.instance = fake;

    await GeofenceForegroundService().addGeofenceZone(
      zone: Zone(
        id: 'office',
        radius: 150,
        coordinates: [LatLng.degree(51.509865, -0.118092)],
      ),
    );

    expect(fake.zones.keys, ['office']);
  });
}
```

To test your handler, move it out of `callbackDispatcher` into its own function and call it with a
`GeofenceEvent`:

```dart
Future<bool> onGeofenceEvent(GeofenceEvent event) async => event.type.isEnter;

void main() {
  test('handles an arrival', () async {
    const event = GeofenceEvent(zoneId: 'office', type: GeofenceEventType.enter);
    expect(await onGeofenceEvent(event), isTrue);
  });
}
```
