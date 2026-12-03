# Override podspec for onnxruntime-c 1.28.0.
# Upstream Microsoft download.onnxruntime.ai has served an invalid TLS cert / 404
# since 2026-11-20 (masicai/flutter_onnxruntime#83). This podspec points to the
# MIT-licensed masicai/onnxruntime-swift-package-manager 1.28.0 release archive
# (repackaged from official Microsoft ORT 1.28.0) with pinned SHA-256 verification.
Pod::Spec.new do |s|
  s.name             = 'onnxruntime-c'
  s.version          = '1.28.0'
  s.summary          = 'ONNX Runtime C/C++ Pod (GitHub mirror for 1.28.0)'
  s.description      = 'ONNX Runtime 1.28.0 static xcframework and C/C++ headers.'
  s.homepage         = 'https://github.com/microsoft/onnxruntime'
  s.license          = { :type => 'MIT' }
  s.authors          = { 'ONNX Runtime' => 'onnxruntime@microsoft.com' }
  s.source           = {
    :http => 'https://github.com/masicai/onnxruntime-swift-package-manager/releases/download/1.28.0/onnxruntime-libs-1.28.0.zip',
    :sha256 => '7e031979787f2da0f3ff45d18431db93c4443033020b210413b287a855870c3c'
  }
  s.platforms        = { :ios => '16.0', :osx => '14.0' }
  # Normalize per-platform static archive names (libonnxruntime-{macos,ios,sim}.a)
  # to libonnxruntime.a so CocoaPods emits a single consistent -lonnxruntime flag
  # across macOS, iOS device, and iOS simulator builds.
  s.prepare_command  = <<-CMD
    set -e
    mv onnxruntime.xcframework/macos-arm64_x86_64/libonnxruntime-macos.a onnxruntime.xcframework/macos-arm64_x86_64/libonnxruntime.a
    mv onnxruntime.xcframework/ios-arm64/libonnxruntime-ios.a onnxruntime.xcframework/ios-arm64/libonnxruntime.a
    mv onnxruntime.xcframework/ios-arm64_x86_64-simulator/libonnxruntime-sim.a onnxruntime.xcframework/ios-arm64_x86_64-simulator/libonnxruntime.a
    sed -i '' 's/libonnxruntime-macos\\.a/libonnxruntime.a/g; s/libonnxruntime-ios\\.a/libonnxruntime.a/g; s/libonnxruntime-sim\\.a/libonnxruntime.a/g' onnxruntime.xcframework/Info.plist
  CMD
  s.vendored_frameworks = 'onnxruntime.xcframework'
  s.static_framework = true
  s.weak_frameworks  = ['CoreML']
  s.ios.frameworks   = ['CoreFoundation', 'Foundation', 'Network', 'Security', 'SystemConfiguration', 'UIKit']
  s.osx.frameworks   = ['CoreFoundation', 'Foundation', 'IOKit', 'Network', 'Security', 'SystemConfiguration']
  s.libraries        = 'c++'
  s.pod_target_xcconfig = {
    'OTHER_CPLUSPLUSFLAGS' => '-fvisibility=hidden -fvisibility-inlines-hidden'
  }
end
