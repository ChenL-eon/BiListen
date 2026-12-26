import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bili/auth_repository.dart';
import '../../data/bili/bili_providers.dart';
import '../../data/bili/models/bili_models.dart';
import 'auth_controller.dart';

class QrLoginState {
  const QrLoginState({
    required this.isPreparing,
    required this.status,
    required this.remainingSeconds,
    this.qrData,
    this.message = '',
    this.loginCompleted = false,
  });

  factory QrLoginState.initial() => const QrLoginState(
    isPreparing: true,
    status: QrPollStatus.waiting,
    remainingSeconds: 180,
  );

  final bool isPreparing;
  final QrPollStatus status;
  final int remainingSeconds;

  /// 二维码内容字符串（传给 `QrImageView(data: ...)`）。
  final String? qrData;
  final String message;

  /// 登录成功标志（UI 监听后置为 true 触发自动返回上一页）。
  final bool loginCompleted;

  QrLoginState copyWith({
    bool? isPreparing,
    QrPollStatus? status,
    int? remainingSeconds,
    String? qrData,
    String? message,
    bool? loginCompleted,
  }) {
    return QrLoginState(
      isPreparing: isPreparing ?? this.isPreparing,
      status: status ?? this.status,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      qrData: qrData ?? this.qrData,
      message: message ?? this.message,
      loginCompleted: loginCompleted ?? this.loginCompleted,
    );
  }
}

/// 扫码登录页专用 provider：`autoDispose` + 页面显式取消双保险，确保页面关闭后零孤儿 Timer。
final qrLoginProvider =
    NotifierProvider.autoDispose<QrLoginController, QrLoginState>(
      QrLoginController.new,
    );

class QrLoginController extends Notifier<QrLoginState> {
  QrLoginSession? _session;

  /// 会话代数：每次 start/cancel 自增，防止「快速连点刷新」时旧 generateQr 慢返回覆盖新会话。
  int _generation = 0;

  @override
  QrLoginState build() {
    // onCancel：页面不再监听本 provider 时立即停轮询（不等 autoDispose 帧调度）。
    // onDispose：provider 销毁时兜底取消。
    // 注意：这两个回调里只操作 _session / _generation，绝不修改 state，避免销毁期 setState。
    ref.onCancel(cancelSession);
    ref.onDispose(cancelSession);
    Future<void>.microtask(() {
      if (ref.mounted) start();
    });
    return QrLoginState.initial();
  }

  /// 立即停止当前扫码轮询（页面离开、刷新二维码、手动取消时调用）。
  void cancelSession() {
    _generation++;
    _session?.cancel();
    _session = null;
  }

  /// 生成新二维码并开始串行轮询（先取消旧会话，并用代数令牌丢弃过期的慢响应）。
  Future<void> start() async {
    cancelSession();
    final token = _generation;

    state = QrLoginState.initial();
    final repo = ref.read(authRepositoryProvider);
    try {
      final qr = await repo.generateQr();
      if (!ref.mounted || token != _generation) return;
      state = QrLoginState(
        isPreparing: false,
        status: QrPollStatus.waiting,
        remainingSeconds: 180,
        qrData: qr.url,
        message: '请使用哔哩哔哩 App 扫码',
      );

      final session = QrLoginSession(() => repo.pollQrOnce(qr.qrcodeKey), (
        st,
        remaining,
      ) {
        if (!ref.mounted || token != _generation) return;
        final text = switch (st) {
          QrPollStatus.waiting => '等待扫码',
          QrPollStatus.scanning => '已扫码，请在手机上确认',
          QrPollStatus.expired => '二维码已过期，请点击刷新',
          QrPollStatus.success => '登录成功',
        };
        state = state.copyWith(
          status: st,
          remainingSeconds: remaining,
          message: text,
        );
      });
      _session = session;
      final outcome = await session.run();
      if (!ref.mounted || token != _generation) return;
      if (outcome == QrSessionOutcome.success) {
        await ref.read(authStateProvider.notifier).refreshAfterLogin();
        if (!ref.mounted || token != _generation) return;
        state = state.copyWith(loginCompleted: true);
      }
    } catch (e) {
      if (!ref.mounted || token != _generation) return;
      state = state.copyWith(
        isPreparing: false,
        status: QrPollStatus.expired,
        qrData: null,
        message: '获取二维码失败，请点击刷新重试',
      );
    }
  }
}
