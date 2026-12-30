import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/bili/bili_providers.dart';
import 'android/android_audio_service_initializer.dart';
import 'android/just_audio_engine.dart';
import 'bilisten_playback_service.dart';
import 'noop_playback_service.dart';
import 'playback_service.dart';
import 'windows/media_kit_audio_engine.dart';
import 'windows/media_kit_port_factory.dart';

export 'playback_service.dart';

/// 全局唯一播放服务实例。
///
/// 平台差异显式分支（AGENTS 铁律 8）：
/// - Android：BiListenPlaybackService + JustAudioEngine；
/// - Windows（阶段 4b）：BiListenPlaybackService + MediaKitAudioEngine（media_kit / libmpv）；
/// - 测试环境（FLUTTER_TEST=true）与其他平台（如 Linux 测试环境）：NoopPlaybackService 安全占位。
///   注意：在 Windows 本机跑 `flutter test` 时 `Platform.isWindows` 同样为 true，而测试宿主进程
///   不会捆绑 `libmpv-2.dll`；因此测试环境默认必须走纯 Dart 实现，显式 `overrideWith` 的测试不受影响。
/// 两端共用同一个纯 Dart [BiListenPlaybackService] 业务核心，因此队列管理、循环模式、切音质续播、
/// 403 自动重解析续播与预取下一首在 Android 与 Windows 上行为完全一致。
final playbackServiceProvider = Provider<PlaybackService>((ref) {
  final PlaybackService service;
  if (Platform.environment['FLUTTER_TEST'] == 'true') {
    service = NoopPlaybackService();
  } else if (Platform.isAndroid) {
    service = BiListenPlaybackService(
      playerEngine: JustAudioEngine(),
      contentRepository: ref.watch(contentRepositoryProvider),
    );
  } else if (Platform.isWindows) {
    service = BiListenPlaybackService(
      playerEngine: MediaKitAudioEngine(port: createMediaKitPlayerPort()),
      contentRepository: ref.watch(contentRepositoryProvider),
    );
  } else {
    service = NoopPlaybackService();
  }
  ref.onDispose(() {
    unawaited(service.dispose());
  });
  return service;
});

/// 播放状态流（UI 通过 `ref.watch(playbackStateProvider)` 订阅，
/// 首帧无值时可回退 `ref.read(playbackServiceProvider).currentState`）。
final playbackStateProvider = StreamProvider<PlaybackState>((ref) {
  final service = ref.watch(playbackServiceProvider);
  return service.stateStream;
});

/// Android 系统媒体会话（通知栏/锁屏/耳机按键控制）初始化 FutureProvider。
///
/// 在 Android 端进入首页时预热一次即可；非 Android 直接返回。
/// Widget 测试中可通过 overrideWith 替换为空 Future，完全不触碰原生插件。
final audioHandlerInitProvider = FutureProvider<void>((ref) async {
  if (!Platform.isAndroid) return;
  final service = ref.watch(playbackServiceProvider);
  // AudioService.init 内部静态持有 handler 实例；keepAlive 保证 Provider 不销毁。
  await AndroidAudioServiceInitializer.ensureInitialized(service);
  ref.keepAlive();
});
