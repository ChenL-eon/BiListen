import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/settings/app_settings.dart';
import '../../player/playback_providers.dart';

/// 默认音质与默认循环模式的设置控制器（AsyncNotifier）。
/// 读取/写入 `shared_preferences`；若平台插件不可用（如未 mock 的测试环境）自动降级内存存储。
class AppSettingsController extends AsyncNotifier<AppSettingsData> {
  AppSettingsStore? _prefsStore;
  final AppSettingsStore _memoryStore = InMemoryAppSettingsStore();

  AppSettingsStore get _activeStore => _prefsStore ?? _memoryStore;

  @override
  Future<AppSettingsData> build() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final store = SharedPreferencesAppSettingsStore(prefs);
      final loaded = await store.load();
      _prefsStore = store;
      _applyInitialToPlayback(loaded);
      return loaded;
    } catch (_) {
      return _memoryStore.load();
    }
  }

  /// 启动时把持久化的默认音质/循环模式同步一次到播放核心。
  /// 若用户在异步读取期间已手动改过（当前值已非出厂默认），不覆盖其操作。
  void _applyInitialToPlayback(AppSettingsData data) {
    try {
      final playback = ref.read(playbackServiceProvider);
      final current = playback.currentState;
      if (data.defaultQuality != AudioQuality.auto &&
          current.quality == AudioQuality.auto) {
        playback.setQuality(data.defaultQuality);
      }
      if (data.loopMode != LoopMode.list && current.loopMode == LoopMode.list) {
        playback.setLoopMode(data.loopMode);
      }
    } catch (_) {
      // 设置同步到播放失败不影响设置本身可用。
    }
  }

  Future<void> setDefaultQuality(AudioQuality quality) async {
    final current = state.asData?.value ?? const AppSettingsData();
    final next = current.copyWith(defaultQuality: quality);
    state = AsyncData(next);
    try {
      await _activeStore.save(next);
    } catch (_) {
      // 持久化写入失败保留当前会话值。
    }
  }

  Future<void> setLoopMode(LoopMode mode) async {
    final current = state.asData?.value ?? const AppSettingsData();
    final next = current.copyWith(loopMode: mode);
    state = AsyncData(next);
    try {
      await _activeStore.save(next);
    } catch (_) {
      // 持久化写入失败保留当前会话值。
    }
  }
}

final appSettingsControllerProvider =
    AsyncNotifierProvider<AppSettingsController, AppSettingsData>(
      AppSettingsController.new,
    );
