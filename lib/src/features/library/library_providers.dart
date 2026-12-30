import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/library/drift_library_service.dart';
import '../../data/library/in_memory_library_service.dart';
import '../../data/library/library_models.dart';
import '../../data/library/library_service.dart';

/// 本地数据库 Provider：
/// - 生产环境：应用文档目录下的文件库 `bilisten_local.sqlite`；
/// - `flutter test` 环境（`FLUTTER_TEST=true`）：每个容器独立的内存 SQLite，
///   避免旧 Widget 测试因未 mock `path_provider` 平台通道而抛 MissingPluginException。
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final isTest = Platform.environment['FLUTTER_TEST'] == 'true';
  final db = isTest
      ? AppDatabase.withExecutor(NativeDatabase.memory())
      : AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// 本地资料库服务 Provider（收藏 + 历史，纯本地，游客可用）。
final libraryServiceProvider = Provider<LibraryService>((ref) {
  final isTest = Platform.environment['FLUTTER_TEST'] == 'true';
  final LibraryService svc = isTest
      ? InMemoryLibraryService()
      : DriftLibraryService(ref.watch(appDatabaseProvider));
  ref.onDispose(svc.dispose);
  return svc;
});

/// 收藏列表流（按收藏时间倒序）。
final favoritesProvider = StreamProvider<List<FavoriteRecord>>((ref) {
  return ref.watch(libraryServiceProvider).watchFavorites();
});

/// 历史列表流（按最近播放时间倒序，最多 500 条）。
final historyProvider = StreamProvider<List<HistoryRecord>>((ref) {
  return ref.watch(libraryServiceProvider).watchHistory();
});

/// 某稿件是否已收藏的派生 Provider（按 bvid 判重）。
final isFavoriteProvider = Provider.family<bool, String>((ref, bvid) {
  final list = ref.watch(favoritesProvider).asData?.value;
  if (list == null) return false;
  return list.any((e) => e.bvid == bvid);
});
