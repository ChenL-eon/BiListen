import 'dart:async';

import 'package:bilisten/src/data/bili/bili_client.dart';
import 'package:bilisten/src/data/bili/bili_providers.dart'
    show biliClientProvider;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:bilisten/src/data/bili/cookie/cookie_store.dart';
import 'package:bilisten/src/data/lyrics/lyric_models.dart';
import 'package:bilisten/src/data/lyrics/lyrics_repository.dart';
import 'package:bilisten/src/features/player/lyric_panel.dart';
import 'package:bilisten/src/desktop/desktop_gateways.dart';
import 'package:bilisten/src/desktop/desktop_shell_providers.dart';
import 'package:bilisten/src/desktop/desktop_shell_service.dart';
import 'package:bilisten/src/desktop/desktop_shell_storage.dart'
    show DesktopShellPrefs;
import 'package:bilisten/src/desktop/lyrics/desktop_lyrics_controller.dart';
import 'package:bilisten/src/features/player/lyrics_providers.dart';
import 'package:bilisten/src/features/player/player_page.dart';
import 'package:bilisten/src/player/playback_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../player/player_ui_test.dart' show FakePlaybackService;

class _SpyDesktopLyrics implements DesktopLyricsController {
  final List<List<LyricLine>> pushed = <List<LyricLine>>[];

