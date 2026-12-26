import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../data/bili/models/bili_models.dart';
import 'qr_login_controller.dart';

/// 阶段 2 扫码登录页（功能验收用骨架界面，正式视觉待阶段 6 按 Figma 实现）。
class QrLoginPage extends ConsumerStatefulWidget {
  const QrLoginPage({super.key});

  @override
  ConsumerState<QrLoginPage> createState() => _QrLoginPageState();
}

class _QrLoginPageState extends ConsumerState<QrLoginPage> {
  bool _allowPop = false;
  bool _closing = false;

  /// 所有退出路径（取消按钮、AppBar 返回、系统返回键/手势、登录成功）统一走这里：
  /// 先同步取消扫码轮询，再放行路由 pop，保证关页后绝无孤儿 Timer。
  void _closePage([Object? result]) {
    if (_closing) return;
    _closing = true;
    ref.read(qrLoginProvider.notifier).cancelSession();
    if (!mounted) return;
    setState(() => _allowPop = true);
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(qrLoginProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    ref.listen<QrLoginState>(qrLoginProvider, (previous, next) {
      if (next.loginCompleted && !(previous?.loginCompleted ?? false)) {
        _closePage(true);
      }
    });

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _closePage();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('扫码登录'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: '返回',
            onPressed: () => _closePage(),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppTokens.spaceLg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '登录你的哔哩哔哩账号，用于同步登录态与解锁更高音质。Cookie 仅加密保存在本机。',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppTokens.spaceLg),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppTokens.spaceLg),
                        child: SizedBox(
                          width: 220,
                          height: 220,
                          child: _buildQrArea(state, scheme),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppTokens.spaceMd),
                    if (!state.isPreparing) ...[
                      Text(
                        state.message,
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      if (state.status != QrPollStatus.expired &&
                          state.status != QrPollStatus.success) ...[
                        const SizedBox(height: AppTokens.spaceXs),
                        Text(
                          '剩余有效期约 ${state.remainingSeconds}s',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.outline,
                          ),
                        ),
                      ],
                    ] else
                      const Padding(
                        padding: EdgeInsets.only(top: AppTokens.spaceSm),
                        child: Text('正在生成二维码…'),
                      ),
                    const SizedBox(height: AppTokens.spaceLg),
                    Wrap(
                      spacing: AppTokens.spaceSm,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: state.isPreparing
                              ? null
                              : () =>
                                    ref.read(qrLoginProvider.notifier).start(),
                          icon: const Icon(Icons.refresh),
                          label: const Text('刷新二维码'),
                        ),
                        TextButton(
                          onPressed: () => _closePage(),
                          child: const Text('取消'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQrArea(QrLoginState state, ColorScheme scheme) {
    final qrData = state.qrData;
    if (state.isPreparing || qrData == null || qrData.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        QrImageView(data: qrData, size: 220, backgroundColor: scheme.surface),
        if (state.status == QrPollStatus.expired)
          Positioned.fill(
            child: ColoredBox(
              color: scheme.surface.withValues(alpha: 0.9),
              child: Center(
                child: FilledButton.tonal(
                  onPressed: () => ref.read(qrLoginProvider.notifier).start(),
                  child: const Text('二维码已过期\n点击刷新'),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
