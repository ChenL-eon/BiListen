import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_repository.dart';
import 'bili_client.dart';
import 'cloud_library_repository.dart';
import 'content_repository.dart';
import 'cookie/cookie_jar.dart';
import 'cookie/cookie_store.dart';
import 'cookie/secure_cookie_store.dart';
import 'web_login_repository.dart';

/// Cookie 持久化介质（默认 flutter_secure_storage；测试环境默认内存实现，亦可显式 override）。
final cookieStoreProvider = Provider<CookieStore>((ref) {
  // Windows 本机 flutter test 没有原生插件宿主，默认走内存避免 MissingPluginException
  if (Platform.environment['FLUTTER_TEST'] == 'true') {
    return InMemoryCookieStore();
  }
  return SecureCookieStore();
});

final cookieJarProvider = Provider<CookieJar>(
  (ref) => CookieJar(persistence: ref.watch(cookieStoreProvider)),
);

final biliClientProvider = Provider<BiliClient>(
  (ref) => BiliClient(cookieJar: ref.watch(cookieJarProvider)),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(biliClientProvider)),
);

final webLoginRepositoryProvider = Provider<WebLoginRepository>(
  (ref) => WebLoginRepository(ref.watch(biliClientProvider)),
);

final contentRepositoryProvider = Provider<ContentRepository>(
  (ref) => ContentRepository(ref.watch(biliClientProvider)),
);

final cloudLibraryRepositoryProvider = Provider<CloudLibraryRepository>(
  (ref) => CloudLibraryRepository(ref.watch(biliClientProvider)),
);
