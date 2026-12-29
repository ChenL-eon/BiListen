import 'package:shared_preferences/shared_preferences.dart';

import 'lyrics_repository.dart';

/// 生产环境歌词手动匹配记忆的 `SharedPreferences` 持久化实现。
///
/// 与纯 Dart [LyricsRepository] 分离放在本文件，使协议仓库本身零 Flutter 插件依赖，
/// 可直接经 `dart run tool/smoke_lyrics.dart` 做真实网络冒烟测试。
class SharedPreferencesLyricsManualStore implements LyricsManualMatchStore {
  const SharedPreferencesLyricsManualStore();

  static const String prefsKey = LyricsRepository.manualMatchPrefsKey;

  Future<SharedPreferences?> _resolve() async {
    try {
      return await SharedPreferences.getInstance();
    } on Object {
      return null;
    }
  }

  @override
  Future<String?> readAllJson() async {
    final prefs = await _resolve();
    if (prefs == null) return null;
    try {
      return prefs.getString(prefsKey);
    } on Object {
      return null;
    }
  }

  @override
  Future<bool> writeAllJson(String json) async {
    final prefs = await _resolve();
    if (prefs == null) return false;
    try {
      return await prefs.setString(prefsKey, json);
    } on Object {
      return false;
    }
  }
}
