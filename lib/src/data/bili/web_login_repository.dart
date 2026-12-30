import '../../core/constants/bili_constants.dart';
import '../../core/error/bili_exception.dart';
import 'bili_client.dart';
import 'login_password_crypto.dart';

/// 非极验 GT3 滑块类型的风控验证（如要求自定义拼图/非 geetest），UI 捕获后引导回退扫码。
class UnsupportedCaptchaException implements Exception {
  const UnsupportedCaptchaException(this.message);

  final String message;

  @override
  String toString() => 'UnsupportedCaptchaException: $message';
}

/// `passport-login/captcha` 返回的一次性极验参数（不跨次缓存）。
class GeetestChallenge {
  const GeetestChallenge({
    required this.token,
    required this.gt,
    required this.challenge,
  });

  final String token;
  final String gt;
  final String challenge;
}

/// 官方极验 GT3 `gt.js` 滑块成功后返回的 `geetest_validate` 与 `geetest_seccode`。
class GeetestTicket {
  const GeetestTicket({required this.validate, required this.seccode});

  final String validate;
  final String seccode;
}

/// 国际冠字码条目。
///
/// 关键区分（API.md 11.2 实测）：`cid` 表单参数传 [id]（中国大陆 `'1'`），
/// [countryId]（`'86'`）只用于界面展示 `+86` 前缀。
class SmsCountry {
  const SmsCountry({
    required this.id,
    required this.cname,
    required this.countryId,
  });

  final String id;
  final String cname;
  final String countryId;

  static const SmsCountry chinaMainland = SmsCountry(
    id: '1',
    cname: '中国大陆',
    countryId: '86',
  );

  String get dialPrefix => '+$countryId';

  String get displayLabel => '$dialPrefix $cname';

  String get selectionKey => '$id|$countryId|$cname';

  @override
  bool operator ==(Object other) =>
      other is SmsCountry &&
      other.id == id &&
      other.cname == cname &&
      other.countryId == countryId;

  @override
  int get hashCode => Object.hash(id, cname, countryId);
}

enum WebLoginOutcomeType {
  /// 服务端下发 `Set-Cookie` 且 `CookieJar` 已含非空 `SESSDATA`。
  success,

  /// `code=0` 但 `data.status != 0`（如 `status=2` 环境风险需二次验证）：不算登录成功。
  riskVerification,
}

class WebLoginOutcome {
  const WebLoginOutcome._({
    required this.type,
    this.riskMessage,
    this.safeVerifyUrl,
  });

  const WebLoginOutcome.success() : this._(type: WebLoginOutcomeType.success);

  factory WebLoginOutcome.risk({
    required String message,
    String? safeVerifyUrl,
  }) {
    return WebLoginOutcome._(
      type: WebLoginOutcomeType.riskVerification,
      riskMessage: message,
      safeVerifyUrl: safeVerifyUrl,
    );
  }

  final WebLoginOutcomeType type;
  final String? riskMessage;
  final String? safeVerifyUrl;

  bool get isSuccess => type == WebLoginOutcomeType.success;
}

/// 阶段 9D 账号密码 / 短信验证码登录仓库（API.md 第 11 节）。
///
/// 纪律：
/// - 所有 HTTP 只经 [BiliClient]，passport 绝不带 `Origin`；
/// - `captcha` 由调用方在每次触发前现调 [fetchCaptcha]，`web/key` 在 [loginWithPassword]
///   内部每次现取，本类不保存任何公钥、hash、token 字段，从结构上杜绝跨次缓存；
/// - 密码与短信码不写日志、不落盘；提交完成后由 UI 立即清空输入框。
class WebLoginRepository {
  WebLoginRepository(this._client);

  final BiliClient _client;

  static const Map<String, String> _webHeaders = {
    'User-Agent': BiliConstants.mediaUa,
    'Referer': BiliConstants.passportLoginUrl,
  };

  /// 现取一次性极验参数（当前线上 `type='geetest'`，非 geetest 抛 [UnsupportedCaptchaException]）。
  Future<GeetestChallenge> fetchCaptcha() async {
    final envelope = await _client.getEnvelope(
      '${BiliConstants.passportBase}/x/passport-login/captcha',
      query: const {'source': 'main_web'},
      headers: _webHeaders,
    );
    final data = _asMap(envelope['data']);
    final type = data['type'] as String? ?? '';
    final geetest = _asMap(data['geetest']);
    final token = data['token'] as String? ?? '';
    final gt = geetest['gt'] as String? ?? '';
    final challenge = geetest['challenge'] as String? ?? '';

    if (type != 'geetest') {
      throw const UnsupportedCaptchaException('当前环境要求非滑块验证，建议使用扫码登录');
    }
    if (token.isEmpty || gt.isEmpty || challenge.isEmpty) {
      throw const BiliApiException(-1, '滑块参数获取不完整，请稍后重试');
    }
    return GeetestChallenge(token: token, gt: gt, challenge: challenge);
  }

