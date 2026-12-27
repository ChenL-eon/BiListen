import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/format_utils.dart';
import '../../player/playback_providers.dart';
import '../../widgets/aurora_backdrop.dart';
import '../../widgets/bili_cover_image.dart';

/// 播放队列管理页（阶段 6 视觉升级，业务与队列手势逻辑完全沿用阶段 4a 已验收实现）。
///
/// 保留全部测试 Key 与交互：queue_item_$i 跳播、queue_remove_$i 删除、
/// queue_drag_$i 拖拽手柄（ReorderableListView + onReorderItem，newIndex 已是最终下标）、
/// queue_clear_button 清空确认（queue_clear_confirm 确认 / queue_clear_cancel 取消）。
/// 无任何歌词、倍速、定时关闭或视频画面入口。
class QueuePage extends ConsumerWidget {
  const QueuePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(playbackServiceProvider);
    final state =
        ref.watch(playbackStateProvider).asData?.value ?? service.currentState;
    final q = state.queue;
    final isDesktop =
        MediaQuery.sizeOf(context).width >= AppTokens.desktopBreakpoint;

    return Scaffold(
      backgroundColor: AppTokens.canvasBg,
      appBar: AppBar(
        title: Text(
          '播放队列（${q.length}）',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppTokens.spaceSm),
            child: TextButton(
              key: const Key('queue_clear_button'),
              style: TextButton.styleFrom(
                foregroundColor: AppTokens.emeraldDeep,
              ),
              onPressed:
                  (q.length > 1 && service.currentState.currentTrack != null)
                  ? () => _confirmClearQueue(context, service)
                  : null,
              child: const Text('清空待播'),
            ),
          ),
        ],
      ),
      body: AuroraBackdrop(
        topHeight: 240,
        child: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppTokens.contentMaxWidth,
              ),
              child: q.isEmpty
                  ? _EmptyQueue(isDesktop: isDesktop)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppTokens.spaceMd,
                            AppTokens.spaceSm,
                            AppTokens.spaceMd,
                            AppTokens.spaceSm,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                state.currentTrack != null &&
                                        state.queueIndex >= 0
                                    ? '共 ${q.length} 首 · 正在播放第 ${state.queueIndex + 1} 首'
                                    : '共 ${q.length} 首',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppTokens.emerald,
                                ),
                              ),
                              const SizedBox(height: AppTokens.spaceXxs),
                              const Text(
                                '点曲目立即播放 · 按住右侧手柄拖动排序',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ReorderableListView(
                            buildDefaultDragHandles: false,
                            // Flutter 3.41+ 新接口：newIndex 已是移除 oldIndex 后的最终下标，直接传入。
                            onReorderItem: (oldIndex, newIndex) {
                              service.moveQueueItem(oldIndex, newIndex);
                            },
                            padding: const EdgeInsets.fromLTRB(
                              AppTokens.spaceMd,
                              0,
                              AppTokens.spaceMd,
                              AppTokens.spaceXl,
                            ),
                            children: [
                              for (var i = 0; i < q.length; i++)
                                _buildRow(
                                  context: context,
                                  index: i,
                                  queue: q,
                                  currentQueueIndex: state.queueIndex,
                                  hasCurrent: state.currentTrack != null,
                                  service: service,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRow({
    required BuildContext context,
    required int index,
    required List<TrackRef> queue,
    required int currentQueueIndex,
    required bool hasCurrent,
    required PlaybackService service,
  }) {
    final item = queue[index];
    final isCurrent = hasCurrent && index == currentQueueIndex;

    // 同一首重复曲目在队列里可能出现多次：用「曲目 key + 第几次出现」构造稳定且不重复的
    // 外层 key（移动曲目时跟随该曲目走，内部 ListTile 保留按位置查找的测试 key）。
    var occurrence = 0;
    for (var k = 0; k < index; k++) {
      if (queue[k].key == item.key) occurrence++;
    }

    final subtitleParts = <String>[
      if (item.upName != null && item.upName!.isNotEmpty) item.upName!,
      if (item.durationSec > 0) formatDurationSec(item.durationSec),
    ];

    return Padding(
      key: ValueKey<String>('qrow_${item.key}_$occurrence'),
      padding: const EdgeInsets.only(bottom: AppTokens.spaceXs + 2),
      child: Material(
        color: isCurrent ? AppTokens.emeraldSoft : AppTokens.cardWhite,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          side: BorderSide(
            color: isCurrent ? AppTokens.emeraldSoftAlt : AppTokens.hairline,
          ),
        ),
        child: ListTile(
          key: Key('queue_item_$index'),
          dense: true,
          contentPadding: const EdgeInsets.fromLTRB(
            AppTokens.spaceMd,
            AppTokens.spaceXxs,
            AppTokens.spaceSm,
            AppTokens.spaceXxs,
          ),
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 26,
                child: isCurrent
                    ? const Icon(
                        Icons.equalizer_rounded,
                        color: AppTokens.emerald,
                        size: 22,
                      )
                    : Text(
                        '${index + 1}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTokens.textMuted,
                        ),
                      ),
              ),
              const SizedBox(width: AppTokens.spaceSm),
              BiliCoverImage(
                url: item.coverUrl,
                width: 40,
                height: 40,
                borderRadius: AppTokens.radiusXs,
                iconSize: 18,
              ),
            ],
          ),
          title: Text(
            item.displayTitle.isEmpty ? '未命名音频' : item.displayTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w600,
              color: isCurrent ? AppTokens.emeraldDeep : AppTokens.textPrimary,
            ),
          ),
          subtitle: subtitleParts.isEmpty
              ? null
              : Text(
                  subtitleParts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTokens.textSecondary,
                  ),
                ),
          // 点正在播的当前项不重复加载打断自己；点其它项立即跳播。
          onTap: isCurrent ? null : () => service.playFromQueue(index),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: Key('queue_remove_$index'),
                tooltip: '从队列移除',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 34,
                  height: 40,
                ),
                padding: EdgeInsets.zero,
                onPressed: () => service.removeQueueItem(index),
                icon: const Icon(
                  Icons.close_rounded,
                  size: 19,
                  color: AppTokens.iconTertiary,
                ),
              ),
              ReorderableDragStartListener(
                index: index,
                child: SizedBox(
                  key: Key('queue_drag_$index'),
                  width: 36,
                  height: 40,
                  child: const Icon(
                    Icons.drag_handle_rounded,
                    size: 22,
                    color: AppTokens.iconTertiary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmClearQueue(
    BuildContext context,
    PlaybackService service,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清空待播队列？'),
        content: const Text('将移除除当前正在播放曲目之外的所有待播歌曲，当前这首不受影响会继续播放。'),
        actions: [
          TextButton(
            key: const Key('queue_clear_cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('queue_clear_confirm'),
            style: FilledButton.styleFrom(backgroundColor: AppTokens.emerald),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认清空'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await service.clearQueue(keepCurrent: true);
    }
  }
}

class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue({required this.isDesktop});

  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.spaceXl),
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
              child: const Icon(
                Icons.queue_music_rounded,
                size: 42,
                color: AppTokens.emerald,
              ),
            ),
            const SizedBox(height: AppTokens.spaceMd),
            const Text(
              '队列还是空的',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppTokens.textPrimary,
              ),
            ),
            const SizedBox(height: AppTokens.spaceXs),
            const Text(
              '去搜索或详情页把想听的稿件加入队列吧',
              style: TextStyle(fontSize: 13, color: AppTokens.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
