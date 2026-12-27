import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/app_info.dart';
import '../core/theme/tokens.dart';
import '../core/utils/format_utils.dart';
import '../data/bili/bili_providers.dart';
import '../data/bili/models/bili_models.dart';
import '../data/library/library_models.dart';
import '../features/library/library_page.dart';
import '../features/library/library_providers.dart';
import '../features/login/auth_controller.dart';
import '../features/login/qr_login_page.dart';
import '../features/search/search_controller.dart';
import '../features/settings/settings_page.dart';
import '../player/playback_providers.dart';
import '../widgets/mini_player_bar.dart';

/// 阶段 5 功能验收首页（非正式 UI；阶段 6 按 Figma 设计稿重做页面结构）。
class Stage2HomePage extends ConsumerStatefulWidget {
  const Stage2HomePage({super.key});

  @override
  ConsumerState<Stage2HomePage> createState() => _Stage2HomePageState();
}

class _Stage2HomePageState extends ConsumerState<Stage2HomePage> {
  final TextEditingController _keywordController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 200) {
      ref.read(searchProvider.notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _keywordController.dispose();
    super.dispose();
  }

  void _submitSearch([String? value]) {
    final kw = (value ?? _keywordController.text).trim();
    FocusScope.of(context).unfocus();
    if (kw.isEmpty) return;
    ref.read(searchProvider.notifier).search(kw);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authStateProvider);
    final search = ref.watch(searchProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text('${AppInfo.appName} · 阶段 5'),
        actions: [
          IconButton(
            key: const Key('home_favorites_button'),
            icon: const Icon(Icons.favorite_border),
            tooltip: '本地收藏',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const LibraryPage(initialTab: 0),
              ),
            ),
          ),
          IconButton(
            key: const Key('home_history_button'),
            icon: const Icon(Icons.history),
            tooltip: '播放历史',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const LibraryPage(initialTab: 1),
              ),
            ),
          ),
          IconButton(
            key: const Key('home_settings_button'),
            icon: const Icon(Icons.settings_outlined),
            tooltip: '设置',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
            ),
          ),
        ],
      ),
      bottomNavigationBar: const MiniPlayerBar(),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.spaceMd,
                vertical: AppTokens.spaceXs,
              ),
              child: _AccountCard(auth: auth),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.spaceMd,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _keywordController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: _submitSearch,
                      decoration: const InputDecoration(
                        hintText: '搜索 B 站视频稿件（音乐、翻唱、纯音乐…）',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.search),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.spaceSm),
                  FilledButton(
                    onPressed: search.isLoading ? null : () => _submitSearch(),
                    child: const Text('搜索'),
                  ),
                ],
              ),
            ),
            if (search.errorMessage != null && search.items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.spaceMd,
                  vertical: AppTokens.spaceXs,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        search.errorMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          ref.read(searchProvider.notifier).loadMore(),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: AppTokens.spaceSm),
            Expanded(child: _buildResultArea(search, theme, scheme)),
          ],
        ),
      ),
    );
  }

  Widget _buildResultArea(
    SearchState search,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    if (!search.hasSearched) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.spaceLg),
          child: Text(
            '输入关键词搜索 B 站稿件。\n点击卡片右侧 ▶ 直接播放首集；点击卡片可选集起播（支持后台与锁屏控制）。',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.outline),
          ),
        ),
      );
    }

    if (search.isLoading && search.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (search.errorMessage != null && search.items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_outlined, size: 40, color: scheme.outline),
              const SizedBox(height: AppTokens.spaceSm),
              Text(
                search.errorMessage!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: AppTokens.spaceMd),
              FilledButton.tonal(
                onPressed: () => _submitSearch(search.keyword),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }

    if (search.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => ref.read(searchProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 120),
            Center(child: Text('没有找到相关视频稿件')),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(searchProvider.notifier).refresh(),
      child: ListView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: search.items.length + 1,
        itemBuilder: (context, index) {
          if (index == search.items.length) {
            return Padding(
              padding: const EdgeInsets.all(AppTokens.spaceMd),
              child: Center(
                child: search.isLoadingMore
                    ? const CircularProgressIndicator()
                    : search.hasMore
                    ? TextButton(
                        onPressed: () =>
                            ref.read(searchProvider.notifier).loadMore(),
                        child: const Text('加载更多'),
                      )
                    : Text(
                        '已展示当前结果（共 ${search.items.length} 条）',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.outline,
                        ),
                      ),
              ),
            );
          }
          final item = search.items[index];
          return _SearchItemCard(
            item: item,
            onTap: () => _showDetailSheet(item),
            onQuickPlay: () => _quickPlay(item),
          );
        },
      ),
    );
  }

  void _quickPlay(VideoSearchItem item) {
    // cid 传空由播放核心自动调用详情接口补齐第一集 cid，再实时解析音频流起播。
    ref
        .read(playbackServiceProvider)
        .playTrack(
          TrackRef(
            bvid: item.bvid,
            title: item.title,
            upName: item.author,
            coverUrl: item.coverUrl,
            durationSec: item.durationSec,
          ),
        );
  }

  void _showDetailSheet(VideoSearchItem item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _DetailSheet(initialItem: item),
    );
  }
}

