// 真实 B 站游客协议链路冒烟测试（联网、低频、不依赖任何 Flutter 插件）。
// 用法：在项目根目录执行 `dart run tool/smoke_guest.dart`
// 注意：请勿频繁连续运行（内部自带 2s 间隔），会真实请求 B 站接口；
//       仅打印 Cookie 名称与非敏感字段，绝不打印 Cookie 值或完整签名直链。

import 'dart:io';

import 'package:bilisten/src/core/constants/bili_constants.dart';
import 'package:bilisten/src/data/bili/auth_repository.dart';
import 'package:bilisten/src/data/bili/bili_client.dart';
import 'package:bilisten/src/data/bili/content_repository.dart';
import 'package:bilisten/src/player/playback_service.dart';

Future<void> pause() => Future<void>.delayed(const Duration(seconds: 2));

Future<void> main() async {
  final client = BiliClient();
  final auth = AuthRepository(client);
  final content = ContentRepository(client);
  var failed = 0;

  void check(bool ok, String label, [String detail = '']) {
    stdout.writeln(
      '${ok ? '[PASS]' : '[FAIL]'} $label${detail.isEmpty ? '' : ' | $detail'}',
    );
    if (!ok) {
      failed++;
    }
  }

  try {
    stdout.writeln('--- 1. 游客 buvid 暖机（spi + 首页 Set-Cookie） ---');
    await auth.ensureBuvid();
    final header = await client.cookieJar.headerFor(
      Uri.parse('https://api.bilibili.com/'),
    );
    final names = (header ?? '')
        .split('; ')
        .where((e) => e.isNotEmpty)
        .map((e) => e.split('=').first)
        .toList();
    check(
      names.contains('buvid3') && names.contains('buvid4'),
      '拿到 buvid3 与 buvid4（spi b_4 补齐）',
      'cookie keys=$names',
    );
    await pause();

    stdout.writeln('--- 2. WBI 视频搜索（常规中文关键词） ---');
    final normal = await content.searchVideos('周杰伦 专辑');
    check(
      normal.items.isNotEmpty,
      'WBI 搜索返回非空列表',
      'count=${normal.items.length}, first=${normal.items.first.bvid}, dur=${normal.items.first.durationSec}s',
    );
    await pause();

    stdout.writeln('--- 3. WBI 搜索含特殊字符（~ / & / +，验证 Uri 规范化后线上签名仍放行） ---');
    try {
      final special = await content.searchVideos('翻唱~ live & studio');
      check(
        special.items.isNotEmpty,
        '含 ~ 等特殊字符关键词签名线上通过',
        'count=${special.items.length}',
      );
    } catch (e) {
      check(false, '含 ~ 等特殊字符关键词签名线上通过', '$e');
    }
    await pause();

    final bvid = normal.items.first.bvid;
    stdout.writeln('--- 4. 视频详情 view（$bvid） ---');
    final detail = await content.videoDetail(bvid);
    check(
      detail.episodes.isNotEmpty && detail.firstCid > 0,
      'view 详情与选集解析正常',
      'pages=${detail.pages.length}, episodes=${detail.episodes.length}, isPay=${detail.isPay}, firstCid=${detail.firstCid}',
    );
    await pause();

    final targetCid = detail.episodes.isNotEmpty
        ? detail.episodes.first.cid
        : detail.firstCid;
    final targetBvid = detail.episodes.isNotEmpty
        ? detail.episodes.first.bvid
        : bvid;
    stdout.writeln('--- 5. playurl DASH 音频取流（cid=$targetCid） ---');
    final play = await content.playUrl(targetBvid, targetCid);
    final infos = play.audios.map((a) => '${a.id}:${a.bandwidth}').join(', ');
    check(play.audios.isNotEmpty, '拿到 DASH 音频流档位', infos);
    final stream = content.buildStreamInfo(play, AudioQuality.k192);
    check(
      stream.headers['User-Agent'] == BiliConstants.mediaUa,
      'buildStreamInfo 携带桌面 UA 与防盗链头',
      'expiresAt=${stream.expiresAt.toIso8601String()}',
    );
    await pause();

    stdout.writeln('--- 6. 音频直链防盗链验证（带 Range: bytes=0-1023 拉首 1KB） ---');
    final httpClient = HttpClient();
    try {
      final req = await httpClient.getUrl(Uri.parse(stream.url));
      stream.headers.forEach(req.headers.set);
      req.headers.set('Range', 'bytes=0-1023');
      final resp = await req.close().timeout(const Duration(seconds: 15));
      var bytesRead = 0;
      await for (final chunk in resp) {
        bytesRead += chunk.length;
      }
      check(
        (resp.statusCode == 200 || resp.statusCode == 206) && bytesRead > 0,
        '音频直链可拉取（200/206 非 403）',
        'status=${resp.statusCode}, contentType=${resp.headers.contentType}, bytes=$bytesRead',
      );
    } finally {
      httpClient.close(force: true);
    }
    await pause();

    stdout.writeln('--- 7. 扫码登录二维码生成（不轮询，仅验证 passport 连通性） ---');
    final qr = await auth.generateQr();
    check(
      qr.qrcodeKey.isNotEmpty && qr.url.isNotEmpty,
      'passport qrcode/generate 返回二维码与 key',
      'urlHost=${Uri.parse(qr.url).host}',
    );
  } catch (e, st) {
    check(false, '冒烟流程未捕获异常', '$e\n$st');
  } finally {
    client.dio.close(force: true);
  }

  stdout.writeln(
    '=== SMOKE_RESULT: ${failed == 0 ? 'ALL_PASSED' : '$failed FAILED'} ===',
  );
  exit(failed == 0 ? 0 : 1);
}
