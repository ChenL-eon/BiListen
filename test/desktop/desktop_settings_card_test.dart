import 'dart:io';

import 'package:bilisten/src/desktop/desktop_shell_storage.dart';
import 'package:bilisten/src/features/settings/settings_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('设置页桌面行为卡片：默认开关值正确，点击切换立即持久化', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: SettingsPage())),
    );
    await tester.pump(const Duration(milliseconds: 100));

    if (!Platform.isWindows) {
      expect(find.text('桌面行为（Windows）'), findsNothing);
      return;
    }

    await tester.dragUntilVisible(
      find.byKey(const Key('settings_close_to_tray_switch')),
      find.byType(ListView),
      const Offset(0, -300),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.dragUntilVisible(
      find.text(
        '全局快捷键：键盘媒体键（播放/暂停、上一首、下一首），备用组合 Ctrl+Alt+P / Ctrl+Alt+← / Ctrl+Alt+→（即使媒体键被其他软件占用也可用）。',
      ),
      find.byType(ListView),
      const Offset(0, -150),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('桌面行为（Windows）'), findsOneWidget);
    expect(
      find.text(
        '全局快捷键：键盘媒体键（播放/暂停、上一首、下一首），备用组合 Ctrl+Alt+P / Ctrl+Alt+← / Ctrl+Alt+→（即使媒体键被其他软件占用也可用）。',
      ),
      findsOneWidget,
    );

    final closeSwitchFinder = find.descendant(
      of: find.byKey(const Key('settings_close_to_tray_switch')),
      matching: find.byType(Switch),
    );
    final minSwitchFinder = find.descendant(
      of: find.byKey(const Key('settings_minimize_to_tray_switch')),
      matching: find.byType(Switch),
    );

    expect(tester.widget<Switch>(closeSwitchFinder).value, isTrue);
    expect(tester.widget<Switch>(minSwitchFinder).value, isFalse);

    // 切换「最小化到系统托盘」为开启
    await tester.ensureVisible(
      find.byKey(const Key('settings_minimize_to_tray_switch')),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('settings_minimize_to_tray_switch')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<Switch>(minSwitchFinder).value, isTrue);
    expect((await DesktopShellStorage().load()).minimizeToTray, isTrue);

    // 切换「关闭按钮最小化到托盘」为关闭
    await tester.tap(find.byKey(const Key('settings_close_to_tray_switch')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<Switch>(closeSwitchFinder).value, isFalse);
    expect((await DesktopShellStorage().load()).closeToTray, isFalse);
  });
}
