import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

/// BiListen 本地数据库（drift）：承载收藏与播放历史。
///
/// 原生库加载机制：sqlite3 3.x 通过构建期原生资产钩子自动捆绑
/// Android `libsqlite3.so` 与 Windows `sqlite3.dll`；不依赖停更的 sqlite3_flutter_libs。
/// 纯本地存储（AGENTS 红线：不调 B 站写接口同步，Cookie 绝不写本库）。
@DriftDatabase(tables: [FavoriteItems, HistoryItems])
class AppDatabase extends _$AppDatabase {
  /// 生产环境构造：文件落在应用文档目录下 `bilisten_local.sqlite`。
  /// 仅在非测试平台默认使用（测试通过 [AppDatabase.withExecutor] 注入内存库）。
  AppDatabase() : super(driftDatabase(name: 'bilisten_local'));

  /// 测试或自定义执行器构造（如 `NativeDatabase.memory()`）。
  AppDatabase.withExecutor(super.executor);

  @override
  int get schemaVersion => 1;

  // ---------------- 本地收藏 DAO ----------------

  /// 监听全部收藏（按收藏时间倒序）。
  Stream<List<FavoriteItem>> watchFavorites() {
    return (select(favoriteItems)..orderBy([
          (t) =>
              OrderingTerm(expression: t.createdAtMs, mode: OrderingMode.desc),
        ]))
        .watch();
  }

  /// 新增或更新一条收藏（主键 bvid 冲突即更新，并刷新收藏时间置顶）。
  Future<void> upsertFavorite({
    required String bvid,
    int? cid,
    required String title,
    String? partTitle,
    String? upName,
    String? coverUrl,
    int durationSec = 0,
    int? nowMs,
  }) {
    final ts = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return into(favoriteItems).insertOnConflictUpdate(
      FavoriteItemsCompanion(
        bvid: Value(bvid),
        cid: Value(cid),
        title: Value(title),
        partTitle: Value(partTitle),
        upName: Value(upName),
        coverUrl: Value(coverUrl),
        durationSec: Value(durationSec),
        createdAtMs: Value(ts),
      ),
    );
  }

  /// 取消某稿件收藏（幂等，不存在时不报错）。
  Future<void> removeFavorite(String bvid) {
    return (delete(favoriteItems)..where((t) => t.bvid.equals(bvid))).go();
  }

  // ---------------- 本地历史 DAO ----------------

  /// 监听最近播放历史（按最近播放时间倒序，同毫秒按 id 倒序保证稳定）。
  Stream<List<HistoryItem>> watchHistory({int limit = 500}) {
    return (select(historyItems)
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.playedAtMs, mode: OrderingMode.desc),
            (t) => OrderingTerm(expression: t.id, mode: OrderingMode.desc),
          ])
          ..limit(limit))
        .watch();
  }

  /// 起播/进度回写 upsert 一条历史记录（按 `(bvid, cid)` 联合唯一键冲突更新），
  /// 并在同一事务中把超出 [maxCount] 的最旧记录裁剪掉，防止无限膨胀。
  Future<void> upsertHistoryPlay({
    required String bvid,
    required int cid,
    required String title,
    String? partTitle,
    String? upName,
    String? coverUrl,
    int durationSec = 0,
    int positionSec = 0,
    int? nowMs,
    int maxCount = 500,
  }) {
    final ts = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final safePos = positionSec < 0 ? 0 : positionSec;
    return transaction(() async {
      await into(historyItems).insert(
        HistoryItemsCompanion(
          bvid: Value(bvid),
          cid: Value(cid),
          title: Value(title),
          partTitle: Value(partTitle),
          upName: Value(upName),
          coverUrl: Value(coverUrl),
          durationSec: Value(durationSec),
          positionSec: Value(safePos),
          playedAtMs: Value(ts),
        ),
        onConflict: DoUpdate(
          (old) => HistoryItemsCompanion(
            title: Value(title),
            partTitle: Value(partTitle),
            upName: Value(upName),
            coverUrl: Value(coverUrl),
            durationSec: Value(durationSec),
            positionSec: Value(safePos),
            playedAtMs: Value(ts),
          ),
          target: [historyItems.bvid, historyItems.cid],
        ),
      );
      await _trimHistory(maxCount);
    });
  }

  /// 节流回写某条历史的最新播放进度（返回受影响行数；默认不改变列表排序时间）。
  Future<int> updateHistoryPosition({
    required String bvid,
    required int cid,
    required int positionSec,
    bool updateTimestamp = false,
    int? nowMs,
  }) async {
    final safePos = positionSec < 0 ? 0 : positionSec;
    final companion = updateTimestamp
        ? HistoryItemsCompanion(
            positionSec: Value(safePos),
            playedAtMs: Value(nowMs ?? DateTime.now().millisecondsSinceEpoch),
          )
        : HistoryItemsCompanion(positionSec: Value(safePos));
    return (update(
      historyItems,
    )..where((t) => t.bvid.equals(bvid) & t.cid.equals(cid))).write(companion);
  }

  /// 按自增主键删除单条历史（精准不误删同稿件其他分 P）。
  Future<int> deleteHistoryById(int id) {
    return (delete(historyItems)..where((t) => t.id.equals(id))).go();
  }

  /// 清空全部历史记录。
  Future<int> clearHistory() => delete(historyItems).go();

  Future<void> _trimHistory(int maxCount) async {
    if (maxCount <= 0) return;
    final all =
        await (select(historyItems)..orderBy([
              (t) => OrderingTerm(
                expression: t.playedAtMs,
                mode: OrderingMode.desc,
              ),
              (t) => OrderingTerm(expression: t.id, mode: OrderingMode.desc),
            ]))
            .get();
    if (all.length <= maxCount) return;
    final excessIds = all.skip(maxCount).map((e) => e.id).toList();
    await (delete(historyItems)..where((t) => t.id.isIn(excessIds))).go();
  }
}
