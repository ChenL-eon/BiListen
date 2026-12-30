import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/error/bili_exception.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format_utils.dart';
import '../../data/bili/bili_providers.dart';
import '../../data/bili/models/cloud_library_models.dart';
import '../../player/playback_providers.dart';
import '../../widgets/bili_cover_image.dart';
import '../../widgets/mini_player_bar.dart';
import '../login/auth_controller.dart';
import '../login/qr_login_page.dart';
import 'cloud_library_providers.dart';

/// 资料库第三个 Tab：「云端」（B 站云端收藏夹与云端播放历史，纯只读展示与起播）。
///
/// 只读承诺（UI 层明示）：
/// - 不写本地 SQLite、不调用 B 站写/删收藏或历史接口；
/// - 本地收藏与历史仍只存在本机，互不混同。
class CloudLibraryTab extends ConsumerStatefulWidget {
  const CloudLibraryTab({super.key});

  @override
  ConsumerState<CloudLibraryTab> createState() => _CloudLibraryTabState();
}

class _CloudLibraryTabState extends ConsumerState<CloudLibraryTab> {
  int _subTab = 0; // 0 = 云端收藏夹，1 = 云端历史

  Future<void> _refreshCurrent() async {
    if (_subTab == 0) {
      await ref.read(cloudFoldersProvider.notifier).refresh();
    } else {
      await ref.read(cloudHistoryProvider.notifier).refresh();
    }
  }

  Future<void> _openLogin() async {
    await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute<bool>(builder: (_) => const QrLoginPage()));
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authStateProvider);

    if (auth.isInitializing) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!auth.isLoggedIn) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTokens.spaceLg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: _CloudCard(
              child: Padding(
                padding: const EdgeInsets.all(AppTokens.spaceLg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppTokens.emeraldSoft,
                      ),
                      child: const Icon(
                        Icons.cloud_outlined,
                        size: 36,
                        color: AppTokens.emerald,
                      ),
                    ),
                    const SizedBox(height: AppTokens.spaceMd),
                    const Text(
                      '登录后查看 B 站云端',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppTokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppTokens.spaceSm),
                    const Text(
                      '登录后可在线浏览你的 B 站收藏夹和云端播放历史。\n云端内容仅只读展示，不会改变你本机的收藏与历史。',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppTokens.spaceLg),
                    FilledButton.icon(
                      key: const Key('cloud_login_button'),
                      onPressed: () => unawaited(_openLogin()),
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                      label: const Text('扫码登录 B 站'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.spaceMd,
            AppTokens.spaceXs,
            AppTokens.spaceMd,
            AppTokens.spaceXs,
          ),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppTokens.surfaceSoft,
                    borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _SubTabPill(
                          label: '云端收藏夹',
                          selected: _subTab == 0,
                          buttonKey: const Key('cloud_subtab_folders'),
                          onTap: () => setState(() => _subTab = 0),
                        ),
                      ),
                      Expanded(
                        child: _SubTabPill(
                          label: '云端历史',
                          selected: _subTab == 1,
                          buttonKey: const Key('cloud_subtab_history'),
                          onTap: () => setState(() => _subTab = 1),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppTokens.spaceSm),
              IconButton(
                key: const Key('cloud_refresh_button'),
                tooltip: '刷新云端列表',
                color: AppTokens.emerald,
                onPressed: () => unawaited(_refreshCurrent()),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppTokens.spaceMd,
            vertical: AppTokens.spaceXs,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '云端列表仅在线只读 · 不修改 B 站数据，不批量写入本地收藏/历史',
              style: TextStyle(fontSize: 11.5, color: AppTokens.textMuted),
            ),
          ),
        ),
        Expanded(
          child: _subTab == 0
              ? const _CloudFoldersView()
              : const _CloudHistoryView(),
        ),
      ],
    );
  }
}

