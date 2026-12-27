import 'dart:async';

import 'library_models.dart';
import 'library_service.dart';

/// 纯 Dart 内存版资料库（用于 `testWidgets` 默认兜底，避免 drift 查询流在 FakeAsync
/// 关闭时残留零时长 Timer；也可供快速 UI 测试注入使用）。
/// 业务语义与 [DriftLibraryService] 对齐：收藏按 bvid 去重、历史按 (bvid,cid) 去重并限上限。
class InMemoryLibraryService implements LibraryService {
  InMemoryLibraryService({
    List<FavoriteRecord>? initialFavorites,
    List<HistoryRecord>? initialHistory,
    this.maxHistoryCount = 500,
    DateTime Function()? clock,
  }) : _favorites = [...?initialFavorites],
       _history = [...?initialHistory],
       _clock = clock ?? DateTime.now {
    _favController.add(_sortedFavorites());
    _hisController.add(List<HistoryRecord>.unmodifiable(_history));
  }

  final DateTime Function() _clock;
  final int maxHistoryCount;
  final List<FavoriteRecord> _favorites;
  final List<HistoryRecord> _history;
  int _nextId = 1;

  final StreamController<List<FavoriteRecord>> _favController =
      StreamController<List<FavoriteRecord>>.broadcast();
  final StreamController<List<HistoryRecord>> _hisController =
      StreamController<List<HistoryRecord>>.broadcast();

  bool _disposed = false;

  List<FavoriteRecord> _sortedFavorites() {
    final list = [..._favorites]
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return List<FavoriteRecord>.unmodifiable(list);
  }

  void _emitFav() {
    if (!_disposed && !_favController.isClosed) {
      _favController.add(_sortedFavorites());
    }
  }

  void _emitHis() {
    if (!_disposed && !_hisController.isClosed) {
      _hisController.add(List<HistoryRecord>.unmodifiable(_history));
    }
  }

  @override
  Stream<List<FavoriteRecord>> watchFavorites() async* {
    yield _sortedFavorites();
    yield* _favController.stream;
  }

  @override
  Future<void> setFavorite({
    required bool favorite,
    required FavoriteRecord record,
  }) async {
    _favorites.removeWhere((e) => e.bvid == record.bvid);
    if (favorite) {
      _favorites.add(
        FavoriteRecord(
          bvid: record.bvid,
          cid: record.cid,
          title: record.title,
          partTitle: record.partTitle,
          upName: record.upName,
          coverUrl: record.coverUrl,
          durationSec: record.durationSec,
          createdAtMs: record.createdAtMs > 0
              ? record.createdAtMs
              : _clock().millisecondsSinceEpoch,
        ),
      );
    }
    _emitFav();
  }

  @override
  Stream<List<HistoryRecord>> watchHistory() async* {
    yield List<HistoryRecord>.unmodifiable(_history);
    yield* _hisController.stream;
  }

  @override
  Future<void> recordHistory(HistoryRecord record) async {
    _history.removeWhere((e) => e.bvid == record.bvid && e.cid == record.cid);
    _history.insert(
      0,
      HistoryRecord(
        id: record.id > 0 ? record.id : _nextId++,
        bvid: record.bvid,
        cid: record.cid,
        title: record.title,
        partTitle: record.partTitle,
        upName: record.upName,
        coverUrl: record.coverUrl,
        durationSec: record.durationSec,
        positionSec: record.positionSec < 0 ? 0 : record.positionSec,
        playedAtMs: record.playedAtMs > 0
            ? record.playedAtMs
            : _clock().millisecondsSinceEpoch,
      ),
    );
    // 按 playedAtMs 倒序稳定排列并裁剪上限。
    _history.sort((a, b) {
      final c = b.playedAtMs.compareTo(a.playedAtMs);
      return c != 0 ? c : b.id.compareTo(a.id);
    });
    if (_history.length > maxHistoryCount) {
      _history.removeRange(maxHistoryCount, _history.length);
    }
    _emitHis();
  }

  @override
  Future<void> updateHistoryProgress({
    required String bvid,
    required int cid,
    required int positionSec,
  }) async {
    final idx = _history.indexWhere((e) => e.bvid == bvid && e.cid == cid);
    if (idx < 0) return;
    final old = _history[idx];
    _history[idx] = HistoryRecord(
      id: old.id,
      bvid: old.bvid,
      cid: old.cid,
      title: old.title,
      partTitle: old.partTitle,
      upName: old.upName,
      coverUrl: old.coverUrl,
      durationSec: old.durationSec,
      positionSec: positionSec < 0 ? 0 : positionSec,
      playedAtMs: old.playedAtMs,
    );
    _emitHis();
  }

  @override
  Future<void> deleteHistoryItem(int id) async {
    _history.removeWhere((e) => e.id == id);
    _emitHis();
  }

  @override
  Future<void> clearHistory() async {
    _history.clear();
    _emitHis();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _favController.close();
    await _hisController.close();
  }
}
