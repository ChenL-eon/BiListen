import 'lyric_models.dart';

/// 行级 LRC 与 B 站 BCC 字幕解析工具（纯函数，零 IO，方便离线单测）。
///
/// 规则（已拍板）：仅做行级歌词（支持 `[mm:ss.xx]`、`[mm:ss.xxx]`、一行多时间标签与 `[offset:±ms]`），
/// 忽略元数据标签；逐字增强型 LRC 的尖括号标签仅剥离按整行显示；纯空白间奏行跳过。

final RegExp _lrcTimeTag = RegExp(r'\[(\d{1,4}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
final RegExp _lrcOffsetTag = RegExp(
  r'\[offset:\s*([+-]?\d+)\s*\]',
  caseSensitive: false,
);
final RegExp _inlineWordTag = RegExp(r'<\d{1,4}:\d{1,2}(?:[.:]\d{1,3})?>');

/// 解析标准 LRC 字符串为排序后的行级歌词列表。
List<LyricLine> parseLrc(String raw) {
  if (raw.trim().isEmpty) return const <LyricLine>[];

  var offsetMs = 0;
  final offsetMatches = _lrcOffsetTag.allMatches(raw).toList();
  if (offsetMatches.isNotEmpty) {
    offsetMs = int.tryParse(offsetMatches.last.group(1) ?? '0') ?? 0;
  }

  final parsed = <LyricLine>[];
  final lines = raw.split(RegExp(r'\r?\n'));
  for (final line in lines) {
    final tags = _lrcTimeTag.allMatches(line).toList();
    if (tags.isEmpty) continue; // 跳过 [ti:] [ar:] [by:] 等无时间标签元数据行

    final textStart = tags.last.end;
    var text = line.substring(textStart).replaceAll(_inlineWordTag, '').trim();
    if (text.isEmpty) continue; // 间奏空白行跳过

    for (final m in tags) {
      final min = int.tryParse(m.group(1) ?? '0') ?? 0;
      final sec = int.tryParse(m.group(2) ?? '0') ?? 0;
      final fracStr = m.group(3);
      var fracMs = 0;
      if (fracStr != null && fracStr.isNotEmpty) {
        final v = int.tryParse(fracStr) ?? 0;
        fracMs = switch (fracStr.length) {
          1 => v * 100,
          2 => v * 10,
          _ => v,
        };
      }
      final rawMs = min * 60000 + sec * 1000 + fracMs;
      final timeMs = (rawMs + offsetMs).clamp(0, 86400000);
      parsed.add(LyricLine(timeMs: timeMs, text: text));
    }
  }

  return _normalizeLines(parsed);
}

/// 解析 B 站 BCC 字幕 JSON 的 `body` 数组（`from`/`to` 单位秒，`content` 为文本）。
///
/// 防御性解析：`from` 兼容 num / String，非 Map 元素或空文本跳过，内嵌换行合并为空格。
List<LyricLine> parseBilibiliSubtitleBody(Object? bodyJson) {
  if (bodyJson is! List) return const <LyricLine>[];
  final parsed = <LyricLine>[];
  for (final item in bodyJson) {
    if (item is! Map) continue;
    final fromSec = switch (item['from']) {
      num n => n.toDouble(),
      String s => double.tryParse(s) ?? -1.0,
      _ => -1.0,
    };
    if (fromSec < 0 || fromSec.isNaN || fromSec.isInfinite) continue;
    final rawContent = item['content'];
    if (rawContent is! String) continue;
    final text = rawContent
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s{2,}'), ' ');
    if (text.isEmpty) continue;
    parsed.add(LyricLine(timeMs: (fromSec * 1000).round(), text: text));
  }
  return _normalizeLines(parsed);
}

List<LyricLine> _normalizeLines(List<LyricLine> items) {
  if (items.isEmpty) return const <LyricLine>[];
  items.sort((a, b) => a.timeMs.compareTo(b.timeMs));
  final out = <LyricLine>[];
  for (final line in items) {
    if (out.isNotEmpty &&
        out.last.timeMs == line.timeMs &&
        out.last.text == line.text) {
      continue;
    }
    out.add(line);
  }
  return List<LyricLine>.unmodifiable(out);
}

/// 判断网易云返回的歌词是否为「纯音乐，请欣赏」类声明（防止把提示语当歌词高亮滚动）。
bool looksLikePureMusicNotice(List<LyricLine> lines, {bool nolyric = false}) {
  if (nolyric) return true;
  if (lines.isEmpty || lines.length > 3) return false;
  final joined = lines.map((e) => e.text).join(' ');
  if (joined.length > 40) return false;
  return joined.contains('纯音乐，请欣赏') ||
      joined.contains('纯音乐，请欣赏！') ||
      joined.contains('此歌曲为没有填词的纯音乐') ||
      (joined.contains('纯音乐') && joined.length <= 10);
}

/// 二分查找当前进度下最后一条 `timeMs <= positionMs` 的歌词行下标。
///
/// 未开始（进度早于第一行时间戳）或列表为空时返回 `-1`。
int findActiveLineIndex(List<LyricLine> lines, int positionMs) {
  if (lines.isEmpty || positionMs < lines.first.timeMs) return -1;
  var lo = 0;
  var hi = lines.length - 1;
  var ans = -1;
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    if (lines[mid].timeMs <= positionMs) {
      ans = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return ans;
}
