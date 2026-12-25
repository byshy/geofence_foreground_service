import 'dart:ui';

import 'package:geofence_foreground_service/constants/json_keys.dart';

/// The resource type of the notification icon.
enum ResourceType {
  /// A resources in the drawable folder.
  /// The drawable folder is where all kinds of images are stored.
  drawable,

  /// A resources in the mipmap folder.
  /// The mipmap folder is usually where the launcher icon image is stored.
  mipmap,
}

/// The resource prefix of the notification icon.
enum ResourcePrefix {
  /// A resources with the `ic_` prefix.
  ic,

  /// A resources with the `img_` prefix.
  img,
}

/// Data for setting the notification icon.
class NotificationIconData {
  /// Constructs an instance of [NotificationIconData].
  const NotificationIconData({
    required this.resType,
    required this.resPrefix,
    required this.name,
    this.backgroundColor,
  }) : assert(name.length > 0);

  /// The resource type of the notification icon.
  /// If the resource is in the drawable folder, set it to [ResourceType.drawable],
  /// if the resource is in the mipmap folder, set it to [ResourceType.mipmap].
  final ResourceType resType;

  /// The resource prefix of the notification icon.
  /// If the notification icon name is `ic_simple_notification`,
  /// set it to [ResourcePrefix.ic] and set [name] to `simple_notification`.
  final ResourcePrefix resPrefix;

  /// Notification icon name without prefix.
  final String name;

  /// The color behind the notification icon.
  ///
  /// Without it Android uses its default color. The alpha is ignored: the color
  /// is always opaque. Android 11 and older color the icon itself instead.
  final Color? backgroundColor;

  /// Returns the data fields of [NotificationIconData] in JSON format.
  Map<String, dynamic> toJson() {
    String? backgroundColorRgb;
    if (backgroundColor != null) {
      final argb = backgroundColor!.toARGB32();
      backgroundColorRgb =
          '${argb >> 16 & 0xFF},${argb >> 8 & 0xFF},${argb & 0xFF}';
    }

    return {
      JsonKeys.resType: resType.toString().split('.').last,
      JsonKeys.resPrefix: resPrefix.toString().split('.').last,
      JsonKeys.name: name,
      JsonKeys.backgroundColorRgb: backgroundColorRgb,
    };
  }
}
