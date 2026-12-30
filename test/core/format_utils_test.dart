import 'package:bilisten/src/core/utils/format_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('format_utils', () {
    test('parseDurationToSec 支持超长分钟数（不做 %60 截断）与 hh:mm:ss', () {
      expect(parseDurationToSec('440:34'), 26434);
      expect(parseDurationToSec('427:19'), 25639);
      expect(parseDurationToSec('03:25'), 205);
      expect(parseDurationToSec('01:02:03'), 3723);
      expect(parseDurationToSec('abc'), 0);
      expect(parseDurationToSec(''), 0);
      expect(parseDurationToSec(null), 0);
      expect(parseDurationToSec('-1:20'), 0);
    });

    test('normalizeImageUrl 补 https', () {
      expect(
        normalizeImageUrl('//i0.hdslb.com/a.jpg'),
        'https://i0.hdslb.com/a.jpg',
      );
      expect(
        normalizeImageUrl('http://i0.hdslb.com/a.jpg'),
        'https://i0.hdslb.com/a.jpg',
      );
      expect(
        normalizeImageUrl('https://i0.hdslb.com/a.jpg'),
        'https://i0.hdslb.com/a.jpg',
      );
      expect(normalizeImageUrl(null), '');
      expect(normalizeImageUrl('  '), '');
    });

    test('cleanHtmlText 去 em 标签并反转义实体', () {
      expect(
        cleanHtmlText(
          '<em class="keyword">安和桥</em> &amp; &quot;宋冬野&quot; &lt;live&gt;',
        ),
        '安和桥 & "宋冬野" <live>',
      );
    });

    test('时长与播放量展示格式化', () {
      expect(formatDurationSec(205), '03:25');
      expect(formatDurationSec(26434), '7:20:34');
      expect(formatDurationSec(0), '--:--');
      expect(formatPlayCount(4269255), '426.9万');
      expect(formatPlayCount(880), '880');
    });
  });
}
