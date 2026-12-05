Pod::Spec.new do |s|
  s.name             = 'google_mlkit_translation'
  s.version          = '0.0.1'
  s.summary          = 'No-op iOS stub for google_mlkit_translation (replaced by native Apple Translation.framework).'
  s.description      = 'Replaces google_mlkit_translation on iOS so unused MLKitTranslate/TensorFlow Lite binaries are omitted from the IPA while Android retains google_mlkit_translation.'
  s.homepage         = 'https://github.com/boitar/eros_fe'
  s.license          = { :type => 'Apache-2.0' }
  s.author           = { 'eros_fe' => 'noreply@example.com' }
  s.source           = { :path => '.' }

  s.ios.deployment_target = '16.0'
  s.dependency 'Flutter'

  s.source_files        = 'Classes/**/*.{h,m}'
  s.public_header_files = 'Classes/**/*.h'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