class _AccountCard extends ConsumerWidget {
  const _AccountCard({required this.auth});

  final AuthState auth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final profile = auth.profile;

    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          if (auth.isInitializing)
            const ListTile(
              leading: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              title: Text('正在初始化登录状态…'),
            )
          else if (profile != null)
            ListTile(
              leading: _Avatar(url: profile.faceUrl, name: profile.uname),
              title: Text(profile.uname),
              subtitle: Text('已登录 · UID ${profile.mid}'),
              trailing: TextButton(
                onPressed: () => ref.read(authStateProvider.notifier).logout(),
                child: const Text('退出登录'),
              ),
            )
          else
            ListTile(
              leading: const Icon(Icons.person_outline, size: 32),
              title: const Text('当前：游客模式'),
              subtitle: const Text('可搜索与查看选集；扫码登录可解锁更高音质'),
              trailing: FilledButton.tonal(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<bool>(
                      builder: (context) => const QrLoginPage(),
                    ),
                  );
                },
                child: const Text('扫码登录'),
              ),
            ),
          if (auth.notice != null && auth.notice!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.spaceMd,
                0,
                AppTokens.spaceMd,
                AppTokens.spaceSm,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  auth.notice!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.url, required this.name});

  final String url;
  final String name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fallback = CircleAvatar(
      backgroundColor: scheme.primaryContainer,
      child: Text(
        name.isNotEmpty ? String.fromCharCode(name.runes.first) : 'B',
        style: TextStyle(color: scheme.onPrimaryContainer),
      ),
    );
    if (url.isEmpty) return fallback;
    return ClipOval(
      child: Image.network(
        url,
        width: 40,
        height: 40,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => fallback,
      ),
    );
  }
}

class _SearchItemCard extends StatelessWidget {
  const _SearchItemCard({
    required this.item,
    required this.onTap,
    this.onQuickPlay,
  });