class _SubTabPill extends StatelessWidget {
  const _SubTabPill({
    required this.label,
    required this.selected,
    required this.buttonKey,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Key buttonKey;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppTokens.spaceXs),
      child: Material(
        key: buttonKey,
        color: selected ? AppTokens.cardWhite : AppTokens.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusPill),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? AppTokens.emeraldDeep
                    : AppTokens.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CloudFoldersView extends ConsumerWidget {
  const _CloudFoldersView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final foldersAsync = ref.watch(cloudFoldersProvider);
    final folders = foldersAsync.asData?.value;

    if (folders == null) {
      if (foldersAsync.hasError) {
        return _CloudErrorState(
          message: _friendlyError(foldersAsync.error),
          onRetry: () => ref.read(cloudFoldersProvider.notifier).refresh(),
        );
      }
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(cloudFoldersProvider.notifier).refresh(),
      child: folders.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: AppTokens.spaceXxl * 2),
                _CloudEmptyView(
                  icon: Icons.folder_open_rounded,
                  title: '暂无 B 站收藏夹',
                  subtitle: '你的账号还没有创建收藏夹，或收藏夹数据暂不可见。',
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppTokens.spaceMd,
                AppTokens.spaceXs,
                AppTokens.spaceMd,
                AppTokens.spaceXl,
              ),
              itemCount: folders.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: AppTokens.spaceSm),
              itemBuilder: (context, index) {
                final folder = folders[index];
                return _CloudCard(
                  child: ListTile(
                    key: ValueKey('cloud_folder_${folder.id}'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.spaceMd,
                      vertical: AppTokens.spaceXs,
                    ),
                    leading: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: AppTokens.emeraldSoft,
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusSmPlus,
                        ),
                      ),
                      child: const Icon(
                        Icons.queue_music_rounded,
                        color: AppTokens.emerald,
                        size: 28,
                      ),
                    ),
                    title: Text(
                      folder.title.isEmpty ? '未命名收藏夹' : folder.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppTokens.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      '${folder.mediaCount} 个内容 · 点击查看',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: AppTokens.iconTertiary,
                    ),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CloudFolderDetailPage(folder: folder),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
    );
  }
}

class _CloudHistoryView extends ConsumerStatefulWidget {
  const _CloudHistoryView();

  @override
  ConsumerState<_CloudHistoryView> createState() => _CloudHistoryViewState();
}

class _CloudHistoryViewState extends ConsumerState<_CloudHistoryView> {
  bool _loadingMoreRequested = false;

  Future<void> _tryLoadMore() async {
    if (_loadingMoreRequested) return;
    final current = ref.read(cloudHistoryProvider).asData?.value;
    if (current == null || !current.hasMore || current.isLoadingMore) return;
    _loadingMoreRequested = true;
    try {
      await ref.read(cloudHistoryProvider.notifier).loadMore();
    } on BiliApiException catch (e) {
      if (mounted) _showSnack(e.message);
    } catch (_) {
      if (mounted) _showSnack('加载更多失败，请稍后重试');
    } finally {
      _loadingMoreRequested = false;
    }
  }

  void _showSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
      );
  }

  Future<void> _playHistoryItem(
    List<CloudHistoryItem> all,
    CloudHistoryItem target,
  ) async {
    if (!target.canPlayAudio) {
      _showSnack('该云端历史记录缺少有效稿件 bvid，暂不支持音频起播');
      return;
    }
    final queue = [
      for (final e in all)
        if (e.canPlayAudio) e.toTrackRef(),
    ];
    var pos = Duration.zero;
    if (target.progressSec > 0 &&
        (target.durationSec <= 0 ||
            target.progressSec < target.durationSec - 3)) {
      pos = Duration(seconds: target.progressSec);
    }
    try {
      await ref
          .read(playbackServiceProvider)
          .playTrack(target.toTrackRef(), queue: queue, initialPosition: pos);
      _showSnack(
        pos > Duration.zero
            ? '从 ${formatDurationSec(pos.inSeconds)} 续播（来自云端历史）'
            : '开始播放（来自云端历史）',
      );
    } catch (e) {
      _showSnack('起播失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(cloudHistoryProvider);
    final state = historyAsync.asData?.value;

    if (state == null) {
      if (historyAsync.hasError) {
        return _CloudErrorState(
          message: _friendlyError(historyAsync.error),
          onRetry: () => ref.read(cloudHistoryProvider.notifier).refresh(),
        );
      }
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(cloudHistoryProvider.notifier).refresh(),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.pixels >=
              notification.metrics.maxScrollExtent - 180) {
            unawaited(_tryLoadMore());
          }
          return false;
        },
        child: state.items.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: AppTokens.spaceXxl * 2),
                  _CloudEmptyView(
                    icon: Icons.cloud_off_outlined,
                    title: '暂无 B 站云端播放历史',
                    subtitle: '你在 B 站客户端或网页看过的视频会出现在这里（只读展示）。',
                  ),
                ],
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.spaceMd,
                  AppTokens.spaceXs,
                  AppTokens.spaceMd,
                  AppTokens.spaceXl,
                ),
                itemCount: state.items.length + 1,
                separatorBuilder: (_, index) => index < state.items.length - 1
                    ? const SizedBox(height: AppTokens.spaceSm)
                    : const SizedBox.shrink(),
                itemBuilder: (context, index) {
                  if (index >= state.items.length) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppTokens.spaceMd,
                      ),
                      child: Center(
                        child: Text(
                          state.hasMore
                              ? (state.isLoadingMore
                                    ? '正在加载更多云端历史…'
                                    : '下拉刷新或继续上滑加载更多')
                              : '已加载全部 ${state.items.length} 条云端历史',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTokens.textMuted,
                          ),
                        ),
                      ),
                    );
                  }
                  final item = state.items[index];
                  final subtitleParts = <String>[
                    if (item.authorName.isNotEmpty) 'UP：${item.authorName}',
                    if (item.durationSec > 0)
                      formatDurationSec(item.durationSec),
                    if (item.viewAt > 0) _formatViewAt(item.viewAt),
                    if (item.progressSec > 0 &&
                        item.durationSec > 0 &&
                        item.progressSec < item.durationSec)
                      '已看 ${formatDurationSec(item.progressSec)}',
                  ];
                  return _CloudCard(
                    child: ListTile(
                      key: ValueKey(
                        'cloud_hist_${item.bvid}_${item.cid}_$index',
                      ),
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
                        item.title.isEmpty ? '未命名稿件' : item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppTokens.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        subtitleParts.join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTokens.textSecondary,
                        ),
                      ),
                      trailing: Icon(
                        item.canPlayAudio
                            ? Icons.play_circle_outline_rounded
                            : Icons.info_outline_rounded,
                        color: item.canPlayAudio
                            ? AppTokens.emerald
                            : AppTokens.textMuted,
                      ),
                      onTap: () =>
                          unawaited(_playHistoryItem(state.items, item)),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// 收藏夹内容二级页（分页加载 `resource/list`，只读起播）。
