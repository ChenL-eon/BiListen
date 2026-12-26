import 'dart:convert';

import '../../../core/constants/bili_constants.dart';
import 'cookie_store.dart';

/// 单个 Cookie（保留 domain / hostOnly / expiresAt / secure，支持无 Expires 会话 Cookie）。
class BiliCookie {
  const BiliCookie({
    required this.name,
    required this.value,
    required this.domain,
    required this.hostOnly,
    required this.path,
    this.expiresAt,
    this.secure = false,
  });

  final String name;
  final String value;

  /// 不带前导点的规范域名，如 `bilibili.com`。
  final String domain;
  final bool hostOnly;
  final String path;

  /// null 表示会话 Cookie（无 Expires/Max-Age），**绝不可当作已过期处理**。
  final DateTime? expiresAt;
  final bool secure;

  bool isExpiredAt(DateTime now) =>
      expiresAt != null && expiresAt!.isBefore(now);

  bool matches(Uri url) {
    if (secure && url.scheme != 'https') return false;
    final host = url.host.toLowerCase();
    if (hostOnly) return host == domain;
    return host == domain || host.endsWith('.$domain');
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'value': value,
    'domain': domain,
    'hostOnly': hostOnly,
    'path': path,
    'expiresAtMs': expiresAt?.millisecondsSinceEpoch,
    'secure': secure,
  };

  factory BiliCookie.fromJson(Map<String, dynamic> json) {
    final ms = json['expiresAtMs'];
    return BiliCookie(
      name: json['name'] as String,
      value: json['value'] as String? ?? '',
      domain: (json['domain'] as String? ?? 'bilibili.com').replaceFirst(
        RegExp(r'^\.'),
        '',
      ),
      hostOnly: json['hostOnly'] as bool? ?? false,
      path: json['path'] as String? ?? '/',
      expiresAt: ms is num
          ? DateTime.fromMillisecondsSinceEpoch(ms.toInt())
          : null,
      secure: json['secure'] as bool? ?? false,
    );
  }

  /// 解析单条 `Set-Cookie` 字符串（注意：不要按逗号切分！Expires 里本身含逗号）。
  static BiliCookie? parseSetCookie(
    String header,
    String requestHost, {
    DateTime? now,
  }) {
    final baseNow = now ?? DateTime.now();
    final parts = header.split(';');
    if (parts.isEmpty) return null;
    final first = parts.first.trim();
    final eq = first.indexOf('=');
    if (eq <= 0) return null;
    final name = first.substring(0, eq).trim();
    final value = first.substring(eq + 1).trim();
    if (name.isEmpty) return null;

    var domain = requestHost.toLowerCase();
    var hostOnly = true;
    var path = '/';
    var secure = false;
    var expiresFromMaxAge = false;
    DateTime? expiresAt;

    for (final rawAttr in parts.skip(1)) {
      final attr = rawAttr.trim();
      if (attr.isEmpty) continue;
      final attrEq = attr.indexOf('=');
      final key = (attrEq > 0 ? attr.substring(0, attrEq) : attr)
          .trim()
          .toLowerCase();
      final val = attrEq > 0 ? attr.substring(attrEq + 1).trim() : '';

      switch (key) {
        case 'domain':
          if (val.isNotEmpty) {
            domain = val.replaceFirst(RegExp(r'^\.'), '').toLowerCase();
            hostOnly = false;
          }
        case 'path':
          if (val.isNotEmpty) path = val;
        case 'secure':
          secure = true;
        case 'max-age':
          final sec = int.tryParse(val);
          if (sec != null) {
            expiresAt = sec <= 0
                ? DateTime.fromMillisecondsSinceEpoch(0)
                : baseNow.add(Duration(seconds: sec));
            // 标记已设置过 max-age，后面的 expires 不再覆盖
            expiresFromMaxAge = true;
          }
        case 'expires':
          if (!expiresFromMaxAge && expiresAt == null) {
            expiresAt = _parseHttpDate(val);
          }
      }
    }

    return BiliCookie(
      name: name,
      value: value,
      domain: domain,
      hostOnly: hostOnly,
      path: path,
      expiresAt: expiresAt,
      secure: secure,
    );
  }

