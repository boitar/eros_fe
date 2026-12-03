# Override podspec for onnxruntime-objc 1.28.0.
# Mirrors upstream Objective-C++ bindings from masicai/onnxruntime-swift-package-manager@1.28.1
# (MIT license, byte-identical bindings to Microsoft ORT 1.28.0) because
# download.onnxruntime.ai is offline (masicai/flutter_onnxruntime#83).
Pod::Spec.new do |s|
  s.name             = 'onnxruntime-objc'
  s.version          = '1.28.0'
  s.summary          = 'ONNX Runtime Objective-C Pod (GitHub mirror for 1.28.0)'
  s.description      = 'Objective-C++ bindings for ONNX Runtime 1.28.0.'
  s.homepage         = 'https://github.com/microsoft/onnxruntime'
  s.license          = { :type => 'MIT', :file => 'LICENSE' }
  s.authors          = { 'ONNX Runtime' => 'onnxruntime@microsoft.com' }
  s.source           = {
    :git => 'https://github.com/masicai/onnxruntime-swift-package-manager.git',
    :tag => '1.28.1'
  }
  s.platforms        = { :ios => '16.0', :osx => '14.0' }
  s.preserve_paths   = ['LICENSE']
  s.default_subspecs = 'Core'
  s.static_framework = true

  s.subspec 'Core' do |core|
    core.dependency 'onnxruntime-c', '1.28.0'
    core.requires_arc = true
    core.compiler_flags = [
      '-std=c++17',
      '-fobjc-arc-exceptions',
      '-Wall',
      '-Wextra',
      '-Wno-error'
    ]
    core.pod_target_xcconfig = {
      'GCC_PREPROCESSOR_DEFINITIONS' => '$(inherited) SPM_BUILD=1',
      'HEADER_SEARCH_PATHS' => '"${PODS_TARGET_SRCROOT}/objectivec"',
      'OTHER_CPLUSPLUSFLAGS' => '-fvisibility=hidden -fvisibility-inlines-hidden'
    }
    core.public_header_files = [
      'objectivec/include/ort_enums.h',
      'objectivec/include/ort_value.h',
      'objectivec/include/ort_env.h',
      'objectivec/include/ort_coreml_execution_provider.h',
      'objectivec/include/ort_xnnpack_execution_provider.h',
      'objectivec/include/ort_custom_op_registration.h',
      'objectivec/include/ort_session.h',
      'objectivec/include/onnxruntime.h'
    ]
    core.source_files = [
      'objectivec/include/ort_coreml_execution_provider.h',
      'objectivec/cxx_utils.h',
      'objectivec/ort_value_internal.h',
      'objectivec/ort_enums.mm',
      'objectivec/include/ort_custom_op_registration.h',
      'objectivec/error_utils.mm',
      'objectivec/include/ort_session.h',
      'objectivec/cxx_api.h',
      'objectivec/ort_enums_internal.h',
      'objectivec/include/ort_enums.h',
      'objectivec/ort_session_internal.h',
      'objectivec/ort_session.mm',
      'objectivec/ort_value.mm',
      'objectivec/ort_coreml_execution_provider.mm',
      'objectivec/ort_xnnpack_execution_provider.mm',
      'objectivec/ort_env.mm',
      'objectivec/error_utils.h',
      'objectivec/include/ort_env.h',
      'objectivec/include/ort_value.h',
      'objectivec/include/ort_xnnpack_execution_provider.h',
      'objectivec/assert_arc_enabled.mm',
      'objectivec/ort_env_internal.h',
      'objectivec/cxx_utils.mm',
      'objectivec/include/onnxruntime.h'
    ]
  end
end
