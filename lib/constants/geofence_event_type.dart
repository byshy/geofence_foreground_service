/// The kinds of transition a geofence zone can report.
enum GeofenceEventType {
  /// The device entered the zone.
  enter(1),

  /// The device left the zone.
  exit(2),

  /// The device stayed in the zone for `Zone.dwellLoiteringDelay`.
  ///
  /// Only supported on Android.
  dwell(4),

  /// The platform reported a transition the plugin does not know.
  unKnown(-1);

  /// The number that stands for this type in calls to the platforms.
  final int value;

  const GeofenceEventType(this.value);

  /// Return a value based on the [id].
  ///
  /// If no value is found, or [id] is null, it will return [GeofenceEventType.unKnown].
  static GeofenceEventType findById([int? id]) =>
      GeofenceEventType.values.firstWhere(
        (element) => element.value == id,
        orElse: () => GeofenceEventType.unKnown,
      );
}

/// Converts platform values to [GeofenceEventType].
extension GeofenceEventTypeIntX on int {
  /// Convert an integer to a [GeofenceEventType].
  ///
  /// If the value doesn't match any [GeofenceEventType], it will
  /// return [GeofenceEventType.unKnown].
  ///
  /// This method is a shorthand for [GeofenceEventType.findById].
  GeofenceEventType toGeofenceEventType() => GeofenceEventType.findById(this);
}

/// Shorthands for comparing a [GeofenceEventType].
extension GeofenceEventTypeX on GeofenceEventType {
  /// Whether this is [GeofenceEventType.enter].
  bool get isEnter => this == GeofenceEventType.enter;

  /// Whether this is [GeofenceEventType.exit].
  bool get isExit => this == GeofenceEventType.exit;

  /// Whether this is [GeofenceEventType.dwell].
  bool get isDwell => this == GeofenceEventType.dwell;

  /// Whether this is [GeofenceEventType.unKnown].
  bool get isUnKnown => this == GeofenceEventType.unKnown;
}

/// Converts names to [GeofenceEventType].
extension GeofenceEventTypeStringX on String {
  /// The type with this name: `enter`, `exit` or `dwell`.
  ///
  /// Any other string gives [GeofenceEventType.unKnown].
  GeofenceEventType toGeofenceEventType() {
    switch (this) {
      case 'enter':
        return GeofenceEventType.enter;
      case 'exit':
        return GeofenceEventType.exit;
      case 'dwell':
        return GeofenceEventType.dwell;
      default:
        return GeofenceEventType.unKnown;
    }
  }
}
