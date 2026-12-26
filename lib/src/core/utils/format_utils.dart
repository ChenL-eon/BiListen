/// 协议层通用格式化与清洗工具（纯 Dart，无 Flutter 依赖）。
library;

/// 规范化图片 URL：协议相对 `//` 补 `https:`，`http://` 替换为 `https://`。
String normalizeImageUrl(String? raw) {
  if (raw == null) return '';
  final s = raw.trim();
  if (s.isEmpty) return '';
  if (s.startsWith('//')) return 'https:$s';
  if (s.startsWith('http://')) return 'https://${s.substring(7)}';
  return s;
}

/// 解析时长字符串为秒。
///
/// 注意：B 站合集时长可能出现 `"440:34"`（分钟数大于 59），此时两段解析直接
/// `440 * 60 + 34 = 26434`，绝不能对分钟做 `% 60`。支持 `mm:ss` 与 `hh:mm:ss`。
/// 解析失败返回 `0`（表示未知，不用于过滤）。
int parseDurationToSec(String? raw) {
  if (raw == null) return 0;
  final parts = raw.trim().split(':');
  if (parts.length < 2 || parts.length > 3) return 0;
  final nums = parts.map((p) => int.tryParse(p.trim())).toList();
  if (nums.any((n) => n == null || n < 0)) return 0;
  if (parts.length == 2) return nums[0]! * 60 + nums[1]!;
  return nums[0]! * 3600 + nums[1]! * 60 + nums[2]!;
}

/// 去掉搜索标题里的 `<em class="keyword">` 等 HTML 标签并反转义常见实体。
String cleanHtmlText(String? raw) {
  if (raw == null) return '';
  var s = raw.replaceAll(RegExp(r'<[^>]*>'), '');
  s = s
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&');
  return s.trim();
}

/// 把秒格式化为 `mm:ss`（超 1 小时为 `h:mm:ss`）供 UI 展示。
String formatDurationSec(int seconds) {
  if (seconds <= 0) return '--:--';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) {
    final mm = m.toString().padLeft(2, '0');
    return '$h:$mm:$ss';
  }
  return '${m.toString().padLeft(2, '0')}:$ss';
}

/// 播放量展示格式化（如 4269255 -> 426.9万）。
String formatPlayCount(int count) {
  if (count < 0) return '--';
  if (count >= 10000) {
    final wan = count / 10000.0;
    return '${wan.toStringAsFixed(1)}万';
  }
  return '$count';
}
