import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../data/bili/models/bili_models.dart';
import '../../widgets/aurora_backdrop.dart';
import 'geetest/windows_loopback_geetest.dart';
import 'password_login_panel.dart';
import 'qr_login_controller.dart';
import 'sms_login_panel.dart';

/// 统一登录页（阶段 6 极光翡翠绿视觉 + 阶段 9D 账密/短信扩展）：
/// - **扫码登录始终是默认主入口**（Tab 0），账号密码与短信验证码通过分段按钮切换；
/// - 保留类名 `QrLoginPage` 与 `const QrLoginPage({super.key})` 以兼容所有既有调用点与测试；
/// - 全页底部只保留**唯一一个** `TextButton`「取消」（各面板内次要按钮统一用 OutlinedButton / tonal 且不用「取消」文案）；
/// - 孤儿资源双保险：所有退出路径（取消、AppBar 返回、系统返回手势、登录成功）统一走 [_closePage]，
///   先取消扫码轮询与 Windows 本地回环滑块服务再 pop。
class QrLoginPage extends ConsumerStatefulWidget {
  const QrLoginPage({super.key});

  @override
  ConsumerState<QrLoginPage> createState() => _QrLoginPageState();
}

class _QrLoginPageState extends ConsumerState<QrLoginPage> {
  bool _allowPop = false;
  bool _closing = false;
  int _tabIndex = 0;

  /// 懒挂载标记：未访问过的密码/短信 Tab 不放进树，避免默认扫码登录时产生额外 GET 请求。
  final Set<int> _visitedTabs = <int>{0};

  void _switchTab(int index) {
    if (index == _tabIndex) return;
    setState(() {
      _tabIndex = index;
      _visitedTabs.add(index);
    });
  }

  void _closePage([Object? result]) {
    if (_closing) return;
    _closing = true;
    ref.read(qrLoginProvider.notifier).cancelSession();
    ref.read(windowsGeetestServiceProvider).cancelActive();
    if (!mounted) return;
    setState(() => _allowPop = true);
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final qrState = ref.watch(qrLoginProvider);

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
            '登录 BiListen',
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
                          child: Icon(
                            switch (_tabIndex) {
                              1 => Icons.lock_person_rounded,
                              2 => Icons.sms_outlined,
                              _ => Icons.qr_code_scanner_rounded,
                            },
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
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: AppTokens.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppTokens.spaceMd),
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<int>(
                            key: const ValueKey('login_mode_segmented'),
                            showSelectedIcon: false,
                            style: ButtonStyle(
                              visualDensity: VisualDensity.compact,
                              backgroundColor: WidgetStateProperty.resolveWith((
                                states,
                              ) {
                                if (states.contains(WidgetState.selected)) {
                                  return AppTokens.emeraldSoft;
                                }
                                return AppTokens.cardWhite;
                              }),
                              foregroundColor: WidgetStateProperty.resolveWith((
                                states,
                              ) {
                                if (states.contains(WidgetState.selected)) {
                                  return AppTokens.emeraldDeep;
                                }
                                return AppTokens.textSecondary;
                              }),
                              side: WidgetStateProperty.resolveWith((states) {
                                return BorderSide(
                                  color: states.contains(WidgetState.selected)
                                      ? AppTokens.emeraldSoftAlt
                                      : AppTokens.hairline,
                                );
                              }),
                              textStyle: const WidgetStatePropertyAll(
                                TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              padding: const WidgetStatePropertyAll(
                                EdgeInsets.symmetric(horizontal: 10),
                              ),
                            ),
                            segments: const [
                              ButtonSegment<int>(value: 0, label: Text('扫码登录')),
                              ButtonSegment<int>(value: 1, label: Text('账号密码')),
                              ButtonSegment<int>(
                                value: 2,
                                label: Text('短信验证码'),
                              ),
                            ],
                            selected: {_tabIndex},
                            onSelectionChanged: (selection) {
                              if (selection.isNotEmpty) {
                                _switchTab(selection.first);
                              }
                            },
                          ),
                        ),
                        const SizedBox(height: AppTokens.spaceMd),
                        IndexedStack(
                          index: _tabIndex,
                          children: [
                            _buildQrTab(qrState),
                            _visitedTabs.contains(1)
                                ? PasswordLoginPanel(
                                    onSwitchToQr: () => _switchTab(0),
                                    onLoginSuccess: () => _closePage(true),
                                  )
                                : const SizedBox.shrink(),
                            _visitedTabs.contains(2)
                                ? SmsLoginPanel(
                                    onSwitchToQr: () => _switchTab(0),
                                    onLoginSuccess: () => _closePage(true),
                                  )
                                : const SizedBox.shrink(),
                          ],
                        ),
                        const SizedBox(height: AppTokens.spaceSm),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppTokens.spaceMd,
                          children: [
                            if (_tabIndex == 0)
                              FilledButton.tonalIcon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppTokens.emeraldSoft,
                                  foregroundColor: AppTokens.emeraldDeep,
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: qrState.isPreparing
                                    ? null
                                    : () => ref
                                          .read(qrLoginProvider.notifier)
                                          .start(),
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 18,
                                ),
                                label: const Text('刷新二维码'),
                              ),
                            TextButton(
                              key: const ValueKey('login_page_cancel_button'),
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

  Widget _buildQrTab(QrLoginState state) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppTokens.cardWhite,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(color: AppTokens.emeraldSoftAlt, width: 1.5),
          ),
          child: SizedBox(width: 184, height: 184, child: _buildQrArea(state)),
        ),
        const SizedBox(height: AppTokens.spaceSm),
        if (!state.isPreparing) ...[
          Text(
            state.message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppTokens.emeraldDeep,
            ),
          ),
          if (state.status != QrPollStatus.expired &&
              state.status != QrPollStatus.success)
            Text(
              '剩余有效期约 ${state.remainingSeconds}s',
              style: const TextStyle(fontSize: 12, color: AppTokens.textMuted),
            ),
        ] else
          const Padding(
            padding: EdgeInsets.only(top: AppTokens.spaceXs),
            child: Text(
              '正在生成二维码…',
              style: TextStyle(fontSize: 14, color: AppTokens.textSecondary),
            ),
          ),
      ],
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
          size: 184,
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
