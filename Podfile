source 'https://cdn.cocoapods.org/'

platform :ios, '17.0'
use_frameworks!

target 'Travelog' do
  # High-precision map rendering, POI / inverse-geocoding requests and
  # driving / walking / cycling / public-transit route planning.
  # NO-IDFA keeps advertising identifiers out of the app.
  pod 'AMap3DMap-NO-IDFA', '11.3.300'
  pod 'AMapSearch-NO-IDFA', '9.8.1'
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
    end
  end
end
