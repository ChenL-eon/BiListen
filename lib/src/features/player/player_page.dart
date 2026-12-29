import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/format_utils.dart';
import '../../data/library/library_models.dart';
import '../../player/playback_providers.dart';
import '../../widgets/bili_cover_image.dart';
import '../../widgets/vinyl_artwork.dart';
import '../../widgets/wave_seek_bar.dart';
import '../detail/video_detail_sheet.dart';
import '../library/library_providers.dart';
import '../settings/settings_providers.dart';
import 'lyric_panel.dart';
import 'queue_page.dart';

/// 全屏播放页（阶段 6 按参考稿 DUMO 播放页视觉高还原 + Windows 宽屏双栏适配）。
///
/// 保留红线：只播音频（无视频画面）、无倍速、无定时关闭。
/// 二期 9C 新增 LRC 行级歌词切换视图（默认保持黑胶视图，用户点击「歌词」切换）。
/// 原稿中部的评论/下载/列表三图标替换为真实合规功能：稿件详情选集、音量调节、音质定位。
class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({super.key});

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage> {
  bool _dragging = false;
  bool _showLyrics = false;
  double _dragSeconds = 0;
  final GlobalKey _qualitySectionKey = GlobalKey();

  Future<void> _toggleFavorite(TrackRef track, Duration stateDuration) async {
    final isFav = ref.read(isFavoriteProvider(track.bvid));
    final durSec = stateDuration.inSeconds > 0
        ? stateDuration.inSeconds
        : track.durationSec;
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
            durationSec: durSec,
            createdAtMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isFav ? '已取消收藏' : '已加入本地收藏'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _cycleLoop(PlaybackService service, LoopMode current) {
    final nextMode = switch (current) {
      LoopMode.list => LoopMode.single,
      LoopMode.single => LoopMode.shuffle,
      LoopMode.shuffle => LoopMode.list,
    };
    service.setLoopMode(nextMode);
    ref.read(appSettingsControllerProvider.notifier).setLoopMode(nextMode);
  }

  void _applyQuality(PlaybackService service, AudioQuality q) {
    service.setQuality(q);
    ref.read(appSettingsControllerProvider.notifier).setDefaultQuality(q);
  }

  Future<void> _openVolumeDialog(
    PlaybackService service,
    PlaybackState state,
  ) async {
    var tempVolume = state.volume.clamp(0.0, 1.0);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('音量调节'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${(tempVolume * 100).round()}%',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppTokens.emeraldDeep,
                ),
              ),
              const SizedBox(height: AppTokens.spaceSm),
              Row(
                children: [
                  const Icon(
                    Icons.volume_down_rounded,
                    color: AppTokens.iconTertiary,
                  ),
                  Expanded(
                    child: Slider(
                      value: tempVolume,
                      onChanged: (v) {
                        setDialogState(() => tempVolume = v);
                        service.setVolume(v);
                      },
                    ),
                  ),
                  const Icon(
                    Icons.volume_up_rounded,
                    color: AppTokens.iconTertiary,
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('完成'),
            ),
          ],
        ),
      ),
    );
  }

  void _scrollToQuality() {
    final ctx = _qualitySectionKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: 0.6,
      );
    }
  }

  void _openQueue() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const QueuePage()));
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(playbackServiceProvider);
    final state =
        ref.watch(playbackStateProvider).asData?.value ?? service.currentState;
    final track = state.currentTrack;
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= AppTokens.desktopBreakpoint;

    return Scaffold(
      backgroundColor: AppTokens.canvasBg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 保留 PRD「封面模糊背景」，叠加高比例浅底与极光绿紫渐变，统一参考稿浅亮氛围。
          if (track?.coverUrl != null && track!.coverUrl!.isNotEmpty)
            Positioned.fill(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(
                  sigmaX: AppTokens.coverBlurSigma,
                  sigmaY: AppTokens.coverBlurSigma,
                ),
                child: BiliCoverImage(
                  url: track.coverUrl,
                  borderRadius: 0,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          Positioned.fill(
            child: ColoredBox(color: AppTokens.canvasBg.withValues(alpha: 0.9)),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppTokens.auroraMint.withValues(alpha: 0.46),
                      AppTokens.auroraLavender.withValues(alpha: 0.38),
                      AppTokens.auroraSky.withValues(alpha: 0.22),
                      AppTokens.canvasBg.withValues(alpha: 0),
                    ],
                    stops: const [0.0, 0.38, 0.7, 1.0],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: track == null
                ? _buildEmpty(context)
                : _buildPlayerBody(
                    context: context,
                    service: service,
                    state: state,
                    track: track,
                    isDesktop: isDesktop,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.all(AppTokens.spaceSm),
            child: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            ),
          ),
        ),
        const Expanded(
          child: Center(
            child: Text(
              '当前没有正在播放的音频',
              style: TextStyle(fontSize: 15, color: AppTokens.textSecondary),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPlayerBody({
    required BuildContext context,
    required PlaybackService service,
    required PlaybackState state,
    required TrackRef track,
    required bool isDesktop,
  }) {
    final isFav = ref.watch(isFavoriteProvider(track.bvid));
    final totalMs = state.duration.inMilliseconds > 0
        ? state.duration.inMilliseconds
        : (track.durationSec * 1000);
    final totalSec = totalMs / 1000.0;
    final currentSec = _dragging
        ? _dragSeconds
        : (state.position.inMilliseconds / 1000.0).clamp(
            0.0,
            totalSec > 0 ? totalSec : double.infinity,
          );

    final isLoading = state.status == PlaybackStatus.loading;
    final isPlaying = state.status == PlaybackStatus.playing;

    // 顶部返回 + 居中提示 + 当前音质胶囊（无多余 AppBar 实色块，融入极光底）。
    final backCircle = Material(
      color: AppTokens.cardWhite.withValues(alpha: 0.9),
      shape: const CircleBorder(),
      child: SizedBox(
        width: 40,
        height: 40,
        child: BackButton(
          color: AppTokens.textPrimary,
          style: IconButton.styleFrom(iconSize: 17, padding: EdgeInsets.zero),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
    final topBar = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceMd,
        vertical: AppTokens.spaceXs,
      ),
      child: Row(
        children: [
          backCircle,
          const Spacer(),
          _PlayerModeCapsule(
            showLyrics: _showLyrics,
            onChanged: (v) => setState(() => _showLyrics = v),
          ),
          const Spacer(),
          _QualityPill(
            key: const Key('player_quality_quick'),
            text: state.quality.label,
            onTap: _scrollToQuality,
          ),
        ],
      ),
    );

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                track.displayTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: isDesktop ? 28 : 22,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: AppTokens.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: AppTokens.spaceSm),
            IconButton(
              key: const Key('player_favorite_button'),
              tooltip: isFav ? '取消收藏' : '收藏当前稿件',
              onPressed: () => _toggleFavorite(track, state.duration),
              icon: Icon(
                isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                color: isFav ? AppTokens.coralRed : AppTokens.iconTertiary,
                size: isDesktop ? 30 : 26,
              ),
            ),
          ],
        ),
        Text(
          track.upName != null && track.upName!.isNotEmpty
              ? track.upName!
              : '哔哩哔哩音频',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppTokens.textSecondary,
          ),
        ),
      ],
    );

    // 中部三格浅灰线框图标（参考稿样式，功能映射为：稿件详情 / 音量 / 音质定位）。
    final toolRow = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _ToolSquareButton(
          icon: Icons.article_outlined,
          label: '稿件详情',
          onTap: () => showVideoDetailSheet(
            context,
            bvid: track.bvid,
            title: track.title,
            upName: track.upName,
            coverUrl: track.coverUrl,
            durationSec: track.durationSec,
          ),
        ),
        const SizedBox(width: AppTokens.spaceXl),
        _ToolSquareButton(
          icon: Icons.volume_up_outlined,
          label: '音量',
          onTap: () => _openVolumeDialog(service, state),
        ),
        const SizedBox(width: AppTokens.spaceXl),
        _ToolSquareButton(
          icon: Icons.tune_rounded,
          label: '音质',
          onTap: _scrollToQuality,
        ),
      ],
    );

    final qualitySection = KeyedSubtree(
      key: _qualitySectionKey,
      child: Wrap(
        spacing: AppTokens.spaceSm,
        runSpacing: AppTokens.spaceXs + 2,
        alignment: WrapAlignment.center,
        children: [
          for (final q in AudioQuality.values)
            ChoiceChip(
              key: Key('quality_chip_${q.name}'),
              label: Text(q.label),
              selected: state.quality == q,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              labelPadding: const EdgeInsets.symmetric(horizontal: 9),
              onSelected: (_) => _applyQuality(service, q),
            ),
        ],
      ),
    );

    final progressBlock = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        WaveSeekBar(
          value: totalSec > 0 ? currentSec.clamp(0.0, totalSec) : 0.0,
          max: totalSec,
          height: 36,
          onChanged: totalSec > 0
              ? (v) => setState(() {
                  _dragging = true;
                  _dragSeconds = v;
                })
              : null,
          onChangeEnd: totalSec > 0
              ? (v) {
                  service.seekTo(Duration(milliseconds: (v * 1000).round()));
                  setState(() => _dragging = false);
                }
              : null,
          onChangeCancel: () {
            // 手势被取消时复位拖拽态且不 seek，避免进度条永久卡在拖拽位置。
            setState(() => _dragging = false);
          },
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              formatDurationSec(currentSec.round()),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppTokens.textSecondary,
              ),
            ),
            Text(
              formatDurationSec(totalMs ~/ 1000),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppTokens.textSecondary,
              ),
            ),
          ],
        ),
      ],
    );

    final controlsRow = Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
          key: const Key('player_loop_button'),
          tooltip: state.loopMode.label,
          iconSize: 26,
          onPressed: () => _cycleLoop(service, state.loopMode),
          icon: Icon(switch (state.loopMode) {
            LoopMode.list => Icons.repeat_rounded,
            LoopMode.single => Icons.repeat_one_rounded,
            LoopMode.shuffle => Icons.shuffle_rounded,
          }, color: AppTokens.textPrimary),
        ),
        IconButton(
          key: const Key('player_previous_button'),
          tooltip: '上一首',
          iconSize: 36,
          onPressed: () => service.previous(),
          icon: const Icon(
            Icons.skip_previous_rounded,
            color: AppTokens.textPrimary,
          ),
        ),
        // 中央大黑圆播放/暂停主钮（参考稿炭黑圆底白图标 + 柔绿投影光晕）。
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppTokens.emerald.withValues(alpha: 0.22),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: IconButton.filled(
            key: const Key('player_play_pause_button'),
            iconSize: 40,
            style: IconButton.styleFrom(
              backgroundColor: AppTokens.inkBlack,
              foregroundColor: AppTokens.cardWhite,
              minimumSize: const Size(72, 72),
              maximumSize: const Size(72, 72),
              shape: const CircleBorder(),
            ),
            onPressed: () => service.playPause(),
            icon: isLoading
                ? const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: AppTokens.cardWhite,
                    ),
                  )
                : Icon(
                    isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
          ),
        ),
        IconButton(
          key: const Key('player_next_button'),
          tooltip: '下一首',
          iconSize: 36,
          onPressed: () => service.next(),
          icon: const Icon(
            Icons.skip_next_rounded,
            color: AppTokens.textPrimary,
          ),
        ),
        // 参考稿底部最右三横线队列入口。
        IconButton(
          key: const Key('player_queue_button'),
          tooltip: '播放队列（${state.queue.length}）',
          iconSize: 26,
          onPressed: _openQueue,
          icon: const Icon(
            Icons.format_list_bulleted_rounded,
            color: AppTokens.textPrimary,
          ),
        ),
      ],
    );

    final errorBlock =
        (state.errorMessage != null && state.errorMessage!.isNotEmpty)
        ? Container(
            margin: const EdgeInsets.only(top: AppTokens.spaceMd),
            padding: const EdgeInsets.all(AppTokens.spaceSm + 4),
            decoration: BoxDecoration(
              color: AppTokens.coralRedSoft,
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              border: Border.all(
                color: AppTokens.coralRed.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    state.errorMessage!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTokens.coralRed,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => service.play(),
                  child: const Text('重试'),
                ),
              ],
            ),
          )
        : const SizedBox.shrink();

    if (isDesktop) {
      // Windows 宽屏双栏：左侧大封面黑胶组合，右侧标题控制与音质进度。
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppTokens.spaceXl,
          0,
          AppTokens.spaceXl,
          AppTokens.spaceXl,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(
              children: [
                topBar,
                const SizedBox(height: AppTokens.spaceLg),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.only(
                            right: AppTokens.spaceLg,
                          ),
                          child: _showLyrics
                              ? SizedBox(
                                  height: math.min(
                                    MediaQuery.sizeOf(context).height * 0.56,
                                    420,
                                  ),
                                  child: const LyricPanel(),
                                )
                              : VinylHeroArtwork(
                                  coverUrl: track.coverUrl,
                                  coverSize: math.min(
                                    MediaQuery.sizeOf(context).height * 0.48,
                                    340,
                                  ),
                                  exposeRatio: 0.58,
                                ),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 6,
                      child: Padding(
                        padding: const EdgeInsets.only(left: AppTokens.spaceLg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            titleBlock,
                            const SizedBox(height: AppTokens.spaceLg),
                            toolRow,
                            const SizedBox(height: AppTokens.spaceMd),
                            qualitySection,
                            const SizedBox(height: AppTokens.spaceMd),
                            progressBlock,
                            const SizedBox(height: AppTokens.spaceSm),
                            controlsRow,
                            errorBlock,
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    // 窄屏单列（高度紧凑，保证测试默认 800×600 下音质 Chip 与主控按钮同屏可见）。
    final compactWidth = MediaQuery.sizeOf(context).width;
    final coverSize = compactWidth < 500
        ? (compactWidth * 0.56).clamp(160.0, 232.0)
        : 198.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.spaceLg,
        0,
        AppTokens.spaceLg,
        AppTokens.spaceLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          topBar,
          const SizedBox(height: AppTokens.spaceXs),
          Center(
            child: _showLyrics
                ? SizedBox(height: coverSize + 96, child: const LyricPanel())
                : VinylHeroArtwork(
                    coverUrl: track.coverUrl,
                    coverSize: coverSize,
                    exposeRatio: 0.38,
                  ),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          titleBlock,
          const SizedBox(height: AppTokens.spaceSm),
          toolRow,
          const SizedBox(height: AppTokens.spaceSm),
          qualitySection,
          const SizedBox(height: AppTokens.spaceSm),
          progressBlock,
          const SizedBox(height: AppTokens.spaceXs),
          controlsRow,
          errorBlock,
        ],
      ),
    );
  }
}

class _QualityPill extends StatelessWidget {
  const _QualityPill({required this.text, required this.onTap, super.key});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTokens.emeraldSoft,
      borderRadius: BorderRadius.circular(AppTokens.radiusPill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppTokens.emeraldDeep,
            ),
          ),
        ),
      ),
    );
  }
}

