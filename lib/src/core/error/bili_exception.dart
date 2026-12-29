/// B 站业务/协议统一异常。
///
/// 业务成功看 JSON 的 `code == 0` 而非 HTTP 200；HTTP 412、风控包等也映射到此异常。
class BiliApiException implements Exception {
  const BiliApiException(this.code, this.message, {this.rawMessage});

  final int code;
  final String message;

  /// 服务端返回的原始 `message`/`msg`（未经过 [friendlyMessage] 覆盖，可选保留供特定场景细粒度提示）。
  final String? rawMessage;

  /// 是否属于 WBI 密钥/签名失效或风控校验失败（可刷新 WBI key 后重试 1 次）。
  bool get isWbiKeyOrSignError => code == -403 || code == -352;

  /// 是否属于 IP/请求频率风控（禁止立即循环重试）。
  bool get isRateLimited => code == -412 || code == -1001;

  static String friendlyMessage(int code, [String? raw]) {
    final r = raw?.trim() ?? '';
    switch (code) {
      case -101:
        return r.isNotEmpty ? r : '账号未登录';
      case -111:
        return 'csrf 校验失败，请重新登录';
      case -352:
        return '请求触发风控校验（-352），请稍后重试';
      case -400:
        return '请求参数错误（-400）';
      case -403:
        return '接口权限不足或签名失效（-403）';
      case -404:
        return '稿件不存在或已删除';
      case -412:
        return '请求被风控拦截（HTTP -412），请稍后再试';
      case -1200:
        return '搜索参数被降级过滤（-1200）';
      case -1001:
        return '搜索被风控，请稍后再试';
      default:
        return r.isNotEmpty ? r : '接口请求失败（code=$code）';
    }
  }

  @override
  String toString() => 'BiliApiException(code=$code, message=$message)';
}
