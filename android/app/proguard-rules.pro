# ONNX Runtime: JNI looks up these classes by name during OrtSession.run / output conversion.
-keep class ai.onnxruntime.** { *; }
-keep class com.microsoft.onnxruntime.** { *; }
-keepclasseswithmembernames class ai.onnxruntime.** { native <methods>; }
-dontwarn ai.onnxruntime.**
-dontwarn com.microsoft.onnxruntime.**
