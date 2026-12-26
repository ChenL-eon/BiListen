import 'dart:async';

import '../../core/constants/bili_constants.dart';
import '../../core/error/bili_exception.dart';
import '../../core/utils/format_utils.dart';
import 'bili_client.dart';
import 'models/bili_models.dart';

/// 登录与设备指纹仓库。
class AuthRepository {
  AuthRepository(this._client);

  final BiliClient _client;

  Future<void>? _buvidInFlight;

  bool get hasLocalSession => _client.cookieJar.hasSessdata;

  /// 确保设备指纹 `buvid3` / `buvid4` 就绪。
  ///
  /// 铁律（API.md 0.4）：
  /// - 只有**完全没有 `buvid3`** 时才请求网页首页 `Set-Cookie` 拿真实 `buvid3`；
  /// - 已有 `buvid3` 绝不刷首页（覆盖 buvid3 会使已有登录 SESSDATA 失效）；
  /// - `spi` 的 `b_3` 绝不写进 `buvid3`，只把 `b_4` 手动写入 `buvid4`（带 1 年过期时间）；
  /// - 并发调用共享同一个 Future，防止启动时重复预热首页。
  Future<void> ensureBuvid() {
    final inflight = _buvidInFlight;
    if (inflight != null) {
      return inflight;
    }
    final fut = _doEnsureBuvid().whenComplete(() {
      _buvidInFlight = null;
    });
    _buvidInFlight = fut;
    return fut;
  }

  Future<void> _doEnsureBuvid() async {
    await _client.cookieJar.ready;
    final jar = _client.cookieJar;
    if (jar.valueOf('buvid3') == null) {
      await _client.warmupHome();
    }
    await _fillBuvid4IfMissing();
  }

  Future<void> _fillBuvid4IfMissing() async {
    final jar = _client.cookieJar;
    if (jar.valueOf('buvid4') != null) return;
    try {
      final b4 = await _client.fetchSpiB4();
      if (b4 != null) {
        await jar.putManual('buvid4', b4);
      }
    } on BiliApiException {
      // buvid4 缺失不阻塞主流程（buvid3 才是 CDN 关键）。
    }
  }

  /// 查询当前登录用户信息。
  ///
  /// 顺带用 nav 返回的 `wbi_img` 预热 WBI 密钥缓存，减少一次额外 nav 请求。
  /// 未登录返回 `null`（不抛异常）。
  Future<UserProfile?> getProfile() async {
    final data = await _client.fetchNavData();
    final wbiImg = data['wbi_img'];
    if (wbiImg is Map) {
      try {
        _client.wbiKeyStore.seed(
          WbiKeys.fromWbiImg(Map<String, dynamic>.from(wbiImg)),
        );
      } catch (_) {
        // 忽略异常 key，后续用到时会重新拉取。
      }
    }

    if (data['isLogin'] != true) {
      return null;
    }
    final mid = (data['mid'] as num?)?.toInt() ?? 0;
    final uname = data['uname'] as String? ?? '';
    return UserProfile(
      mid: mid,
      uname: uname,
      faceUrl: normalizeImageUrl(data['face'] as String?),
    );
  }

  /// 生成扫码登录二维码（passport 接口，Header 拦截器保证不带 Origin）。
  Future<QrCodeInfo> generateQr() async {
    final data = await _client.getApiData(
      '${BiliConstants.passportBase}/x/passport-login/web/qrcode/generate',
    );
    final url = data['url'] as String?;
    final key = data['qrcode_key'] as String?;
    if (url == null || url.isEmpty || key == null || key.isEmpty) {
      throw const BiliApiException(-1, '二维码生成接口返回数据不完整');
    }
    return QrCodeInfo(url: url, qrcodeKey: key);
  }

