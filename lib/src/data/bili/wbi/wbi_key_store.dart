import '../models/bili_models.dart';

/// WBI 密钥缓存（内存缓存 12h，并发共享同一次拉取 Future，防并发打爆 nav）。
class WbiKeyStore {
  WbiKeyStore(
    this._fetchKeys, {
    this.ttl = const Duration(hours: 12),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Future<WbiKeys> Function() _fetchKeys;
  final Duration ttl;
  final DateTime Function() _clock;

  WbiKeys? _cached;
  DateTime? _expiresAt;
  Future<WbiKeys>? _inFlight;

  /// 主动失效（接口返回 -403/-352 时调用）。
  void invalidate() {
    _expiresAt = null;
  }

  /// 用其他接口（如启动时的 nav 登录态查询）已拿到的 key 直接填充缓存，避免重复请求 nav。
  void seed(WbiKeys keys, {DateTime? now}) {
    _cached = keys;
    _expiresAt = (now ?? _clock()).add(ttl);
  }

  Future<WbiKeys> getKeys({bool forceRefresh = false}) {
    if (forceRefresh) invalidate();
    final now = _clock();
    final cached = _cached;
    final exp = _expiresAt;
    if (cached != null && exp != null && now.isBefore(exp)) {
      return Future.value(cached);
    }
    // 并发互斥：多个请求同时需要 key 时共享同一个 Future。
    final inflight = _inFlight;
    if (inflight != null) return inflight;

    final fut = _fetchKeys()
        .then((keys) {
          seed(keys);
          return keys;
        })
        .whenComplete(() {
          _inFlight = null;
        });
    _inFlight = fut;
    return fut;
  }
}
