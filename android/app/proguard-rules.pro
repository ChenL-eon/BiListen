# audio_service：禁止 R8 垂直合并/内联删除 AudioServiceActivity（其提供共享 FlutterEngine 的 provideFlutterEngine 必须保留）
-keep class com.ryanheise.audioservice.** { *; }
-keepclassmembers class * extends com.ryanheise.audioservice.AudioServiceActivity {
    *;
}
