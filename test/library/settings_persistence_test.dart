import 'package:bilisten/src/data/settings/app_settings.dart';
import 'package:bilisten/src/features/settings/settings_providers.dart';
import 'package:bilisten/src/player/noop_playback_service.dart';
import 'package:bilisten/src/player/playback_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SpyPlayback extends NoopPlaybackService {
  final List<AudioQuality> qualitySet = <AudioQuality>[];
  final List<LoopMode> loopSet = <LoopMode>[];

  @override
  Future<void> setQuality(AudioQuality quality) async {
    qualitySet.add(quality);
  }

  @override
  Future<void> setLoopMode(LoopMode mode) async {
    loopSet.add(mode);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SharedPreferencesAppSettingsStore 默认值为自动音质 + 列表循环，写入后重读恢复', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = SharedPreferencesAppSettingsStore(prefs);

    final init = await store.load();
    expect(init.defaultQuality, AudioQuality.auto);
    expect(init.loopMode, LoopMode.list);

    await store.save(
      const AppSettingsData(
        defaultQuality: AudioQuality.k192,
        loopMode: LoopMode.single,
      ),
    );

    // 底层确实写入了键值对，再新建 store 实例读回一致
    expect(
      prefs.getString(SharedPreferencesAppSettingsStore.keyDefaultQuality),
      'k192',
    );
    expect(
      prefs.getString(SharedPreferencesAppSettingsStore.keyLoopMode),
      'single',
    );
    final reloaded = await SharedPreferencesAppSettingsStore(prefs).load();
    expect(reloaded.defaultQuality, AudioQuality.k192);
    expect(reloaded.loopMode, LoopMode.single);
  });

  test('持久化值遇到未知脏字符串时安全回退默认而不抛异常', () async {
    SharedPreferences.setMockInitialValues({
      'biting.settings.default_quality': 'unknown_codec_999',
      'biting.settings.loop_mode': 'random_old_enum',
    });
    final prefs = await SharedPreferences.getInstance();
    final data = await SharedPreferencesAppSettingsStore(prefs).load();
    expect(data.defaultQuality, AudioQuality.auto);
    expect(data.loopMode, LoopMode.list);
  });

  test('AppSettingsController 持久化设置并在新容器中启动恢复应用到播放核心', () async {
    SharedPreferences.setMockInitialValues({});
    final spy1 = _SpyPlayback();

    // 第一个容器（模拟第一次运行 App）：修改默认音质与循环模式
    final c1 = ProviderContainer(
      overrides: [playbackServiceProvider.overrideWithValue(spy1)],
    );
    await c1.read(appSettingsControllerProvider.future);
    final notifier1 = c1.read(appSettingsControllerProvider.notifier);
    await notifier1.setDefaultQuality(AudioQuality.k132);
    await notifier1.setLoopMode(LoopMode.shuffle);

    expect(
      c1.read(appSettingsControllerProvider).asData?.value.defaultQuality,
      AudioQuality.k132,
    );
    c1.dispose();

    // 第二个全新容器（模拟杀进程重启 App）：自动读出并应用到播放服务
    final spy2 = _SpyPlayback();
    final c2 = ProviderContainer(
      overrides: [playbackServiceProvider.overrideWithValue(spy2)],
    );
    final loaded = await c2.read(appSettingsControllerProvider.future);
    expect(loaded.defaultQuality, AudioQuality.k132);
    expect(loaded.loopMode, LoopMode.shuffle);
    expect(spy2.qualitySet, contains(AudioQuality.k132));
    expect(spy2.loopSet, contains(LoopMode.shuffle));
    c2.dispose();
  });

  test('用户启动时已手动改过音质/循环时，持久化恢复不覆盖其手动选择', () async {
    SharedPreferences.setMockInitialValues({
      'biting.settings.default_quality': 'flac',
      'biting.settings.loop_mode': 'single',
    });
    final spy = _SpyPlayback();
    // 模拟启动瞬间用户已先点过循环
    final c = ProviderContainer(
      overrides: [playbackServiceProvider.overrideWithValue(spy)],
    );
    // spy 初始 loopMode 仍是 list，我们模拟在异步 getInstance 完成前用户改过：
    // 通过 Fake NoopPlaybackService 改 _state 不可见，直接测 _applyInitialToPlayback 的判断规则：
    // 构造一个 currentState.loopMode 已为 single 的 spy 来验证不重复覆盖。
    final preModifiedSpy = _PreModifiedPlayback();
    c.dispose();

    final c2 = ProviderContainer(
      overrides: [playbackServiceProvider.overrideWithValue(preModifiedSpy)],
    );
    await c2.read(appSettingsControllerProvider.future);
    expect(preModifiedSpy.loopSet, isEmpty); // 当前已是 single，不重复覆盖
    expect(
      preModifiedSpy.qualitySet,
      contains(AudioQuality.flac),
    ); // 音质仍是 auto 则正常恢复 flac
    c2.dispose();
  });
}

class _PreModifiedPlayback extends NoopPlaybackService {
  @override
  PlaybackState get currentState => const PlaybackState(
    status: PlaybackStatus.idle,
    loopMode: LoopMode.single,
  );

  final List<AudioQuality> qualitySet = <AudioQuality>[];
  final List<LoopMode> loopSet = <LoopMode>[];

  @override
  Future<void> setQuality(AudioQuality quality) async {
    qualitySet.add(quality);
  }

  @override
  Future<void> setLoopMode(LoopMode mode) async {
    loopSet.add(mode);
  }
}
