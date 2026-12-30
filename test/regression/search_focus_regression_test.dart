import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/app/bilisten_app.dart';
import 'package:bilisten/src/data/bili/bili_client.dart';
import 'package:bilisten/src/data/bili/bili_providers.dart';
import 'package:bilisten/src/data/bili/cookie/cookie_store.dart';
import 'package:bilisten/src/player/playback_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_bili_adapter.dart';
import '../player/player_ui_test.dart' show FakePlaybackService;

Map<String, dynamic> _loadJson(String path) =>
    Map<String, dynamic>.from(jsonDecode(File(path).readAsStringSync()) as Map);

void main() {
  const timeout = Timeout(Duration(seconds: 10));

  Future<void> pumpHomeWithSearch(WidgetTester tester) async {
    final fakePlayer = FakePlaybackService();
    final searchFixture = _loadJson('test/fixtures/search.json');
    (searchFixture['data']['result'] as List).first['title'] = '测试歌曲 纯享版';
    final adapter = FakeHttpClientAdapter((options) async {
      final path = options.uri.path;
      if (options.uri.host == 'www.bilibili.com') {
        return rawResponse(
          '<html/>',
          setCookies: <String>['buvid3=B3; Domain=.bilibili.com; Path=/'],
        );
      }
      if (path.contains('/finger/spi')) {
        return jsonResponse({
          'code': 0,
          'data': {'b_4': 'B4'},
        });
      }
      if (path.contains('/nav')) {
        return jsonResponse(_loadJson('test/fixtures/nav.json'));
      }
      if (path.contains('/wbi/search/type')) {
        return jsonResponse(searchFixture);
      }
      return jsonResponse({'code': 0, 'data': {}});
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cookieStoreProvider.overrideWithValue(InMemoryCookieStore()),
          biliClientProvider.overrideWith((ref) {
            final client = BiliClient(cookieJar: ref.watch(cookieJarProvider));
            client.dio.httpClientAdapter = adapter;
            return client;
          }),
          playbackServiceProvider.overrideWithValue(fakePlayer),
          audioHandlerInitProvider.overrideWith((ref) async {}),
        ],
        child: const BiListenApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  bool searchFieldHasFocus(WidgetTester tester) {
    final editable = tester.widget<EditableText>(find.byType(EditableText));
    return editable.focusNode.hasFocus;
  }

  Future<void> pushSettingsAndBack(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('home_settings_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // 确认已经进入子路由（首页的设置图标不在子路由顶层，或返回键出现）
    expect(find.byTooltip('Back'), findsWidgets);
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('点击「搜索」按钮提交后释放搜索框焦点，子页面返回后不再自动聚焦弹键盘', (tester) async {
    await pumpHomeWithSearch(tester);

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(searchFieldHasFocus(tester), isTrue);

    await tester.enterText(find.byType(TextField), 'miku');
    await tester.tap(find.widgetWithText(FilledButton, '搜索'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 搜索正常执行、输入框保留关键词，但焦点必须离开输入框
    expect(find.text('测试歌曲 纯享版'), findsWidgets);
    expect(
      (tester.widget<TextField>(find.byType(TextField))).controller!.text,
      'miku',
    );
    expect(searchFieldHasFocus(tester), isFalse, reason: '点击搜索按钮后搜索框不应继续持有焦点');

    await pushSettingsAndBack(tester);
    expect(
      searchFieldHasFocus(tester),
      isFalse,
      reason: '从子页面返回首页后不应恢复搜索框焦点（真机上会触发软键盘自动弹出）',
    );

    // 主动点击搜索框仍应正常获得焦点（不破坏后续手动输入）
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(searchFieldHasFocus(tester), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  }, timeout: timeout);

  testWidgets('键盘搜索键（onSubmitted）提交后释放焦点，子页面返回后不再自动聚焦', (tester) async {
    await pumpHomeWithSearch(tester);

    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '初音未来');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(searchFieldHasFocus(tester), isFalse);
    expect(
      (tester.widget<TextField>(find.byType(TextField))).controller!.text,
      '初音未来',
    );

    await pushSettingsAndBack(tester);
    expect(searchFieldHasFocus(tester), isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
  }, timeout: timeout);
}
