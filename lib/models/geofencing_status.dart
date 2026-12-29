/// How far the user lets the app use the location.
enum GeofencingPermission {
  /// iOS only: the user has not been asked yet.
  notDetermined,

  /// Not granted, or taken away. iOS also says this while Location Services
  /// are off for the whole device.
  denied,

  /// Only while the app is open. Zones need [always].
  whileInUse,

  /// Also in the background. On Android 8 and 9 this is every granted location
  /// permission, because those versions make no difference.
  always,
}

/// Something that keeps zone events from arriving, see
/// [GeofencingStatus.problems].
enum GeofencingProblem {
  /// The app may not use the location at all.
  locationPermissionMissing,

  /// The app may use the location only while it is open.
  backgroundPermissionMissing,

  /// The user allows only the approximate location.
  preciseLocationMissing,

  /// Location is turned off for the whole device.
  locationTurnedOff,
}

/// Whether zones can be monitored right now, and what is in the way if not.
class GeofencingStatus {
  /// Creates a status, for example to test code that handles one.
  const GeofencingStatus({
    required this.permission,
    required this.isPreciseLocationAllowed,
    required this.isLocationTurnedOn,
    required this.isServiceRunning,
  });

  /// The location permission the app has.
  final GeofencingPermission permission;

  /// Whether the app gets the precise location, which zones need.
  final bool isPreciseLocationAllowed;

  /// Whether location is turned on for the device.
  final bool isLocationTurnedOn;

  /// The same as `GeofenceForegroundService.isForegroundServiceRunning`.
  final bool isServiceRunning;

  /// What has to be solved before zone events can arrive. Empty when nothing
  /// is in the way.
  ///
  /// A service that does not run is not listed: only the app knows whether it
  /// should. Check [isServiceRunning] for that.
  Set<GeofencingProblem> get problems => {
    if (permission == GeofencingPermission.notDetermined ||
        permission == GeofencingPermission.denied)
      GeofencingProblem.locationPermissionMissing
    else ...{
      if (permission == GeofencingPermission.whileInUse)
        GeofencingProblem.backgroundPermissionMissing,
      if (!isPreciseLocationAllowed) GeofencingProblem.preciseLocationMissing,
    },
    if (!isLocationTurnedOn) GeofencingProblem.locationTurnedOff,
  };

  /// Whether nothing keeps zone events from arriving: [problems] is empty.
  bool get canMonitorZones => problems.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is GeofencingStatus &&
      other.permission == permission &&
      other.isPreciseLocationAllowed == isPreciseLocationAllowed &&
      other.isLocationTurnedOn == isLocationTurnedOn &&
      other.isServiceRunning == isServiceRunning;

  @override
  int get hashCode => Object.hash(
    permission,
    isPreciseLocationAllowed,
    isLocationTurnedOn,
    isServiceRunning,
  );

  @override
  String toString() =>
      'GeofencingStatus(permission: ${permission.name}, '
      'isPreciseLocationAllowed: $isPreciseLocationAllowed, '
      'isLocationTurnedOn: $isLocationTurnedOn, '
      'isServiceRunning: $isServiceRunning)';
}
