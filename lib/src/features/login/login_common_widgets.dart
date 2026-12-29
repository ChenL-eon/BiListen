import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../data/bili/web_login_repository.dart';
import 'geetest_launcher.dart';

/// 登录表单底部统一的错误/风险提示区配色组件。
class LoginErrorBanner extends StatelessWidget {
  const LoginErrorBanner({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('login_error_banner'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: AppTokens.spaceSm),
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceMd,
        vertical: AppTokens.spaceSm,
      ),
      decoration: BoxDecoration(
        color: AppTokens.coralRedSoft,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: AppTokens.coralRed,
          ),
          const SizedBox(width: AppTokens.spaceSm),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppTokens.coralRed,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// `code=0 status=2` 风控二次验证提示卡：
/// - 明确提示未登录成功，建议改用扫码/短信；
/// - 绝不自动请求或打开 `data.url`；只有用户主动点按钮时才打开/复制，且 URL 必须是经白名单校验的官方 https 链接。
class LoginRiskNoticeCard extends ConsumerWidget {
  const LoginRiskNoticeCard({
    required this.outcome,
    required this.onUseQrLogin,
    super.key,
  });

  final WebLoginOutcome outcome;
  final VoidCallback onUseQrLogin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final safeUrl = outcome.safeVerifyUrl;
    return Container(
      key: const ValueKey('login_risk_notice_card'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: AppTokens.spaceMd),
      padding: const EdgeInsets.all(AppTokens.spaceMd),
      decoration: BoxDecoration(
        color: AppTokens.emeraldSoft,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.emeraldSoftAlt),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            outcome.riskMessage ?? '本次登录需要额外安全验证',
            style: const TextStyle(
              fontSize: 13,
              height: 1.45,
              color: AppTokens.emeraldDeep,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppTokens.spaceSm),
          const Text(
            '当前尚未登录成功。推荐直接使用扫码登录；如希望验证当前环境，可使用下方官方安全链接。',
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: AppTokens.textSecondary,
            ),
          ),
          const SizedBox(height: AppTokens.spaceSm),
          Wrap(
            spacing: AppTokens.spaceSm,
            runSpacing: AppTokens.spaceSm,
            children: [
              FilledButton.tonal(
                onPressed: onUseQrLogin,
                child: const Text('改用扫码登录'),
              ),
              if (safeUrl != null)
                OutlinedButton(
                  onPressed: () async {
                    if (Platform.isWindows ||
                        Platform.isLinux ||
                        Platform.isMacOS) {
                      try {
                        await ref.read(loginExternalUrlOpenerProvider)(safeUrl);
                      } catch (_) {
                        // 打开失败时下方复制按钮仍可用，不弹原始异常堆栈。
                      }
                    } else {
                      await Clipboard.setData(ClipboardData(text: safeUrl));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('官方验证链接已复制，请粘贴到系统浏览器打开')),
                      );
                    }
                  },
                  child: Text(
                    Platform.isWindows || Platform.isLinux || Platform.isMacOS
                        ? '打开官方验证页'
                        : '复制官方验证链接',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
