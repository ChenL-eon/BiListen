import '../../data/db/app_database.dart' as db;
import 'library_models.dart';
import 'library_service.dart';

/// 基于 drift 的本地资料库实现（纯本地 SQLite，不上传、不调 B 站写接口）。
class DriftLibraryService implements LibraryService {
  DriftLibraryService(this._db, {this.maxHistoryCount = 500});

  final db.AppDatabase _db;

  /// 历史记录最大保留条数（超出后自动清理最旧记录）。
  final int maxHistoryCount;

  @override
  Stream<List<FavoriteRecord>> watchFavorites() {
    return _db.watchFavorites().map((rows) {
      return [
        for (final r in rows)
          FavoriteRecord(
            bvid: r.bvid,
            cid: r.cid,
            title: r.title,
            partTitle: r.partTitle,
            upName: r.upName,
            coverUrl: r.coverUrl,
            durationSec: r.durationSec,
            createdAtMs: r.createdAtMs,
          ),
      ];
    });
  }

  @override
  Future<void> setFavorite({
    required bool favorite,
    required FavoriteRecord record,
  }) async {
    if (favorite) {
      await _db.upsertFavorite(
        bvid: record.bvid,
        cid: record.cid,
        title: record.title,
        partTitle: record.partTitle,
        upName: record.upName,
        coverUrl: record.coverUrl,
        durationSec: record.durationSec,
      );
    } else {
      await _db.removeFavorite(record.bvid);
    }
  }

  @override
  Stream<List<HistoryRecord>> watchHistory() {
    return _db.watchHistory(limit: maxHistoryCount).map((rows) {
      return [
        for (final r in rows)
          HistoryRecord(
            id: r.id,
            bvid: r.bvid,
            cid: r.cid,
            title: r.title,
            partTitle: r.partTitle,
            upName: r.upName,
            coverUrl: r.coverUrl,
            durationSec: r.durationSec,
            positionSec: r.positionSec,
            playedAtMs: r.playedAtMs,
          ),
      ];
    });
  }

  @override
  Future<void> recordHistory(HistoryRecord record) {
    return _db.upsertHistoryPlay(
      bvid: record.bvid,
      cid: record.cid,
      title: record.title,
      partTitle: record.partTitle,
      upName: record.upName,
      coverUrl: record.coverUrl,
      durationSec: record.durationSec,
      positionSec: record.positionSec,
      nowMs: record.playedAtMs > 0 ? record.playedAtMs : null,
      maxCount: maxHistoryCount,
    );
  }

  @override
  Future<void> updateHistoryProgress({
    required String bvid,
    required int cid,
    required int positionSec,
  }) async {
    final affected = await _db.updateHistoryPosition(
      bvid: bvid,
      cid: cid,
      positionSec: positionSec,
    );
    // 极端兜底：若目标行因并发清空等原因不存在，下一帧起播/下次 tick 会重新 upsert，
    // 这里不强行写回幽灵记录，避免刚执行「清空历史」后马上冒出一条残影记录。
    if (affected == 0) return;
  }

  @override
  Future<void> deleteHistoryItem(int id) async {
    await _db.deleteHistoryById(id);
  }

  @override
  Future<void> clearHistory() async {
    await _db.clearHistory();
  }

  @override
  Future<void> dispose() async {
    // 数据库连接由 appDatabaseProvider 的 ref.onDispose 统一关闭，这里不重复关闭。
  }
}
