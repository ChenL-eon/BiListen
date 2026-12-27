import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'src/app/biting_app.dart';
import 'src/desktop/desktop_startup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Windows 桌面壳启动前预恢复窗口位置与尺寸（首帧 Show() 之前生效，零跳变；
  // 非 Windows / 测试环境内部直接返回）。
  await prepareDesktopStartup();
  runApp(const ProviderScope(child: BiTingApp()));
}
