import 'package:bilisten/src/data/lyrics/lrc_parser.dart';
import 'package:bilisten/src/data/lyrics/lyric_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseLrc 行级解析', () {
    test('支持 1/2/3 位小数、无小数与一行多标签并按时间排序', () {
      const raw = '''
[ti:测试标题]
[ar:测试歌手]
[00:10.50]第一句
[00:05]零点零五或整五秒
[00:01.2][00:20.123]多标签句
[00:30.5]三位与一位小数
''';
      final lines = parseLrc(raw);
      expect(lines.map((e) => e.timeMs), <int>[
        1200,
        5000,
        10500,
        20123,
        30500,
      ]);
      expect(lines.map((e) => e.text).toList(), <String>[
        '多标签句',
        '零点零五或整五秒',
        '第一句',
        '多标签句',
        '三位与一位小数',
      ]);
    });

    test('支持 [offset:±ms] 偏移且非负 clamp，跳过空白间奏与元数据', () {
      const raw = '''
[offset: -2500]
[00:01.00]会被截断到0的提前句
[00:05.00]
[00:06.00]      
[00:07.00]正常句
''';
      final lines = parseLrc(raw);
      expect(lines.length, 2);
      expect(lines.first.timeMs, 0);
      expect(lines.first.text, '会被截断到0的提前句');
      expect(lines.last.timeMs, 4500);
      expect(lines.last.text, '正常句');
    });

    test('正 offset 生效、剥离逐字尖括号标签并合并相邻同时间同文本', () {
      const raw = '''
[offset:+1000]
[00:00.00]<00:00.00>你<00:00.50>好
[00:00.00]你好
[00:01:50]冒号小数也支持
''';
      final lines = parseLrc(raw);
      expect(lines.length, 2);
      expect(lines[0], const LyricLine(timeMs: 1000, text: '你好'));
      // [00:01:50] = 1s + 0.50s = 1500ms，加 +1000ms offset = 2500ms。
      expect(lines[1].timeMs, 2500);
      expect(lines[1].text, '冒号小数也支持');
    });

    test('空输入与全元数据返回空列表', () {
      expect(parseLrc(''), isEmpty);
      expect(parseLrc('   \n\t'), isEmpty);
      expect(parseLrc('[ti:a]\n[ar:b]\n[length:03:20]'), isEmpty);
    });
  });

  group('parseBilibiliSubtitleBody BCC 字幕解析', () {
    test('from 秒转毫秒、支持字符串数字、换行合并并跳过无效项', () {
      final lines = parseBilibiliSubtitleBody(<Object?>[
        <String, Object?>{'from': 2.5, 'to': 4.0, 'content': '第二句\n换行  合并'},
        <String, Object?>{'from': '1.25', 'content': '  第一句  '},
        <String, Object?>{'from': 3.0, 'content': '   '},
        <String, Object?>{'from': -1, 'content': '负时间跳过'},
        'not-a-map',
      ]);
      expect(lines.length, 2);
      expect(lines[0].timeMs, 1250);
      expect(lines[0].text, '第一句');
      expect(lines[1].timeMs, 2500);
      expect(lines[1].text, '第二句 换行 合并');
    });

    test('非 List 输入安全返回空', () {
      expect(parseBilibiliSubtitleBody(null), isEmpty);
      expect(parseBilibiliSubtitleBody(<String, Object?>{}), isEmpty);
    });
  });

  group('纯音乐识别与二分查找高亮行', () {
    test('looksLikePureMusicNotice', () {
      expect(
        looksLikePureMusicNotice(const <LyricLine>[], nolyric: true),
        isTrue,
      );
      expect(
        looksLikePureMusicNotice(const <LyricLine>[
          LyricLine(timeMs: 0, text: '纯音乐，请欣赏'),
        ]),
        isTrue,
      );
      expect(
        looksLikePureMusicNotice(const <LyricLine>[
          LyricLine(timeMs: 0, text: '第一句真正的歌词'),
          LyricLine(timeMs: 1000, text: '第二句'),
        ]),
        isFalse,
      );
    });

    test('findActiveLineIndex 二分边界', () {
      const lines = <LyricLine>[
        LyricLine(timeMs: 1000, text: 'a'),
        LyricLine(timeMs: 5000, text: 'b'),
        LyricLine(timeMs: 10000, text: 'c'),
      ];
      expect(findActiveLineIndex(const <LyricLine>[], 5000), -1);
      expect(findActiveLineIndex(lines, 0), -1);
      expect(findActiveLineIndex(lines, 999), -1);
      expect(findActiveLineIndex(lines, 1000), 0);
      expect(findActiveLineIndex(lines, 4999), 0);
      expect(findActiveLineIndex(lines, 5000), 1);
      expect(findActiveLineIndex(lines, 99999), 2);
    });
  });
}
