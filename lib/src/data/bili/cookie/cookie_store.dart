/// Cookie 持久化纯 Dart 接口（与存储介质解耦，协议层不依赖 Flutter 插件）。
abstract interface class CookieStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

/// 内存实现（供离线单测与 Widget 测试 override 使用）。
class InMemoryCookieStore implements CookieStore {
  String? data;
  int writeCount = 0;

  @override
  Future<String?> read() async => data;

  @override
  Future<void> write(String value) async {
    data = value;
    writeCount++;
  }

  @override
  Future<void> clear() async {
    data = null;
  }
}
