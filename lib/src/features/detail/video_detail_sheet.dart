import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/utils/format_utils.dart';
import '../../data/bili/bili_providers.dart';
import '../../data/bili/models/bili_models.dart';
import '../../data/library/library_models.dart';
import '../../player/playback_providers.dart';
import '../../widgets/aurora_backdrop.dart';
import '../../widgets/bili_cover_image.dart';
import '../library/library_providers.dart';

/// 统一打开稿件详情弹窗（手机底部弹窗，桌面居中圆角对话框）。
///
/// 详情数据仅来自协议层 [ContentRepository.videoDetail]（内存缓存 + 在途合并），
/// 选集规则沿用 ugc_season 优先否则分 P pages；不做 UP 主搜索或播客时长过滤。
Future<void> showVideoDetailSheet(
  BuildContext context, {
  required String bvid,
  String? title,
  String? upName,
  String? coverUrl,
  int durationSec = 0,
}) {
  final width = MediaQuery.sizeOf(context).width;
  if (width >= AppTokens.desktopBreakpoint) {
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.spaceXxl,
          vertical: AppTokens.spaceLg,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 660,
            maxHeight: MediaQuery.sizeOf(context).height * 0.86,
          ),
          child: VideoDetailSheet(
            bvid: bvid,
            initialTitle: title,
            initialUpName: upName,
            initialCoverUrl: coverUrl,
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTokens.transparent,
    builder: (sheetContext) {
      final h = MediaQuery.sizeOf(sheetContext).height * 0.84;
      return SizedBox(
        height: h,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppTokens.radiusXxl),
          ),
          child: VideoDetailSheet(
            bvid: bvid,
            initialTitle: title,
            initialUpName: upName,
            initialCoverUrl: coverUrl,
          ),
        ),
      );
    },
  );
}

class VideoDetailSheet extends ConsumerStatefulWidget {
  const VideoDetailSheet({
    required this.bvid,
    this.initialTitle,
    this.initialUpName,
    this.initialCoverUrl,
    super.key,
  });

  final String bvid;
  final String? initialTitle;
  final String? initialUpName;
  final String? initialCoverUrl;

  @override
  ConsumerState<VideoDetailSheet> createState() => _VideoDetailSheetState();
}

class _VideoDetailSheetState extends ConsumerState<VideoDetailSheet> {
  late Future<VideoDetail> _future;
  final ScrollController _episodeScrollController = ScrollController();
  final Map<int, GlobalKey> _episodeAnchorKeys = <int, GlobalKey>{};
  bool _initialScrollDone = false;

  @override
  void initState() {
    super.initState();
    _future = ref.read(contentRepositoryProvider).videoDetail(widget.bvid);
  }

