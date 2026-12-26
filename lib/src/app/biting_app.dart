import 'package:material_ui/material_ui.dart';

import '../core/constants/app_info.dart';
import '../core/theme/tokens.dart';
import 'skeleton_home_page.dart';

/// 应用根组件。
class BiTingApp extends StatelessWidget {
  const BiTingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppInfo.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTokens.lightTheme(),
      home: const SkeletonHomePage(),
    );
  }
}
