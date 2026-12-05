Pod::Spec.new do |s|
  s.name             = 'flutter_onnxruntime'
  s.version          = '0.0.1'
  s.summary          = 'No-op Apple stub for flutter_onnxruntime (replaced by native CoreML).'
  s.description      = 'Replaces flutter_onnxruntime on iOS and macOS so onnxruntime-c/objc binaries are omitted from Apple app bundles while Android/Windows/Linux retain flutter_onnxruntime.'
  s.homepage         = 'https://github.com/boitar/eros_fe'
  s.license          = { :type => 'Apache-2.0' }
  s.author           = { 'eros_fe' => 'noreply@example.com' }
  s.source           = { :path => '.' }

  s.ios.deployment_target = '16.0'
  s.osx.deployment_target = '14.0'

  s.ios.dependency 'Flutter'
  s.osx.dependency 'FlutterMacOS'

  s.source_files        = 'Classes/**/*.{h,m}'
  s.public_header_files = 'Classes/**/*.h'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