  @override
  void dispose() {
    _episodeScrollController.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = ref
          .read(contentRepositoryProvider)
          .videoDetail(widget.bvid, forceRefresh: true);
    });
  }

  Future<void> _appendAllToQueue(VideoDetail detail) async {
    final service = ref.read(playbackServiceProvider);
    final st = service.currentState;
    final wasActive = st.status != PlaybackStatus.idle && st.queue.isNotEmpty;
    final messenger = ScaffoldMessenger.of(context);
    final tracks = _buildTracks(detail);
    await service.appendToQueue(tracks);
    if (!mounted) return;
    Navigator.of(context).pop();
    if (wasActive) {
      messenger.showSnackBar(
        SnackBar(content: Text('已追加 ${tracks.length} 集到播放队列末尾')),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text('已加入 ${tracks.length} 集并开始播放'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _playNextEpisode(TrackRef track, String epTitle) async {
    final service = ref.read(playbackServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    await service.playNextInQueue(track);
    if (!mounted) return;
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '已设为下一首播放：$epTitle',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  List<TrackRef> _buildTracks(VideoDetail detail) {
    return [
      for (final ep in detail.episodes)
        TrackRef(
          bvid: ep.bvid.isNotEmpty ? ep.bvid : detail.bvid,
          cid: ep.cid,
          // title 保留干净主标题，分集名单独存 partTitle，UI 通过 displayTitle 优先展示分集名。
          title: detail.title,
          partTitle: ep.title.trim().isNotEmpty ? ep.title : null,
          upName: detail.ownerName,
          coverUrl: (ep.coverUrl != null && ep.coverUrl!.isNotEmpty)
              ? ep.coverUrl
              : detail.coverUrl,
          durationSec: ep.durationSec > 0 ? ep.durationSec : detail.durationSec,
        ),
    ];
  }

  /// 首次渲染完成后自动把列表定位到「正在播放的分集」或「当前打开的稿件所在集」，
  /// 避免打开跨稿件合集时弹窗标题是《宅男》、列表顶部却停在别的第 1 集。
  void _scheduleScrollToCurrent(List<TrackRef> tracks) {
    if (_initialScrollDone || tracks.isEmpty) return;
    _initialScrollDone = true;
    final currentTrack = ref
        .read(playbackServiceProvider)
        .currentState
        .currentTrack;
    var targetIndex = -1;
    if (currentTrack != null) {
      targetIndex = tracks.indexWhere(
        (t) =>
            t.bvid == currentTrack.bvid &&
            (t.cid == currentTrack.cid || currentTrack.cid == null),
      );
    }
    if (targetIndex < 0) {
      targetIndex = tracks.indexWhere((t) => t.bvid == widget.bvid);
    }
    if (targetIndex <= 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_episodeScrollController.hasClients) return;
      final pos = _episodeScrollController.position;
      final offset = (targetIndex * 66.0).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      );
      _episodeScrollController.jumpTo(offset);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = _episodeAnchorKeys[targetIndex]?.currentContext;
        if (ctx != null && ctx.mounted) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.25,
            duration: Duration.zero,
          );
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuroraBackdrop(
      topHeight: 240,
      baseColor: AppTokens.canvasBg,
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: AppTokens.spaceSm),
            Center(
              child: Container(
                width: 38,
                height: 4.5,
                decoration: BoxDecoration(
                  color: AppTokens.hairline,
                  borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<VideoDetail>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError || !snapshot.hasData) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('稿件详情加载失败：${snapshot.error ?? "未知错误"}'),
                          const SizedBox(height: AppTokens.spaceSm),
                          FilledButton.tonal(
                            onPressed: _reload,
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    );
                  }

                  final detail = snapshot.data!;
                  final detailTracks = _buildTracks(detail);
                  _scheduleScrollToCurrent(detailTracks);
                  final detailFav = ref.watch(isFavoriteProvider(detail.bvid));
                  return _buildLoaded(detail, detailTracks, detailFav);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoaded(
    VideoDetail detail,
    List<TrackRef> tracks,
    bool detailFav,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.spaceMd,
            AppTokens.spaceSm,
            AppTokens.spaceMd,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BiliCoverImage(
                    url: detail.coverUrl.isNotEmpty
                        ? detail.coverUrl
                        : widget.initialCoverUrl,
                    width: 64,
                    height: 64,
                    borderRadius: AppTokens.radiusMd,
                  ),
                  const SizedBox(width: AppTokens.spaceSm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          detail.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: AppTokens.spaceXs),
                        Text(
                          'UP主：${detail.ownerName} · 总时长 ${formatDurationSec(detail.durationSec)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppTokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              if (detail.desc.trim().isNotEmpty) ...[
                const SizedBox(height: AppTokens.spaceXs),
                Text(
                  detail.desc.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppTokens.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: AppTokens.spaceSm),
              Wrap(
                spacing: AppTokens.spaceSm,
                children: [
                  _TagPill(
                    text: detail.isSeason ? '合集' : '分 P',
                    background: AppTokens.emeraldSoft,
                    foreground: AppTokens.emeraldDeep,
                  ),
                  if (detail.isPay)
                    const _TagPill(
                      text: '付费/充电专属',
                      background: AppTokens.coralRedSoft,
                      foreground: AppTokens.coralRed,
                    ),
                  _TagPill(
                    text: '共 ${detail.episodes.length} 集',
                    background: AppTokens.surfaceSoft,
                    foreground: AppTokens.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.spaceSm),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      key: const Key('play_all_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTokens.emerald,
                        foregroundColor: AppTokens.cardWhite,
                        elevation: 0,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusPill,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 20),
                      label: Text(
                        '播放全部（${detail.episodes.length} 集）',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                      onPressed: detail.episodes.isEmpty
                          ? null
                          : () {
                              ref
                                  .read(playbackServiceProvider)
                                  .playTrack(tracks.first, queue: tracks);
                              Navigator.of(context).pop();
                            },
                    ),
                  ),
                  const SizedBox(width: AppTokens.spaceSm),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      key: const Key('append_all_button'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTokens.emeraldDeep,
                        backgroundColor: AppTokens.cardWhite,
                        side: const BorderSide(color: AppTokens.emeraldSoftAlt),
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusPill,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.playlist_add_rounded, size: 18),
                      label: const Text(
                        '追加到队列',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13),
                      ),
                      onPressed: detail.episodes.isEmpty
                          ? null
                          : () => _appendAllToQueue(detail),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.spaceSm),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const Key('detail_favorite_button'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: detailFav
                        ? AppTokens.coralRed
                        : AppTokens.textPrimary,
                    backgroundColor: detailFav
                        ? AppTokens.coralRedSoft
                        : AppTokens.cardWhite,
                    side: BorderSide(
                      color: detailFav
                          ? AppTokens.coralRed.withValues(alpha: 0.35)
                          : AppTokens.hairline,
                    ),
                    minimumSize: const Size(0, 40),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                    ),
                  ),
                  icon: Icon(
                    detailFav ? Icons.favorite_rounded : Icons.favorite_border,
                    color: detailFav
                        ? AppTokens.coralRed
                        : AppTokens.iconTertiary,
                    size: 18,
                  ),
                  label: Text(detailFav ? '已收藏本稿件（点击取消）' : '收藏本稿件（本地）'),
                  onPressed: tracks.isEmpty
                      ? null
                      : () async {
                          final nowPlaying = ref
                              .read(playbackServiceProvider)
                              .currentState
                              .currentTrack;
                          var target = tracks.first;
                          if (nowPlaying != null &&
                              nowPlaying.bvid == detail.bvid) {
                            for (final t in tracks) {
                              if (t.cid == nowPlaying.cid) {
                                target = t;
                                break;
                              }
                            }
                          }
                          await ref
                              .read(libraryServiceProvider)
                              .setFavorite(
                                favorite: !detailFav,
                                record: FavoriteRecord(
                                  bvid: target.bvid,
                                  cid: target.cid,
                                  title: target.title,
                                  partTitle: target.partTitle,
                                  upName: target.upName,
                                  coverUrl: target.coverUrl,
                                  durationSec: target.durationSec,
                                  createdAtMs:
                                      DateTime.now().millisecondsSinceEpoch,
                                ),
                              );
                        },
                ),
              ),
              const SizedBox(height: AppTokens.spaceXs),
              const Divider(height: AppTokens.spaceMd),
            ],
          ),
        ),
        Expanded(
          child: Consumer(
            builder: (context, ref, child) {
              final currentTrack =
                  ref.watch(playbackStateProvider).asData?.value.currentTrack ??
                  ref.read(playbackServiceProvider).currentState.currentTrack;
              return ListView.builder(
                controller: _episodeScrollController,
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.spaceMd,
                  0,
                  AppTokens.spaceMd,
                  AppTokens.spaceLg,
                ),
                itemCount: detail.episodes.length,
                itemBuilder: (context, i) {
                  final ep = detail.episodes[i];
                  final t = tracks[i];
                  final isPlayingThis =
                      currentTrack != null &&
                      currentTrack.bvid == t.bvid &&
                      currentTrack.cid == t.cid;
                  final isCurrentArchive = ep.bvid == widget.bvid;
                  final anchorKey = _episodeAnchorKeys.putIfAbsent(
                    i,
                    () => GlobalKey(),
                  );
                  return Padding(
                    key: anchorKey,
                    padding: const EdgeInsets.only(bottom: AppTokens.spaceXs),
                    child: Material(
                      color: isPlayingThis
                          ? AppTokens.emeraldSoft
                          : AppTokens.cardWhite,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                        side: BorderSide(
                          color: isPlayingThis || isCurrentArchive
                              ? AppTokens.emeraldSoftAlt
                              : AppTokens.hairline,
                        ),
                      ),
                      child: ListTile(
                        key: Key('episode_item_$i'),
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.spaceMd,
                          vertical: AppTokens.spaceXxs,
                        ),
                        title: Text(
                          '${ep.index}. ${ep.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: isPlayingThis
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: isPlayingThis || isCurrentArchive
                                ? AppTokens.emeraldDeep
                                : AppTokens.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          isCurrentArchive && !isPlayingThis
                              ? '当前稿件 · ${formatDurationSec(ep.durationSec)}'
                              : '时长 ${formatDurationSec(ep.durationSec)}',
                          style: theme.textTheme.bodySmall,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              key: Key('episode_play_next_$i'),
                              tooltip: '下一首播放',
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints.tightFor(
                                width: 38,
                                height: 40,
                              ),
                              padding: EdgeInsets.zero,
                              onPressed: () => _playNextEpisode(t, ep.title),
                              icon: const Icon(
                                Icons.playlist_play_rounded,
                                size: 22,
                                color: AppTokens.emerald,
                              ),
                            ),
                            Icon(
                              isPlayingThis
                                  ? Icons.equalizer_rounded
                                  : Icons.play_circle_outline_rounded,
                              color: isPlayingThis
                                  ? AppTokens.emerald
                                  : AppTokens.iconTertiary,
                              size: 20,
                            ),
                          ],
                        ),
                        onTap: () {
                          ref
                              .read(playbackServiceProvider)
                              .playTrack(t, queue: tracks);
                          Navigator.of(context).pop();
                        },
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({
    required this.text,
    required this.background,
    required this.foreground,
  });

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}
