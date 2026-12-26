import 'package:dio/dio.dart';

import '../../../core/constants/bili_constants.dart';
import '../cookie/cookie_jar.dart';
import '../models/bili_models.dart';
import '../wbi/wbi_key_store.dart';
import '../wbi/wbi_signer.dart';

/// 统一请求头（兜底默认值，不覆盖调用方显式设置的 UA 如 CDN 桌面 UA）。
///
/// 规则（API.md 0.2）：
/// - 普通接口默认移动端 UA；
/// - `Origin` 只在 host == `api.bilibili.com` 时带，`passport.bilibili.com` 和网页首页禁止带 Origin。
class BiliHeaderInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final headers = options.headers;
    headers.putIfAbsent('User-Agent', () => BiliConstants.ua);
    headers.putIfAbsent('Referer', () => BiliConstants.referer);
    headers.putIfAbsent('Accept', () => 'application/json, text/plain, */*');
    headers['Accept-Language'] = 'zh-CN,zh;q=0.9';

    if (options.uri.host == 'api.bilibili.com') {
      headers.putIfAbsent('Origin', () => BiliConstants.origin);
    } else {
      // 显式确保非 api 主域不带 Origin（防止上层默认头误带 passport）
      headers.remove('Origin');
    }
    handler.next(options);
  }
}

/// Cookie 收集与下发拦截器。
///
/// dio 的 `validateStatus` 已配置为放行所有 HTTP 状态码（业务层统一判 code），
/// 因此所有响应都会进 `onResponse`，Set-Cookie 不会漏收。
class BiliCookieInterceptor extends Interceptor {
  BiliCookieInterceptor(this.cookieJar);

  final CookieJar cookieJar;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    await cookieJar.ready;
    final existing = options.headers['Cookie'];
    if (existing == null || '$existing'.isEmpty) {
      final cookieHeader = await cookieJar.headerFor(options.uri);
      if (cookieHeader != null) {
        options.headers['Cookie'] = cookieHeader;
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final setCookies = response.headers.map['set-cookie'];
    if (setCookies != null && setCookies.isNotEmpty) {
      await cookieJar.storeFromHeaders(
        response.requestOptions.uri.host,
        setCookies,
      );
    }
    handler.next(response);
  }
}

/// WBI 签名拦截器：只对 `api.bilibili.com` 且路径含 `/wbi/` 的 GET 请求签名。
///
/// 风险点：签名后的完整 query 字符串直接写入 `options.path` 并清空
/// `queryParameters`，保证实际发出的字节与计算 `w_rid` 的字符串 100% 一致，
/// 不被 dio 二次 URL 编码（如 `%` -> `%25` 或 `~` 不转 `%7E`）。
class WbiSignInterceptor extends Interceptor {
  WbiSignInterceptor(this.keyStore, {int Function()? clockSeconds})
    : _clockSeconds =
          clockSeconds ?? (() => DateTime.now().millisecondsSinceEpoch ~/ 1000);

  final WbiKeyStore keyStore;
  final int Function() _clockSeconds;

  static bool needSign(Uri uri) =>
      uri.host == 'api.bilibili.com' && uri.path.contains('/wbi/');

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final uri = options.uri;
    if (!needSign(uri) || uri.queryParameters.containsKey('w_rid')) {
      handler.next(options);
      return;
    }

    // 收集业务参数（剔除已有的 w_rid，wts 由 signer 统一覆盖），忽略 null 值。
    final businessParams = <String, Object?>{};
    options.queryParameters.forEach((k, v) {
      if (v != null && k != 'w_rid' && k != 'wts') businessParams[k] = v;
    });
    uri.queryParameters.forEach((k, v) {
      if (k != 'w_rid' && k != 'wts') businessParams[k] = v;
    });

    final WbiKeys keys;
    try {
      keys = await keyStore.getKeys();
    } catch (_) {
      // 取不到密钥按未签名发出，由服务端错误码（-403/-352）提示上层。
      handler.next(options);
      return;
    }

    final signed = WbiSigner.sign(
      businessParams,
      imgKey: keys.imgKey,
      subKey: keys.subKey,
      wts: _clockSeconds(),
    );

    final base = '${uri.scheme}://${uri.authority}${uri.path}';
    options.path = '$base?${signed.fullQuery}';
    options.queryParameters = <String, dynamic>{};
    handler.next(options);
  }
}
