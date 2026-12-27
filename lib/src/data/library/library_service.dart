import 'library_models.dart';

/// 本地资料库（收藏 + 历史）统一抽象。
/// 纯本地读写，绝不触碰 B 站收藏写接口（游客可用）。
abstract interface class LibraryService {
  /// 监听全部收藏，按收藏时间倒序。
  Stream<List<FavoriteRecord>> watchFavorites();

  /// 设置某稿件收藏状态；收藏时记录当前选集 cid 作为起播入口。
  Future<void> setFavorite({
    required bool favorite,
    required FavoriteRecord record,
  });

  /// 监听历史列表，按最近播放时间倒序（最多 500 条）。
  Stream<List<HistoryRecord>> watchHistory();

  /// 记录一次起播历史（按 `(bvid, cid)` 去重 upsert，并裁剪超上限旧记录）。
  Future<void> recordHistory(HistoryRecord record);

  /// 轻量回写某集的最新断点进度（秒），不改变列表排序。
  Future<void> updateHistoryProgress({
    required String bvid,
    required int cid,
    required int positionSec,
  });

  /// 删除单条历史（按自增 id 精准删除）。
  Future<void> deleteHistoryItem(int id);

  /// 清空全部历史。
  Future<void> clearHistory();

  /// 释放资源（数据库生命周期由持有方管理）。
  Future<void> dispose();
}
