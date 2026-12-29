import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/bili_constants.dart';
import '../../core/error/bili_exception.dart';
import '../../core/theme/tokens.dart';
import '../../data/bili/bili_providers.dart';
import '../../data/bili/web_login_repository.dart';
import 'auth_controller.dart';
import 'geetest/geetest_bridge.dart';
import 'geetest_launcher.dart';
import 'login_common_widgets.dart';

/// 短信验证码登录面板（阶段 9D）：
/// - 发短信前现取 `captcha` 并滑块，成功后保存 `captcha_key` 于内存并开启 60s 重发倒计时；
/// - 倒计时 Timer 在归零、重新发送、`dispose` 时均显式 cancel，零孤儿 Timer；
/// - `captcha_key` 绑定发送时的 `cid + tel`，手机号或国家码变更后需重新获取验证码；
/// - 提交登录时验证码立即从输入框清空，成功 Cookie 自动进入 `CookieJar` 加密持久化。
class SmsLoginPanel extends ConsumerStatefulWidget {
  const SmsLoginPanel({
    required this.onSwitchToQr,
    required this.onLoginSuccess,
    super.key,
  });

  final VoidCallback onSwitchToQr;
  final VoidCallback onLoginSuccess;

  @override
  ConsumerState<SmsLoginPanel> createState() => _SmsLoginPanelState();
}

class _SmsLoginPanelState extends ConsumerState<SmsLoginPanel> {
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _codeCtrl = TextEditingController();

  List<SmsCountry> _countries = const [SmsCountry.chinaMainland];
  SmsCountry _selectedCountry = SmsCountry.chinaMainland;

  String? _captchaKey;
  String _sentCid = '';
  String _sentPhone = '';

  Timer? _cooldownTimer;
  int _secondsLeft = 0;

  bool _sendingCode = false;
  bool _submittingLogin = false;
  String? _errorText;
  String? _infoText;
  WebLoginOutcome? _riskOutcome;
  int _gen = 0;

