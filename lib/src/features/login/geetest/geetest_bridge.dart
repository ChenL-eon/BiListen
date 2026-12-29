import 'dart:convert';

import '../../../data/bili/web_login_repository.dart';

enum GeetestBridgeStatus { success, cancelled, error }

/// 极验滑块桥的归一化结果（Android WebView channel 与 Windows 回环 HTTP 共用）。
class GeetestBridgeResult {
  const GeetestBridgeResult._({
    required this.status,
    this.ticket,
    this.message,
  });

  const GeetestBridgeResult.success(GeetestTicket ticket)
    : this._(status: GeetestBridgeStatus.success, ticket: ticket);

  const GeetestBridgeResult.cancelled()
    : this._(status: GeetestBridgeStatus.cancelled);

  const GeetestBridgeResult.error(String message)
    : this._(status: GeetestBridgeStatus.error, message: message);

  final GeetestBridgeStatus status;
  final GeetestTicket? ticket;
  final String? message;

  bool get isSuccess => status == GeetestBridgeStatus.success && ticket != null;
}

/// 解析 HTML JS 桥回传的 JSON 字符串（未知类型/坏 JSON 一律归为 error，绝不抛未捕获异常）。
GeetestBridgeResult parseGeetestBridgePayload(String raw) {
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    return const GeetestBridgeResult.error('安全验证回传数据格式异常，请重试');
  }
  if (decoded is! Map) {
    return const GeetestBridgeResult.error('安全验证回传数据异常，请重试');
  }
  final type = decoded['type'] as String? ?? '';
  switch (type) {
    case 'success':
      final validate = decoded['validate'] as String? ?? '';
      final seccode = decoded['seccode'] as String? ?? '';
      if (validate.isEmpty || seccode.isEmpty) {
        return const GeetestBridgeResult.error('滑块验证结果为空，请重新验证');
      }
      return GeetestBridgeResult.success(
        GeetestTicket(validate: validate, seccode: seccode),
      );
    case 'cancel':
      return const GeetestBridgeResult.cancelled();
    case 'error':
      return const GeetestBridgeResult.error('滑块验证组件异常，请重试或改用扫码登录');
    default:
      return const GeetestBridgeResult.error('未知的安全验证状态，请重试');
  }
}
