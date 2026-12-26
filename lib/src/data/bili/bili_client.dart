import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/constants/bili_constants.dart';
import '../../core/error/bili_exception.dart';
import 'cookie/cookie_jar.dart';
import 'cookie/cookie_store.dart';
import 'http/bili_interceptors.dart';
import 'models/bili_models.dart';
import 'wbi/wbi_key_store.dart';

/// B 站协议层统一 HTTP 门面（业务层只准通过它发 B 站请求，见 AGENTS 铁律 2）。
class BiliClient {
  BiliClient({CookieJar? cookieJar, CookieStore? cookieStore, Dio? dio})
    : cookieJar = cookieJar ?? CookieJar(persistence: cookieStore),
      _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: BiliConstants.connectTimeout,
              receiveTimeout: BiliConstants.receiveTimeout,
              // 统一拿原始字符串，自己控制 JSON 解析与 HTML/412 错误分支。
              responseType: ResponseType.plain,
              // 全部状态码放行进入响应链，确保非 200 响应的 Set-Cookie 也能被 CookieJar 收集。
              validateStatus: (status) => status != null && status < 600,
              followRedirects: true,
              maxRedirects: 5,
            ),
          ) {
    wbiKeyStore = WbiKeyStore(_loadWbiKeysFromNav);
    _dio.interceptors.addAll([
      BiliHeaderInterceptor(),
      WbiSignInterceptor(wbiKeyStore),
      BiliCookieInterceptor(this.cookieJar),
    ]);
  }

  final CookieJar cookieJar;
  final Dio _dio;
  late final WbiKeyStore wbiKeyStore;

  /// 供测试或特定场景替换底层 HttpClientAdapter（离线 fake）。
  Dio get dio => _dio;

  Future<void> get _ready => cookieJar.ready;

  /// 发起 GET 并返回完整 JSON envelope（`Map<String, dynamic>`）。
  ///
  /// - [allowUnloginCode]：nav 接口未登录返回 `code=-101` 但 `data` 有效时传 true。
  /// - HTTP 412 / 非 JSON / 业务非 0 code 统一抛 [BiliApiException]。
  Future<Map<String, dynamic>> getEnvelope(
    String url, {
    Map<String, Object?>? query,
    bool allowUnloginCode = false,
  }) async {
    await _ready;
    Response<String> resp;
    try {
      resp = await _dio.get<String>(
        url,
        queryParameters: query == null
            ? null
            : {
                for (final e in query.entries)
                  if (e.value != null) e.key: '${e.value}',
              },
      );
    } on DioException catch (e) {
      throw BiliApiException(-1, '网络连接失败，请检查网络后重试（${e.type.name}）');
    }

    final status = resp.statusCode ?? 0;
    final rawBody = resp.data ?? '';

    // HTTP 412 通常是风控直接返回纯文本/HTML，不能走 JSON 解析。
    if (status == 412) {
      throw const BiliApiException(-412, '请求被风控拦截（HTTP 412），请稍后再试');
    }

    Map<String, dynamic>? decoded;
    try {
      final obj = jsonDecode(rawBody);
      if (obj is Map) decoded = Map<String, dynamic>.from(obj);
    } catch (_) {
      decoded = null;
    }

    if (decoded == null) {
      if (status >= 500) {
        throw BiliApiException(status, 'B 站服务器繁忙（HTTP $status），请稍后重试');
      }
      throw BiliApiException(status > 0 ? -status : -1, '接口返回异常（HTTP $status）');
    }

    final code = (decoded['code'] as num?)?.toInt() ?? -1;
    final msg = (decoded['message'] ?? decoded['msg']) as String?;
    if (code == 0 || (allowUnloginCode && code == -101)) {
      return decoded;
    }
    throw BiliApiException(code, BiliApiException.friendlyMessage(code, msg));
  }

  /// 请求 `api.bilibili.com` 接口并取 `data`（Map）。
  ///
  /// WBI 接口若返回 `-403` / `-352`（密钥或签名失效/风控校验失败），
  /// 自动调用 `wbiKeyStore.invalidate()` 刷新密钥并**最多重试 1 次**（API.md 0.5）。
  Future<Map<String, dynamic>> getApiData(
    String url, {
    Map<String, Object?>? query,
    bool retryOnWbiError = true,
  }) async {
    try {
      final envelope = await getEnvelope(url, query: query);
      final data = envelope['data'];
      if (data is Map) return Map<String, dynamic>.from(data);
      return <String, dynamic>{};
    } on BiliApiException catch (e) {
      if (retryOnWbiError && e.isWbiKeyOrSignError) {
        wbiKeyStore.invalidate();
        return getApiData(url, query: query, retryOnWbiError: false);
      }
      rethrow;
    }
  }

  /// 网页首页预热（仅拿 `Set-Cookie` 中的 `buvid3`/`b_nut`，不解析 HTML）。
  Future<void> warmupHome() async {
    await _ready;
    try {
      await _dio.get<String>(
        BiliConstants.homeUrl,
        options: Options(
          headers: {'Accept': 'text/html,application/xhtml+xml,*/*;q=0.8'},
        ),
      );
    } on DioException catch (e) {
      throw BiliApiException(-1, '首页预热失败（${e.type.name}）');
    }
  }

  /// 取 SPI 指纹，**只返回 `b_4` 用于补 buvid4**，严禁拿 `b_3` 冒充 buvid3。
  Future<String?> fetchSpiB4() async {
    final data = await getApiData(
      '${BiliConstants.apiBase}/x/frontend/finger/spi',
    );
    final b4 = data['b_4'] as String?;
    return (b4 != null && b4.isNotEmpty) ? b4 : null;
  }

  /// 获取 nav 原始 `data`（未登录 `code=-101` 时也返回有效 data，`wbi_img` 可用）。
  Future<Map<String, dynamic>> fetchNavData() async {
    final envelope = await getEnvelope(
      '${BiliConstants.apiBase}/x/web-interface/nav',
      allowUnloginCode: true,
    );
    final data = envelope['data'];
    if (data is! Map) {
      throw const BiliApiException(-101, 'nav 接口未返回有效 data');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<WbiKeys> _loadWbiKeysFromNav() async {
    final data = await fetchNavData();
    final wbiImg = data['wbi_img'];
    if (wbiImg is! Map) {
      throw const BiliApiException(-403, 'nav 未返回 wbi_img 密钥');
    }
    return WbiKeys.fromWbiImg(Map<String, dynamic>.from(wbiImg));
  }
}
