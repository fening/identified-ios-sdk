Pod::Spec.new do |s|
  s.name = 'Identified'
  s.version = '0.3.0'
  s.summary = 'Native iOS identity verification flow'
  s.homepage = 'https://identified.cc'
  s.license = { :type => 'MIT', :file => 'LICENSE' }
  s.author = { 'Identified' => 'support@identified.cc' }
  s.source = { :git => 'https://github.com/fening/identified-ios-sdk.git', :tag => s.version.to_s }
  s.ios.deployment_target = '16.0'
  s.swift_version = '6.0'
  s.pod_target_xcconfig = { 'OTHER_SWIFT_FLAGS' => '$(inherited) -package-name Identified' }
  s.source_files = 'Sources/Identified/**/*.swift', 'CocoaPods/BundleModule.swift'
  s.resource_bundles = { 'IdentifiedResources' => 'Sources/Identified/Resources/**/*' }
  s.frameworks = 'AVFoundation', 'CoreImage', 'CoreLocation', 'CoreText', 'ImageIO', 'PhotosUI',
                 'SwiftUI', 'UIKit', 'UniformTypeIdentifiers', 'Vision'
  s.dependency 'IdentifiedCore', s.version.to_s
end