  final VideoSearchItem item;
  final VoidCallback onTap;
  final VoidCallback? onQuickPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceMd,
        vertical: AppTokens.spaceXs,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.spaceSm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                child: item.coverUrl.isNotEmpty
                    ? Image.network(
                        item.coverUrl,
                        width: 96,
                        height: 60,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            _coverPlaceholder(scheme),
                      )
                    : _coverPlaceholder(scheme),
              ),
              const SizedBox(width: AppTokens.spaceSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppTokens.spaceXs),
                    Text(
                      item.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppTokens.spaceXs),
                    Text(
                      '时长 ${formatDurationSec(item.durationSec)} · 播放 ${formatPlayCount(item.playCount)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
              if (onQuickPlay != null)
                IconButton(
                  key: Key('quick_play_${item.bvid}'),
                  tooltip: '立即播放首集',
                  onPressed: onQuickPlay,
                  icon: Icon(
                    Icons.play_circle_fill,
                    color: scheme.primary,
                    size: 32,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _coverPlaceholder(ColorScheme scheme) => Container(
    width: 96,
    height: 60,
    color: scheme.surfaceContainerHighest,
    alignment: Alignment.center,
    child: Icon(Icons.music_note_outlined, color: scheme.outline),
  );
}

class _DetailSheet extends ConsumerStatefulWidget {
  const _DetailSheet({required this.initialItem});

  final VideoSearchItem initialItem;

  @override
  ConsumerState<_DetailSheet> createState() => _DetailSheetState();
}

class _DetailSheetState extends ConsumerState<_DetailSheet> {
  late Future<VideoDetail> _future;

  @override
  void initState() {
    super.initState();
    _future = ref
        .read(contentRepositoryProvider)
        .videoDetail(widget.initialItem.bvid);
  }

  void _reload() {
    setState(() {
      _future = ref
          .read(contentRepositoryProvider)
          .videoDetail(widget.initialItem.bvid, forceRefresh: true);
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
          title: detail.episodes.length > 1
              ? '${detail.title} · ${ep.title}'
              : detail.title,
          upName: detail.ownerName,
          coverUrl: detail.coverUrl,
          durationSec: ep.durationSec,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final height = MediaQuery.of(context).size.height * 0.75;

    return SizedBox(
      height: height,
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
          final detailFav = ref.watch(isFavoriteProvider(detail.bvid));
          return SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.spaceMd,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(detail.title, style: theme.textTheme.titleMedium),
                      const SizedBox(height: AppTokens.spaceXs),
                      Text(
                        'UP主：${detail.ownerName} · 总时长 ${formatDurationSec(detail.durationSec)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppTokens.spaceXs),
                      Wrap(
                        spacing: AppTokens.spaceSm,
                        children: [
                          Chip(
                            label: Text(detail.isSeason ? '合集' : '分 P'),
                            visualDensity: VisualDensity.compact,
                          ),
                          if (detail.isPay)
                            Chip(
                              label: const Text('付费/充电专属'),
                              visualDensity: VisualDensity.compact,
                              backgroundColor: scheme.errorContainer,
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
                              icon: const Icon(Icons.play_arrow),
                              label: Text(
                                '播放全部（${detail.episodes.length} 集）',
                                overflow: TextOverflow.ellipsis,
                              ),
                              onPressed: detail.episodes.isEmpty
                                  ? null
                                  : () {
                                      final tracks = _buildTracks(detail);
                                      ref
                                          .read(playbackServiceProvider)
                                          .playTrack(
                                            tracks.first,
                                            queue: tracks,
                                          );
                                      Navigator.of(context).pop();
                                    },
                            ),
                          ),
                          const SizedBox(width: AppTokens.spaceSm),
                          Expanded(
                            flex: 2,
                            child: OutlinedButton.icon(
                              key: const Key('append_all_button'),
                              icon: const Icon(Icons.playlist_add, size: 20),
                              label: const Text(
                                '追加到队列',
                                overflow: TextOverflow.ellipsis,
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
                          icon: Icon(
                            detailFav ? Icons.favorite : Icons.favorite_border,
                          ),
                          label: Text(detailFav ? '已收藏本稿件（点击取消）' : '收藏本稿件（本地）'),
                          onPressed: detailTracks.isEmpty
                              ? null
                              : () async {
                                  final nowPlaying = ref
                                      .read(playbackServiceProvider)
                                      .currentState
                                      .currentTrack;
                                  var target = detailTracks.first;
                                  if (nowPlaying != null &&
                                      nowPlaying.bvid == detail.bvid) {
                                    for (final t in detailTracks) {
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
                                          upName: target.upName,
                                          coverUrl: target.coverUrl,
                                          durationSec: target.durationSec,
                                          createdAtMs: DateTime.now()
                                              .millisecondsSinceEpoch,
                                        ),
                                      );
                                },
                        ),
                      ),
                      const Divider(height: AppTokens.spaceLg),
                    ],
                  ),
                ),
                Expanded(
                  child: Consumer(
                    builder: (context, ref, child) {
                      final currentTrack =
                          ref
                              .watch(playbackStateProvider)
                              .asData
                              ?.value
                              .currentTrack ??
                          ref
                              .read(playbackServiceProvider)
                              .currentState
                              .currentTrack;
                      final tracks = _buildTracks(detail);
                      return ListView.builder(
                        itemCount: detail.episodes.length,
                        itemBuilder: (context, i) {
                          final ep = detail.episodes[i];
                          final t = tracks[i];
                          final isPlayingThis =
                              currentTrack != null &&
                              currentTrack.bvid == t.bvid &&
                              currentTrack.cid == t.cid;
                          return ListTile(
                            key: Key('episode_item_$i'),
                            dense: true,
                            selected: isPlayingThis,
                            title: Text(
                              '${ep.index}. ${ep.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '时长 ${formatDurationSec(ep.durationSec)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.outline,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  key: Key('episode_play_next_$i'),
                                  tooltip: '下一首播放',
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints.tightFor(
                                    width: 36,
                                    height: 40,
                                  ),
                                  padding: EdgeInsets.zero,
                                  onPressed: () =>
                                      _playNextEpisode(t, ep.title),
                                  icon: Icon(
                                    Icons.playlist_play,
                                    size: 22,
                                    color: scheme.primary,
                                  ),
                                ),
                                Icon(
                                  isPlayingThis
                                      ? Icons.equalizer
                                      : Icons.play_circle_outline,
                                  color: isPlayingThis ? scheme.primary : null,
                                ),
                              ],
                            ),
                            onTap: () {
                              ref
                                  .read(playbackServiceProvider)
                                  .playTrack(t, queue: tracks);
                              Navigator.of(context).pop();
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
