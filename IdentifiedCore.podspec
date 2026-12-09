Pod::Spec.new do |s|
  s.name = 'IdentifiedCore'
  s.version = '0.3.1'
  s.summary = 'Core models and API client for Identified verification'
  s.homepage = 'https://identified.cc'
  s.license = { :type => 'MIT', :file => 'LICENSE' }
  s.author = { 'Identified' => 'support@identified.cc' }
  s.source = { :git => 'https://github.com/fening/identified-ios-sdk.git', :tag => s.version.to_s }
  s.ios.deployment_target = '16.0'
  s.swift_version = '6.0'
  s.pod_target_xcconfig = { 'OTHER_SWIFT_FLAGS' => '$(inherited) -package-name Identified' }
  s.source_files = 'Sources/IdentifiedCore/**/*.swift'
end