  /// 获取账号密码登录公钥（每次密码提交内部现调，不缓存）。
  Future<({String hash, String publicKeyPem})> _fetchPasswordKey() async {
    final envelope = await _client.getEnvelope(
      '${BiliConstants.passportBase}/x/passport-login/web/key',
      headers: _webHeaders,
    );
    final data = _asMap(envelope['data']);
    final hash = data['hash'] as String? ?? '';
    final pem = data['key'] as String? ?? '';
    if (hash.isEmpty || !pem.contains('BEGIN PUBLIC KEY')) {
      throw const BiliApiException(-1, '获取登录公钥失败，请稍后重试');
    }
    return (hash: hash, publicKeyPem: pem);
  }

  /// 拉取国际冠字码列表（合并 `common` 与 `others`）。
  ///
  /// 冠字码为辅助展示接口：拉取失败或返回空列表时降级返回默认中国大陆 `id='1'`（已实测字段），
  /// 不阻塞用户发送验证码主流程；成功后保证中国大陆条目去重排在首位。
  Future<List<SmsCountry>> fetchCountries() async {
    try {
      final envelope = await _client.getEnvelope(
        BiliConstants.smsCountryListUrl,
        headers: _webHeaders,
      );
      final data = _asMap(envelope['data']);
      final rawList = <dynamic>[
        ...?data['common'] as List<dynamic>?,
        ...?data['others'] as List<dynamic>?,
      ];
      final seen = <String>{};
      final result = <SmsCountry>[SmsCountry.chinaMainland];
      seen.add(SmsCountry.chinaMainland.id);
      for (final item in rawList) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final idRaw = m['id'];
        final id = idRaw is num
            ? '${idRaw.toInt()}'
            : (idRaw as String? ?? '').trim();
        final cname = (m['cname'] as String? ?? '').trim();
        final cidRaw = m['country_id'];
        final countryId = cidRaw is num
            ? '${cidRaw.toInt()}'
            : (cidRaw as String? ?? '').trim();
        if (id.isEmpty || cname.isEmpty || countryId.isEmpty) continue;
        if (seen.contains(id)) continue;
        seen.add(id);
        result.add(SmsCountry(id: id, cname: cname, countryId: countryId));
      }
      return result;
    } catch (_) {
      return const [SmsCountry.chinaMainland];
    }
  }

  /// 账号密码登录：每次调用现取 `web/key` 并 RSA(PKCS1) 加密，再提交表单。
  Future<WebLoginOutcome> loginWithPassword({
    required String username,
    required String password,
    required GeetestChallenge challenge,
    required GeetestTicket ticket,
  }) async {
    final cleanUser = username.trim();
    if (cleanUser.isEmpty || password.isEmpty) {
      throw const BiliApiException(-653, '请输入账号和密码');
    }

    try {
      final key = await _fetchPasswordKey();
      final encrypted = encryptBiliLoginPassword(
        password: password,
        hash: key.hash,
        publicKeyPem: key.publicKeyPem,
      );
      final envelope = await _client.postFormEnvelope(
        '${BiliConstants.passportBase}/x/passport-login/web/login',
        {
          'username': cleanUser,
          'password': encrypted,
          'keep': '0',
          'source': 'main_web',
          'token': challenge.token,
          'challenge': challenge.challenge,
          'validate': ticket.validate,
          'seccode': ticket.seccode,
        },
        headers: _webHeaders,
      );
      return _interpretOutcome(envelope);
    } on BiliApiException catch (e) {
      throw mapWebLoginApiException(e);
    }
  }

  /// 发送短信验证码（需先完成本次 `captcha` 对应的极验滑块）。
  ///
  /// 返回 `data.captcha_key`（调用方仅放内存持有）；同号 CD 60s。
  Future<String> sendSmsCode({
    required SmsCountry country,
    required String phone,
    required GeetestChallenge challenge,
    required GeetestTicket ticket,
  }) async {
    final cleanTel = phone.trim();
    if (cleanTel.isEmpty) {
      throw const BiliApiException(1002, '手机号格式不正确，请检查后重试');
    }

    try {
      final envelope = await _client.postFormEnvelope(
        '${BiliConstants.passportBase}/x/passport-login/web/sms/send',
        {
          'cid': country.id,
          'tel': cleanTel,
          'source': 'main_web',
          'token': challenge.token,
          'challenge': challenge.challenge,
          'validate': ticket.validate,
          'seccode': ticket.seccode,
        },
        headers: _webHeaders,
      );
      final data = _asMap(envelope['data']);
      final captchaKey = data['captcha_key'] as String? ?? '';
      if (captchaKey.isEmpty) {
        throw const BiliApiException(-1, '短信服务未返回发送凭证，请稍后重试');
      }
      return captchaKey;
    } on BiliApiException catch (e) {
      throw mapWebLoginApiException(e);
    }
  }

  /// 短信验证码登录（`captcha_key` 已绑定发送时的滑块结果，本步不再滑块）。
  Future<WebLoginOutcome> loginWithSms({
    required SmsCountry country,
    required String phone,
    required String code,
    required String captchaKey,
  }) async {
    final cleanTel = phone.trim();
    final cleanCode = code.trim();
    if (cleanTel.isEmpty || cleanCode.isEmpty || captchaKey.isEmpty) {
      throw const BiliApiException(1006, '请输入正确的短信验证码');
    }

    try {
      final envelope = await _client.postFormEnvelope(
        '${BiliConstants.passportBase}/x/passport-login/web/login/sms',
        {
          'cid': country.id,
          'tel': cleanTel,
          'code': cleanCode,
          'source': 'main_web',
          'captcha_key': captchaKey,
        },
        headers: _webHeaders,
      );
      return _interpretOutcome(envelope);
    } on BiliApiException catch (e) {
      throw mapWebLoginApiException(e);
    }
  }

  WebLoginOutcome _interpretOutcome(Map<String, dynamic> envelope) {
    final data = _asMap(envelope['data']);
    final status = (data['status'] as num?)?.toInt();

    // 必须显式返回 status == 0：若响应缺少 status 字段（异常响应），即便本地残留旧 SESSDATA 也绝不误判成功。
    if (status == null) {
      throw const BiliApiException(-65504, '登录响应缺少状态字段，请重试或改用扫码登录');
    }

    // `data.status != 0` 优先级最高：即便本地残留旧 SESSDATA 或响应下发临时 Cookie，也绝不判成功。
    if (status != 0) {
      final rawMsg = (data['message'] as String?)?.trim() ?? '';
      return WebLoginOutcome.risk(
        message: rawMsg.isNotEmpty ? rawMsg : '本次登录环境存在风险，建议改用短信验证码或扫码登录',
        safeVerifyUrl: sanitizeBiliVerifyUrl(data['url'] as String?),
      );
    }

    // BiliCookieInterceptor 已在 onResponse 中 await 写入 CookieJar，这里可直接同步判定。
    if (!_client.cookieJar.hasSessdata) {
      throw const BiliApiException(-65503, '登录未下发有效会话凭证，请重试或改用扫码登录');
    }
    return const WebLoginOutcome.success();
  }

  static Map<String, dynamic> _asMap(Object? raw) {
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return <String, dynamic>{};
  }

  /// 只放行 B 站官方 https 域名（`bilibili.com` 或其子域）链接，防 `url` 字段钓鱼跳转。
  static String? sanitizeBiliVerifyUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    if (uri.scheme.toLowerCase() != 'https') return null;
    if (uri.userInfo.isNotEmpty) return null;
    if (host != 'bilibili.com' && !host.endsWith('.bilibili.com')) {
      return null;
    }
    return raw.trim();
  }
}

