import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bili/bili_providers.dart';
import '../../data/bili/models/bili_models.dart';

class AuthState {
  const AuthState({required this.isInitializing, this.profile, this.notice});

  factory AuthState.initial() => const AuthState(isInitializing: true);

  final bool isInitializing;
  final UserProfile? profile;

  /// 非阻塞提示（例如启动预热失败但允许游客继续）。
  final String? notice;

  bool get isLoggedIn => profile != null;

  AuthState copyWith({
    bool? isInitializing,
    UserProfile? profile,
    String? notice,
    bool clearProfile = false,
    bool clearNotice = false,
  }) {
    return AuthState(
      isInitializing: isInitializing ?? this.isInitializing,
      profile: clearProfile ? null : (profile ?? this.profile),
      notice: clearNotice ? null : (notice ?? this.notice),
    );
  }
}

final authStateProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// 全局登录态控制器：启动恢复 Cookie → 预热设备指纹 → nav 校验登录态。
class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future<void>.microtask(_initialize);
    return AuthState.initial();
  }

  Future<void> _initialize() async {
    final repo = ref.read(authRepositoryProvider);
    var notice = '';

    try {
      await repo.ensureBuvid();
    } catch (_) {
      notice = '设备指纹预热失败（可正常浏览界面，搜索异常时请重试）';
    }

    UserProfile? profile;
    try {
      profile = await repo.getProfile();
    } catch (_) {
      // nav 请求失败不阻塞进入游客模式；本地 SESSDATA 保留，稍后重试可恢复。
    }

    if (!ref.mounted) return;
    state = AuthState(
      isInitializing: false,
      profile: profile,
      notice: notice.isEmpty ? null : notice,
    );
  }

  /// 扫码成功后刷新用户信息（并清理旧详情缓存，因为新身份权限不同）。
  Future<void> refreshAfterLogin() async {
    final repo = ref.read(authRepositoryProvider);
    ref.read(contentRepositoryProvider).clearCache();
    try {
      final profile = await repo.getProfile();
      if (!ref.mounted) return;
      state = AuthState(isInitializing: false, profile: profile);
    } catch (_) {
      // Cookie 已写入，nav 暂时失败时保持现有状态，首页后续可手动重进刷新。
    }
  }

  /// 本地登出：清空 Cookie 后重新补一份游客 buvid3，保证退出后立即可搜索。
  Future<void> logout() async {
    final repo = ref.read(authRepositoryProvider);
    await repo.logout();
    ref.read(contentRepositoryProvider).clearCache();
    try {
      await repo.ensureBuvid();
    } catch (_) {
      // 预热失败不阻塞登出状态更新。
    }
    if (!ref.mounted) return;
    state = const AuthState(isInitializing: false, profile: null);
  }
}
