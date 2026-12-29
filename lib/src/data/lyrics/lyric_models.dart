// 二期 9C：行级歌词数据模型（纯 Dart，不依赖任何播放插件或平台通道）。

/// 歌词来源类型（UI 展示来源标签，帮助用户判断歌词是否匹配正确）。
enum LyricSource { bilibiliCc, bilibiliAiCc, netease, none }

extension LyricSourceLabel on LyricSource {
  String get label => switch (this) {
    LyricSource.bilibiliCc => 'B站 CC 字幕',
    LyricSource.bilibiliAiCc => 'B站 AI 字幕',
    LyricSource.netease => '网易云歌词',
    LyricSource.none => '暂无歌词',
  };
}

/// 单行歌词（行级 LRC，不做逐字高亮）。
class LyricLine {
  const LyricLine({required this.timeMs, required this.text});

  final int timeMs;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is LyricLine && other.timeMs == timeMs && other.text == text;

  @override
  int get hashCode => Object.hash(timeMs, text);

  @override
  String toString() => 'LyricLine($timeMs, "$text")';
}

/// 网易云公开歌词搜索候选曲目（只含元信息，不含音频流，绝不用于播放）。
class LyricCandidate {
  const LyricCandidate({
    required this.id,
    required this.name,
    required this.artist,
    this.durationMs = 0,
    this.album,
  });

  factory LyricCandidate.fromJson(Map<String, dynamic> json) {
    final id = switch (json['id']) {
      num n => n.toInt(),
      String s => int.tryParse(s) ?? 0,
      _ => 0,
    };
    final rawAr = json['ar'];
    final artists = <String>[];
    if (rawAr is List) {
      for (final a in rawAr) {
        if (a is Map && a['name'] is String) {
          final n = (a['name'] as String).trim();
          if (n.isNotEmpty) artists.add(n);
        }
      }
    }
    final dt = switch (json['dt']) {
      num n => n.toInt(),
      String s => int.tryParse(s) ?? 0,
      _ => 0,
    };
    final al = json['al'];
    return LyricCandidate(
      id: id,
      name: (json['name'] as String? ?? '').trim(),
      artist: artists.join(' / '),
      durationMs: dt > 0 ? dt : 0,
      album: al is Map ? (al['name'] as String?)?.trim() : null,
    );
  }

  final int id;
  final String name;
  final String artist;

  /// 歌曲时长（毫秒），来自实测字段 `dt`。
  final int durationMs;
  final String? album;

  String get formattedDuration {
    if (durationMs <= 0) return '--:--';
    final totalSec = durationMs ~/ 1000;
    final m = totalSec ~/ 60;
    final s = totalSec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  bool operator ==(Object other) => other is LyricCandidate && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'LyricCandidate($id, $name, $artist, ${durationMs}ms)';
}

/// 一次成功匹配到的歌词包。
class LyricBundle {
  const LyricBundle({
    required this.trackKey,
    required this.lines,
    required this.source,
    required this.sourceLabel,
  });

  final String trackKey;
  final List<LyricLine> lines;
  final LyricSource source;

  /// 命中来源的补充说明（例如字幕语种名或「歌名 · 歌手」），供用户核对是否错配。
  final String sourceLabel;

  bool get hasLines => lines.isNotEmpty;
}

/// 自动/手动匹配歌词的结果类型。
enum LyricResolveType {
  /// 命中有效歌词。
  bundle,

  /// 未找到歌词或纯音乐（附提示文案）。
  empty,

  /// 找到候选但版本时长差异较大或自动候选无歌词，需用户确认选择以防错配。
  candidates,
}

class LyricResolveResult {
  const LyricResolveResult._({
    required this.type,
    this.bundle,
    this.candidates = const <LyricCandidate>[],
    this.message = '',
  });

  factory LyricResolveResult.bundle(LyricBundle bundle) =>
      LyricResolveResult._(type: LyricResolveType.bundle, bundle: bundle);

  factory LyricResolveResult.empty(String message) =>
      LyricResolveResult._(type: LyricResolveType.empty, message: message);

  factory LyricResolveResult.candidates(
    List<LyricCandidate> candidates, {
    String message = '请从候选中选择匹配的歌词版本',
  }) => LyricResolveResult._(
    type: LyricResolveType.candidates,
    candidates: List<LyricCandidate>.unmodifiable(candidates),
    message: message,
  );

  final LyricResolveType type;
  final LyricBundle? bundle;
  final List<LyricCandidate> candidates;
  final String message;
}
