import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/format_utils.dart';
import '../../data/library/library_models.dart';
import '../../player/playback_providers.dart';
import '../../widgets/aurora_backdrop.dart';
import '../../widgets/bili_cover_image.dart';
import '../../widgets/mini_player_bar.dart';
import 'cloud_library_page.dart';
import 'library_providers.dart';

/// 资料库页（PRD 第 4 节）：本地收藏、播放历史两个纯本地 Tab + 云端只读 Tab。
///
/// 本地收藏与历史仍只存本地 SQLite（游客默认可用）；「云端」Tab 为阶段 9A 新增，
/// 只在线读取展示 B 站云端收藏夹与历史，不写入本地库也不修改 B 站。
class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key, this.initialTab = 0});

  /// 0 = 本地收藏，1 = 播放历史，2 = 云端（只读）。
  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 3,
      initialIndex: initialTab,
      child: Scaffold(
        backgroundColor: AppTokens.canvasBg,
        appBar: AppBar(
          title: const Text(
            '资料库',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(54),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.spaceMd,
                0,
                AppTokens.spaceMd,
                AppTokens.spaceSm,
              ),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 480),
                height: 44,
                decoration: BoxDecoration(
                  color: AppTokens.surfaceSoft,
                  borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                ),
                child: TabBar(
                  dividerHeight: 0,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: AppTokens.cardWhite,
                    borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                    boxShadow: AppTokens.cardShadow,
                  ),
                  labelColor: AppTokens.emeraldDeep,
                  unselectedLabelColor: AppTokens.textSecondary,
                  labelStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                  tabs: const [
                    Tab(text: '本地收藏'),
                    Tab(text: '播放历史'),
                    Tab(key: Key('library_cloud_tab'), text: '云端'),
                  ],
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: const MiniPlayerBar(),
        body: AuroraBackdrop(
          topHeight: 240,
          child: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppTokens.contentMaxWidth,
                ),
                child: const TabBarView(
                  children: [_FavoritesTab(), _HistoryTab(), CloudLibraryTab()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FavoritesTab extends ConsumerWidget {
  const _FavoritesTab();

  Future<void> _playItem(
    BuildContext context,
    WidgetRef ref,
    List<FavoriteRecord> all,
    FavoriteRecord target,
  ) async {
    final service = ref.read(playbackServiceProvider);
    final queue = [for (final e in all) e.toTrackRef()];
    await service.playTrack(target.toTrackRef(), queue: queue);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('开始播放收藏稿件'), duration: Duration(seconds: 1)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favsAsync = ref.watch(favoritesProvider);
    final items = favsAsync.asData?.value;

    if (items == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty) {
      return const _EmptyState(
        icon: Icons.favorite_border_rounded,
        title: '暂无本地收藏',
        subtitle: '在稿件详情弹窗或全屏播放页点击「爱心」即可添加，游客可用、仅存本机。',
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.spaceMd,
            AppTokens.spaceSm,
            AppTokens.spaceMd,
            AppTokens.spaceXs,
          ),
          child: Row(
            children: [
              Text(
                '共 ${items.length} 个稿件（按稿件去重）',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.spaceMd,
              AppTokens.spaceXs,
              AppTokens.spaceMd,
              AppTokens.spaceXl,
            ),
            itemCount: items.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: AppTokens.spaceSm),
            itemBuilder: (context, index) {
              final item = items[index];
              return _RoundedCard(
                child: ListTile(
                  key: ValueKey('favorite_card_${item.bvid}'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.spaceMd,
                    vertical: AppTokens.spaceXs,
                  ),
                  leading: BiliCoverImage(
                    url: item.coverUrl,
                    width: 56,
                    height: 56,
                    borderRadius: AppTokens.radiusSmPlus,
                  ),
                  title: Text(
                    item.displayTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppTokens.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    _buildSubtitle(
                      upName: item.upName,
                      extra: item.partTitle,
                      durationSec: item.durationSec,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTokens.textSecondary,
                    ),
                  ),
                  trailing: IconButton(
                    key: ValueKey('fav_remove_${item.bvid}'),
                    icon: const Icon(
                      Icons.favorite_rounded,
                      color: AppTokens.coralRed,
                    ),
                    tooltip: '取消收藏',
                    onPressed: () async {
                      await ref
                          .read(libraryServiceProvider)
                          .setFavorite(favorite: false, record: item);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('已取消收藏'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                  ),
                  onTap: () => unawaited(_playItem(context, ref, items, item)),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab();

  /// 点击历史项：默认把当前历史列表作为队列，并从上次播放进度续播。
  /// 若进度距结尾不足 3 秒（已基本听完），自动从头播放避免立即跳下一集。
  Future<void> _playHistoryItem(
    BuildContext context,
    WidgetRef ref,
    List<HistoryRecord> all,
    HistoryRecord target,
  ) async {
    final service = ref.read(playbackServiceProvider);
    final queue = [for (final e in all) e.toTrackRef()];
    var pos = target.initialPosition;
    if (target.durationSec > 0 &&
        target.positionSec >= target.durationSec - 3) {
      pos = Duration.zero;
    }
    await service.playTrack(
      target.toTrackRef(),
      queue: queue,
      initialPosition: pos,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          pos > Duration.zero
              ? '从 ${formatDurationSec(pos.inSeconds)} 继续播放'
              : '从头开始播放',
        ),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Future<void> _confirmClearHistory(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空播放历史？'),
        content: const Text('将删除全部本地播放历史与断点进度，不会影响已收藏的稿件。'),
        actions: [
          TextButton(
            key: const Key('cancel_clear_history_button'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            key: const Key('confirm_clear_history_button'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              '清空',
              style: TextStyle(color: AppTokens.coralRed),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(libraryServiceProvider).clearHistory();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(historyProvider);
    final items = historyAsync.asData?.value;

    if (items == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty) {
      return const _EmptyState(
        icon: Icons.history_rounded,
        title: '暂无播放历史',
        subtitle: '播放过的 B 站稿件会自动记录在这里（最多保留最近 500 条），下次点击可从断点续播。',
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.spaceMd,
            AppTokens.spaceXs,
            AppTokens.spaceMd,
            0,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '共 ${items.length} 条 · 点击断点续播',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTokens.textSecondary,
                  ),
                ),
              ),
              TextButton.icon(
                key: const Key('clear_history_button'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTokens.textSecondary,
                ),
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('清空历史'),
                onPressed: () => unawaited(_confirmClearHistory(context, ref)),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.spaceMd,
              AppTokens.spaceXs,
              AppTokens.spaceMd,
              AppTokens.spaceXl,
            ),
            itemCount: items.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: AppTokens.spaceSm),
            itemBuilder: (context, index) {
              final item = items[index];
              return _RoundedCard(
                child: ListTile(
                  key: ValueKey('history_card_${item.id}'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.spaceMd,
                    vertical: AppTokens.spaceXs,
                  ),
                  leading: BiliCoverImage(
                    url: item.coverUrl,
                    width: 56,
                    height: 56,
                    borderRadius: AppTokens.radiusSmPlus,
                  ),
                  title: Text(
                    item.displayTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppTokens.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    _buildSubtitle(
                      upName: item.upName,
                      extra: item.positionSec > 0
                          ? '已播至 ${formatDurationSec(item.positionSec)}'
                          : '从头播放',
                      durationSec: item.durationSec,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTokens.textSecondary,
                    ),
                  ),
                  trailing: IconButton(
                    key: ValueKey('history_delete_${item.id}'),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppTokens.iconTertiary,
                      size: 20,
                    ),
                    tooltip: '删除此条历史',
                    onPressed: () async {
                      await ref
                          .read(libraryServiceProvider)
                          .deleteHistoryItem(item.id);
                    },
                  ),
                  onTap: () =>
                      unawaited(_playHistoryItem(context, ref, items, item)),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _RoundedCard extends StatelessWidget {
  const _RoundedCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTokens.cardWhite,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        side: const BorderSide(color: AppTokens.hairline),
      ),
      child: child,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppTokens.emeraldSoft,
              ),
              child: Icon(icon, size: 38, color: AppTokens.emerald),
            ),
            const SizedBox(height: AppTokens.spaceMd),
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppTokens.textPrimary,
              ),
            ),
            const SizedBox(height: AppTokens.spaceSm),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: AppTokens.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _buildSubtitle({
  String? upName,
  String? extra,
  required int durationSec,
}) {
  final parts = <String>[
    if (upName != null && upName.isNotEmpty) 'UP：$upName',
    if (extra != null && extra.isNotEmpty) extra,
    if (durationSec > 0) formatDurationSec(durationSec),
  ];
  return parts.join(' · ');
}
