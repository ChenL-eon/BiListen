import 'dart:io';

import 'package:bilisten/src/core/utils/windows_legacy_migration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WindowsLegacyMigration 一次性安全迁移', () {
    late Directory root;
    late Directory oldSupport;
    late Directory newSupport;
    late Directory docs;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('bilisten_mig_test_');
      oldSupport = Directory('${root.path}/old_support');
      newSupport = Directory('${root.path}/new_support');
      docs = Directory('${root.path}/docs');
      await oldSupport.create(recursive: true);
      await docs.create(recursive: true);
    });

    tearDown(() async {
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    });

    test('旧 prefs 与 secure_storage 及 SQLite（含 WAL/SHM）正常复制且保留旧文件', () async {
      await File('${oldSupport.path}/shared_preferences.json')
          .writeAsString('{"flutter.k":1}');
      await File('${oldSupport.path}/flutter_secure_storage.dat')
          .writeAsString('encrypted-blob');
      await File('${docs.path}/biting_local.sqlite').writeAsBytes([1, 2, 3]);
      await File('${docs.path}/biting_local.sqlite-wal').writeAsBytes([4, 5]);
      await File('${docs.path}/biting_local.sqlite-shm').writeAsBytes([6]);

      final migrated = await WindowsLegacyMigration.run(
        oldSupportDir: oldSupport,
        newSupportDir: newSupport,
        documentsDir: docs,
      );

      expect(migrated, contains('shared_preferences.json'));
      expect(migrated, contains('flutter_secure_storage.dat'));
      expect(migrated, contains('bilisten_local.sqlite'));
      expect(
        await File('${newSupport.path}/shared_preferences.json').readAsString(),
        '{"flutter.k":1}',
      );
      expect(
        await File('${newSupport.path}/flutter_secure_storage.dat')
            .readAsString(),
        'encrypted-blob',
      );
      expect(await File('${docs.path}/bilisten_local.sqlite').readAsBytes(), [
        1,
        2,
        3,
      ]);
      expect(
        await File('${docs.path}/bilisten_local.sqlite-wal').readAsBytes(),
        [4, 5],
      );
      expect(
        await File('${docs.path}/bilisten_local.sqlite-shm').readAsBytes(),
        [6],
      );

      // 旧文件必须原样保留
      expect(await File('${docs.path}/biting_local.sqlite').exists(), isTrue);
      expect(
        await File('${oldSupport.path}/shared_preferences.json').exists(),
        isTrue,
      );
    });

    test('新目录已有新文件时绝不覆盖，且不向已有新库写入旧 WAL', () async {
      await newSupport.create(recursive: true);
      await File('${newSupport.path}/shared_preferences.json')
          .writeAsString('{"new":true}');
      await File('${docs.path}/bilisten_local.sqlite').writeAsBytes([9, 9, 9]);

      await File('${oldSupport.path}/shared_preferences.json')
          .writeAsString('{"old":true}');
      await File('${docs.path}/biting_local.sqlite').writeAsBytes([1, 1, 1]);
      await File('${docs.path}/biting_local.sqlite-wal').writeAsBytes([8, 8]);

      final migrated = await WindowsLegacyMigration.run(
        oldSupportDir: oldSupport,
        newSupportDir: newSupport,
        documentsDir: docs,
      );

      expect(migrated, isEmpty);
      expect(
        await File('${newSupport.path}/shared_preferences.json').readAsString(),
        '{"new":true}',
      );
      expect(await File('${docs.path}/bilisten_local.sqlite').readAsBytes(), [
        9,
        9,
        9,
      ]);
      expect(
        await File('${docs.path}/bilisten_local.sqlite-wal').exists(),
        isFalse,
      );
    });

    test('同名文件不自我覆盖且重复执行第二次完全幂等', () async {
      await File('${docs.path}/shared_preferences.json')
          .writeAsString('{"keep":1}');
      await File('${docs.path}/biting_local.sqlite').writeAsBytes([7]);

      final first = await WindowsLegacyMigration.run(
        oldSupportDir: docs,
        newSupportDir: docs,
        documentsDir: docs,
      );
      // prefs 同名不自我复制，数据库因新旧文件名不同正常复制一次
      expect(first, isNot(contains('shared_preferences.json')));
      expect(first, contains('bilisten_local.sqlite'));
      expect(
        await File('${docs.path}/shared_preferences.json').readAsString(),
        '{"keep":1}',
      );
      expect(await File('${docs.path}/biting_local.sqlite').readAsBytes(), [7]);

      final second = await WindowsLegacyMigration.run(
        oldSupportDir: docs,
        newSupportDir: docs,
        documentsDir: docs,
      );
      expect(second, isEmpty);
    });

    test('旧文件完全不存在时不创建多余文件也不报错', () async {
      final migrated = await WindowsLegacyMigration.run(
        oldSupportDir: oldSupport,
        newSupportDir: newSupport,
        documentsDir: docs,
      );
      expect(migrated, isEmpty);
      expect(await newSupport.exists(), isFalse);
      expect(
        await File('${docs.path}/bilisten_local.sqlite').exists(),
        isFalse,
      );
    });

    test('FLUTTER_TEST=true 时顶层守卫直接跳过绝不触碰真实目录', () async {
      final res = await migrateLegacyWindowsDataIfNeeded();
      expect(res, isEmpty);
    });
  });
}
