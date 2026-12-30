import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bilisten/src/data/bili/cookie/cookie_store.dart';
import 'package:bilisten/src/data/lyrics/lyric_models.dart';
import 'package:bilisten/src/data/lyrics/lyrics_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_bili_adapter.dart';

class _MemoryManualStore implements LyricsManualMatchStore {
  String? saved;
  int writeCount = 0;

  @override
  Future<String?> readAllJson() async => saved;

  @override
  Future<bool> writeAllJson(String json) async {
    saved = json;
    writeCount++;
    return true;
  }
}

String _lrcWith(List<String> lines, {int stepMs = 4000}) {
  final sb = StringBuffer();
  for (var i = 0; i < lines.length; i++) {
    final ms = i * stepMs;
    final mm = (ms ~/ 60000).toString().padLeft(2, '0');
    final ss = ((ms % 60000) ~/ 1000).toString().padLeft(2, '0');
    final xx = (ms % 1000).toString().padLeft(3, '0');
    sb.writeln('[$mm:$ss.$xx]${lines[i]}');
  }
  return sb.toString();
}

void main() {
  Map<String, dynamic> loadFixture(String path) =>
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

  Dio plainDioWith(FakeHttpClientAdapter adapter) {
    return Dio(BaseOptions(responseType: ResponseType.plain))
      ..httpClientAdapter = adapter;
  }

  group('线上真实响应脱敏 fixture 校验', () {
    test('网易云搜索与歌词 fixture 结构有效且可解析出多行歌词', () {
      final search = loadFixture(
        'test/fixtures/netease_cloudsearch_online.json',
      );
      expect(search['code'], 200);
      final songs = (search['result'] as Map)['songs'] as List;
      expect(songs, isNotEmpty);
      for (final s in songs) {
        expect(s['id'], isA<num>());
        expect(s['name'], isNotEmpty);
        expect(s['ar'], isList);
        expect(s['dt'], isA<num>());
      }
      final lyric = loadFixture('test/fixtures/netease_lyric_online.json');
      expect(lyric['code'], 200);
      final text = ((lyric['lrc'] as Map)['lyric'] as String);
      expect(text, contains('夜に駆け出していく'));
    });
  });

  group('LyricsRepository 离线协议与策略', () {
    test('游客态跳过 B 站 CC 查询，网易云按时长差优选 TAKE 版且不携带 Cookie', () async {
      final biliAdapter = FakeHttpClientAdapter((options) async {
        return jsonResponse(<String, Object?>{
          'code': -1,
          'message': 'unexpected bili request',
        }, statusCode: 400);
      });
      final biliClient = buildFakeClient(biliAdapter);

      final neteaseAdapter = FakeHttpClientAdapter((options) async {
        if (options.uri.path.endsWith('/api/cloudsearch/pc')) {
          return rawResponse(
            File('test/fixtures/netease_cloudsearch_online.json')
                .readAsStringSync(),
          );
        }
        if (options.uri.path.endsWith('/api/song/lyric')) {
          return rawResponse(
            File('test/fixtures/netease_lyric_online.json').readAsStringSync(),
          );
        }
        return jsonResponse(<String, Object?>{'code': -404}, statusCode: 404);
      });
      final neteaseDio = plainDioWith(neteaseAdapter)
        ..options.headers['Cookie'] = 'SESSDATA=should_not_leak';

      final repo = LyricsRepository(
        biliClient: biliClient,
        neteaseDio: neteaseDio,
        isLoggedIn: () => false,
        minNeteaseInterval: Duration.zero,
      );

      final res = await repo.resolveLyrics(
        bvid: 'BV1xx411c7mD',
        cid: 12345,
        title: '[Hi-Res 48kHz/24bit][中字]YOASOBI - 夜に駆ける',
        durationMs: 248546,
      );

      expect(res.type, LyricResolveType.bundle);
      expect(res.bundle!.source, LyricSource.netease);
      expect(res.bundle!.sourceLabel, contains('THE FIRST TAKE'));
      // 游客态绝不请求 B 站 x/player/wbi/v2。
      expect(biliAdapter.requests, isEmpty);
      // 网易云全程零 Cookie 泄漏（即使调用方预设了 Cookie 头也被剥离）。
      expect(neteaseAdapter.requests, isNotEmpty);
      for (final r in neteaseAdapter.requests) {
        expect(r.headers['Cookie'], isNull);
        expect(r.headers['cookie'], isNull);
      }
    });

    test('searchCandidates 首次网络超时自动用干净连接重试一次并成功（自动链路同样受保护）', () async {
      var calls = 0;
      final neteaseAdapter = FakeHttpClientAdapter((options) async {
        calls++;
        if (calls == 1) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.receiveTimeout,
            message: 'simulated cold connection timeout',
          );
        }
        return rawResponse(
          File('test/fixtures/netease_cloudsearch_online.json')
              .readAsStringSync(),
        );
      });
      final repo = LyricsRepository(
        biliClient: buildFakeClient(
          FakeHttpClientAdapter(
            (_) async => jsonResponse(<String, Object?>{'code': -1}),
          ),
        ),
        neteaseDio: plainDioWith(neteaseAdapter),
        isLoggedIn: () => false,
        minNeteaseInterval: Duration.zero,
      );

      final out = await repo.searchCandidates('夜に駆ける', limit: 8);
      expect(out, isNotEmpty);
      expect(calls, 2, reason: '首次超时后应自动重试一次');
      bool hasClose(RecordedRequest r) => r.headers.entries.any(
        (e) =>
            e.key.toLowerCase() == 'connection' &&
            e.value.toString().toLowerCase() == 'close',
      );
      expect(
        hasClose(neteaseAdapter.requests.first),
        isFalse,
        reason: '首次请求保持默认长连接',
      );
      expect(
        hasClose(neteaseAdapter.requests.last),
        isTrue,
        reason: '重试必须强制新建干净连接，避开超时残留的半开 keep-alive 连接',
      );
    });

    test('searchCandidates 重试后拿到 songCount=0 真空结果时不抛异常返回空列表', () async {
      var calls = 0;
      final neteaseAdapter = FakeHttpClientAdapter((options) async {
        calls++;
        if (calls == 1) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionTimeout,
          );
        }
        return rawResponse('{"result":{"songCount":0},"code":200}');
      });
      final repo = LyricsRepository(
        biliClient: buildFakeClient(
          FakeHttpClientAdapter(
            (_) async => jsonResponse(<String, Object?>{'code': -1}),
          ),
        ),
        neteaseDio: plainDioWith(neteaseAdapter),
        isLoggedIn: () => false,
        minNeteaseInterval: Duration.zero,
      );

      final out = await repo.searchCandidates(
        '绝对不存在的歌名xyz123',
        throwOnError: true,
      );
      expect(out, isEmpty);
      expect(calls, 2);
    });

    test('searchCandidates 首次即真空结果时绝不触发多余重试', () async {
      var calls = 0;
      final neteaseAdapter = FakeHttpClientAdapter((options) async {
        calls++;
        return rawResponse('{"result":{"songCount":0},"code":200}');
      });
      final repo = LyricsRepository(
        biliClient: buildFakeClient(
          FakeHttpClientAdapter(
            (_) async => jsonResponse(<String, Object?>{'code': -1}),
          ),
        ),
        neteaseDio: plainDioWith(neteaseAdapter),
        isLoggedIn: () => false,
        minNeteaseInterval: Duration.zero,
      );

      final out = await repo.searchCandidates(
        '绝对不存在的歌名xyz123',
        throwOnError: true,
      );
      expect(out, isEmpty);
      expect(calls, 1, reason: '真空结果属于正常响应，不得触发重试');
    });

    test('登录态优先 B 站 CC：人工中文轨优先于 AI 中文轨，有效 CC 不打网易云', () async {
      final biliAdapter = FakeHttpClientAdapter((options) async {
        if (options.uri.path.endsWith('/x/player/wbi/v2')) {
          return jsonResponse(<String, Object?>{
            'code': 0,
            'data': <String, Object?>{
              'subtitle': <String, Object?>{
                'subtitles': <Object?>[
                  <String, Object?>{
                    'id': 2,
                    'lan': 'ai-zh',
                    'lan_doc': 'AI 中文',
                    'ai_type': 1,
                    'subtitle_url': 'https://aisubtitle.hdslb.com/ai.json',
                  },
                  <String, Object?>{
                    'id': 1,
                    'lan': 'zh-CN',
                    'lan_doc': '中文（人工字幕）',
                    'ai_type': 0,
                    'subtitle_url': '//aisubtitle.hdslb.com/manual.json',
                  },
                ],
              },
            },
          });
        }
        return jsonResponse(<String, Object?>{'code': -404}, statusCode: 404);
      });

      final subtitleAdapter = FakeHttpClientAdapter((options) async {
        expect(options.uri.host, 'aisubtitle.hdslb.com');
        if (options.uri.path.endsWith('/manual.json')) {
          return jsonResponse(<String, Object?>{
            'body': <Object?>[
              <String, Object?>{'from': 1.0, 'to': 3.0, 'content': '人工第一行'},
              <String, Object?>{'from': 4.0, 'to': 6.0, 'content': '人工第二行'},
              <String, Object?>{'from': 7.0, 'to': 9.0, 'content': '人工第三行'},
            ],
          });
        }
        if (options.uri.path.endsWith('/ai.json')) {
          return jsonResponse(<String, Object?>{
            'body': <Object?>[
              <String, Object?>{'from': 1, 'content': 'AI一'},
              <String, Object?>{'from': 2, 'content': 'AI二'},
              <String, Object?>{'from': 3, 'content': 'AI三'},
            ],
          });
        }
        return jsonResponse(<String, Object?>{}, statusCode: 404);
      });

      final neteaseAdapter = FakeHttpClientAdapter((options) async {
        fail('命中有效 CC 字幕时不应请求网易云');
      });

      final repo = LyricsRepository(
        biliClient: buildFakeClient(biliAdapter, store: InMemoryCookieStore()),
        subtitleDio: plainDioWith(subtitleAdapter),
        neteaseDio: plainDioWith(neteaseAdapter),
        isLoggedIn: () => true,
        minNeteaseInterval: Duration.zero,
      );

      final res = await repo.resolveLyrics(
        bvid: 'BV1ccTest',
        cid: 777,
        title: '某首歌',
        durationMs: 180000,
      );

      expect(res.type, LyricResolveType.bundle);
      expect(res.bundle!.source, LyricSource.bilibiliCc);
      expect(res.bundle!.sourceLabel, '中文（人工字幕）');
      expect(res.bundle!.lines.first.text, '人工第一行');
      expect(subtitleAdapter.requests.map((r) => r.uri.path).toList(), <String>[
        '/manual.json',
      ]);
      expect(neteaseAdapter.requests, isEmpty);
    });

    test('非白名单字幕域名被拦截（绝不发请求），自动回退网易云', () async {
      final biliAdapter = FakeHttpClientAdapter((options) async {
        return jsonResponse(<String, Object?>{
          'code': 0,
          'data': <String, Object?>{
            'subtitle': <String, Object?>{
              'subtitles': <Object?>[
                <String, Object?>{
                  'id': 9,
                  'lan': 'zh-CN',
                  'lan_doc': '中文',
                  'subtitle_url': 'https://evil.example.com/sub.json',
                },
              ],
            },
          },
        });
      });
      final subtitleAdapter = FakeHttpClientAdapter((options) async {
        fail('非白名单字幕域名不应发出请求: ${options.uri}');
      });
      final neteaseAdapter = FakeHttpClientAdapter((options) async {
        if (options.uri.path.endsWith('/api/cloudsearch/pc')) {
          return jsonResponse(<String, Object?>{
            'code': 200,
            'result': <String, Object?>{
              'songs': <Object?>[
                <String, Object?>{
                  'id': 101,
                  'name': '回退歌',
                  'ar': <Object?>[
                    <String, Object?>{'name': '歌手'},
                  ],
                  'dt': 180000,
                },
              ],
            },
          });
        }
        if (options.uri.path.endsWith('/api/song/lyric')) {
          return jsonResponse(<String, Object?>{
            'code': 200,
            'lrc': <String, Object?>{
              'lyric': _lrcWith(<String>['回退一', '回退二', '回退三']),
            },
          });
        }
        return jsonResponse(<String, Object?>{'code': -404}, statusCode: 404);
      });

      final repo = LyricsRepository(
        biliClient: buildFakeClient(biliAdapter),
        subtitleDio: plainDioWith(subtitleAdapter),
        neteaseDio: plainDioWith(neteaseAdapter),
        isLoggedIn: () => true,
        minNeteaseInterval: Duration.zero,
      );

      final res = await repo.resolveLyrics(
        bvid: 'BVevilhost',
        cid: 1,
        title: '回退歌',
        durationMs: 180000,
      );
      expect(subtitleAdapter.requests, isEmpty);
      expect(res.type, LyricResolveType.bundle);
      expect(res.bundle!.source, LyricSource.netease);
      expect(res.bundle!.lines.first.text, '回退一');
    });

    test('时长差距超过 30 秒返回 candidates 防错配，不盲目硬套歌词', () async {
      var lyricFetchCount = 0;
      final neteaseAdapter = FakeHttpClientAdapter((options) async {
        if (options.uri.path.endsWith('/api/cloudsearch/pc')) {
          return jsonResponse(<String, Object?>{
            'code': 200,
            'result': <String, Object?>{
              'songs': <Object?>[
                <String, Object?>{
                  'id': 2083193896,
                  'name': '夜に駆ける - From THE FIRST TAKE',
                  'ar': <Object?>[
                    <String, Object?>{'name': 'YOASOBI'},
                  ],
                  'dt': 248523,
                },
                <String, Object?>{
                  'id': 1409311773,
                  'name': '夜に駆ける',
                  'ar': <Object?>[
                    <String, Object?>{'name': 'YOASOBI'},
                  ],
                  'dt': 261013,
                },
              ],
            },
          });
        }
        if (options.uri.path.endsWith('/api/song/lyric')) {
          lyricFetchCount++;
          return jsonResponse(<String, Object?>{
            'code': 200,
            'lrc': <String, Object?>{
              'lyric': _lrcWith(<String>['不该拉取', '的歌词']),
            },
          });
        }
        return jsonResponse(<String, Object?>{}, statusCode: 404);
      });

      final repo = LyricsRepository(
        biliClient: buildFakeClient(
          FakeHttpClientAdapter((_) async {
            return jsonResponse(<String, Object?>{
              'code': 0,
              'data': <String, Object?>{},
            });
          }),
        ),
        neteaseDio: plainDioWith(neteaseAdapter),
        isLoggedIn: () => false,
        minNeteaseInterval: Duration.zero,
      );

      final res = await repo.resolveLyrics(
        bvid: 'BVshort60s',
        cid: 9,
        title: '夜に駆ける',
        durationMs: 60000,
      );
      expect(res.type, LyricResolveType.candidates);
      expect(res.candidates, hasLength(2));
      expect(res.candidates.first.id, 2083193896);
      expect(lyricFetchCount, 0, reason: '超容差不应直接拉歌词上屏');
    });

    test('手动选词持久化记忆：新会话优先读记忆，restoreAutoForTrack 清除并恢复自动', () async {
      final store = _MemoryManualStore();
      final neteaseAdapter = FakeHttpClientAdapter((options) async {
        if (options.uri.path.endsWith('/api/cloudsearch/pc')) {
          return jsonResponse(<String, Object?>{
            'code': 200,
            'result': <String, Object?>{
              'songs': <Object?>[
                <String, Object?>{
                  'id': 555,
                  'name': '候选版本A',
                  'ar': <Object?>[
                    <String, Object?>{'name': '歌手A'},
                  ],
                  'dt': 180000,
                },
                <String, Object?>{
                  'id': 777,
                  'name': '候选版本B',
                  'ar': <Object?>[
                    <String, Object?>{'name': '歌手B'},
                  ],
                  'dt': 179500,
                },
              ],
            },
          });
        }
        if (options.uri.path.endsWith('/api/song/lyric')) {
          final id = options.uri.queryParameters['id'];
          return jsonResponse(<String, Object?>{
            'code': 200,
            'lrc': <String, Object?>{
              'lyric': _lrcWith(<String>['歌曲$id第一句', '歌曲$id第二句']),
            },
          });
        }
        return jsonResponse(<String, Object?>{}, statusCode: 404);
      });

      LyricsRepository buildRepo() => LyricsRepository(
        biliClient: buildFakeClient(
          FakeHttpClientAdapter((_) async {
            return jsonResponse(<String, Object?>{
              'code': 0,
              'data': <String, Object?>{},
            });
          }),
        ),
        neteaseDio: plainDioWith(neteaseAdapter),
        manualStore: store,
        isLoggedIn: () => false,
        minNeteaseInterval: Duration.zero,
      );

      final repo1 = buildRepo();
      final pick = await repo1.loadFromCandidate(
        bvid: 'BVmemo',
        cid: 42,
        candidate: const LyricCandidate(
          id: 555,
          name: '候选版本A',
          artist: '歌手A',
          durationMs: 180000,
        ),
      );
      expect(pick.type, LyricResolveType.bundle);
      expect(pick.bundle!.sourceLabel, '候选版本A · 歌手A');
      expect(store.saved, isNotNull);

      // 模拟重启 App（新建仓库实例、空 sessionCache），标题与时长都变得面目全非：
      // 只要用户手动选过，仍按记忆选 555，绝不重新搜索。
      neteaseAdapter.requests.clear();
      final repo2 = buildRepo();
      final remembered = await repo2.resolveLyrics(
        bvid: 'BVmemo',
        cid: 42,
        title: '完全不相关的标题',
        durationMs: 999999,
      );
      expect(remembered.type, LyricResolveType.bundle);
      expect(remembered.bundle!.lines.first.text, '歌曲555第一句');
      expect(
        neteaseAdapter.requests.where(
          (r) => r.uri.path.endsWith('/api/cloudsearch/pc'),
        ),
        isEmpty,
      );

      // 恢复自动匹配：清除记忆，重新触发搜索并选中时长最贴近 180000ms 的 555（差 0ms）；
      // 用 durationMs 179500 验证切回按距离优选。
      final restored = await repo2.restoreAutoForTrack(
        bvid: 'BVmemo',
        cid: 42,
        title: '候选版本',
        durationMs: 179500,
      );
      expect(restored.type, LyricResolveType.bundle);
      expect(restored.bundle!.lines.first.text, '歌曲777第一句');
    });

    test('纯音乐歌词（nolyric 或纯音乐提示）不当作正常歌词展示', () async {
      final neteaseAdapter = FakeHttpClientAdapter((options) async {
        if (options.uri.path.endsWith('/api/cloudsearch/pc')) {
          return jsonResponse(<String, Object?>{
            'code': 200,
            'result': <String, Object?>{
              'songs': <Object?>[
                <String, Object?>{
                  'id': 888,
                  'name': '纯音乐钢琴曲',
                  'ar': <Object?>[
                    <String, Object?>{'name': '作曲人'},
                  ],
                  'dt': 120000,
                },
              ],
            },
          });
        }
        return jsonResponse(<String, Object?>{
          'code': 200,
          'nolyric': true,
          'lrc': <String, Object?>{
            'lyric': _lrcWith(<String>['纯音乐，请欣赏']),
          },
        });
      });

      final repo = LyricsRepository(
        biliClient: buildFakeClient(
          FakeHttpClientAdapter((_) async {
            return jsonResponse(<String, Object?>{});
          }),
        ),
        neteaseDio: plainDioWith(neteaseAdapter),
        isLoggedIn: () => false,
        minNeteaseInterval: Duration.zero,
      );
      final res = await repo.resolveLyrics(
        bvid: 'BVpuremusic',
        cid: 3,
        title: '纯音乐钢琴曲',
        durationMs: 120000,
      );
      expect(res.type, isNot(LyricResolveType.bundle));
    });
  });

  group('9C 网易云串行节流队列过期任务跳过回归', () {
    test('旧曲排队任务在 shouldSkip 为 true 时立即跳过：不发 HTTP、不占重试退避，新歌任务正常执行', () async {
      final gateFirst = Completer<void>();
      final searchedKeywords = <String>[];

      final neteaseAdapter = FakeHttpClientAdapter((options) async {
        if (options.uri.path.endsWith('/api/cloudsearch/pc')) {
          final rawData = options.data;
          Map<String, dynamic> map;
          if (rawData is String) {
            map = Map<String, dynamic>.from(jsonDecode(rawData) as Map);
          } else if (rawData is Map) {
            map = Map<String, dynamic>.from(rawData);
          } else {
            map = <String, dynamic>{};
          }
          final kw = '${map['s'] ?? ''}';
          searchedKeywords.add(kw);
          if (kw == 'first_slow') {
            await gateFirst.future;
          }
          return jsonResponse({
            'code': 200,
            'result': {
              'songCount': 1,
              'songs': [
                {
                  'id': 101,
                  'name': kw,
                  'ar': [
                    {'name': '歌手'},
                  ],
                  'dt': 200000,
                },
              ],
            },
          });
        }
        return jsonResponse({'code': 404});
      });

      final repo = LyricsRepository(
        biliClient: buildFakeClient(
          FakeHttpClientAdapter((options) async => jsonResponse({'code': 0})),
        ),
        neteaseDio: plainDioWith(neteaseAdapter),
        searchRetryDelay: Duration.zero,
        minNeteaseInterval: const Duration(milliseconds: 20),
      );

      var skipOld = false;
      final f1 = repo.searchCandidates('first_slow');
      // 等第一个慢请求真正进入适配器，占住串行队列头部
      for (var i = 0; i < 50 && searchedKeywords.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(searchedKeywords, ['first_slow']);

      final fStale1 = repo.searchCandidates(
        'stale_one',
        shouldSkip: () => skipOld,
      );
      final fStale2 = repo.searchCandidates(
        'stale_two',
        shouldSkip: () => skipOld,
      );
      final fFresh = repo.searchCandidates('fresh_new');

      skipOld = true;
      gateFirst.complete();

      final results = await Future.wait([f1, fStale1, fStale2, fFresh])
          .timeout(const Duration(seconds: 5));

      expect(results[1], isEmpty);
      expect(results[2], isEmpty);
      expect(results[3], hasLength(1));
      expect(searchedKeywords, [
        'first_slow',
        'fresh_new',
      ], reason: '排队的过期旧曲任务必须在发出网络请求前直接跳过，绝不能排在队列里逐个执行');
    });
  });
}