/// 9D 错误码友好中文映射（API.md 11.5），绝不拼接账号、密码、手机号或验证码明文。
BiliApiException mapWebLoginApiException(BiliApiException e) {
  final raw = e.rawMessage?.trim() ?? '';
  switch (e.code) {
    case -105:
      return BiliApiException(e.code, '滑块验证已失效，请重新完成验证');
    case -400:
      return BiliApiException(
        e.code,
        raw.isNotEmpty && raw.length <= 60 ? raw : '请求参数有误，请检查后重试',
      );
    case -629:
      return BiliApiException(e.code, '账号或密码错误，请核对后重试');
    case -653:
      return BiliApiException(e.code, '请输入账号和密码');
    case -662:
      return BiliApiException(e.code, '登录凭证已超时，请重新点击登录并完成验证');
    case -2001:
      return BiliApiException(e.code, '登录参数不完整，请重新完成滑块验证');
    case -2100:
      return BiliApiException(e.code, '当前账号需额外验证，建议使用短信验证码或扫码登录');
    case 2400:
      return BiliApiException(e.code, '滑块凭证已失效，请重新验证后再试');
    case 2406:
      return BiliApiException(e.code, '滑块验证服务繁忙，请稍后重试或使用扫码登录');
    case 86000:
      return BiliApiException(e.code, '密码加密校验失败，请重新提交');
    case 1002:
      return BiliApiException(e.code, '手机号格式不正确，请检查后重试');
    case 1003:
      return BiliApiException(e.code, '验证码已发送，请稍后再重新获取');
    case 1006:
      return BiliApiException(e.code, '短信验证码不正确，请核对后重试');
    case 1007:
      return BiliApiException(e.code, '短信验证码已过期，请重新获取');
    case 1025:
      return BiliApiException(e.code, '该手机号状态异常，请改用扫码登录');
    case 86203:
      return BiliApiException(e.code, '今日短信发送次数已达上限，请改用扫码登录');
    case -412:
    case -1001:
      return BiliApiException(e.code, '请求触发频率限制，请稍后再试或改用扫码登录');
    default:
      return BiliApiException(
        e.code,
        raw.isNotEmpty && raw.length <= 80
            ? raw
            : (e.message.isNotEmpty ? e.message : '操作失败（错误码 ${e.code}）'),
      );
  }
}
