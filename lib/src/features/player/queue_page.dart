import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/format_utils.dart';
import '../../player/playback_providers.dart';

/// 播放队列管理页（阶段 4a 新增；功能验收壳样式，阶段 6 按 Figma 重定视觉）。
///
/// 支持：查看当前队列、点击非当前曲目立即跳播、按住右侧手柄拖拽排序（`onReorderItem`）、
/// 删除任意单曲（删当前首自动切补位、删唯一首停止）、清空待播（保留当前正在播放曲目继续播）。
/// 无任何歌词、倍速、定时关闭或视频画面入口。
class QueuePage extends ConsumerWidget {
  const QueuePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(playbackServiceProvider);
    final state =
        ref.watch(playbackStateProvider).asData?.value ?? service.currentState;
    final q = state.queue;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text('播放队列（${q.length}）'),
        actions: [
          TextButton(
            key: const Key('queue_clear_button'),
            onPressed:
                (q.length > 1 && service.currentState.currentTrack != null)
                ? () => _confirmClearQueue(context, service)
                : null,
            child: const Text('清空待播'),
          ),
          const SizedBox(width: AppTokens.spaceXs),
        ],
      ),
      body: q.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppTokens.spaceXl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.queue_music, size: 56, color: scheme.outline),
                    const SizedBox(height: AppTokens.spaceMd),
                    Text('队列还是空的', style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppTokens.spaceXs),
                    Text(
                      '去搜索或详情页把想听的歌加入队列吧',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.spaceMd,
                    vertical: AppTokens.spaceSm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.currentTrack != null && state.queueIndex >= 0
                            ? '共 ${q.length} 首 · 正在播放第 ${state.queueIndex + 1} 首'
                            : '共 ${q.length} 首',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(height: AppTokens.spaceXs),
                      Text(
                        '点曲目立即播放 · 按住右侧手柄拖动排序',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ReorderableListView(
                    buildDefaultDragHandles: false,
                    // Flutter 3.41+ 新接口：newIndex 已是移除 oldIndex 后的最终下标，直接传入。
                    onReorderItem: (oldIndex, newIndex) {
                      service.moveQueueItem(oldIndex, newIndex);
                    },
                    padding: const EdgeInsets.only(bottom: AppTokens.spaceXl),
                    children: [
                      for (var i = 0; i < q.length; i++)
                        _buildRow(
                          context: context,
                          index: i,
                          queue: q,
                          currentQueueIndex: state.queueIndex,
                          hasCurrent: state.currentTrack != null,
                          service: service,
                          scheme: scheme,
                        ),
                    ],
                  ),
                ),
              ],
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
    required ColorScheme scheme,
  }) {
    final item = queue[index];
    final isCurrent = hasCurrent && index == currentQueueIndex;

    // 同一首重复曲目在队列里可能出现多次：用「曲目 key + 第几次出现」构造稳定且不重复的
    // widget key（移动曲目时跟随该曲目走，而内部 ListTile 保留按位置查找的测试 key）。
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
      padding: EdgeInsets.zero,
      child: ListTile(
        key: Key('queue_item_$index'),
        dense: true,
        selected: isCurrent,
        selectedTileColor: scheme.primaryContainer.withValues(alpha: 0.35),
        leading: SizedBox(
          width: 28,
          child: isCurrent
              ? Icon(Icons.equalizer, color: scheme.primary, size: 22)
              : Text(
                  '${index + 1}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
        ),
        title: Text(
          item.title.isEmpty ? '未命名音频' : item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: isCurrent
              ? const TextStyle(fontWeight: FontWeight.bold)
              : null,
        ),
        subtitle: subtitleParts.isEmpty
            ? null
            : Text(
                subtitleParts.join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
              constraints: const BoxConstraints.tightFor(width: 34, height: 40),
              padding: EdgeInsets.zero,
              onPressed: () => service.removeQueueItem(index),
              icon: Icon(Icons.close, size: 20, color: scheme.outline),
            ),
            ReorderableDragStartListener(
              index: index,
              child: SizedBox(
                key: Key('queue_drag_$index'),
                width: 36,
                height: 40,
                child: Icon(
                  Icons.drag_handle,
                  size: 22,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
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
