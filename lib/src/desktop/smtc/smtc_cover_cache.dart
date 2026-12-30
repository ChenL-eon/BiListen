import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../../core/constants/bili_constants.dart';
import '../../core/utils/format_utils.dart';

/// 阶段 9B：SMTC 封面本地缓存器（解决 Windows SMTC 系统后台直接拉 B 站 URL 可能 403/超时导致无封面的问题）。
///
/// 工作方式：
/// - 用独立 Dio（不带任何 Cookie，仅带封面防盗链 Referer 与桌面 UA，URL 经 `normalizeImageUrl` 补 https）
///   下载封面原始字节到系统临时目录 `BiListenSMTC/smtc_cover_<md5>.jpg`；
/// - 先写 `.part` 临时文件再原子 rename 成正式 `.jpg`，绝不让 SMTC 读到半张图片；
/// - 内存维护最近 16 条 `url -> localPath` 映射避免重复下载同一封面；
/// - 写新文件时顺带清理 7 天前的过期封面文件（不在退出瞬间删当前文件，避免系统后台稍后读取封面时文件已消失）；
/// - 任何网络/IO 异常均静默返回 null（不影响曲目名与 UP 主文字元数据展示）。
class SmtcCoverCache {
  SmtcCoverCache._()
    : _dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 8),
          responseType: ResponseType.bytes,
          headers: <String, String>{
            'Referer': BiliConstants.referer,
            'User-Agent': BiliConstants.ua,
          },
        ),
      );

  static final SmtcCoverCache instance = SmtcCoverCache._();

  final Dio _dio;
  final Map<String, String> _memory = <String, String>{};
  bool _lastSweepDateDone = false;

  /// 同步查询已缓存好的本地封面路径（无缓存返回 null，用于零延迟首帧发送）。
  String? peek(String rawUrl) {
    final path = _memory[rawUrl];
    if (path == null) return null;
    try {
      if (File(path).existsSync()) return path;
    } on Object {
      // 文件被外部清理则视为无缓存。
    }
    _memory.remove(rawUrl);
    return null;
  }

  /// 异步下载并返回本地文件绝对路径；失败返回 null。
  Future<String?> load(String rawUrl) async {
    if (rawUrl.trim().isEmpty) return null;
    final cached = peek(rawUrl);
    if (cached != null) return cached;

    try {
      final dir = Directory(
        '${Directory.systemTemp.path}${Platform.pathSeparator}BiListenSMTC',
      );
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }

      final url = normalizeImageUrl(rawUrl.trim());
      final hash = md5.convert(utf8.encode(url)).toString();
      final targetPath =
          '${dir.path}${Platform.pathSeparator}smtc_cover_$hash.jpg';
      final targetFile = File(targetPath);

      if (targetFile.existsSync() && targetFile.lengthSync() > 0) {
        _putMemory(rawUrl, targetPath);
        _sweepOldFilesOnce(dir);
        return targetPath;
      }

      final resp = await _dio.get<List<int>>(url);
      final bytes = resp.data;
      if (resp.statusCode != 200 || bytes == null || bytes.isEmpty) return null;

      final partFile = File('$targetPath.part');
      await partFile.writeAsBytes(bytes, flush: true);
      if (targetFile.existsSync()) {
        await targetFile.delete();
      }
      await partFile.rename(targetPath);
      _putMemory(rawUrl, targetPath);
      _sweepOldFilesOnce(dir);
      return targetPath;
    } on Object {
      return null;
    }
  }

  void _putMemory(String key, String path) {
    _memory.remove(key);
    _memory[key] = path;
    while (_memory.length > 16) {
      _memory.remove(_memory.keys.first);
    }
  }

  void _sweepOldFilesOnce(Directory dir) {
    if (_lastSweepDateDone) return;
    _lastSweepDateDone = true;
    try {
      final cutoff = DateTime.now().subtract(const Duration(days: 7));
      for (final entity in dir.listSync()) {
        if (entity is! File) continue;
        final name = entity.path.split(Platform.pathSeparator).last;
        if (!name.startsWith('smtc_cover_')) continue;
        if (entity.lastModifiedSync().isBefore(cutoff)) {
          try {
            entity.deleteSync();
          } on Object {
            // 忽略单个文件占用导致的删除失败。
          }
        }
      }
    } on Object {
      // 目录扫描失败不影响主流程。
    }
  }
}
