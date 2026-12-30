// 二期 9C：歌词真实联网冒烟脚本（B 站 CC + 网易云公开 LRC 兜底）。
// 用法：在项目根目录执行 `dart run tool/smoke_lyrics.dart`
// 注意：纯 Dart 脚本（零 Flutter 插件 import），低频运行（内置节流），只拉歌词文本不播放第三方音频。

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:bilisten/src/data/bili/bili_client.dart';
import 'package:bilisten/src/data/lyrics/lyric_models.dart';
import 'package:bilisten/src/data/lyrics/lyrics_repository.dart';

Future<void> main() async {
  var failed = 0;
  void check(bool ok, String label, [String detail = '']) {
    stdout.writeln(
      '${ok ? '[PASS]' : '[FAIL]'} $label${detail.isEmpty ? '' : ' | $detail'}',
    );
    if (!ok) failed++;
  }

  final client = BiliClient();
  final neteaseDio = Dio(
    BaseOptions(
      baseUrl: 'https://music.163.com',
      responseType: ResponseType.plain,
      validateStatus: (s) => s != null && s < 600,
    ),
  );
  var cookieLeak = false;
  neteaseDio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        if (options.headers.keys.any((k) => k.toLowerCase() == 'cookie')) {
          cookieLeak = true;
        }
        handler.next(options);
      },
    ),
  );

  final repo = LyricsRepository(
    biliClient: client,
    neteaseDio: neteaseDio,
    isLoggedIn: () => false, // 显式游客态：验证跳过 B 站 CC 直接走网易云兜底
    minNeteaseInterval: const Duration(milliseconds: 700),
  );

  try {
    // 1. 关键词清洗
    final cleaned = LyricsRepository.cleanKeywordFromTitle(
      '[Hi-Res 48kHz/24bit][中字]YOASOBI - 夜に駆ける',
    );
    check(cleaned == 'YOASOBI - 夜に駆ける', '噪声括号清洗保留歌名与歌手', 'got="$cleaned"');

    // 2. THE FIRST TAKE 版本时长优选（当前分集 248.546s）
    final r1 = await repo.resolveLyrics(
      bvid: 'BV_smoke_tft',
      cid: 111,
      title: '夜に駆ける - From THE FIRST TAKE - YOASOBI',
      durationMs: 248546,
    );
    final b1 = r1.bundle;
    check(
      r1.type == LyricResolveType.bundle &&
          b1 != null &&
          b1.source == LyricSource.netease &&
          b1.lines.length >= 10 &&
          b1.sourceLabel.contains('FIRST TAKE'),
      '时长优选精准命中 THE FIRST TAKE 版本歌词',
      'type=${r1.type} label=${b1?.sourceLabel} lines=${b1?.lines.length}',
    );

    // 3. 普通版（约 261s）带噪声标题
    final r2 = await repo.resolveLyrics(
      bvid: 'BV_smoke_norm',
      cid: 222,
      title: '[Hi-Res 48kHz/24bit][中字]YOASOBI - 夜に駆ける',
      durationMs: 261000,
    );
    check(
      r2.type == LyricResolveType.bundle &&
          (r2.bundle?.lines.isNotEmpty ?? false),
      '普通版带噪声标题自动匹配歌词成功',
      'label=${r2.bundle?.sourceLabel} lines=${r2.bundle?.lines.length}',
    );

    // 4. 防错配护栏：目标时长 60s（与实际 4 分钟版本相差 >3 分钟）不应盲目硬套歌词
    final r3 = await repo.resolveLyrics(
      bvid: 'BV_smoke_mismatch',
      cid: 333,
      title: '夜に駆ける',
      durationMs: 60000,
    );
    check(
      r3.type == LyricResolveType.candidates && r3.candidates.isNotEmpty,
      '目标时长严重不符时进入候选待确认而不盲目错配',
      'type=${r3.type} candidates=${r3.candidates.length} msg=${r3.message}',
    );

    // 5. 手动选择候选后记忆（内存 Map 同样生效）
    final manualPick = LyricCandidate(
      id: 2083193896,
      name: '夜に駆ける - From THE FIRST TAKE',
      artist: 'YOASOBI',
      durationMs: 248523,
    );
    final manualRes = await repo.loadFromCandidate(
      bvid: 'BV_smoke_manual',
      cid: 444,
      candidate: manualPick,
    );
    final again = await repo.resolveLyrics(
      bvid: 'BV_smoke_manual',
      cid: 444,
      title: '完全无关的标题文本',
      durationMs: 999000,
    );
    check(
      manualRes.type == LyricResolveType.bundle &&
          again.type == LyricResolveType.bundle &&
          again.bundle?.sourceLabel.contains('FIRST TAKE') == true,
      '手动选择候选后本曲后续直接命中已记忆版本',
      'label=${again.bundle?.sourceLabel}',
    );

    check(!cookieLeak, '网易云歌词请求全程未携带 Cookie 头', 'cookieLeak=$cookieLeak');

    // 导出真实响应脱敏 fixture（供离线单测使用）。
    await Future<void>.delayed(const Duration(milliseconds: 800));
    final sr = await neteaseDio.post<String>(
      '/api/cloudsearch/pc',
      data:
          's=${Uri.encodeQueryComponent('夜に駆ける - From THE FIRST TAKE')}&type=1&limit=5&offset=0',
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        headers: const <String, String>{
          'User-Agent': 'Mozilla/5.0',
          'Referer': 'https://music.163.com/',
        },
      ),
    );
    if (sr.statusCode == 200 && sr.data != null) {
      final sObj = jsonDecode(sr.data!) as Map<String, dynamic>;
      final sRes = sObj['result'] as Map<String, dynamic>;
      final songs = (sRes['songs'] as List).map((s) {
        final m = s as Map;
        return <String, dynamic>{
          'id': m['id'],
          'name': m['name'],
          'ar': m['ar'],
          'dt': m['dt'],
        };
      }).toList();
      File('test/fixtures/netease_cloudsearch_online.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
          'code': sObj['code'],
          'result': <String, dynamic>{'songs': songs},
        }),
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 800));
    final lr = await neteaseDio.get<String>(
      '/api/song/lyric?id=2083193896&lv=1&kv=1&tv=-1',
      options: Options(
        headers: const <String, String>{
          'User-Agent': 'Mozilla/5.0',
          'Referer': 'https://music.163.com/',
        },
      ),
    );
    if (lr.statusCode == 200 && lr.data != null) {
      final lobj = jsonDecode(lr.data!) as Map<String, dynamic>;
      File('test/fixtures/netease_lyric_online.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
          'code': lobj['code'],
          'lrc': lobj['lrc'],
          'nolyric': lobj['nolyric'],
        }),
      );
    }
    stdout.writeln('Fixture export attempted.');
  } on Object catch (e) {
    stdout.writeln('[FAIL] unhandled exception: $e');
    failed++;
  }

  stdout.writeln(
    failed == 0
        ? 'LYRICS_SMOKE_ALL_PASSED'
        : 'LYRICS_SMOKE_FAILED count=$failed',
  );
  exitCode = failed == 0 ? 0 : 1;
}