  bool get _busy => _sendingCode || _submittingLogin;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCountries());
  }

  Future<void> _loadCountries() async {
    final list = await ref.read(webLoginRepositoryProvider).fetchCountries();
    if (!mounted) return;
    setState(() {
      _countries = list.isEmpty ? const [SmsCountry.chinaMainland] : list;
      if (!_countries.contains(_selectedCountry)) {
        _selectedCountry = SmsCountry.chinaMainland;
      }
    });
  }

  @override
  void dispose() {
    _gen++;
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    _secondsLeft = BiliConstants.smsResendCooldownSeconds;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        timer.cancel();
        if (identical(_cooldownTimer, timer)) {
          _cooldownTimer = null;
        }
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft -= 1);
      }
    });
  }

  Future<void> _sendCode() async {
    if (_busy || _secondsLeft > 0) return;
    final phone = _phoneCtrl.text.trim();
    if (phone.isEmpty) {
      setState(() => _errorText = '请输入手机号后再获取验证码');
      return;
    }

    final gen = ++_gen;
    setState(() {
      _sendingCode = true;
      _errorText = null;
      _infoText = null;
      _riskOutcome = null;
    });

    try {
      final repo = ref.read(webLoginRepositoryProvider);
      final challenge = await repo.fetchCaptcha();
      if (!mounted || gen != _gen) return;

      final bridge = await launchGeetest(context, ref, challenge);
      if (!mounted || gen != _gen) return;

      if (bridge.status == GeetestBridgeStatus.cancelled) {
        setState(() => _sendingCode = false);
        return;
      }
      if (!bridge.isSuccess || bridge.ticket == null) {
        setState(() {
          _sendingCode = false;
          _errorText = bridge.message ?? '滑块验证未完成，请重试';
        });
        return;
      }

      final captchaKey = await repo.sendSmsCode(
        country: _selectedCountry,
        phone: phone,
        challenge: challenge,
        ticket: bridge.ticket!,
      );
      if (!mounted || gen != _gen) return;

      setState(() {
        _sendingCode = false;
        _captchaKey = captchaKey;
        _sentCid = _selectedCountry.id;
        _sentPhone = phone;
        _infoText = '验证码已发送，请在 5 分钟内填写完成登录';
      });
      _startCooldown();
    } on UnsupportedCaptchaException catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _sendingCode = false;
        _errorText = e.message;
      });
    } on BiliApiException catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _sendingCode = false;
        _errorText = e.message;
        // 服务端提示 CD 内重复发送（1003）时同步开启倒计时，防止继续连点。
        if (e.code == 1003 && _secondsLeft == 0) {
          _startCooldown();
        }
      });
    } catch (_) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _sendingCode = false;
        _errorText = '发送验证码失败，请检查网络后重试或使用扫码登录';
      });
    }
  }

  Future<void> _submitLogin() async {
    if (_busy) return;
    final phone = _phoneCtrl.text.trim();
    final code = _codeCtrl.text.trim();
    final captchaKey = _captchaKey;
    if (phone.isEmpty || code.isEmpty) {
      setState(() => _errorText = '请输入手机号和短信验证码');
      return;
    }
    if (captchaKey == null ||
        _sentCid != _selectedCountry.id ||
        _sentPhone != phone) {
      setState(() => _errorText = '手机号或国家/地区已变更，请重新获取短信验证码');
      return;
    }

    // 验证码即取即清，不在输入框内驻留。
    _codeCtrl.clear();
    final gen = ++_gen;
    setState(() {
      _submittingLogin = true;
      _errorText = null;
      _infoText = null;
      _riskOutcome = null;
    });

    try {
      final outcome = await ref
          .read(webLoginRepositoryProvider)
          .loginWithSms(
            country: _selectedCountry,
            phone: phone,
            code: code,
            captchaKey: captchaKey,
          );
      if (!mounted || gen != _gen) return;

      if (outcome.isSuccess) {
        await ref.read(authStateProvider.notifier).refreshAfterLogin();
        if (!mounted || gen != _gen) return;
        widget.onLoginSuccess();
        return;
      }

      setState(() {
        _submittingLogin = false;
        _riskOutcome = outcome;
      });
    } on BiliApiException catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _submittingLogin = false;
        _errorText = e.message;
      });
    } catch (_) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _submittingLogin = false;
        _errorText = '短信登录请求失败，请稍后重试或使用扫码登录';
      });
    }
  }

  String get _sendButtonLabel {
    if (_sendingCode) return '发送中…';
    if (_secondsLeft > 0) return '${_secondsLeft}s 后重发';
    return '获取验证码';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 152,
              child: DropdownButtonFormField<SmsCountry>(
                key: const ValueKey('sms_country_dropdown'),
                initialValue: _countries.contains(_selectedCountry)
                    ? _selectedCountry
                    : SmsCountry.chinaMainland,
                isExpanded: true,
                items: [
                  for (final c in _countries)
                    DropdownMenuItem<SmsCountry>(
                      value: c,
                      child: Text(
                        c.displayLabel,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                ],
                decoration: InputDecoration(
                  labelText: '国家/地区',
                  filled: true,
                  fillColor: AppTokens.surfaceMuted,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.spaceSm,
                    vertical: AppTokens.spaceSm,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: _busy
                    ? null
                    : (val) {
                        if (val == null) return;
                        setState(() {
                          _selectedCountry = val;
                          if (_errorText != null) _errorText = null;
                        });
                      },
              ),
            ),
            const SizedBox(width: AppTokens.spaceSm),
            Expanded(
              child: TextField(
                key: const ValueKey('sms_phone_field'),
                controller: _phoneCtrl,
                enabled: !_busy,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: '手机号',
                  hintText: '绑定手机号',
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
            ),
          ],
        ),
        const SizedBox(height: AppTokens.spaceMd),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('sms_code_field'),
                controller: _codeCtrl,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: InputDecoration(
                  labelText: '短信验证码',
                  counterText: '',
                  hintText: '6 位验证码',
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
                  if (!_busy) unawaited(_submitLogin());
                },
              ),
            ),
            const SizedBox(width: AppTokens.spaceSm),
            SizedBox(
              width: 118,
              height: 56,
              child: FilledButton.tonal(
                key: const ValueKey('sms_send_code_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTokens.emeraldSoft,
                  foregroundColor: AppTokens.emeraldDeep,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                  ),
                ),
                onPressed: (_busy || _secondsLeft > 0)
                    ? null
                    : () => unawaited(_sendCode()),
                child: Text(
                  _sendButtonLabel,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.spaceSm),
        const Text(
          '60 秒内限发一次；验证码仅用于本次登录，不写入本地存储。',
          style: TextStyle(
            fontSize: 11.5,
            height: 1.45,
            color: AppTokens.textMuted,
          ),
        ),
        if (_infoText != null)
          Padding(
            padding: const EdgeInsets.only(top: AppTokens.spaceSm),
            child: Text(
              _infoText!,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTokens.emeraldDeep,
                fontWeight: FontWeight.w600,
              ),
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
            key: const ValueKey('sms_submit_button'),
            style: FilledButton.styleFrom(
              backgroundColor: AppTokens.emerald,
              foregroundColor: AppTokens.cardWhite,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTokens.radiusPill),
              ),
            ),
            onPressed: _busy ? null : () => unawaited(_submitLogin()),
            child: Text(
              _submittingLogin ? '登录中…' : '短信登录',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
