import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/bili_constants.dart';
import '../core/theme/tokens.dart';
import '../features/player/player_page.dart';
import '../features/player/queue_page.dart';
import '../player/playback_providers.dart';

/// 常驻底部迷你播放条（功能验收壳，阶段 6 按 Figma 重定样式）。
class MiniPlayerBar extends ConsumerWidget {
  const MiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(playbackServiceProvider);
    final asyncState = ref.watch(playbackStateProvider);
    final state = asyncState.asData?.value ?? service.currentState;

    if (state.status == PlaybackStatus.idle || state.currentTrack == null) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final track = state.currentTrack!;
    final isLoading = state.status == PlaybackStatus.loading;
    final isPlaying = state.status == PlaybackStatus.playing;

    final totalMs = state.duration.inMilliseconds > 0
        ? state.duration.inMilliseconds
        : (track.durationSec * 1000);
    final progress = totalMs > 0
        ? (state.position.inMilliseconds / totalMs).clamp(0.0, 1.0).toDouble()
        : 0.0;

    return Material(
      color: scheme.surfaceContainerHigh,
      elevation: 2,
      child: InkWell(
        key: const Key('mini_player_bar'),
        onTap: () {
          Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const PlayerPage()));
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.spaceSm,
                vertical: AppTokens.spaceXs,
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    child: _MiniCover(url: track.coverUrl),
                  ),
                  const SizedBox(width: AppTokens.spaceSm),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                        if (track.upName != null && track.upName!.isNotEmpty)
                          Text(
                            track.upName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('mini_play_pause'),
                    tooltip: isPlaying ? '暂停' : '播放',
                    onPressed: () => service.playPause(),
                    icon: isLoading
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: scheme.primary,
                            ),
                          )
                        : Icon(
                            isPlaying
                                ? Icons.pause_circle_filled
                                : Icons.play_circle_filled,
                            color: scheme.primary,
                            size: 30,
                          ),
                  ),
                  IconButton(
                    key: const Key('mini_next'),
                    tooltip: '下一首',
                    onPressed: () => service.next(),
                    icon: const Icon(Icons.skip_next),
                  ),
                  IconButton(
                    key: const Key('mini_queue_button'),
                    tooltip: '播放队列',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const QueuePage(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.queue_music),
                  ),
                ],
              ),
            ),
            LinearProgressIndicator(
              value: progress,
              minHeight: 2,
              backgroundColor: scheme.primary.withValues(alpha: 0.12),
              color: scheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniCover extends StatelessWidget {
  const _MiniCover({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fallback = Container(
      width: 44,
      height: 44,
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Icons.music_note, color: scheme.outline, size: 20),
    );
    final u = url;
    if (u == null || u.isEmpty) return fallback;
    return Image.network(
      u,
      width: 44,
      height: 44,
      fit: BoxFit.cover,
      headers: const {
        'Referer': BiliConstants.referer,
        'User-Agent': BiliConstants.ua,
      },
      errorBuilder: (context, error, stackTrace) => fallback,
    );
  }
}
