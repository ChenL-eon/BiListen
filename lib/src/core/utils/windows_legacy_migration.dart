import 'dart:io';

// ignore: depend_on_referenced_packages
import 'package:path_provider/path_provider.dart';

/// Windows 旧品牌标识（BiTing / com.biting.app）本地数据向新标识（BiListen / com.bilisten.app）
/// 的一次性安全迁移。
///
/// 为什么需要迁移：
/// - `shared_preferences_windows` 与 `flutter_secure_storage_windows` 都把文件放在
///   `%APPDATA%\<exe CompanyName>\<exe ProductName>\` 下（如 `shared_preferences.json` 和
///   `flutter_secure_storage.dat`）。改名后 `Runner.rc` 的 CompanyName/ProductName 改变，目录随之改变；
/// - `drift_flutter` 默认把 SQLite 放在 `getApplicationDocumentsDirectory()`（Windows 为 `Documents`
///   根目录，不受 CompanyName 影响），本次仅数据库文件名由 `biting_local` 改为 `bilisten_local`。
///
/// 安全原则：
/// 1. **只复制、绝不移动或删除旧文件**（旧文件原样保留作备份）；
/// 2. **仅当目标新文件尚不存在时才复制**，绝不覆盖新版已经写入的任何数据；
/// 3. 所有文件操作异常均吞掉返回，绝不阻塞 App 启动。
class WindowsLegacyMigration {
  const WindowsLegacyMigration._();

  static const String legacyFolderRel = 'com.biting.app/BiTing';
  static const String currentFolderRel = 'com.bilisten.app/BiListen';
  static const String legacyDbFileName = 'biting_local.sqlite';
  static const String currentDbFileName = 'bilisten_local.sqlite';

  /// 纯文件层迁移实现（跨平台可单测），返回实际发生复制的目标文件名列表。
  static Future<List<String>> run({
    required Directory oldSupportDir,
    required Directory newSupportDir,
    required Directory documentsDir,
  }) async {
    final migrated = <String>[];

    Future<void> copyIfMissing(File src, File dst, String label) async {
      try {
        if (await dst.exists()) return; // 新文件已存在：绝不覆盖
        if (!await src.exists()) return; // 无旧文件：跳过
        await dst.parent.create(recursive: true);
        // 二次检查防 TOCTOU：copy 前若已存在仍不覆盖
        if (await dst.exists()) return;
        await src.copy(dst.path);
        migrated.add(label);
      } on Object {
        // 单文件迁移失败静默跳过，不影响启动与其余文件迁移
      }
    }

    for (final name in const [
      'shared_preferences.json',
      'flutter_secure_storage.dat',
    ]) {
      await copyIfMissing(
        File('${oldSupportDir.path}${Platform.pathSeparator}$name'),
        File('${newSupportDir.path}${Platform.pathSeparator}$name'),
        name,
      );
    }

    final oldDb = File(
      '${documentsDir.path}${Platform.pathSeparator}$legacyDbFileName',
    );
    final newDb = File(
      '${documentsDir.path}${Platform.pathSeparator}$currentDbFileName',
    );
    await copyIfMissing(oldDb, newDb, currentDbFileName);
    // 仅当主库本次被复制时，才一并迁移残留的 WAL/SHM（若新库早已存在绝不写入附属文件）
    if (migrated.contains(currentDbFileName)) {
      for (final suffix in const ['-wal', '-shm']) {
        await copyIfMissing(
          File('${oldDb.path}$suffix'),
          File('${newDb.path}$suffix'),
          '$currentDbFileName$suffix',
        );
      }
    }

    return migrated;
  }
}

/// App 启动最早入口（`WidgetsFlutterBinding.ensureInitialized()` 之后、
/// `prepareDesktopStartup()` 读取 `SharedPreferences` 之前）调用。
/// 仅真实 Windows 运行环境执行，测试环境与 Android 直接跳过。
Future<List<String>> migrateLegacyWindowsDataIfNeeded() async {
  if (!Platform.isWindows || Platform.environment['FLUTTER_TEST'] == 'true') {
    return const <String>[];
  }
  try {
    final appData = Platform.environment['APPDATA'];
    if (appData == null || appData.isEmpty) return const <String>[];
    final sep = Platform.pathSeparator;
    final docs = await getApplicationDocumentsDirectory();
    return await WindowsLegacyMigration.run(
      oldSupportDir: Directory(
        '$appData$sep${WindowsLegacyMigration.legacyFolderRel.replaceAll('/', sep)}',
      ),
      newSupportDir: Directory(
        '$appData$sep${WindowsLegacyMigration.currentFolderRel.replaceAll('/', sep)}',
      ),
      documentsDir: docs,
    ).timeout(const Duration(seconds: 3));
  } on Object {
    return const <String>[];
  }
}
