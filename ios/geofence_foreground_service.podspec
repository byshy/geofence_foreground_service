# Run `pod lib lint geofence_foreground_service.podspec` to validate before publishing.

Pod::Spec.new do |s|
  s.name             = 'geofence_foreground_service'
  s.version          = '1.10.0'
  s.summary          = 'Background geofencing for Android and iOS. Get enter and exit events for circles and polygons (as covering circles), even when the app is terminated or after a reboot.'
  s.description      = <<-DESC
Background geofencing for Android and iOS. Get enter and exit events for circles and polygons (as covering circles), even when the app is terminated or after a reboot.
                       DESC
  s.homepage         = 'https://pub.dev/packages/geofence_foreground_service'
  s.license          = { :type => 'Apache-2.0', :file => '../LICENSE' }
  s.author           = 'Basel AbuHadrous'
  s.platform         = :ios, '13.0'

  s.source           = { :git => 'https://github.com/byshy/geofence_foreground_service.git' }

  s.source_files     = 'geofence_foreground_service/Sources/**/*.swift'

  s.swift_versions   = ['5.1']
  s.static_framework = true

  s.dependency 'Flutter'

  s.preserve_paths = 'geofence_foreground_service/Sources/**'
end
