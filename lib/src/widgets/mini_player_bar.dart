import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/tokens.dart';
import '../core/utils/format_utils.dart';
import '../data/library/library_models.dart';
import '../features/library/library_providers.dart';
import '../features/player/player_page.dart';
import '../features/player/queue_page.dart';
import '../features/settings/settings_providers.dart';
import '../player/playback_providers.dart';
import 'bili_cover_image.dart';

/// 常驻迷你播放条：窄屏为白底圆角悬浮卡，宽屏桌面为全宽播放器控制台。
///
/// 保留原测试 Key：`mini_player_bar`、`mini_play_pause`、`mini_next`、`mini_queue_button`。
/// 点击条主体进入全屏播放页；队列按钮直达独立队列路由。
class MiniPlayerBar extends ConsumerWidget {
  const MiniPlayerBar({super.key});

  void _openFullPlayer(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const PlayerPage()));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(playbackServiceProvider);
    final state =
        ref.watch(playbackStateProvider).asData?.value ?? service.currentState;

    if (state.status == PlaybackStatus.idle || state.currentTrack == null) {
      return const SizedBox.shrink();
    }

    final width = MediaQuery.sizeOf(context).width;
    if (width >= AppTokens.desktopBreakpoint) {
      return _buildDesktopConsole(context, ref, service, state);
    }
    return _buildCompactBar(context, service, state);
  }

  Widget _buildCompactBar(
    BuildContext context,
    PlaybackService service,
    PlaybackState state,
  ) {
    final track = state.currentTrack!;
    final isLoading = state.status == PlaybackStatus.loading;
    final isPlaying = state.status == PlaybackStatus.playing;
    final progress = _progressValue(state, track);

    return Material(
      color: AppTokens.transparent,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppTokens.spaceSm,
          0,
          AppTokens.spaceSm,
          AppTokens.spaceXs,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: AppTokens.cardWhite,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(color: AppTokens.hairline),
            boxShadow: AppTokens.cardShadow,
          ),
          child: Material(
            color: AppTokens.transparent,
            child: InkWell(
              key: const Key('mini_player_bar'),
              onTap: () => _openFullPlayer(context),
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppTokens.spaceSm,
                      AppTokens.spaceSm,
                      AppTokens.spaceXs,
                      AppTokens.spaceSm,
                    ),
                    child: Row(
                      children: [
                        BiliCoverImage(
                          url: track.coverUrl,
                          width: 46,
                          height: 46,
                          borderRadius: AppTokens.radiusSmPlus,
                          iconSize: 22,
                        ),
                        const SizedBox(width: AppTokens.spaceSm),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppTokens.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                track.upName != null && track.upName!.isNotEmpty
                                    ? track.upName!
                                    : '哔哩哔哩音频',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppTokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // 深翡翠绿圆形播放键（呼应参考稿圆形主播放元素）。
                        Material(
                          color: AppTokens.emerald,
                          shape: const CircleBorder(),
                          child: InkWell(
                            key: const Key('mini_play_pause'),
                            onTap: () => service.playPause(),
                            customBorder: const CircleBorder(),
                            child: SizedBox(
                              width: 36,
                              height: 36,
                              child: isLoading
                                  ? const Center(
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: AppTokens.cardWhite,
                                        ),
                                      ),
                                    )
                                  : Icon(
                                      isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      color: AppTokens.cardWhite,
                                      size: 22,
                                    ),
                            ),
                          ),
                        ),
                        IconButton(
                          key: const Key('mini_next'),
                          tooltip: '下一首',
                          constraints: const BoxConstraints.tightFor(
                            width: 38,
                            height: 38,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: () => service.next(),
                          icon: const Icon(
                            Icons.skip_next_rounded,
                            color: AppTokens.textPrimary,
                            size: 24,
                          ),
                        ),
                        IconButton(
                          key: const Key('mini_queue_button'),
                          tooltip: '播放队列',
                          constraints: const BoxConstraints.tightFor(
                            width: 38,
                            height: 38,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: () => _openQueue(context),
                          icon: const Icon(
                            Icons.queue_music_rounded,
                            color: AppTokens.textPrimary,
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.spaceMd,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 3,
                        backgroundColor: AppTokens.emeraldSoft,
                        color: AppTokens.emerald,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppTokens.spaceXs),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopConsole(
    BuildContext context,
    WidgetRef ref,
    PlaybackService service,
    PlaybackState state,
  ) {
    final track = state.currentTrack!;
    final isLoading = state.status == PlaybackStatus.loading;
    final isPlaying = state.status == PlaybackStatus.playing;
    final totalMs = state.duration.inMilliseconds > 0
        ? state.duration.inMilliseconds
        : (track.durationSec * 1000);
    final currentSec = state.position.inSeconds.toDouble().clamp(
      0.0,
      totalMs > 0 ? totalMs / 1000.0 : 0.0,
    );
    final totalSec = totalMs > 0 ? totalMs / 1000.0 : 1.0;
    final isFav = ref.watch(isFavoriteProvider(track.bvid));

    return Material(
      color: AppTokens.cardWhite,
      child: Container(
        height: 86,
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppTokens.hairline)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.spaceLg),
        child: Row(
          children: [
            // 左侧：封面 + 标题（点击进入全屏页）+ 收藏爱心。
            Expanded(
              flex: 4,
              child: Row(
                children: [
                  InkWell(
                    key: const Key('mini_player_bar'),
                    onTap: () => _openFullPlayer(context),
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BiliCoverImage(
                          url: track.coverUrl,
                          width: 54,
                          height: 54,
                          borderRadius: AppTokens.radiusMd,
                        ),
                        const SizedBox(width: AppTokens.spaceMd),
                      ],
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => _openFullPlayer(context),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: AppTokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            track.upName != null && track.upName!.isNotEmpty
                                ? track.upName!
                                : '哔哩哔哩音频',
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
                  ),
                  IconButton(
                    tooltip: isFav ? '取消收藏' : '加入本地收藏',
                    onPressed: () => _toggleFavorite(ref, state, isFav),
                    icon: Icon(
                      isFav ? Icons.favorite_rounded : Icons.favorite_border,
                      color: isFav
                          ? AppTokens.coralRed
                          : AppTokens.iconTertiary,
                      size: 21,
                    ),
                  ),
                ],
              ),
            ),
            // 中间：上下曲/播放暂停 + 进度条与时间。
            Expanded(
              flex: 5,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: '上一首',
                        onPressed: () => service.previous(),
                        icon: const Icon(Icons.skip_previous_rounded, size: 26),
                      ),
                      const SizedBox(width: AppTokens.spaceSm),
                      Material(
                        color: AppTokens.inkBlack,
                        shape: const CircleBorder(),
                        child: InkWell(
                          key: const Key('mini_play_pause'),
                          onTap: () => service.playPause(),
                          customBorder: const CircleBorder(),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: isLoading
                                ? const Center(
                                    child: SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppTokens.cardWhite,
                                      ),
                                    ),
                                  )
                                : Icon(
                                    isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    color: AppTokens.cardWhite,
                                    size: 24,
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppTokens.spaceSm),
                      IconButton(
                        key: const Key('mini_next'),
                        tooltip: '下一首',
                        onPressed: () => service.next(),
                        icon: const Icon(Icons.skip_next_rounded, size: 26),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 22,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 40,
                          child: Text(
                            formatDurationSec(currentSec.round()),
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTokens.textMuted,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Slider(
                            value: currentSec.clamp(0.0, totalSec),
                            max: totalSec,
                            onChanged: totalMs > 0
                                ? (v) => service.seekTo(
                                    Duration(milliseconds: (v * 1000).round()),
                                  )
                                : null,
                          ),
                        ),
                        SizedBox(
                          width: 40,
                          child: Text(
                            formatDurationSec(totalMs ~/ 1000),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTokens.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // 右侧：循环、音质菜单、音量、队列。
            Expanded(
              flex: 4,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: state.loopMode.label,
                    onPressed: () => _cycleLoop(ref, service, state),
                    icon: Icon(
                      switch (state.loopMode) {
                        LoopMode.list => Icons.repeat_rounded,
                        LoopMode.single => Icons.repeat_one_rounded,
                        LoopMode.shuffle => Icons.shuffle_rounded,
                      },
                      color: AppTokens.textPrimary,
                      size: 21,
                    ),
                  ),
                  PopupMenuButton<AudioQuality>(
                    tooltip: '切换音质',
                    onSelected: (q) {
                      service.setQuality(q);
                      ref
                          .read(appSettingsControllerProvider.notifier)
                          .setDefaultQuality(q);
                    },
                    itemBuilder: (_) => [
                      for (final q in AudioQuality.values)
                        PopupMenuItem<AudioQuality>(
                          value: q,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (q == state.quality)
                                const Padding(
                                  padding: EdgeInsets.only(right: 8),
                                  child: Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: AppTokens.emerald,
                                  ),
                                ),
                              Text(q.label),
                            ],
                          ),
                        ),
                    ],
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppTokens.emeraldSoft,
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusPill,
                        ),
                      ),
                      child: Text(
                        state.quality.label,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppTokens.emeraldDeep,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.spaceSm),
                  const Icon(
                    Icons.volume_up_rounded,
                    size: 20,
                    color: AppTokens.iconTertiary,
                  ),
                  SizedBox(
                    width: 78,
                    child: Slider(
                      value: state.volume.clamp(0.0, 1.0),
                      onChanged: (v) => service.setVolume(v),
                    ),
                  ),
                  IconButton(
                    key: const Key('mini_queue_button'),
                    tooltip: '播放队列',
                    onPressed: () => _openQueue(context),
                    icon: const Icon(
                      Icons.queue_music_rounded,
                      color: AppTokens.textPrimary,
                      size: 23,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openQueue(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const QueuePage()));
  }

  double _progressValue(PlaybackState state, TrackRef track) {
    final totalMs = state.duration.inMilliseconds > 0
        ? state.duration.inMilliseconds
        : track.durationSec * 1000;
    if (totalMs <= 0) return 0;
    return (state.position.inMilliseconds / totalMs).clamp(0.0, 1.0).toDouble();
  }

  void _cycleLoop(WidgetRef ref, PlaybackService service, PlaybackState state) {
    final next = switch (state.loopMode) {
      LoopMode.list => LoopMode.single,
      LoopMode.single => LoopMode.shuffle,
      LoopMode.shuffle => LoopMode.list,
    };
    service.setLoopMode(next);
    ref.read(appSettingsControllerProvider.notifier).setLoopMode(next);
  }

  Future<void> _toggleFavorite(
    WidgetRef ref,
    PlaybackState state,
    bool isFav,
  ) async {
    final track = state.currentTrack!;
    await ref
        .read(libraryServiceProvider)
        .setFavorite(
          favorite: !isFav,
          record: FavoriteRecord(
            bvid: track.bvid,
            cid: track.cid,
            title: track.title,
            partTitle: track.partTitle,
            upName: track.upName,
            coverUrl: track.coverUrl,
            durationSec: state.duration.inSeconds > 0
                ? state.duration.inSeconds
                : track.durationSec,
            createdAtMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
  }
}
