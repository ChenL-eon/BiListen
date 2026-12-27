import 'package:shared_preferences/shared_preferences.dart';

import '../../player/playback_service.dart';

/// 用户设置数据（v0.1 仅持久化默认音质与默认循环模式，不引入红线功能项）。
class AppSettingsData {
  const AppSettingsData({
    this.defaultQuality = AudioQuality.auto,
    this.loopMode = LoopMode.list,
  });

  final AudioQuality defaultQuality;
  final LoopMode loopMode;

  AppSettingsData copyWith({AudioQuality? defaultQuality, LoopMode? loopMode}) {
    return AppSettingsData(
      defaultQuality: defaultQuality ?? this.defaultQuality,
      loopMode: loopMode ?? this.loopMode,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppSettingsData &&
      other.defaultQuality == defaultQuality &&
      other.loopMode == loopMode;

  @override
  int get hashCode => Object.hash(defaultQuality, loopMode);
}

/// 设置持久化存储抽象。
abstract interface class AppSettingsStore {
  Future<AppSettingsData> load();
  Future<void> save(AppSettingsData data);
}

/// 基于 `shared_preferences` 的本地设置存储。
/// 仅写键值对（默认音质、循环模式），绝不存 Cookie 等敏感凭据。
class SharedPreferencesAppSettingsStore implements AppSettingsStore {
  SharedPreferencesAppSettingsStore(this._prefs);

  final SharedPreferences _prefs;

  static const String keyDefaultQuality = 'biting.settings.default_quality';
  static const String keyLoopMode = 'biting.settings.loop_mode';

  @override
  Future<AppSettingsData> load() async {
    final qName = _prefs.getString(keyDefaultQuality);
    final lName = _prefs.getString(keyLoopMode);
    return AppSettingsData(
      defaultQuality: AudioQuality.values.firstWhere(
        (e) => e.name == qName,
        orElse: () => AudioQuality.auto,
      ),
      loopMode: LoopMode.values.firstWhere(
        (e) => e.name == lName,
        orElse: () => LoopMode.list,
      ),
    );
  }

  @override
  Future<void> save(AppSettingsData data) async {
    await Future.wait([
      _prefs.setString(keyDefaultQuality, data.defaultQuality.name),
      _prefs.setString(keyLoopMode, data.loopMode.name),
    ]);
  }
}

/// 内存兜底实现（未 mock SharedPreferences 的旧测试或插件不可用时使用，不崩溃）。
class InMemoryAppSettingsStore implements AppSettingsStore {
  InMemoryAppSettingsStore([this._data = const AppSettingsData()]);

  AppSettingsData _data;

  @override
  Future<AppSettingsData> load() async => _data;

  @override
  Future<void> save(AppSettingsData data) async {
    _data = data;
  }
}