  /// 兼容 RFC 1123（`Wed, 21 Oct 2026 ...`）与常见非标准日期。
  static DateTime? _parseHttpDate(String input) {
    if (input.isEmpty) return null;
    try {
      return DateTime.parse(input);
    } catch (_) {
      // Dart DateTime.parse 不支持 `Wed, 21 Oct 2026 07:28:00 GMT` 中的英文星期，去掉星期前缀重试。
      final cleaned = input.replaceFirst(RegExp(r'^[A-Za-z]{3,},?\s*'), '');
      // 月份英文缩写替换为数字再解析
      const months = {
        'Jan': '01',
        'Feb': '02',
        'Mar': '03',
        'Apr': '04',
        'May': '05',
        'Jun': '06',
        'Jul': '07',
        'Aug': '08',
        'Sep': '09',
        'Oct': '10',
        'Nov': '11',
        'Dec': '12',
      };
      var iso = cleaned;
      months.forEach((m, numStr) {
        iso = iso.replaceAll(RegExp(' $m '), ' $numStr ');
      });
      // 形如 `21 10 2026 07:28:00 GMT` -> 转 ISO `2026-10-21 07:28:00Z`
      final m = RegExp(
        r'^(\d{1,2})\s+(\d{1,2})\s+(\d{4})\s+(\d{2}:\d{2}:\d{2})(?:\s*(GMT|UTC|[+-]\d{4}))?$',
      ).firstMatch(iso.trim());
      if (m == null) return null;
      final day = m.group(1)!.padLeft(2, '0');
      final mon = m.group(2)!.padLeft(2, '0');
      final year = m.group(3)!;
      final hms = m.group(4)!;
      try {
        // B 站 Cookie 的 Expires 均为 GMT，统一按 UTC 构造。
        return DateTime.utc(
          int.parse(year),
          int.parse(mon),
          int.parse(day),
        ).add(
          Duration(
            hours: int.parse(hms.substring(0, 2)),
            minutes: int.parse(hms.substring(3, 5)),
            seconds: int.parse(hms.substring(6, 8)),
          ),
        );
      } catch (_) {
        return null;
      }
    }
  }
}

/// 自写 Cookie 容器（dio 无内建 CookieJar）。
///
/// 关键设计：
/// 1. 构造时立即从 [CookieStore] 异步恢复 Cookie，所有请求前必须 `await ready`，
///    防止启动瞬间请求先于磁盘恢复发出而漏带登录 Cookie；
/// 2. 写盘用串行 Future 链，不使用 Timer 去抖，杜绝页面退出/测试结束残留 Timer；
/// 3. 加密存储异常只吞掉并保留内存态，不让整个 App 崩溃。
class CookieJar {
  CookieJar({this.persistence, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    ready = _restore();
  }

  final CookieStore? persistence;
  final DateTime Function() _clock;
  final Map<String, BiliCookie> _cookies = <String, BiliCookie>{};
  Future<void>? _writeChain;

  /// 临时不下发 `buvid3`（仅作用于请求 header，内存中仍保留）。
  /// 用于搜索命中 `v_voucher` 风控包时重试一次。
  bool skipBuvid3 = false;

  late final Future<void> ready;

  static String _keyOf(BiliCookie c) => '${c.domain}|${c.path}|${c.name}';

  Future<void> _restore() async {
    final store = persistence;
    if (store == null) return;
    try {
      final raw = await store.read();
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final item in decoded) {
        if (item is! Map) continue;
        final c = BiliCookie.fromJson(Map<String, dynamic>.from(item));
        if (!c.isExpiredAt(_clock())) {
          _cookies[_keyOf(c)] = c;
        }
      }
    } catch (_) {
      // 解密/反序列化失败：本次会话以空 Cookie 启动，不阻塞用户使用。
    }
  }

