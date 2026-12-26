import 'dart:convert';

import 'package:crypto/crypto.dart';

/// WBI 签名纯函数工具（与 docs/API.md 0.6 及 BiliPod `WbiSigner.kt` 严格一致）。
abstract final class WbiSigner {
  static const List<int> _mixinKeyEncTab = [
    46,
    47,
    18,
    2,
    53,
    8,
    23,
    32,
    15,
    50,
    10,
    31,
    58,
    3,
    45,
    35,
    27,
    43,
    5,
    49,
    33,
    9,
    42,
    19,
    29,
    28,
    14,
    39,
    12,
    38,
    41,
    13,
    37,
    48,
    7,
    16,
    24,
    55,
    40,
    61,
    26,
    17,
    0,
    1,
    60,
    51,
    30,
    4,
    22,
    25,
    54,
    21,
    56,
    59,
    6,
    63,
    57,
    62,
    11,
    36,
    20,
    34,
    44,
    52,
  ];

  static final RegExp _illegalChars = RegExp(r"[!'()*]");

  static String mixinKey(String imgKey, String subKey) {
    final raw = imgKey + subKey;
    final sb = StringBuffer();
    for (final idx in _mixinKeyEncTab) {
      if (idx < raw.length) sb.write(raw[idx]);
    }
    return sb.toString().substring(0, 32);
  }

  /// 与 Kotlin `URLEncoder.encode(s, "UTF-8").replace("+", "%20")` 对齐。
  static String encode(String value) =>
      Uri.encodeComponent(value).replaceAll('~', '%7E');

  static String md5Hex(String input) =>
      md5.convert(utf8.encode(input)).toString();

  /// 计算签名。
  ///
  /// 返回的 `fullQuery` 已经是逐键值 `wbiEncode` 编码后的完整 query 字符串
  /// （含 `wts` 和末尾追加的 `w_rid`）。**发送 HTTP 时必须原样使用该字符串**，
  /// 不要再把已编码的值塞给 dio 的 `queryParameters`（会导致 `%` 被二次编码为 `%25`
  /// 或 `~` 不编码为 `%7E`，从而服务端重算 MD5 不匹配）。
  static WbiSignOutput sign(
    Map<String, Object?> params, {
    required String imgKey,
    required String subKey,
    required int wts,
  }) {
    final mixin = mixinKey(imgKey, subKey);
    final cleaned = <String, String>{};
    params.forEach((k, v) {
      if (v == null) return;
      cleaned[k] = '$v'.replaceAll(_illegalChars, '');
    });
    cleaned['wts'] = '$wts';

    final sortedKeys = cleaned.keys.toList()..sort();
    final baseQuery = sortedKeys
        .map((k) => '${encode(k)}=${encode(cleaned[k]!)}')
        .join('&');
    final wRid = md5Hex('$baseQuery$mixin');
    return WbiSignOutput(
      baseQuery: baseQuery,
      wRid: wRid,
      fullQuery: '$baseQuery&w_rid=$wRid',
    );
  }
}

class WbiSignOutput {
  const WbiSignOutput({
    required this.baseQuery,
    required this.wRid,
    required this.fullQuery,
  });

  final String baseQuery;
  final String wRid;
  final String fullQuery;
}
