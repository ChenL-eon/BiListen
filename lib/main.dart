import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'src/app/bilisten_app.dart';
import 'src/core/utils/windows_legacy_migration.dart';
import 'src/desktop/desktop_startup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 必须在任何 SharedPreferences / 数据库读取之前完成旧标识数据的一次性复制迁移
  // （prepareDesktopStartup 内部会加载 SharedPreferences 单例缓存）。
  await migrateLegacyWindowsDataIfNeeded();
  // Windows 桌面壳启动前预恢复窗口位置与尺寸（首帧 Show() 之前生效，零跳变；
  // 非 Windows / 测试环境内部直接返回）。
  await prepareDesktopStartup();
  runApp(const ProviderScope(child: BiListenApp()));
}
