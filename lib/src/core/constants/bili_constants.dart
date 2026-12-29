/// B 站协议全局常量（与 docs/API.md 第 0 节保持一致，禁止随意改动）。
abstract final class BiliConstants {
  static const String apiBase = 'https://api.bilibili.com';
  static const String passportBase = 'https://passport.bilibili.com';
  static const String homeUrl = 'https://www.bilibili.com/';

  /// 普通接口使用的移动端浏览器 UA。
  static const String ua =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

  /// 音频流 CDN 专用桌面 Chrome UA（playurl 固定 platform=pc，换移动 UA 实测 403）。
  static const String mediaUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  static const String referer = 'https://www.bilibili.com/';
  static const String origin = 'https://www.bilibili.com';

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 30);

  /// 扫码轮询间隔（铁律：串行 2s，上一次响应回来后再计时）。
  static const Duration qrPollInterval = Duration(milliseconds: 2000);

  /// 二维码有效期与轮询总上限（180 秒）。
  static const Duration qrMaxWait = Duration(seconds: 180);

  /// 手动写入 Cookie 的默认有效期（1 年，避免会话 Cookie 落盘丢失）。
  static const Duration manualCookieTtl = Duration(days: 365);

  /// 网页登录页地址（阶段 9D 密码/短信/captcha 接口 Referer，passport 严禁带 Origin）。
  static const String passportLoginUrl = 'https://passport.bilibili.com/login';

  /// 极验 GT3 官方滑块脚本（2026-12-30 实测 HTTP 200；`static/js/gt.js` 与根路径 `gt.js` 均不可用）。
  static const String geetestScriptUrl =
      'https://static.geetest.com/static/js/gt.0.4.9.js';

  /// 国际冠字码列表接口（`cid` 参数取返回项的 `id` 字段而非 `country_id`）。
  static const String smsCountryListUrl =
      'https://passport.bilibili.com/web/generic/country/list';

  /// 手机短信验证码重发冷却秒数（B 站同号 CD 60s）。
  static const int smsResendCooldownSeconds = 60;
}
