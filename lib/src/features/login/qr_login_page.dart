import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../data/bili/models/bili_models.dart';
import '../../widgets/aurora_backdrop.dart';
import 'qr_login_controller.dart';

/// 扫码登录页（阶段 6 视觉升级；仅扫码登录，不添加账密/短信/极验登录）。
///
/// 保留阶段 2 已验收的孤儿 Timer 保护：所有退出路径（取消按钮、AppBar 返回、
/// 系统返回键/手势、登录成功）统一走 [_closePage]，先取消扫码轮询再 pop。
class QrLoginPage extends ConsumerStatefulWidget {
  const QrLoginPage({super.key});

  @override
  ConsumerState<QrLoginPage> createState() => _QrLoginPageState();
}

class _QrLoginPageState extends ConsumerState<QrLoginPage> {
  bool _allowPop = false;
  bool _closing = false;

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
        backgroundColor: AppTokens.canvasBg,
        appBar: AppBar(
          backgroundColor: AppTokens.transparent,
          title: const Text(
            '扫码登录',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            tooltip: '返回',
            onPressed: () => _closePage(),
          ),
        ),
        body: AuroraBackdrop(
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTokens.cardWhite,
                      borderRadius: BorderRadius.circular(AppTokens.radiusXl),
                      border: Border.all(color: AppTokens.hairline),
                      boxShadow: AppTokens.cardShadow,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppTokens.emeraldSoft,
                          ),
                          child: const Icon(
                            Icons.qr_code_scanner_rounded,
                            size: 24,
                            color: AppTokens.emerald,
                          ),
                        ),
                        const SizedBox(height: AppTokens.spaceSm),
                        const Text(
                          '连接哔哩哔哩账号',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppTokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: AppTokens.spaceXs),
                        const Text(
                          '解锁更高音质并同步账号信息。Cookie 仅加密存于本机，游客也可正常使用本地收藏与历史。',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: AppTokens.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppTokens.spaceMd),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTokens.cardWhite,
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusLg,
                            ),
                            border: Border.all(
                              color: AppTokens.emeraldSoftAlt,
                              width: 1.5,
                            ),
                          ),
                          child: SizedBox(
                            width: 216,
                            height: 216,
                            child: _buildQrArea(state),
                          ),
                        ),
                        const SizedBox(height: AppTokens.spaceMd),
                        if (!state.isPreparing) ...[
                          Text(
                            state.message,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: AppTokens.emeraldDeep,
                            ),
                          ),
                          if (state.status != QrPollStatus.expired &&
                              state.status != QrPollStatus.success) ...[
                            const SizedBox(height: AppTokens.spaceXs),
                            Text(
                              '剩余有效期约 ${state.remainingSeconds}s',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTokens.textMuted,
                              ),
                            ),
                          ],
                        ] else
                          const Padding(
                            padding: EdgeInsets.only(top: AppTokens.spaceSm),
                            child: Text(
                              '正在生成二维码…',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppTokens.textSecondary,
                              ),
                            ),
                          ),
                        const SizedBox(height: AppTokens.spaceSm + 4),
                        Wrap(
                          spacing: AppTokens.spaceSm,
                          alignment: WrapAlignment.center,
                          children: [
                            FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTokens.emeraldSoft,
                                foregroundColor: AppTokens.emeraldDeep,
                              ),
                              onPressed: state.isPreparing
                                  ? null
                                  : () => ref
                                        .read(qrLoginProvider.notifier)
                                        .start(),
                              icon: const Icon(Icons.refresh_rounded, size: 18),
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
        ),
      ),
    );
  }

  Widget _buildQrArea(QrLoginState state) {
    final qrData = state.qrData;
    if (state.isPreparing || qrData == null || qrData.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        QrImageView(
          data: qrData,
          size: 216,
          backgroundColor: AppTokens.cardWhite,
        ),
        if (state.status == QrPollStatus.expired)
          Positioned.fill(
            child: ColoredBox(
              color: AppTokens.cardWhite.withValues(alpha: 0.92),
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
