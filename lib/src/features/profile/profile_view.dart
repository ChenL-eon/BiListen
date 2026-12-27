import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/format_utils.dart';
import '../../data/library/library_models.dart';
import '../../player/playback_providers.dart';
import '../../widgets/aurora_backdrop.dart';
import '../../widgets/bili_cover_image.dart';
import '../../widgets/vinyl_artwork.dart';
import '../library/library_page.dart';
import '../library/library_providers.dart';
import '../login/auth_controller.dart';
import '../login/qr_login_page.dart';
import '../player/queue_page.dart';
import '../settings/settings_page.dart';

/// 「我的」页（参考稿右下个人页视觉语言高还原）：
/// 极光渐变底 + 白圆角资料卡（绿胶囊真实身份标签）+ 三列本地真实统计 +
/// 可关闭提示胶囊 + 三个渐变叠图快捷卡（收藏 / 最近 / 队列）+ 收藏精选黑胶横卡 + 最近常听。
///
/// 绝不伪造会员等级、粉丝数或云端歌单，也不展示离线「本地下载」入口。
class ProfileView extends ConsumerStatefulWidget {
  const ProfileView({super.key});

  @override
  ConsumerState<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends ConsumerState<ProfileView> {
  bool _tipDismissed = false;

  void _openLibrary(int tab) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => LibraryPage(initialTab: tab)),
    );
  }

  void _openQueue() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const QueuePage()));
  }

  void _openSettings() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsPage()));
  }

  Future<void> _playFavorite(FavoriteRecord target) async {
    final favs = ref.read(favoritesProvider).asData?.value ?? const [];
    final queue = [for (final e in favs) e.toTrackRef()];
    await ref
        .read(playbackServiceProvider)
        .playTrack(target.toTrackRef(), queue: queue);
  }

  Future<void> _playHistory(HistoryRecord target) async {
    final history = ref.read(historyProvider).asData?.value ?? const [];
    final queue = [for (final e in history) e.toTrackRef()];
    var pos = target.initialPosition;
    if (target.durationSec > 0 &&
        target.positionSec >= target.durationSec - 3) {
      pos = Duration.zero;
    }
    await ref
        .read(playbackServiceProvider)
        .playTrack(target.toTrackRef(), queue: queue, initialPosition: pos);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authStateProvider);
    final favs =
        ref.watch(favoritesProvider).asData?.value ?? const <FavoriteRecord>[];
    final history =
        ref.watch(historyProvider).asData?.value ?? const <HistoryRecord>[];
    final service = ref.watch(playbackServiceProvider);
    final playback =
        ref.watch(playbackStateProvider).asData?.value ?? service.currentState;
    final profile = auth.profile;

    return AuroraBackdrop(
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppTokens.contentMaxWidth,
            ),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.spaceMd,
                AppTokens.spaceXs,
                AppTokens.spaceMd,
                AppTokens.spaceXxl,
              ),
              children: [
                Row(
                  children: [
                    const Text(
                      '个人空间',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: '设置',
                      onPressed: _openSettings,
                      icon: const Icon(
                        Icons.settings_outlined,
                        color: AppTokens.textPrimary,
                        size: 24,
                      ),
                    ),
                  ],
                ),
                _buildProfileCard(auth),
                if (!_tipDismissed) ...[
                  const SizedBox(height: AppTokens.spaceMd),
                  Container(
                    padding: const EdgeInsets.fromLTRB(
                      AppTokens.spaceSm,
                      AppTokens.spaceXs,
                      AppTokens.spaceXs,
                      AppTokens.spaceXs,
                    ),
                    decoration: BoxDecoration(
                      color: AppTokens.cardWhite.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                      border: Border.all(color: AppTokens.hairline),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppTokens.emerald,
                          ),
                          child: const Icon(
                            Icons.graphic_eq_rounded,
                            size: 18,
                            color: AppTokens.cardWhite,
                          ),
                        ),
                        const SizedBox(width: AppTokens.spaceSm),
                        Expanded(
                          child: Text(
                            profile != null
                                ? '账号已连接 · 播放纯音频流，音质以 B 站实际返回为准'
                                : '登录哔哩哔哩账号可解锁更高音质档位（可选）',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppTokens.textPrimary,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: _openSettings,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusPill,
                          ),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            child: Text(
                              '音质设置',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppTokens.emerald,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭提示',
                          constraints: const BoxConstraints.tightFor(
                            width: 30,
                            height: 30,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: () => setState(() => _tipDismissed = true),
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: AppTokens.iconTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppTokens.spaceLg),
                // 参考稿「我喜欢 / 最近 / 本地」三卡位置 → 收藏 / 最近 / 队列真实映射。
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _GradientShortcutCard(
                        startColor: AppTokens.gradCardMintStart,
                        endColor: AppTokens.gradCardMintEnd,
                        icon: Icons.favorite_rounded,
                        label: '收藏',
                        count: favs.length,
                        coverUrl: favs.isNotEmpty ? favs.first.coverUrl : null,
                        onTap: () => _openLibrary(0),
                        onPlay: favs.isNotEmpty
                            ? () => unawaited(_playFavorite(favs.first))
                            : null,
                      ),
                    ),
                    const SizedBox(width: AppTokens.spaceSm),
                    Expanded(
                      child: _GradientShortcutCard(
                        startColor: AppTokens.gradCardLavenderStart,
                        endColor: AppTokens.gradCardLavenderEnd,
                        icon: Icons.history_rounded,
                        label: '最近',
                        count: history.length,
                        coverUrl: history.isNotEmpty
                            ? history.first.coverUrl
                            : null,
                        onTap: () => _openLibrary(1),
                        onPlay: history.isNotEmpty
                            ? () => unawaited(_playHistory(history.first))
                            : null,
                      ),
                    ),
                    const SizedBox(width: AppTokens.spaceSm),
                    Expanded(
                      child: _GradientShortcutCard(
                        startColor: AppTokens.gradCardSkyStart,
                        endColor: AppTokens.gradCardSkyEnd,
                        icon: Icons.format_list_bulleted_rounded,
                        label: '队列',
                        count: playback.queue.length,
                        coverUrl: playback.currentTrack?.coverUrl,
                        onTap: _openQueue,
                        onPlay: playback.queue.isNotEmpty ? _openQueue : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppTokens.spaceLg),
                _SectionTitleRow(
                  title: '收藏精选',
                  trailingText: '${favs.length} 个稿件',
                  actionLabel: '全部',
                  onAction: () => _openLibrary(0),
                ),
                const SizedBox(height: AppTokens.spaceXs),
                SizedBox(
                  height: 210,
                  child: favs.isEmpty
                      ? _EmptyGuideCard(
                          text: '还没有收藏稿件\n去搜索喜欢的音乐，在详情里点亮爱心吧',
                          onTap: () => _openLibrary(0),
                        )
                      : ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: favs.length > 10 ? 10 : favs.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(width: AppTokens.spaceSm),
                          itemBuilder: (context, i) {
                            final item = favs[i];
                            return VinylCoverCard(
                              title: item.displayTitle,
                              subtitle: item.upName ?? '哔哩哔哩音频',
                              coverUrl: item.coverUrl,
                              onTap: () => unawaited(_playFavorite(item)),
                              onPlayTap: () => unawaited(_playFavorite(item)),
                            );
                          },
                        ),
                ),
                const SizedBox(height: AppTokens.spaceLg),
                _SectionTitleRow(
                  title: '最近常听',
                  trailingText: '${history.length} 条历史',
                  actionLabel: '更多',
                  onAction: () => _openLibrary(1),
                ),
                const SizedBox(height: AppTokens.spaceXs),
                if (history.isEmpty)
                  const _PlainEmptyBox(text: '暂无最近播放记录，点搜索结果右侧 ▶ 即刻开听')
                else
                  for (final item in history.take(4))
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppTokens.spaceXs),
                      child: _TrackLineCard(
                        title: item.displayTitle,
                        subtitle: _subtitle(
                          item.upName,
                          item.positionSec > 0
                              ? '已播至 ${formatDurationSec(item.positionSec)}'
                              : '从头播放',
                          item.durationSec,
                        ),
                        coverUrl: item.coverUrl,
                        onTap: () => unawaited(_playHistory(item)),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfileCard(AuthState auth) {
    final profile = auth.profile;
    return Container(
      padding: const EdgeInsets.all(AppTokens.spaceLg),
      decoration: BoxDecoration(
        color: AppTokens.cardWhite.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(AppTokens.radiusXl),
        border: Border.all(color: AppTokens.hairline),
        boxShadow: AppTokens.cardShadow,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [AppTokens.mintGlowSoft, AppTokens.auroraLavender],
                  ),
                ),
                child: BiliAvatar(
                  url: profile?.faceUrl,
                  name: profile?.uname ?? '游客',
                  size: 58,
                ),
              ),
              const SizedBox(width: AppTokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            auth.isInitializing
                                ? '正在加载账号…'
                                : (profile?.uname ?? '当前：游客模式'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppTokens.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppTokens.spaceXs),
                        _SmallMintBadge(
                          text: profile != null ? 'B站账号' : '本地可用',
                        ),
                      ],
                    ),
                    const SizedBox(height: AppTokens.spaceXs),
                    Text(
                      profile != null
                          ? 'UID ${profile.mid} · 本机加密'
                          : '无需登录即可使用收藏与历史记录',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!auth.isInitializing)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.spaceXs),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  profile != null
                      ? TextButton(
                          onPressed: () =>
                              ref.read(authStateProvider.notifier).logout(),
                          child: const Text('退出登录'),
                        )
                      : FilledButton.tonal(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<bool>(
                                builder: (_) => const QrLoginPage(),
                              ),
                            );
                          },
                          child: const Text('扫码登录'),
                        ),
                ],
              ),
            ),
          if (auth.notice != null && auth.notice!.isNotEmpty) ...[
            const SizedBox(height: AppTokens.spaceSm),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                auth.notice!,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppTokens.textMuted,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppTokens.spaceMd),
          const Divider(height: 1),
          const SizedBox(height: AppTokens.spaceMd),
          Consumer(
            builder: (context, ref, _) {
              final favCount =
                  ref.watch(favoritesProvider).asData?.value.length ?? 0;
              final hisCount =
                  ref.watch(historyProvider).asData?.value.length ?? 0;
              final queueCount = ref
                  .watch(playbackServiceProvider)
                  .currentState
                  .queue
                  .length;
              return Row(
                children: [
                  Expanded(
                    child: _StatCell(
                      value: favCount,
                      label: '本地收藏',
                      onTap: () => _openLibrary(0),
                    ),
                  ),
                  Expanded(
                    child: _StatCell(
                      value: hisCount,
                      label: '播放历史',
                      onTap: () => _openLibrary(1),
                    ),
                  ),
                  Expanded(
                    child: _StatCell(
                      value: queueCount,
                      label: '队列曲目',
                      onTap: _openQueue,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  static String _subtitle(String? upName, String? extra, int durationSec) {
    final parts = <String>[
      if (upName != null && upName.isNotEmpty) upName,
      if (extra != null && extra.isNotEmpty) extra,
      if (durationSec > 0) formatDurationSec(durationSec),
    ];
    return parts.join(' · ');
  }
}

class _SmallMintBadge extends StatelessWidget {
  const _SmallMintBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTokens.mintGlowSoft, AppTokens.auroraMint],
        ),
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: AppTokens.emeraldDeep,
        ),
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.value,
    required this.label,
    required this.onTap,
  });

  final int value;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      child: Column(
        children: [
          Text(
            '$value',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppTokens.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppTokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// 参考稿「我喜欢/最近/本地」渐变叠图卡：左侧柔白大图标 + 右侧露封面 + 右下白圆播放键。
class _GradientShortcutCard extends StatelessWidget {
  const _GradientShortcutCard({
    required this.startColor,
    required this.endColor,
    required this.icon,
    required this.label,
    required this.count,
    required this.coverUrl,
    required this.onTap,
    this.onPlay,
  });

  final Color startColor;
  final Color endColor;
  final IconData icon;
  final String label;
  final int count;
  final String? coverUrl;
  final VoidCallback onTap;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final artStack = Stack(
      children: [
        Positioned(
          left: 10,
          bottom: 12,
          child: Icon(
            icon,
            size: 36,
            color: AppTokens.cardWhite.withValues(alpha: 0.9),
          ),
        ),
        Positioned(
          right: 8,
          top: 14,
          child: Transform.rotate(
            angle: 0.12,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppTokens.radiusSmPlus),
                border: Border.all(color: AppTokens.cardWhite, width: 2.5),
                boxShadow: AppTokens.cardShadow,
              ),
              child: BiliCoverImage(
                url: coverUrl,
                width: 42,
                height: 42,
                borderRadius: AppTokens.radiusXs,
                iconSize: 20,
              ),
            ),
          ),
        ),
        Positioned(
          right: 8,
          bottom: 8,
          child: Material(
            color: AppTokens.cardWhite,
            shape: const CircleBorder(),
            elevation: 1,
            child: InkWell(
              onTap: onPlay ?? onTap,
              customBorder: const CircleBorder(),
              child: const SizedBox(
                width: 24,
                height: 24,
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: 16,
                  color: AppTokens.emerald,
                ),
              ),
            ),
          ),
        ),
      ],
    );

    final isDesktop =
        MediaQuery.sizeOf(context).width >= AppTokens.desktopBreakpoint;

    return Column(
      children: [
        Material(
          color: AppTokens.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            child: Ink(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [startColor, endColor],
                ),
                borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              ),
              child: isDesktop
                  ? SizedBox(height: 128, child: artStack)
                  : AspectRatio(aspectRatio: 1.02, child: artStack),
            ),
          ),
        ),
        const SizedBox(height: AppTokens.spaceSm),
        Text(
          '$label $count',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTokens.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _SectionTitleRow extends StatelessWidget {
  const _SectionTitleRow({
    required this.title,
    required this.trailingText,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String trailingText;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppTokens.textPrimary,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(width: AppTokens.spaceSm),
        Text(
          trailingText,
          style: const TextStyle(fontSize: 12, color: AppTokens.textMuted),
        ),
        const Spacer(),
        Material(
          color: AppTokens.cardWhite,
          borderRadius: BorderRadius.circular(AppTokens.radiusPill),
          child: InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(AppTokens.radiusPill),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                border: Border.all(color: AppTokens.chipBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppTokens.textSecondary,
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 15,
                    color: AppTokens.iconTertiary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TrackLineCard extends StatelessWidget {
  const _TrackLineCard({
    required this.title,
    required this.subtitle,
    required this.coverUrl,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String? coverUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTokens.cardWhite,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        side: const BorderSide(color: AppTokens.hairline),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.spaceMd,
          vertical: AppTokens.spaceXs,
        ),
        leading: BiliCoverImage(
          url: coverUrl,
          width: 50,
          height: 50,
          borderRadius: AppTokens.radiusSmPlus,
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppTokens.textPrimary,
          ),
        ),
        subtitle: Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary),
        ),
        trailing: Container(
          width: 32,
          height: 32,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppTokens.emeraldSoft,
          ),
          child: const Icon(
            Icons.play_arrow_rounded,
            color: AppTokens.emerald,
            size: 20,
          ),
        ),
      ),
    );
  }
}

class _EmptyGuideCard extends StatelessWidget {
  const _EmptyGuideCard({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTokens.cardWhite,
      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        child: Container(
          width: double.infinity,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(color: AppTokens.hairline),
          ),
          padding: const EdgeInsets.all(AppTokens.spaceMd),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: AppTokens.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _PlainEmptyBox extends StatelessWidget {
  const _PlainEmptyBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppTokens.spaceLg),
      decoration: BoxDecoration(
        color: AppTokens.cardWhite,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.hairline),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12.5, color: AppTokens.textSecondary),
      ),
    );
  }
}
