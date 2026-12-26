import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_repository.dart';
import 'bili_client.dart';
import 'content_repository.dart';
import 'cookie/cookie_jar.dart';
import 'cookie/cookie_store.dart';
import 'cookie/secure_cookie_store.dart';

/// Cookie 持久化介质（默认 flutter_secure_storage；测试 override 为内存实现）。
final cookieStoreProvider = Provider<CookieStore>((ref) => SecureCookieStore());

final cookieJarProvider = Provider<CookieJar>(
  (ref) => CookieJar(persistence: ref.watch(cookieStoreProvider)),
);

final biliClientProvider = Provider<BiliClient>(
  (ref) => BiliClient(cookieJar: ref.watch(cookieJarProvider)),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(biliClientProvider)),
);

final contentRepositoryProvider = Provider<ContentRepository>(
  (ref) => ContentRepository(ref.watch(biliClientProvider)),
);
