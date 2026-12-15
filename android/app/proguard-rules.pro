# Flutter & SONORA R8 keep rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# SONORA MainActivity & MediaStore channel
-keep class com.mrhrafi3.sonora.MainActivity { *; }

# Audio Service & Just Audio background playback
-keep class com.ryanheise.audioservice.** { *; }
-keep class com.ryanheise.just_audio.** { *; }
-keep class androidx.media.** { *; }
-keep class androidx.media3.** { *; }

# Native FFI audio engine
-keep class com.mrhrafi3.sonora_audio_engine.** { *; }

# Flutter PlayStoreDeferredComponentManager optional play-core references
-dontwarn com.google.android.play.core.**
