import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/format_utils.dart';
import '../../data/library/library_models.dart';
import '../../player/playback_providers.dart';
import '../../widgets/mini_player_bar.dart';
import 'library_providers.dart';

/// 本地资料库页（PRD 第 3/4 节）：收藏与历史两个子 Tab。
/// 游客默认可用，纯本地存储，不同步 B 站收藏。
class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key, this.initialTab = 0});

  /// 0 = 本地收藏，1 = 播放历史。
  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('资料库'),
          bottom: const TabBar(
            tabs: [
              Tab(text: '本地收藏'),
              Tab(text: '播放历史'),
            ],
          ),
        ),
        bottomNavigationBar: const MiniPlayerBar(),
        body: const SafeArea(
          top: false,
          child: TabBarView(children: [_FavoritesTab(), _HistoryTab()]),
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
      return _EmptyState(
        icon: Icons.favorite_border,
        title: '暂无本地收藏',
        subtitle: '在播放详情弹窗或全屏播放页点击「收藏」即可添加，游客可用、仅存本机。',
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
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(AppTokens.spaceMd),
            itemCount: items.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: AppTokens.spaceSm),
            itemBuilder: (context, index) {
              final item = items[index];
              return Card(
                key: ValueKey('favorite_card_${item.bvid}'),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: _CoverThumb(url: item.coverUrl),
                  title: Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    _buildSubtitle(
                      upName: item.upName,
                      extra: item.partTitle,
                      durationSec: item.durationSec,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    key: ValueKey('fav_remove_${item.bvid}'),
                    icon: Icon(
                      Icons.favorite,
                      color: Theme.of(context).colorScheme.primary,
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
            child: Text(
              '清空',
              style: TextStyle(color: Theme.of(ctx).colorScheme.error),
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
        icon: Icons.history,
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
            AppTokens.spaceSm,
            0,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '共 ${items.length} 条 · 点击断点续播',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton.icon(
                key: const Key('clear_history_button'),
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('清空历史'),
                onPressed: () => unawaited(_confirmClearHistory(context, ref)),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(AppTokens.spaceMd),
            itemCount: items.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: AppTokens.spaceSm),
            itemBuilder: (context, index) {
              final item = items[index];
              return Card(
                key: ValueKey('history_card_${item.id}'),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: _CoverThumb(url: item.coverUrl),
                  title: Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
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
                  ),
                  trailing: IconButton(
                    key: ValueKey('history_delete_${item.id}'),
                    icon: const Icon(Icons.close),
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
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: scheme.onSurfaceVariant),
            const SizedBox(height: AppTokens.spaceMd),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppTokens.spaceSm),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _CoverThumb extends StatelessWidget {
  const _CoverThumb({this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final u = url;
    final placeholder = Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      ),
      child: Icon(
        Icons.music_note,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
    if (u == null || u.isEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        child: placeholder,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: Image.network(
        u,
        width: 56,
        height: 56,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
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
