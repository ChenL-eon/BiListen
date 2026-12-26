import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'cookie_store.dart';

/// 基于 `flutter_secure_storage` 的加密持久化实现（Android Keystore / Windows DPAPI）。
class SecureCookieStore implements CookieStore {
  SecureCookieStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _key = 'biting_bili_cookies_v1';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
