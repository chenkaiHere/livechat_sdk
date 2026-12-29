Pod::Spec.new do |s|
  s.name             = 'livechat_sdk_plus'
  s.version          = '1.0.0'
  s.summary          = 'LiveChat customer support chat for Flutter, wrapping the official SDK.'
  s.homepage         = 'https://github.com/chenkaiHere/livechat_sdk'
  s.license          = { :type => 'MIT', :file => '../LICENSE' }
  s.author           = 'chenkaiHere'
  s.source           = { :path => '.' }
  s.source_files     = 'livechat_sdk_plus/Sources/livechat_sdk_plus/**/*.swift'
  s.resource_bundles = { 'livechat_sdk_plus_privacy' => ['livechat_sdk_plus/Sources/livechat_sdk_plus/PrivacyInfo.xcprivacy'] }
  s.dependency 'Flutter'
  s.dependency 'LiveChat', '~> 2.0.26'
  # Minimum version supported by LiveChat 2.0.26.
  s.platform = :ios, '15.6'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
end