  /// 把响应里的 `Set-Cookie` 列表写入 CookieJar，并触发持久化。
  Future<void> storeFromHeaders(
    String host,
    List<String>? setCookieHeaders,
  ) async {
    await ready;
    if (setCookieHeaders == null || setCookieHeaders.isEmpty) return;
    var changed = false;
    for (final header in setCookieHeaders) {
      final c = BiliCookie.parseSetCookie(header, host, now: _clock());
      if (c == null) continue;
      final key = _keyOf(c);
      // 服务端下发空值且已过期 -> 删除该 Cookie（服务端主动清除登录态）。
      if (c.expiresAt != null && c.expiresAt!.millisecondsSinceEpoch == 0) {
        _cookies.remove(key);
        changed = true;
        continue;
      }
      _cookies[key] = c;
      changed = true;
    }
    if (changed) _schedulePersist();
  }

  /// 手动写入 Cookie（如 buvid4），显式给 1 年过期时间，domain 默认 `bilibili.com`。
  Future<void> putManual(
    String name,
    String value, {
    String domain = 'bilibili.com',
  }) async {
    await ready;
    final d = domain.replaceFirst(RegExp(r'^\.'), '').toLowerCase();
    final c = BiliCookie(
      name: name,
      value: value,
      domain: d,
      hostOnly: false,
      path: '/',
      expiresAt: _clock().add(BiliConstants.manualCookieTtl),
      secure: true,
    );
    _cookies[_keyOf(c)] = c;
    _schedulePersist();
  }

  /// 构造请求应携带的 Cookie header 值；无可用 Cookie 时返回 null。
  Future<String?> headerFor(Uri url) async {
    await ready;
    final now = _clock();
    final expiredKeys = <String>[];
    final matched = <BiliCookie>[];
    for (final entry in _cookies.entries) {
      final c = entry.value;
      if (c.isExpiredAt(now)) {
        expiredKeys.add(entry.key);
        continue;
      }
      if (skipBuvid3 && c.name == 'buvid3') continue;
      if (c.matches(url)) matched.add(c);
    }
    if (expiredKeys.isNotEmpty) {
      for (final k in expiredKeys) {
        _cookies.remove(k);
      }
      _schedulePersist();
    }
    if (matched.isEmpty) return null;
    return matched.map((c) => '${c.name}=${c.value}').join('; ');
  }

  /// 同步读取非过期 Cookie 值（`ready` 完成后使用，如检查 buvid3/SESSDATA 是否存在）。
  String? valueOf(String name) {
    final now = _clock();
    for (final c in _cookies.values) {
      if (c.name == name && !c.isExpiredAt(now)) {
        return c.value.isEmpty ? null : c.value;
      }
    }
    return null;
  }

  bool get hasSessdata {
    final v = valueOf('SESSDATA');
    return v != null && v.isNotEmpty;
  }

  Future<void> clear() async {
    await ready;
    _cookies.clear();
    final store = persistence;
    if (store != null) {
      _writeChain = (_writeChain ?? Future.value()).then((_) async {
        try {
          await store.clear();
        } catch (_) {}
      });
      await _writeChain;
    }
  }

  void _schedulePersist() {
    final store = persistence;
    if (store == null) return;
    final snapshot = _cookies.values.map((c) => c.toJson()).toList();
    final encoded = jsonEncode(snapshot);
    _writeChain = (_writeChain ?? Future.value()).then((_) async {
      try {
        await store.write(encoded);
      } catch (_) {
        // 持久化失败仅影响下次启动恢复，不影响当前内存会话。
      }
    });
  }

  /// 等待所有排队中的持久化写入完成（测试和退出前使用）。
  Future<void> flush() async {
    await ready;
    if (_writeChain != null) await _writeChain;
  }
}
