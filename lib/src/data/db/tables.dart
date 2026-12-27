import 'package:drift/drift.dart';

/// 本地收藏表：按稿件 bvid 去重（避免多 P 合集刷爆收藏列表），
/// 记录收藏时所在选集 cid（可空，起播时优先用，无则播放核心自动补第一集）。
/// 纯本地存储，不调 B 站写收藏接口同步；游客默认可用。
class FavoriteItems extends Table {
  TextColumn get bvid => text()();
  IntColumn get cid => integer().nullable()();
  TextColumn get title => text()();
  TextColumn get partTitle => text().nullable()();
  TextColumn get upName => text().nullable()();
  TextColumn get coverUrl => text().nullable()();
  IntColumn get durationSec => integer().withDefault(const Constant(0))();
  IntColumn get createdAtMs => integer()();

  @override
  Set<Column> get primaryKey => {bvid};
}

/// 本地播放历史表：记录最近播放条目、播放时间与断点续播进度（秒）。
/// 自增 id 为主键，(bvid, cid) 设联合唯一约束保证同一集只保留最新一条记录。
class HistoryItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get bvid => text()();
  IntColumn get cid => integer()();
  TextColumn get title => text()();
  TextColumn get partTitle => text().nullable()();
  TextColumn get upName => text().nullable()();
  TextColumn get coverUrl => text().nullable()();
  IntColumn get durationSec => integer().withDefault(const Constant(0))();

  /// 断点续播进度（秒）。
  IntColumn get positionSec => integer().withDefault(const Constant(0))();

  /// 最近播放时间（毫秒时间戳，列表按此倒序）。
  IntColumn get playedAtMs => integer()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {bvid, cid},
  ];
}
