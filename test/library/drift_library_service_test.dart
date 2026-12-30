import 'dart:io';

import 'package:bilisten/src/data/db/app_database.dart';
import 'package:bilisten/src/data/library/drift_library_service.dart';
import 'package:bilisten/src/data/library/library_models.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final dbs = <AppDatabase>[];
  final services = <DriftLibraryService>[];

  AppDatabase newMemoryDb() {
    final db = AppDatabase.withExecutor(NativeDatabase.memory());
    dbs.add(db);
    return db;
  }

  DriftLibraryService newSvc(AppDatabase db, {int maxCount = 500}) {
    final svc = DriftLibraryService(db, maxHistoryCount: maxCount);
    services.add(svc);
    return svc;
  }

  Future<void> tickDb([int ms = 40]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  tearDown(() async {
    for (final s in services) {
      await s.dispose();
    }
    services.clear();
    for (final db in dbs) {
      await db.close();
    }
    dbs.clear();
  });

  FavoriteRecord fav({
    required String bvid,
    int? cid = 100,
    String title = '测试稿件',
    int createdAtMs = 0,
  }) {
    return FavoriteRecord(
      bvid: bvid,
      cid: cid,
      title: title,
      upName: '测试UP主',
      coverUrl: null,
      durationSec: 180,
      createdAtMs: createdAtMs,
    );
  }

  HistoryRecord his({
    required String bvid,
    required int cid,
    int positionSec = 0,
    int playedAtMs = 0,
    String title = '测试稿件',
  }) {
    return HistoryRecord(
      id: 0,
      bvid: bvid,
      cid: cid,
      title: title,
      positionSec: positionSec,
      playedAtMs: playedAtMs,
      upName: '测试UP主',
      durationSec: 300,
    );
  }

  test('初始收藏与历史均为空列表，watch 流立即给出空快照', () async {
    final svc = newSvc(newMemoryDb());
    final f0 = await svc.watchFavorites().first;
    final h0 = await svc.watchHistory().first;
    expect(f0, isEmpty);
    expect(h0, isEmpty);
  });

  test('收藏按 bvid 去重（同稿件多集只保留一条并更新选集），按收藏时间倒序', () async {
    final svc = newSvc(newMemoryDb());
    final listStream = svc.watchFavorites();
    final future = _collectLatest(listStream);

    await svc.setFavorite(
      favorite: true,
      record: fav(bvid: 'BV_A', cid: 1, title: '稿件A', createdAtMs: 1000),
    );
    await svc.setFavorite(
      favorite: true,
      record: fav(bvid: 'BV_B', cid: 20, title: '稿件B', createdAtMs: 2000),
    );
    // 同一稿件 BV_A 换个选集再次收藏：不新增第二条，而是更新并刷新排序。
    await svc.setFavorite(
      favorite: true,
      record: fav(bvid: 'BV_A', cid: 3, title: '稿件A-改', createdAtMs: 3000),
    );
    await tickDb();

    final rows = future();
    expect(rows, hasLength(2));
    expect(rows.first.bvid, 'BV_A');
    expect(rows.first.cid, 3);
    expect(rows.first.title, '稿件A-改');
    expect(rows.last.bvid, 'BV_B');
  });

  test('收藏 cid 可空时 toTrackRef 保持 cid 为 null 交由播放核心补第一集', () async {
    final svc = newSvc(newMemoryDb());
    await svc.setFavorite(
      favorite: true,
      record: fav(bvid: 'BV_NULL', cid: null),
    );
    final rows = await svc.watchFavorites().first;
    expect(rows.single.cid, isNull);
    expect(rows.single.toTrackRef().cid, isNull);
  });

  test('取消收藏立即从列表移除，对不存在项取消幂等不报错', () async {
    final svc = newSvc(newMemoryDb());
    var latest = <FavoriteRecord>[];
    final sub = svc.watchFavorites().listen((e) => latest = e);
    await tickDb();

    await svc.setFavorite(favorite: true, record: fav(bvid: 'BV_1'));
    await tickDb();
    expect(latest, hasLength(1));

    await svc.setFavorite(favorite: false, record: fav(bvid: 'BV_1'));
    await tickDb();
    expect(latest, isEmpty);

    // 重复取消不抛错
    await svc.setFavorite(favorite: false, record: fav(bvid: 'BV_NONE'));
    expect(latest, isEmpty);
    await sub.cancel();
  });

  test('历史按 (bvid, cid) 去重 upsert：不同分P各一条，同集更新进度并置顶', () async {
    final svc = newSvc(newMemoryDb());
    var latest = <HistoryRecord>[];
    final sub = svc.watchHistory().listen((e) => latest = e);
    await tickDb();

    await svc.recordHistory(
      his(
        bvid: 'BV_X',
        cid: 11,
        positionSec: 10,
        playedAtMs: 1000,
        title: 'X-P1',
      ),
    );
    await svc.recordHistory(
      his(
        bvid: 'BV_X',
        cid: 12,
        positionSec: 20,
        playedAtMs: 2000,
        title: 'X-P2',
      ),
    );
    await tickDb();
    expect(latest, hasLength(2));
    expect(latest.first.cid, 12);

    // 回到 P1 听，只更新 P1 那条并把它移到最前
    await svc.recordHistory(
      his(
        bvid: 'BV_X',
        cid: 11,
        positionSec: 45,
        playedAtMs: 3000,
        title: 'X-P1',
      ),
    );
    await tickDb();
    expect(latest, hasLength(2));
    expect(latest.first.cid, 11);
    expect(latest.first.positionSec, 45);
    expect(latest.first.toTrackRef().cid, 11);
    expect(latest.first.initialPosition, const Duration(seconds: 45));
    await sub.cancel();
  });

  test('节流回写 updateHistoryProgress 只改断点进度，不打乱最近播放排序', () async {
    final svc = newSvc(newMemoryDb());
    var latest = <HistoryRecord>[];
    final sub = svc.watchHistory().listen((e) => latest = e);
    await tickDb();

    await svc.recordHistory(
      his(bvid: 'BV_1', cid: 1, positionSec: 5, playedAtMs: 1000, title: 'A'),
    );
    await svc.recordHistory(
      his(bvid: 'BV_2', cid: 2, positionSec: 8, playedAtMs: 2000, title: 'B'),
    );
    await svc.updateHistoryProgress(bvid: 'BV_1', cid: 1, positionSec: 66);
    await tickDb();

    expect(latest.first.bvid, 'BV_2');
    expect(latest.last.bvid, 'BV_1');
    expect(latest.last.positionSec, 66);
    await sub.cancel();
  });

  test('历史超过 maxCount 上限时自动裁剪最旧记录，保留最新 500 条', () async {
    final db = newMemoryDb();
    final svc = newSvc(db, maxCount: 500);
    var latest = <HistoryRecord>[];
    final sub = svc.watchHistory().listen((e) => latest = e);
    await tickDb();

    for (var i = 1; i <= 510; i++) {
      await svc.recordHistory(his(bvid: 'BV_$i', cid: 1, playedAtMs: i * 1000));
    }
    await tickDb(80);
    expect(latest, hasLength(500));
    expect(latest.first.bvid, 'BV_510');
    expect(latest.last.bvid, 'BV_11');

    final directRows = await db.select(db.historyItems).get();
    expect(directRows, hasLength(500));
    await sub.cancel();
  });

  test('单条删除按自增 id 精准删（不误删同 bvid 其他分P），清空历史不影响收藏', () async {
    final svc = newSvc(newMemoryDb());
    var hist = <HistoryRecord>[];
    var favs = <FavoriteRecord>[];
    final s1 = svc.watchHistory().listen((e) => hist = e);
    final s2 = svc.watchFavorites().listen((e) => favs = e);
    await tickDb();

    await svc.setFavorite(favorite: true, record: fav(bvid: 'BV_K'));
    await svc.recordHistory(his(bvid: 'BV_K', cid: 1, playedAtMs: 100));
    await svc.recordHistory(his(bvid: 'BV_K', cid: 2, playedAtMs: 200));
    await svc.recordHistory(his(bvid: 'BV_K', cid: 3, playedAtMs: 300));
    await tickDb();

    expect(hist, hasLength(3));
    final target = hist.firstWhere((e) => e.cid == 2);
    await svc.deleteHistoryItem(target.id);
    await tickDb();
    expect(hist.map((e) => e.cid).toList(), [3, 1]);

    await svc.clearHistory();
    await tickDb();
    expect(hist, isEmpty);
    expect(favs, hasLength(1)); // 收藏不受清空历史影响
    await s1.cancel();
    await s2.cancel();
  });

  test('真实磁盘文件持久化：关闭数据库（模拟杀进程）后重新打开，收藏与断点进度原样保留', () async {
    final tmpDir = await Directory.systemTemp.createTemp('biting_stage5_test_');
    final file = File('${tmpDir.path}/bilisten_local.sqlite');
    try {
      // 第一次打开写入数据
      final db1 = AppDatabase.withExecutor(NativeDatabase(file));
      final svc1 = DriftLibraryService(db1);
      await svc1.setFavorite(
        favorite: true,
        record: FavoriteRecord(
          bvid: 'BV_PERSIST',
          cid: 77,
          title: '重启后还要在',
          upName: 'UP主X',
          durationSec: 200,
          createdAtMs: 12345,
        ),
      );
      await svc1.recordHistory(
        HistoryRecord(
          id: 0,
          bvid: 'BV_PERSIST',
          cid: 77,
          title: '重启后还要在',
          positionSec: 58,
          playedAtMs: 99999,
          durationSec: 200,
        ),
      );
      await svc1.dispose();
      await db1.close();

      // 模拟进程重启：用全新实例打开同一个 SQLite 文件
      final db2 = AppDatabase.withExecutor(NativeDatabase(file));
      final svc2 = DriftLibraryService(db2);
      try {
        final favs = await svc2.watchFavorites().first;
        final hist = await svc2.watchHistory().first;
        expect(favs, hasLength(1));
        expect(favs.single.bvid, 'BV_PERSIST');
        expect(favs.single.cid, 77);
        expect(favs.single.title, '重启后还要在');
        expect(hist, hasLength(1));
        expect(hist.single.bvid, 'BV_PERSIST');
        expect(hist.single.cid, 77);
        expect(hist.single.positionSec, 58);
      } finally {
        await svc2.dispose();
        await db2.close();
      }
    } finally {
      if (tmpDir.existsSync()) {
        tmpDir.deleteSync(recursive: true);
      }
    }
  });
}

/// 辅助：订阅流并把每次最新快照通过闭包提供给断言读取。
List<T> Function() _collectLatest<T>(Stream<List<T>> stream) {
  var latest = <T>[];
  stream.listen((v) => latest = v);
  return () => latest;
}