/// 参考稿播放页中部的灰色线框小圆角方块图标。
class _ToolSquareButton extends StatelessWidget {
  const _ToolSquareButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusSmPlus),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 40,
              decoration: BoxDecoration(
                color: AppTokens.surfaceSoft.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(AppTokens.radiusSmPlus),
                border: Border.all(color: AppTokens.hairline),
              ),
              child: Icon(icon, size: 20, color: AppTokens.textSecondary),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                color: AppTokens.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 顶栏中央「黑胶 / 歌词」分段切换胶囊（紧凑高度不挤压下方布局）。
class _PlayerModeCapsule extends StatelessWidget {
  const _PlayerModeCapsule({required this.showLyrics, required this.onChanged});

  final bool showLyrics;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget segment({
      required Key key,
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return Material(
        key: key,
        color: selected ? AppTokens.cardWhite : AppTokens.transparent,
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
        elevation: selected ? 1 : 0,
        shadowColor: AppTokens.emerald.withValues(alpha: 0.15),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTokens.radiusPill),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected
                    ? AppTokens.emeraldDeep
                    : AppTokens.textSecondary,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppTokens.emeraldSoft.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          segment(
            key: const Key('player_tab_vinyl'),
            label: '黑胶',
            selected: !showLyrics,
            onTap: () => onChanged(false),
          ),
          segment(
            key: const Key('player_tab_lyrics'),
            label: '歌词',
            selected: showLyrics,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }
}
