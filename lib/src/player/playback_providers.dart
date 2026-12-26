import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/bili/bili_providers.dart';
import 'android/android_audio_service_initializer.dart';
import 'android/just_audio_engine.dart';
import 'biting_playback_service.dart';
import 'noop_playback_service.dart';
import 'playback_service.dart';

export 'playback_service.dart';

/// 全局唯一播放服务实例。
///
/// 平台差异显式分支（AGENTS 铁律 8）：
/// - Android：BitingPlaybackService + JustAudioEngine；
/// - 其他平台：NoopPlaybackService 安全占位（Windows 于阶段 4 换为 media_kit 实现）。
final playbackServiceProvider = Provider<PlaybackService>((ref) {
  final PlaybackService service;
  if (Platform.isAndroid) {
    service = BitingPlaybackService(
      playerEngine: JustAudioEngine(),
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