class CloudFolderDetailPage extends ConsumerStatefulWidget {
  const CloudFolderDetailPage({super.key, required this.folder});

  final CloudFavoriteFolder folder;

  @override
  ConsumerState<CloudFolderDetailPage> createState() =>
      _CloudFolderDetailPageState();
}

class _CloudFolderDetailPageState extends ConsumerState<CloudFolderDetailPage> {
  final List<CloudMediaItem> _items = [];
  int _page = 1;
  bool _hasMore = true;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadFirstPage());
  }

  Future<void> _loadFirstPage() async {
    final seq = ++_requestSeq;
    if (mounted) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
      });
    }
    try {
      final result = await ref
          .read(cloudLibraryRepositoryProvider)
          .fetchFolderItems(widget.folder.id, page: 1);
      if (!mounted || seq != _requestSeq) return;
      final seen = <int>{};
      setState(() {
        _items
          ..clear()
          ..addAll(result.items.where((e) => seen.add(e.id)));
        _page = result.page;
        _hasMore = result.hasMore;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = _friendlyError(e);
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    final seq = _requestSeq;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final result = await ref
          .read(cloudLibraryRepositoryProvider)
          .fetchFolderItems(widget.folder.id, page: nextPage);
      if (!mounted || seq != _requestSeq) return;
      final existingIds = <int>{for (final e in _items) e.id};
      setState(() {
        // 收藏夹跨页在云端增删收藏时可能返回重复稿件：按 id 去重，避免相同 ValueKey 渲染报错。
        _items.addAll(result.items.where((e) => existingIds.add(e.id)));
        _page = result.page;
        _hasMore = result.hasMore;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('加载下一页失败：${_friendlyError(e)}'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
      );
  }

  Future<void> _playSingle(CloudMediaItem item) async {
    if (!item.canPlayAudio) {
      _snack('该收藏为非视频稿件（类型 ${item.type}），仅保留展示，不支持普通稿件音频起播');
      return;
    }
    final queue = [
      for (final e in _items)
        if (e.canPlayAudio) e.toTrackRef(),
    ];
    try {
      await ref
          .read(playbackServiceProvider)
          .playTrack(item.toTrackRef(), queue: queue);
      _snack('开始播放（云端收藏列表保持只读）');
    } catch (_) {
      _snack('起播失败，请稍后重试');
    }
  }

  Future<void> _playAll() async {
    final playable = [
      for (final e in _items)
        if (e.canPlayAudio) e,
    ];
    if (playable.isEmpty) {
      _snack('当前列表中没有可直接起播的视频稿件');
      return;
    }
    final queue = [for (final e in playable) e.toTrackRef()];
    try {
      await ref
          .read(playbackServiceProvider)
          .playTrack(queue.first, queue: queue);
      _snack('已按当前云端列表开始播放');
    } catch (_) {
      _snack('起播失败，请稍后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTokens.canvasBg,
      appBar: AppBar(
        title: Text(
          widget.folder.title.isEmpty ? '云端收藏夹' : widget.folder.title,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      bottomNavigationBar: const MiniPlayerBar(),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppTokens.contentMaxWidth,
            ),
            child: Column(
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
                      Expanded(
                        child: Text(
                          '已加载 ${_items.length} 条 · 云端只读',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTokens.textSecondary,
                          ),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        key: const Key('cloud_folder_play_all_button'),
                        onPressed: _items.isEmpty || _loading
                            ? null
                            : () => unawaited(_playAll()),
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: const Text('播放列表'),
                      ),
                    ],
                  ),
                ),
                Expanded(child: _buildBody()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty) {
      return _CloudErrorState(message: _error!, onRetry: _loadFirstPage);
    }
    return RefreshIndicator(
      onRefresh: _loadFirstPage,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.pixels >=
              notification.metrics.maxScrollExtent - 180) {
            unawaited(_loadMore());
          }
          return false;
        },
        child: _items.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: AppTokens.spaceXxl * 2),
                  _CloudEmptyView(
                    icon: Icons.folder_open_rounded,
                    title: '收藏夹为空',
                    subtitle: '该收藏夹内暂时没有内容。',
                  ),
                ],
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.spaceMd,
                  AppTokens.spaceXs,
                  AppTokens.spaceMd,
                  AppTokens.spaceXl,
                ),
                itemCount: _items.length + 1,
                separatorBuilder: (_, index) => index < _items.length - 1
                    ? const SizedBox(height: AppTokens.spaceSm)
                    : const SizedBox.shrink(),
                itemBuilder: (context, index) {
                  if (index >= _items.length) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppTokens.spaceMd,
                      ),
                      child: Center(
                        child: Text(
                          _loadingMore
                              ? '加载下一页…'
                              : (_hasMore
                                    ? '继续上滑加载'
                                    : '已加载全部 ${_items.length} 条'),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTokens.textMuted,
                          ),
                        ),
                      ),
                    );
                  }
                  final item = _items[index];
                  final parts = <String>[
                    if (!item.canPlayAudio)
                      item.bvid.isEmpty
                          ? '非视频收藏（类型 ${item.type}）'
                          : '类型 ${item.type}',
                    if (item.upperName.isNotEmpty) 'UP：${item.upperName}',
                    if (item.durationSec > 0)
                      formatDurationSec(item.durationSec),
                  ];
                  return _CloudCard(
                    child: ListTile(
                      key: ValueKey('cloud_media_${item.id}'),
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
                        item.title.isEmpty ? '未命名条目' : item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: item.canPlayAudio
                              ? AppTokens.textPrimary
                              : AppTokens.textSecondary,
                        ),
                      ),
                      subtitle: Text(
                        parts.isEmpty ? item.bvid : parts.join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTokens.textSecondary,
                        ),
                      ),
                      trailing: Icon(
                        item.canPlayAudio
                            ? Icons.play_circle_outline_rounded
                            : Icons.block_rounded,
                        color: item.canPlayAudio
                            ? AppTokens.emerald
                            : AppTokens.textMuted,
                        size: 24,
                      ),
                      onTap: () => unawaited(_playSingle(item)),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _CloudCard extends StatelessWidget {
  const _CloudCard({required this.child});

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

class _CloudEmptyView extends StatelessWidget {
  const _CloudEmptyView({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppTokens.spaceLg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppTokens.emeraldSoft,
            ),
            child: Icon(icon, size: 34, color: AppTokens.emerald),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          Text(
            title,
            style: const TextStyle(
              fontSize: 16.5,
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
    );
  }
}

class _CloudErrorState extends StatelessWidget {
  const _CloudErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.spaceLg),
        child: _CloudCard(
          child: Padding(
            padding: const EdgeInsets.all(AppTokens.spaceLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 40,
                  color: AppTokens.emerald,
                ),
                const SizedBox(height: AppTokens.spaceMd),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: AppTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: AppTokens.spaceMd),
                FilledButton.tonalIcon(
                  key: const Key('cloud_retry_button'),
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('重试'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _friendlyError(Object? error) {
  if (error is BiliApiException) return error.message;
  return '加载失败，请检查网络后重试';
}

String _formatViewAt(int seconds) {
  final dt = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
}
