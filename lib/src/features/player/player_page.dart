import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/bili_constants.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format_utils.dart';
import '../../player/playback_providers.dart';

/// 全屏播放页（阶段 3 功能验收骨架，阶段 6 按 Figma 还原正式视觉）。
///
/// 严格遵守边界：只播音频（无视频画面）、无歌词（v0.1 不做）、无倍速、无定时关闭。
class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({super.key});

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage> {
  bool _dragging = false;
  double _dragSeconds = 0;

  String _formatDuration(Duration d) => formatDurationSec(d.inSeconds);

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(playbackServiceProvider);
    final state =
        ref.watch(playbackStateProvider).asData?.value ?? service.currentState;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final track = state.currentTrack;

    final totalMs = state.duration.inMilliseconds > 0
        ? state.duration.inMilliseconds
        : ((track?.durationSec ?? 0) * 1000);
    final totalSec = totalMs / 1000.0;
    final currentSec = _dragging
        ? _dragSeconds
        : (state.position.inMilliseconds / 1000.0).clamp(
            0.0,
            totalSec > 0 ? totalSec : double.infinity,
          );

    final loopIcon = switch (state.loopMode) {
      LoopMode.list => Icons.repeat,
      LoopMode.single => Icons.repeat_one,
      LoopMode.shuffle => Icons.shuffle,
    };

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('正在播放'),
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            key: const Key('player_queue_button'),
            tooltip: '播放队列',
            onPressed: () => _showQueueSheet(context, ref, state),
            icon: const Icon(Icons.queue_music),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 封面高斯模糊背景（sigma 走 AppTokens，阶段 6 按 Figma 精调）。
          if (track?.coverUrl != null && track!.coverUrl!.isNotEmpty)
            Positioned.fill(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(
                  sigmaX: AppTokens.coverBlurSigma,
                  sigmaY: AppTokens.coverBlurSigma,
                ),
                child: Image.network(
                  track.coverUrl!,
                  fit: BoxFit.cover,
                  headers: const {
                    'Referer': BiliConstants.referer,
                    'User-Agent': BiliConstants.ua,
                  },
                  errorBuilder: (context, error, stackTrace) =>
                      const SizedBox.shrink(),
                ),
              ),
            ),
          Positioned.fill(
            child: ColoredBox(color: scheme.surface.withValues(alpha: 0.9)),
          ),
          SafeArea(
            child: track == null
                ? const Center(child: Text('当前没有正在播放的音频'))
                : SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.spaceLg,
                      vertical: AppTokens.spaceMd,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: AppTokens.spaceSm),
                        Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusLg,
                            ),
                            child: AspectRatio(
                              aspectRatio: 1,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 300,
                                ),
                                child: _LargeCover(url: track.coverUrl),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppTokens.spaceLg),
                        Text(
                          track.title,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: AppTokens.spaceXs),
                        Text(
                          track.upName ?? '哔哩哔哩音频',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppTokens.spaceMd),
                        Slider(
                          key: const Key('player_seek_slider'),
                          value: totalSec > 0
                              ? currentSec.clamp(0.0, totalSec)
                              : 0.0,
                          max: totalSec > 0 ? totalSec : 1.0,
                          onChanged: totalSec > 0
                              ? (v) {
                                  setState(() {
                                    _dragging = true;
                                    _dragSeconds = v;
                                  });
                                }
                              : null,
                          onChangeEnd: totalSec > 0
                              ? (v) {
                                  service.seekTo(
                                    Duration(milliseconds: (v * 1000).round()),
                                  );
                                  setState(() => _dragging = false);
                                }
                              : null,
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppTokens.spaceXs,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _formatDuration(
                                  Duration(seconds: currentSec.round()),
                                ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                _formatDuration(
                                  Duration(milliseconds: totalMs),
                                ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppTokens.spaceSm),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            IconButton(
                              key: const Key('player_loop_button'),
                              tooltip: state.loopMode.label,
                              iconSize: 28,
                              onPressed: () {
                                final nextMode = switch (state.loopMode) {
                                  LoopMode.list => LoopMode.single,
                                  LoopMode.single => LoopMode.shuffle,
                                  LoopMode.shuffle => LoopMode.list,
                                };
                                service.setLoopMode(nextMode);
                              },
                              icon: Icon(loopIcon, color: scheme.primary),
                            ),
                            IconButton(
                              key: const Key('player_previous_button'),
                              tooltip: '上一首',
                              iconSize: 36,
                              onPressed: () => service.previous(),
                              icon: const Icon(Icons.skip_previous),
                            ),
                            IconButton.filled(
                              key: const Key('player_play_pause_button'),
                              iconSize: 44,
                              style: IconButton.styleFrom(
                                minimumSize: const Size(68, 68),
                              ),
                              onPressed: () => service.playPause(),
                              icon: state.status == PlaybackStatus.loading
                                  ? SizedBox(
                                      width: 28,
                                      height: 28,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 3,
                                        color: scheme.onPrimary,
                                      ),
                                    )
                                  : Icon(
                                      state.status == PlaybackStatus.playing
                                          ? Icons.pause
                                          : Icons.play_arrow,
                                    ),
                            ),
                            IconButton(
                              key: const Key('player_next_button'),
                              tooltip: '下一首',
                              iconSize: 36,
                              onPressed: () => service.next(),
                              icon: const Icon(Icons.skip_next),
                            ),
                            IconButton(
                              key: const Key('player_quality_quick'),
                              tooltip: '当前音质：${state.quality.label}',
                              iconSize: 28,
                              onPressed: null, // 仅状态展示，切换用下方 Chips。
                              icon: Text(
                                'HQ',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppTokens.spaceMd),
                        Text(
                          '音质选择（切换后从当前进度续播）',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppTokens.spaceXs),
                        Wrap(
                          spacing: AppTokens.spaceSm,
                          runSpacing: AppTokens.spaceXs,
                          children: [
                            for (final q in AudioQuality.values)
                              ChoiceChip(
                                key: Key('quality_chip_${q.name}'),
                                label: Text(q.label),
                                selected: state.quality == q,
                                visualDensity: VisualDensity.compact,
                                onSelected: (_) => service.setQuality(q),
                              ),
                          ],
                        ),
                        if (state.errorMessage != null &&
                            state.errorMessage!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(
                              top: AppTokens.spaceMd,
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(AppTokens.spaceSm),
                              decoration: BoxDecoration(
                                color: scheme.errorContainer,
                                borderRadius: BorderRadius.circular(
                                  AppTokens.radiusSm,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      state.errorMessage!,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: scheme.onErrorContainer,
                                          ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => service.play(),
                                    child: const Text('重试'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  void _showQueueSheet(
    BuildContext context,
    WidgetRef ref,
    PlaybackState state,
  ) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final q = state.queue;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.spaceMd,
                  vertical: AppTokens.spaceXs,
                ),
                child: Text(
                  '当前队列（${q.length} 首）',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Flexible(
                child: q.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(AppTokens.spaceLg),
                        child: Text('队列为空'),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: q.length,
                        itemBuilder: (context, i) {
                          final item = q[i];
                          final isCurrent = i == state.queueIndex;
                          return ListTile(
                            key: Key('queue_item_$i'),
                            dense: true,
                            leading: Text('${i + 1}'),
                            title: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: item.upName != null
                                ? Text(
                                    item.upName!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : null,
                            trailing: isCurrent
                                ? const Icon(Icons.volume_up)
                                : null,
                            onTap: () {
                              Navigator.of(sheetContext).pop();
                              ref
                                  .read(playbackServiceProvider)
                                  .playFromQueue(i);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LargeCover extends StatelessWidget {
  const _LargeCover({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fallback = Container(
      width: double.infinity,
      height: double.infinity,
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Icons.music_note, size: 72, color: scheme.outline),
    );
    final u = url;
    if (u == null || u.isEmpty) return fallback;
    return Image.network(
      u,
      fit: BoxFit.cover,
      headers: const {
        'Referer': BiliConstants.referer,
        'User-Agent': BiliConstants.ua,
      },
      errorBuilder: (context, error, stackTrace) => fallback,
    );
  }
}
