import CoreLocation
import Flutter

/// Tells the Dart code of every attached Flutter engine about everything that can change the
/// status. It can send the same status twice; Dart leaves repeats out.
final class GeofencingStatusReporter {
    /// Weak: background engines come and go, and each has a messenger of its own.
    private let messengers = NSHashTable<AnyObject>.weakObjects()

    func attach(_ messenger: FlutterBinaryMessenger) {
        messengers.add(messenger)
    }

    func report(_ status: StatusMessage) {
        for case let messenger as FlutterBinaryMessenger in messengers.allObjects {
            // Fails if the Dart code does not listen, which is fine.
            GeofenceStatusFlutterApi(binaryMessenger: messenger).onStatusChanged(status: status) { _ in }
        }
    }

    static func permission(_ status: CLAuthorizationStatus) -> PermissionMessage {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorizedWhenInUse: return .whileInUse
        case .authorizedAlways: return .always
        default: return .denied
        }
    }
}