  /// 轮询一次二维码状态。
  ///
  /// 注意：状态码看 `data.code`（不是外层 code）；成功时 `SESSDATA` 等 Cookie
  /// 已由 Cookie 拦截器从本次响应的 `Set-Cookie` 自动收集，**不要再请求 `data.url`**。
  Future<QrPollResult> pollQrOnce(String qrcodeKey) async {
    final data = await _client.getApiData(
      '${BiliConstants.passportBase}/x/passport-login/web/qrcode/poll',
      query: {'qrcode_key': qrcodeKey},
    );
    final innerCode = (data['code'] as num?)?.toInt() ?? -1;
    final message = data['message'] as String? ?? '';
    switch (innerCode) {
      case 0:
        // 登录成功后补一次指纹检查（已有 buvid3 不会重刷首页）。
        await ensureBuvid();
        return QrPollResult(QrPollStatus.success, message: message);
      case 86101:
        return QrPollResult(QrPollStatus.waiting, message: message);
      case 86090:
        return QrPollResult(QrPollStatus.scanning, message: message);
      case 86038:
        return QrPollResult(QrPollStatus.expired, message: message);
      default:
        throw BiliApiException(
          innerCode,
          message.isNotEmpty
              ? message
              : BiliApiException.friendlyMessage(innerCode),
        );
    }
  }

  /// 本地登出：清除内存与加密存储中的全部 Cookie，不调服务端 logout。
  Future<void> logout() async {
    await _client.cookieJar.clear();
  }
}

enum QrSessionOutcome { success, expired, cancelled }

/// 纯 Dart 扫码轮询执行器（与 Flutter widget 解耦，方便离线测试）。
///
/// 设计要点（防止孤儿 Timer 与并发轮询）：
/// - 严格串行：上一次 poll 请求完成后，才开启下一次 `Timer` 等待；
/// - `cancel()` 立即取消挂起的 `Timer` 并完成 Completer，不留下 pending Timer；
/// - 总等待时长超过 [maxWait]（默认 180s）自动按 `expired` 结束。
class QrLoginSession {
  QrLoginSession(
    this._pollOnce,
    this._onUpdate, {
    this.interval = BiliConstants.qrPollInterval,
    this.maxWait = BiliConstants.qrMaxWait,
  });

  final Future<QrPollResult> Function() _pollOnce;
  final void Function(QrPollStatus status, int remainingSeconds) _onUpdate;
  final Duration interval;
  final Duration maxWait;

  bool _cancelled = false;
  Timer? _timer;
  Completer<void>? _cancelCompleter;

  bool get isCancelled => _cancelled;

  void cancel() {
    _cancelled = true;
    _timer?.cancel();
    _timer = null;
    final c = _cancelCompleter;
    if (c != null && !c.isCompleted) c.complete();
    _cancelCompleter = null;
  }

  Future<QrSessionOutcome> run() async {
    final sw = Stopwatch()..start();
    while (!_cancelled) {
      final elapsed = sw.elapsed;
      if (elapsed >= maxWait) {
        _onUpdate(QrPollStatus.expired, 0);
        return QrSessionOutcome.expired;
      }
      final remaining = (maxWait - elapsed).inSeconds.clamp(
        0,
        maxWait.inSeconds,
      );

      QrPollResult result;
      try {
        result = await _pollOnce();
      } catch (_) {
        // 单次轮询网络抖动不打断整个会话，按等待中处理继续下一次串行轮询。
        result = const QrPollResult(QrPollStatus.waiting);
      }
      if (_cancelled) {
        return QrSessionOutcome.cancelled;
      }

      _onUpdate(result.status, remaining);
      if (result.status == QrPollStatus.success) {
        return QrSessionOutcome.success;
      }
      if (result.status == QrPollStatus.expired) {
        return QrSessionOutcome.expired;
      }

      final ok = await _delayCancelable(interval);
      if (!ok || _cancelled) {
        return QrSessionOutcome.cancelled;
      }
    }
    return QrSessionOutcome.cancelled;
  }

  Future<bool> _delayCancelable(Duration d) async {
    if (_cancelled) {
      return false;
    }
    final completer = Completer<void>();
    _cancelCompleter = completer;
    final timer = Timer(d, () {
      if (!completer.isCompleted) completer.complete();
    });
    _timer = timer;
    await completer.future;
    if (identical(_timer, timer)) {
      _timer = null;
      _cancelCompleter = null;
    }
    return !_cancelled;
  }
}
