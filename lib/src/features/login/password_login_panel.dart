import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../data/bili/bili_providers.dart';
import '../../core/error/bili_exception.dart';
import '../../data/bili/web_login_repository.dart';
import 'auth_controller.dart';
import 'geetest/geetest_bridge.dart';
import 'geetest_launcher.dart';
import 'login_common_widgets.dart';

/// 账号密码登录面板（阶段 9D）：
/// - 每次点击登录都现取 `captcha` 并拉起极验滑块，滑块成功后再由仓库现取 `web/key` 加密提交；
/// - 密码提交发起后立即清空输入框，明文只在局部变量与 RSA 函数参数内存中短暂存在；
/// - 退出面板/重试使用代数令牌 `_gen` 丢弃过期慢响应，无 Timer 无后台轮询。
class PasswordLoginPanel extends ConsumerStatefulWidget {
  const PasswordLoginPanel({
    required this.onSwitchToQr,
    required this.onLoginSuccess,
    super.key,
  });

  final VoidCallback onSwitchToQr;
  final VoidCallback onLoginSuccess;

  @override
  ConsumerState<PasswordLoginPanel> createState() => _PasswordLoginPanelState();
}

class _PasswordLoginPanelState extends ConsumerState<PasswordLoginPanel> {
  final TextEditingController _usernameCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();

  bool _obscure = true;
  bool _busy = false;
  String? _errorText;
  WebLoginOutcome? _riskOutcome;
  int _gen = 0;

  @override
  void dispose() {
    _gen++;
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final username = _usernameCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _errorText = '请输入账号和密码');
      return;
    }

    // 密码即从输入框清除，不在界面内驻留。
    _passwordCtrl.clear();
    final gen = ++_gen;
    setState(() {
      _busy = true;
      _errorText = null;
      _riskOutcome = null;
    });

    try {
      final repo = ref.read(webLoginRepositoryProvider);
      final challenge = await repo.fetchCaptcha();
      if (!mounted || gen != _gen) return;

      final bridge = await launchGeetest(context, ref, challenge);
      if (!mounted || gen != _gen) return;

      if (bridge.status == GeetestBridgeStatus.cancelled) {
        setState(() => _busy = false);
        return;
      }
      if (!bridge.isSuccess || bridge.ticket == null) {
        setState(() {
          _busy = false;
          _errorText = bridge.message ?? '滑块验证未完成，请重试';
        });
        return;
      }

      final outcome = await repo.loginWithPassword(
        username: username,
        password: password,
        challenge: challenge,
        ticket: bridge.ticket!,
      );
      if (!mounted || gen != _gen) return;

      if (outcome.isSuccess) {
        await ref.read(authStateProvider.notifier).refreshAfterLogin();
        if (!mounted || gen != _gen) return;
        widget.onLoginSuccess();
        return;
      }

      setState(() {
        _busy = false;
        _riskOutcome = outcome;
      });
    } on UnsupportedCaptchaException catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _busy = false;
        _errorText = e.message;
      });
    } on BiliApiException catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _busy = false;
        _errorText = e.message;
      });
    } catch (_) {
      // 绝不输出原始异常 toString（防止底层网络异常携带表单参数）。
      if (!mounted || gen != _gen) return;
      setState(() {
        _busy = false;
        _errorText = '登录请求失败，请检查网络后重试或使用扫码登录';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('password_username_field'),
          controller: _usernameCtrl,
          enabled: !_busy,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: '手机号或邮箱',
            hintText: '请输入 B 站绑定手机号或邮箱',
            prefixIcon: const Icon(Icons.person_outline_rounded, size: 20),
            filled: true,
            fillColor: AppTokens.surfaceMuted,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              borderSide: BorderSide.none,
            ),
          ),
          onChanged: (_) {
            if (_errorText != null) setState(() => _errorText = null);
          },
        ),
        const SizedBox(height: AppTokens.spaceMd),
        TextField(
          key: const ValueKey('password_secret_field'),
          controller: _passwordCtrl,
          enabled: !_busy,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: '密码',
            hintText: '输入登录密码（不保存到本机）',
            prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
            suffixIcon: IconButton(
              tooltip: _obscure ? '显示密码' : '隐藏密码',
              icon: Icon(
                _obscure
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
            filled: true,
            fillColor: AppTokens.surfaceMuted,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              borderSide: BorderSide.none,
            ),
          ),
          onChanged: (_) {
            if (_errorText != null) setState(() => _errorText = null);
          },
          onSubmitted: (_) {
            if (!_busy) unawaited(_submit());
          },
        ),
        const SizedBox(height: AppTokens.spaceSm),
        const Text(
          '点击登录后将先完成官方极验滑块验证；密码与登录凭证仅加密传输并保存在安全 Cookie 存储中。',
          style: TextStyle(
            fontSize: 11.5,
            height: 1.45,
            color: AppTokens.textMuted,
          ),
        ),
        if (_errorText != null) LoginErrorBanner(message: _errorText!),
        if (_riskOutcome != null)
          LoginRiskNoticeCard(
            outcome: _riskOutcome!,
            onUseQrLogin: () {
              setState(() => _riskOutcome = null);
              widget.onSwitchToQr();
            },
          ),
        const SizedBox(height: AppTokens.spaceMd),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: FilledButton(
            key: const ValueKey('password_submit_button'),
            style: FilledButton.styleFrom(
              backgroundColor: AppTokens.emerald,
              foregroundColor: AppTokens.cardWhite,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTokens.radiusPill),
              ),
            ),
            onPressed: _busy ? null : () => unawaited(_submit()),
            child: Text(
              _busy ? '验证登录中…' : '登录',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