  @override
  void setLyricLines(List<LyricLine> lines, {String statusText = ''}) {
    pushed.add(List<LyricLine>.from(lines));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _NoopWindowGateway implements DesktopWindowGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _NoopTrayGateway implements DesktopTrayGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _NoopHotkeyGateway implements DesktopHotkeyGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _TestDesktopPrefsController extends DesktopBehaviorPrefsController {
  @override
  DesktopShellPrefs build() => const DesktopShellPrefs();

  void setLyricsFlag(bool value) {
    state = state.copyWith(lyricsEnabled: value);
  }
}

const _trackA = TrackRef(
  bvid: 'BVtrackA',
  cid: 1001,
  title: '夜に駆ける',
  durationSec: 248,
);

const _trackB = TrackRef(
  bvid: 'BVtrackB',
  cid: 2002,
  title: 'アイドル',
  durationSec: 214,
);

LyricBundle _bundle(String trackKey, String tag) {
  return LyricBundle(
    trackKey: trackKey,
    source: LyricSource.netease,
    sourceLabel: '$tag · 歌手',
    lines: <LyricLine>[
      LyricLine(timeMs: 0, text: '$tag 第一句'),
      LyricLine(timeMs: 5000, text: '$tag 第二句'),
      LyricLine(timeMs: 10000, text: '$tag 第三句'),
      LyricLine(timeMs: 15000, text: '$tag 第四句'),
    ],
  );
}

class _FakeLyricsRepository extends LyricsRepository {
  _FakeLyricsRepository()
    : super(biliClient: BiliClient(cookieStore: InMemoryCookieStore()));

  int resolveCalls = 0;
  final List<String> resolvedBvids = <String>[];
  final List<int> resolvedDurationMs = <int>[];
  final List<int?> resolvedCids = <int?>[];
  final Map<String, Future<LyricResolveResult> Function()> handlers =
      <String, Future<LyricResolveResult> Function()>{};
  List<LyricCandidate> searchResults = const <LyricCandidate>[];
  int searchCalls = 0;
  int restoreAutoCalls = 0;
  LyricResolveResult? candidateResult;

  @override
  Future<LyricResolveResult> resolveLyrics({
    required String bvid,
    required int? cid,
    required String title,
    String? partTitle,
    String? upName,
    required int durationMs,
    bool forceRefresh = false,
    bool ignoreSessionCache = false,
    bool Function()? shouldSkip,
  }) async {
    resolveCalls++;
    resolvedBvids.add(bvid);
    resolvedDurationMs.add(durationMs);
    resolvedCids.add(cid);
    final custom = handlers[bvid];
    if (custom != null) return custom();
    return LyricResolveResult.bundle(_bundle('$bvid:${cid ?? 0}', title));
  }

  int searchFailuresRemaining = 0;
  final List<bool> searchThrowOnErrorArgs = <bool>[];

  @override
  Future<List<LyricCandidate>> searchCandidates(
    String keyword, {
    int limit = 8,
    bool throwOnError = false,
    bool Function()? shouldSkip,
  }) async {
    searchCalls++;
    searchThrowOnErrorArgs.add(throwOnError);
    if (searchFailuresRemaining > 0) {
      searchFailuresRemaining--;
      throw const LyricsSearchException('mock network timeout');
    }
    return searchResults;
  }

  @override
  Future<LyricResolveResult> loadFromCandidate({
    required String bvid,
    required int? cid,
    required LyricCandidate candidate,
    bool remember = true,
  }) async {
    return candidateResult ??
        LyricResolveResult.bundle(_bundle('$bvid:$cid', candidate.name));
  }

  @override
  Future<LyricResolveResult> restoreAutoForTrack({
    required String bvid,
    required int? cid,
    required String title,
    String? partTitle,
    String? upName,
    required int durationMs,
  }) async {
    restoreAutoCalls++;
    return LyricResolveResult.bundle(_bundle('$bvid:$cid', '自动恢复'));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LyricsController 曲目与竞态控制', () {
    test('切歌防串：慢返回的旧曲目结果绝不覆盖新曲目歌词', () async {
      final fakePlayer = FakePlaybackService();
      final fakeRepo = _FakeLyricsRepository();
      final completerA = Completer<LyricResolveResult>();
      final completerB = Completer<LyricResolveResult>();
      fakeRepo.handlers['BVtrackA'] = () => completerA.future;
      fakeRepo.handlers['BVtrackB'] = () => completerB.future;

      final container = ProviderContainer(
        overrides: [
          playbackServiceProvider.overrideWithValue(fakePlayer),
          lyricsRepositoryProvider.overrideWithValue(fakeRepo),
          lyricsAutoResolveProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(fakePlayer.dispose);

      container.read(lyricsControllerProvider);
      await fakePlayer.playTrack(_trackA);
      await Future<void>.delayed(Duration.zero);
      await fakePlayer.playTrack(_trackB);
      await Future<void>.delayed(Duration.zero);

      expect(fakeRepo.resolvedBvids, <String>['BVtrackA', 'BVtrackB']);

      // B 先完成，A 后完成。
      completerB.complete(
        LyricResolveResult.bundle(_bundle('BVtrackB:2002', 'B')),
      );
      await Future<void>.delayed(Duration.zero);
      completerA.complete(
        LyricResolveResult.bundle(_bundle('BVtrackA:1001', 'A')),
      );
      await Future<void>.delayed(Duration.zero);

      final s = container.read(lyricsControllerProvider);
      expect(s.status, LyricsLoadStatus.ready);
      expect(s.lines.first.text, 'B 第一句');
    });

    test('同一 bvid 仅补齐 cid 不重搜；切多 P（cid 有效值切换）重新匹配', () async {
      final fakePlayer = FakePlaybackService();
      final fakeRepo = _FakeLyricsRepository();
      final container = ProviderContainer(
        overrides: [
          playbackServiceProvider.overrideWithValue(fakePlayer),
          lyricsRepositoryProvider.overrideWithValue(fakeRepo),
          lyricsAutoResolveProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(fakePlayer.dispose);
      container.read(lyricsControllerProvider);

      await fakePlayer.playTrack(
        const TrackRef(
          bvid: 'BVmulti',
          cid: null,
          title: '第一P',
          durationSec: 100,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(fakeRepo.resolveCalls, 1);

      // cid 从 null 补齐到 555：不重新发 resolveLyrics。
      await fakePlayer.playTrack(
        const TrackRef(
          bvid: 'BVmulti',
          cid: 555,
          title: '第一P',
          durationSec: 100,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(fakeRepo.resolveCalls, 1);
      expect(container.read(lyricsControllerProvider).trackKey, 'BVmulti:555');

      // 切到第二 P（cid 555 -> 666）：重新匹配。
      await fakePlayer.playTrack(
        const TrackRef(
          bvid: 'BVmulti',
          cid: 666,
          title: '第二P',
          durationSec: 120,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(fakeRepo.resolveCalls, 2);
    });

    test('回归：多 P 合集整稿估值时长污染首搜后，引擎真实分集时长下发自动重匹配修正', () async {
      final fakePlayer = FakePlaybackService();
      final fakeRepo = _FakeLyricsRepository();
      final cand = LyricCandidate(
        id: 1409311773,
        name: '夜に駆ける',
        artist: 'YOASOBI',
        durationMs: 261013,
      );
      fakeRepo.handlers['BVtake'] = () async {
        // 模拟真实仓库：传进来整稿总时长（>60s 偏差 11000s）时落入超容差候选；传真实分集时长时命中 TAKE 版。
        if (fakeRepo.resolvedDurationMs.last > 600000) {
          return LyricResolveResult.candidates(<LyricCandidate>[
            cand,
          ], message: '时长差距较大');
        }
        return LyricResolveResult.bundle(
          _bundle('BVtake:667', '夜に駆ける - From THE FIRST TAKE'),
        );
      };
      final container = ProviderContainer(
        overrides: [
          playbackServiceProvider.overrideWithValue(fakePlayer),
          lyricsRepositoryProvider.overrideWithValue(fakeRepo),
          lyricsAutoResolveProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(fakePlayer.dispose);
      container.read(lyricsControllerProvider);

      // 1) 起播首帧：TrackRef.durationSec 是整稿合集总时长 11732s，cid 尚未补齐（null）。
      await fakePlayer.playTrack(
        const TrackRef(
          bvid: 'BVtake',
          cid: null,
          title: '夜に駆ける - From THE FIRST TAKE - YOASOBI',
          partTitle: 'Video_1793868048939_667第2版',
          durationSec: 11732,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(fakeRepo.resolveCalls, 1);
      expect(
        container.read(lyricsControllerProvider).status,
        LyricsLoadStatus.candidates,
      );

      // 2) 协议层补全 cid=667（同 bvid 仅 cid 补齐），随后引擎解析出真实分集时长 248546ms。
      await fakePlayer.playTrack(
        const TrackRef(
          bvid: 'BVtake',
          cid: 667,
          title: '夜に駆ける - From THE FIRST TAKE - YOASOBI',
          partTitle: 'Video_1793868048939_667第2版',
          durationSec: 11732,
        ),
      );
      fakePlayer.emitDurationForTest(const Duration(milliseconds: 248546));
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }

      final s = container.read(lyricsControllerProvider);
      expect(
        s.status,
        LyricsLoadStatus.ready,
        reason: '拿到真实分集时长后应自动修正命中歌词，而非停在候选态',
      );
      expect(fakeRepo.resolvedDurationMs.last, 248546);
      expect(fakeRepo.resolvedCids.last, 667);
      expect(s.lines.first.text, contains('夜に駆ける'));

      // 3) 每秒 position 推进绝不触发重新搜索。
      final callsAfterFix = fakeRepo.resolveCalls;
      await fakePlayer.seekTo(const Duration(seconds: 10));
      await Future<void>.delayed(Duration.zero);
      expect(fakeRepo.resolveCalls, callsAfterFix);
    });

    test('回归：单 P 真实时长与估值仅亚秒级微差（546ms）时不重复请求歌词', () async {
      final fakePlayer = FakePlaybackService();
      final fakeRepo = _FakeLyricsRepository();
      final container = ProviderContainer(
        overrides: [
          playbackServiceProvider.overrideWithValue(fakePlayer),
          lyricsRepositoryProvider.overrideWithValue(fakeRepo),
          lyricsAutoResolveProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(fakePlayer.dispose);
      container.read(lyricsControllerProvider);

      await fakePlayer.playTrack(
        const TrackRef(bvid: 'BVs', cid: 1, title: '单P歌', durationSec: 248),
      );
      fakePlayer.emitDurationForTest(const Duration(milliseconds: 248546));
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(fakeRepo.resolveCalls, 1);
    });

    test('用户手动选定歌词版本后，引擎随后下发真实时长变化绝不自动覆盖用户选择', () async {
      final fakePlayer = FakePlaybackService();
      final fakeRepo = _FakeLyricsRepository();
      fakeRepo.candidateResult = LyricResolveResult.bundle(
        _bundle('BVman:1', '用户手动指定版本'),
      );
      final container = ProviderContainer(
        overrides: [
          playbackServiceProvider.overrideWithValue(fakePlayer),
          lyricsRepositoryProvider.overrideWithValue(fakeRepo),
          lyricsAutoResolveProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(fakePlayer.dispose);
      container.read(lyricsControllerProvider);

      await fakePlayer.playTrack(
        const TrackRef(bvid: 'BVman', cid: 1, title: '长合集', durationSec: 11732),
      );
      await Future<void>.delayed(Duration.zero);
      final manual = LyricCandidate(
        id: 777,
        name: '用户手选版',
        artist: '歌手',
        durationMs: 180000,
      );
      final ok = await container
          .read(lyricsControllerProvider.notifier)
          .selectCandidate(manual);
      expect(ok, isTrue);
      expect(
        container.read(lyricsControllerProvider).lines.first.text,
        contains('用户手动指定版本'),
      );

      final callsBefore = fakeRepo.resolveCalls;
      fakePlayer.emitDurationForTest(const Duration(milliseconds: 248546));
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(fakeRepo.resolveCalls, callsBefore);
      expect(
        container.read(lyricsControllerProvider).lines.first.text,
        contains('用户手动指定版本'),
      );
    });
  });

  group('关键词清洗与短词回退护栏', () {
    test('乱码系统分集名不污染主标题歌名，短词回退优先歌名首段而非歌手尾段', () {
      final kw = LyricsRepository.cleanKeywordFromTitle(
        '夜に駆ける - From THE FIRST TAKE - YOASOBI',
        partTitle: 'Video_1793868048939_667第2版',
      );
      expect(kw, contains('夜に駆ける'));
      expect(kw, isNot(contains('1793868048939')));
      expect(
        LyricsRepository.fallbackShortKeyword(
          '夜に駆ける - From THE FIRST TAKE - YOASOBI',
        ),
        '夜に駆ける',
      );
    });
  });

  group('手动重搜可靠性与真实时长展示', () {
    test('手动重搜单次委托仓库重试，正确映射成功/异常/真空三种状态', () async {
      final fakePlayer = FakePlaybackService();
      final fakeRepo = _FakeLyricsRepository();
      fakeRepo.searchResults = const <LyricCandidate>[
        LyricCandidate(id: 1, name: '歌名', artist: '歌手', durationMs: 248000),
      ];
      final container = ProviderContainer(
        overrides: [
          playbackServiceProvider.overrideWithValue(fakePlayer),
          lyricsRepositoryProvider.overrideWithValue(fakeRepo),
          lyricsAutoResolveProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(fakePlayer.dispose);
      container.read(lyricsControllerProvider);

      // 1) 仓库返回成功候选（重试逻辑内聚在真实仓库层，这里验证 controller 单次调用并透传结果）。
      fakeRepo.searchFailuresRemaining = 0;
      await container
          .read(lyricsControllerProvider.notifier)
          .searchManually('夜に駆ける');
      var s = container.read(lyricsControllerProvider);
      expect(fakeRepo.searchCalls, 1, reason: '重试收敛在仓库层，controller 只调一次不嵌套重试');
      expect(fakeRepo.searchThrowOnErrorArgs, everyElement(isTrue));
      expect(s.searchResults.length, 1);
      expect(s.searchError, isEmpty);
      expect(s.isSearching, isFalse);

      // 2) 仓库重试后仍抛异常：controller 映射为明确网络异常提示，且不误判为真空结果。
      fakeRepo.searchFailuresRemaining = 1;
      await container
          .read(lyricsControllerProvider.notifier)
          .searchManually('夜に駆ける');
      s = container.read(lyricsControllerProvider);
      expect(fakeRepo.searchCalls, 2, reason: '本次失败也只调用仓库一次，绝不二次嵌套重试');
      expect(s.searchResults, isEmpty);
      expect(s.searchError, contains('超时或网络异常'));
      expect(s.isSearching, isFalse);

      // 3) 真正无结果：不显示网络异常提示。
      fakeRepo.searchFailuresRemaining = 0;
      fakeRepo.searchResults = const <LyricCandidate>[];
      await container
          .read(lyricsControllerProvider.notifier)
          .searchManually('完全不存在的歌xyz');
      s = container.read(lyricsControllerProvider);
      expect(s.searchResults, isEmpty);
      expect(s.searchError, isEmpty);
      expect(s.isSearching, isFalse);
    });
    testWidgets('弹窗显示引擎真实分集时长而非整稿时长，搜索异常显示重试提示', (tester) async {
      final fakePlayer = FakePlaybackService();
      final fakeRepo = _FakeLyricsRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            playbackServiceProvider.overrideWithValue(fakePlayer),
            lyricsRepositoryProvider.overrideWithValue(fakeRepo),
            lyricsAutoResolveProvider.overrideWithValue(true),
          ],
          child: const MaterialApp(
            home: Scaffold(body: SizedBox(height: 460, child: LyricPanel())),
          ),
        ),
      );
      await fakePlayer.playTrack(
        const TrackRef(
          bvid: 'BVtake',
          cid: 667,
          title: '夜に駆ける - From THE FIRST TAKE - YOASOBI',
          durationSec: 11732,
        ),
      );
      fakePlayer.emitDurationForTest(const Duration(milliseconds: 248546));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.byKey(const Key('lyric_search_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.textContaining('当前曲目时长：4:08'), findsOneWidget);
      expect(find.textContaining('195:32'), findsNothing);

      fakeRepo.searchFailuresRemaining = 1; // 仓库内建重试后仍失败的最终异常
      await tester.tap(find.byKey(const Key('lyric_search_submit')));
      await tester.pump();
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(fakeRepo.searchCalls, 1, reason: '重试收敛在仓库层，controller 不再二次嵌套重试');
      expect(find.textContaining('超时或网络异常'), findsWidgets);
      expect(find.text('暂无搜索结果'), findsNothing);
    });
  });

  group('LyricPanel 与 PlayerPage 歌词 UI', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    testWidgets('歌词高亮、点击歌词行 seek 到对应时间、手动重搜并选候选', (tester) async {
      final fakePlayer = FakePlaybackService();
      final fakeRepo = _FakeLyricsRepository();
      fakeRepo.searchResults = const <LyricCandidate>[
        LyricCandidate(
          id: 9001,
          name: '手动选中的版本',
          artist: '歌手X',
          durationMs: 248500,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            playbackServiceProvider.overrideWithValue(fakePlayer),
            lyricsRepositoryProvider.overrideWithValue(fakeRepo),
            lyricsAutoResolveProvider.overrideWithValue(true),
          ],
          child: const MaterialApp(
            home: Scaffold(body: SizedBox(height: 460, child: LyricPanel())),
          ),
        ),
      );
      await fakePlayer.playTrack(_trackA);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.textContaining('第一句'), findsOneWidget);
      // 进度到 6 秒：第二句（5000ms）成为当前行（广播流微任务派发 + postFrame 动画需多帧推进）。
      await fakePlayer.seekTo(const Duration(milliseconds: 6000));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(find.text('夜に駆ける 第二句'), findsOneWidget);
      await tester.tap(find.byKey(const Key('lyric_line_2')));
      await tester.pump();
      expect(
        fakePlayer.currentState.position,
        const Duration(milliseconds: 10000),
      );

      // 打开手动重搜弹窗、输入关键词、搜索并选择候选。
      await tester.tap(find.byKey(const Key('lyric_search_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      await tester.enterText(
        find.byKey(const Key('lyric_search_input')),
        '夜に駆ける YOASOBI',
      );
      await tester.tap(find.byKey(const Key('lyric_search_submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakeRepo.searchCalls, 1);
      expect(find.byKey(const Key('lyric_search_result_9001')), findsOneWidget);

      await tester.tap(find.byKey(const Key('lyric_search_result_9001')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('手动选中的版本 第一句'), findsOneWidget);
    });

    testWidgets('时长容差外候选确认列表可点选消除错配风险', (tester) async {
      final fakePlayer = FakePlaybackService();
      final fakeRepo = _FakeLyricsRepository();
      fakeRepo.handlers['BVtrackA'] = () async =>
          LyricResolveResult.candidates(const <LyricCandidate>[
            LyricCandidate(
              id: 3001,
              name: '现场版',
              artist: '歌手',
              durationMs: 220000,
            ),
          ], message: '找到同名歌曲但版本时长差距较大，请手动确认歌词版本');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            playbackServiceProvider.overrideWithValue(fakePlayer),
            lyricsRepositoryProvider.overrideWithValue(fakeRepo),
            lyricsAutoResolveProvider.overrideWithValue(true),
          ],
          child: const MaterialApp(
            home: Scaffold(body: SizedBox(height: 460, child: LyricPanel())),
          ),
        ),
      );
      await fakePlayer.playTrack(_trackA);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.textContaining('时长差距较大'), findsOneWidget);
      expect(find.byKey(const Key('lyric_candidate_3001')), findsOneWidget);

      await tester.tap(find.byKey(const Key('lyric_candidate_3001')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('现场版 第一句'), findsOneWidget);
    });

    testWidgets('鼠标滚轮滚动歌词也暂停自动跟随并显示回到当前行，点击后恢复跟随', (tester) async {
      final fakePlayer = FakePlaybackService();
      final fakeRepo = _FakeLyricsRepository();
      final manyLines = List<LyricLine>.generate(
        30,
        (i) => LyricLine(timeMs: i * 5000, text: '第$i句歌词内容'),
      );
      fakeRepo.handlers['BVtrackA'] = () async => LyricResolveResult.bundle(
        LyricBundle(
          trackKey: 'BVtrackA:1001',
          source: LyricSource.netease,
          sourceLabel: '长列表 · 歌手',
          lines: manyLines,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            playbackServiceProvider.overrideWithValue(fakePlayer),
            lyricsRepositoryProvider.overrideWithValue(fakeRepo),
            lyricsAutoResolveProvider.overrideWithValue(true),
          ],
          child: const MaterialApp(
            home: Scaffold(body: SizedBox(height: 460, child: LyricPanel())),
          ),
        ),
      );
      await fakePlayer.playTrack(_trackA);
      await fakePlayer.seekTo(const Duration(seconds: 60)); // activeIndex = 12
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }

      expect(
        find.byKey(const Key('lyric_back_to_current_button')),
        findsNothing,
      );
      final listFinder = find.byKey(const Key('lyric_line_list'));
      final controller = tester.widget<ListView>(listFinder).controller!;
      final offsetBeforeWheel = controller.position.pixels;

      // 模拟鼠标悬停在歌词列表上并向下滚动滚轮（大幅偏离当前行）。
      final pointer = TestPointer(99, PointerDeviceKind.mouse);
      final center = tester.getCenter(listFinder);
      pointer.hover(center);
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 420)));
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }

      expect(
        find.byKey(const Key('lyric_back_to_current_button')),
        findsOneWidget,
        reason: '桌面鼠标滚轮滚动后必须暂停自动跟随并出现「回到当前行」按钮',
      );
      final offsetAfterWheel = controller.position.pixels;
      expect(
        (offsetAfterWheel - offsetBeforeWheel).abs(),
        greaterThan(120),
        reason: '滚轮后滚动位置应真实偏离而非被强行锁死',
      );

      // 滚轮偏离期间跨句推进播放，不得把用户强拽回当前行。
      await fakePlayer.seekTo(const Duration(seconds: 120)); // activeIndex = 24
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(
        find.byKey(const Key('lyric_back_to_current_button')),
        findsOneWidget,
        reason: '暂停跟随期间换句也不得自动抢回滚动位置',
      );
      expect(
        (controller.position.pixels - offsetAfterWheel).abs(),
        lessThan(5),
        reason: '暂停跟随期间 ScrollController 偏移量绝不被程序动画改动',
      );

      // 点「回到当前行」恢复自动跟随并滚动到第 24 句。
      await tester.tap(find.byKey(const Key('lyric_back_to_current_button')));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(
        find.byKey(const Key('lyric_back_to_current_button')),
        findsNothing,
      );
      expect((controller.position.pixels - 24 * 50).abs(), lessThan(5));
    });

    testWidgets('PlayerPage 默认黑胶视图，切换「歌词」后再切回「黑胶」', (tester) async {
      final fakePlayer = FakePlaybackService();
      final fakeRepo = _FakeLyricsRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            playbackServiceProvider.overrideWithValue(fakePlayer),
            lyricsRepositoryProvider.overrideWithValue(fakeRepo),
            lyricsAutoResolveProvider.overrideWithValue(true),
          ],
          child: const MaterialApp(home: PlayerPage()),
        ),
      );
      await fakePlayer.playTrack(_trackA);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // 默认黑胶态，不显示歌词面板，不自动请求歌词（因为尚未激活面板时 controller 已在后台匹配，
      // 此处检查视图组件渲染状态）。
      expect(find.byType(LyricPanel), findsNothing);

      await tester.tap(find.byKey(const Key('player_tab_lyrics')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(LyricPanel), findsOneWidget);

      await tester.tap(find.byKey(const Key('player_tab_vinyl')));
      await tester.pump();
      expect(find.byType(LyricPanel), findsNothing);
    });
  });

  group('9C 歌词控制器回归修复专项', () {
    test(
      '同 bvid 的 cid 从 null 补齐为真实 cid 后，立即携带真实 cid 重查以命中 B 站 CC 字幕',
      () async {
        final fakePlayer = FakePlaybackService();
        final fakeRepo = _FakeLyricsRepository();
        final loggedInClient = BiliClient(cookieStore: InMemoryCookieStore());
        await loggedInClient.cookieJar.putManual(
          'SESSDATA',
          'login_for_cc_test',
        );
        fakeRepo.handlers['BVcidfill'] = () async {
          final cidNow = fakeRepo.resolvedCids.last;
          if (cidNow != null && cidNow > 0) {
            return LyricResolveResult.bundle(
              _bundle('BVcidfill:$cidNow', 'B站CC字幕歌词'),
            );
          }
          return LyricResolveResult.bundle(_bundle('BVcidfill:0', '网易云兜底歌词'));
        };

        final container = ProviderContainer(
          overrides: [
            playbackServiceProvider.overrideWithValue(fakePlayer),
            lyricsRepositoryProvider.overrideWithValue(fakeRepo),
            biliClientProvider.overrideWithValue(loggedInClient),
            lyricsAutoResolveProvider.overrideWithValue(true),
          ],
        );
        addTearDown(container.dispose);
        addTearDown(fakePlayer.dispose);
        container.read(lyricsControllerProvider);

        await fakePlayer.playTrack(
          const TrackRef(
            bvid: 'BVcidfill',
            cid: null,
            title: '某歌曲',
            durationSec: 200,
          ),
        );
        for (var i = 0; i < 5; i++) {
          await Future<void>.delayed(Duration.zero);
        }

        expect(
          container.read(lyricsControllerProvider).lines.first.text,
          contains('网易云兜底歌词'),
        );
        expect(fakeRepo.resolvedCids.last, isNull);

        // 同 bvid 补齐真实 cid=667
        await fakePlayer.playTrack(
          const TrackRef(
            bvid: 'BVcidfill',
            cid: 667,
            title: '某歌曲',
            durationSec: 200,
          ),
        );
        for (var i = 0; i < 8; i++) {
          await Future<void>.delayed(Duration.zero);
        }

        final s = container.read(lyricsControllerProvider);
        expect(fakeRepo.resolvedCids.last, 667, reason: '补齐真实 cid 后必须重查一次解析');
        expect(s.trackKey, 'BVcidfill:667');
        expect(s.status, LyricsLoadStatus.ready);
        expect(s.lines.first.text, contains('B站CC字幕歌词'));
      },
    );

    test('歌词已 ready 后开启桌面悬浮歌词开关：立即把当前歌词行推送给桌面歌词，无需等切歌', () async {
      final fakePlayer = FakePlaybackService();
      final fakeRepo = _FakeLyricsRepository();
      fakeRepo.handlers['BVdesk'] = () async =>
          LyricResolveResult.bundle(_bundle('BVdesk:1', '桌面当前已加载歌词'));

      final spyDesktop = _SpyDesktopLyrics();
      final shellService = DesktopShellService(
        windowGateway: _NoopWindowGateway(),
        trayGateway: _NoopTrayGateway(),
        hotkeyGateway: _NoopHotkeyGateway(),
        playback: fakePlayer,
        lyricsController: spyDesktop,
      );

      final container = ProviderContainer(
        overrides: [
          playbackServiceProvider.overrideWithValue(fakePlayer),
          lyricsRepositoryProvider.overrideWithValue(fakeRepo),
          lyricsAutoResolveProvider.overrideWithValue(true),
          desktopShellServiceProvider.overrideWithValue(shellService),
          desktopBehaviorPrefsProvider.overrideWith(
            () => _TestDesktopPrefsController(),
          ),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(fakePlayer.dispose);
      container.read(lyricsControllerProvider);
      // 触发 desktopBehaviorPrefsProvider 初始构建（模拟开关初始为 false）
      container.read(desktopBehaviorPrefsProvider);

      await fakePlayer.playTrack(
        const TrackRef(bvid: 'BVdesk', cid: 1, title: '桌面歌', durationSec: 200),
      );
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(
        container.read(lyricsControllerProvider).status,
        LyricsLoadStatus.ready,
      );
      spyDesktop.pushed.clear();

      // 歌词已 ready 后，用户打开桌面悬浮歌词开关
      final prefsCtl = container.read(
        desktopBehaviorPrefsProvider.notifier,
      ) as _TestDesktopPrefsController;
      prefsCtl.setLyricsFlag(true);
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(Duration.zero);
      }

      expect(spyDesktop.pushed, isNotEmpty, reason: '开启桌面歌词开关后应立即推送当前歌词');
      expect(spyDesktop.pushed.last.first.text, contains('桌面当前已加载歌词'));
      await shellService.dispose();
    });
  });
}
